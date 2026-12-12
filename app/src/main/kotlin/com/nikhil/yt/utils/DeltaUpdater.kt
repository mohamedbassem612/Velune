package com.nikhil.yt.utils

import android.content.Context
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.os.Build
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.io.RandomAccessFile
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.Locale

private const val MAX_PATCH_SIZE = 512L * 1024L * 1024L
private const val MAX_APK_SIZE = 1024L * 1024L * 1024L
private const val MAX_PATCH_RATIO = 0.80

private data class UpdateManifest(
    val format: String,
    val packageName: String,
    val device: String,
    val baseVersionCode: Long,
    val targetVersionCode: Long,
    val baseSha256: String,
    val targetApkSha256: String,
    val patchSha256: String,
    val signingCertificateSha256: String,
    val patchUrl: String,
    val patchSizeBytes: Long,
    val apkSizeBytes: Long
) {
    companion object {
        private val SHA256_PATTERN = Regex("^[0-9a-fA-F]{64}$")

        fun parse(json: String): UpdateManifest {
            val obj = JSONObject(json)

            fun requiredString(name: String): String {
                val value = obj.optString(name, "").trim()
                require(value.isNotEmpty()) { "Manifest field '$name' is missing" }
                return value
            }

            fun requiredLong(name: String): Long {
                require(obj.has(name) && !obj.isNull(name)) {
                    "Manifest field '$name' is missing"
                }
                return obj.getLong(name)
            }

            fun requiredHash(name: String): String {
                val value = requiredString(name)
                require(SHA256_PATTERN.matches(value)) {
                    "Manifest field '$name' is not a SHA-256 hash"
                }
                return value.lowercase(Locale.ROOT)
            }

            val manifest = UpdateManifest(
                format = requiredString("format"),
                packageName = requiredString("packageName"),
                device = requiredString("device").lowercase(Locale.ROOT),
                baseVersionCode = requiredLong("baseVersionCode"),
                targetVersionCode = requiredLong("targetVersionCode"),
                baseSha256 = requiredHash("baseSha256"),
                targetApkSha256 = requiredHash("targetApkSha256"),
                patchSha256 = requiredHash("patchSha256"),
                signingCertificateSha256 =
                    requiredHash("signingCertificateSha256"),
                patchUrl = requiredString("patchUrl"),
                patchSizeBytes = requiredLong("patchSizeBytes"),
                apkSizeBytes = requiredLong("apkSizeBytes")
            )

            require(manifest.format == "VLD1") {
                "Unsupported delta format: ${manifest.format}"
            }
            require(manifest.device == "mobile" || manifest.device == "tv") {
                "Unsupported device type: ${manifest.device}"
            }
            require(manifest.baseVersionCode > 0L) {
                "Invalid base version code"
            }
            require(manifest.targetVersionCode > manifest.baseVersionCode) {
                "Target version is not newer than base version"
            }
            require(manifest.patchSizeBytes in 1L..MAX_PATCH_SIZE) {
                "Invalid patch size"
            }
            require(manifest.apkSizeBytes in 1L..MAX_APK_SIZE) {
                "Invalid target APK size"
            }
            require(
                manifest.patchSizeBytes.toDouble() <
                    manifest.apkSizeBytes.toDouble() * MAX_PATCH_RATIO
            ) {
                "Delta patch is not sufficiently smaller than the full APK"
            }

            val patchUri = URL(manifest.patchUrl)
            require(patchUri.protocol.equals("https", ignoreCase = true)) {
                "Patch URL must use HTTPS"
            }

            return manifest
        }
    }
}

object DeltaUpdater {
    private const val TAG = "VeluneDelta"
    private const val FORMAT_MAGIC = "VLD1"

    private const val MAX_MANIFEST_SIZE = 64 * 1024L
    private const val MAX_PATCH_SIZE = 512L * 1024L * 1024L
    private const val MAX_APK_SIZE = 1024L * 1024L * 1024L
    private const val MAX_COMMANDS = 2_000_000
    private const val MAX_PATCH_RATIO = 0.80

    private const val COMMAND_COPY = 0
    private const val COMMAND_LITERAL = 1

    private const val BUFFER_SIZE = 64 * 1024

    data class DeltaResult(
        val apk: File,
        val targetVersionCode: Long
    )

    private fun log(message: String) {
        android.util.Log.i(TAG, message)
    }

    private fun logError(message: String, error: Throwable? = null) {
        android.util.Log.w(TAG, message, error)
    }

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        FileInputStream(file).use { input ->
            val buffer = ByteArray(BUFFER_SIZE)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                digest.update(buffer, 0, count)
            }
        }
        return digest.digest().joinToString("") {
            "%02x".format(Locale.ROOT, it)
        }
    }

    @Suppress("DEPRECATION")
    private fun installedVersionCode(context: Context): Long {
        val info: PackageInfo = context.packageManager.getPackageInfo(
            context.packageName,
            0
        )
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            info.versionCode.toLong()
        }
    }

    private fun reportProgress(
        callback: (Int) -> Unit,
        progress: Int
    ) {
        val value = progress.coerceIn(0, 100)
        android.os.Handler(android.os.Looper.getMainLooper()).post { callback(value) }
    }

    private suspend fun download(
        url: String,
        destination: File,
        maximumBytes: Long,
        onProgress: (Int) -> Unit
    ) = withContext(Dispatchers.IO) {
        val connection = URL(url).openConnection() as HttpURLConnection
        try {
            connection.connectTimeout = 15_000
            connection.readTimeout = 30_000
            connection.instanceFollowRedirects = true
            connection.setRequestProperty("Accept-Encoding", "identity")
            connection.connect()

            val responseCode = connection.responseCode
            if (responseCode !in 200..299) {
                throw IOException("HTTP $responseCode while downloading update data")
            }

            val contentLength = connection.contentLengthLong
            if (contentLength > maximumBytes) {
                throw IOException("Download exceeds allowed size")
            }

            destination.parentFile?.let { parent ->
                if (!parent.isDirectory && !parent.mkdirs()) {
                    throw IOException("Cannot create update directory")
                }
            }

            var downloaded = 0L
            var lastProgress = -1

            BufferedInputStream(connection.inputStream).use { input ->
                FileOutputStream(destination, false).use { fileOutput ->
                    BufferedOutputStream(fileOutput).use { output ->
                        val buffer = ByteArray(BUFFER_SIZE)

                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break

                            downloaded += count
                            if (downloaded > maximumBytes) {
                                throw IOException("Download exceeds allowed size")
                            }

                            output.write(buffer, 0, count)

                            val progress = if (contentLength > 0L) {
                                (downloaded * 100L / contentLength)
                                    .toInt()
                                    .coerceIn(0, 99)
                            } else {
                                -1
                            }

                            if (progress >= 0 && progress != lastProgress) {
                                lastProgress = progress
                                reportProgress(onProgress, progress)
                            }
                        }

                        output.flush()
                        fileOutput.fd.sync()
                    }
                }
            }

            if (downloaded <= 0L) {
                throw IOException("Downloaded file is empty")
            }

            if (contentLength > 0L && downloaded != contentLength) {
                throw IOException("Incomplete download")
            }

            if (destination.length() != downloaded) {
                throw IOException("Downloaded file size mismatch")
            }

            reportProgress(onProgress, 100)
        } finally {
            connection.disconnect()
        }
    }

    private fun applyVld1(
        baseApk: File,
        patchFile: File,
        outputApk: File,
        expectedTargetSize: Long
    ) {
        require(baseApk.isFile && baseApk.length() > 0L) {
            "Installed base APK is unavailable"
        }
        require(patchFile.isFile && patchFile.length() > 0L) {
            "Patch file is unavailable"
        }

        outputApk.parentFile?.let { parent ->
            if (!parent.isDirectory && !parent.mkdirs()) {
                throw IOException("Cannot create output directory")
            }
        }

        DataInputStream(
            BufferedInputStream(FileInputStream(patchFile))
        ).use { input ->
            val magic = ByteArray(4)
            input.readFully(magic)

            require(String(magic, Charsets.US_ASCII) == FORMAT_MAGIC) {
                "Invalid VLD1 patch header"
            }

            val baseSize = input.readLong()
            val targetSize = input.readLong()
            val commandCount = input.readInt()

            require(baseSize == baseApk.length()) {
                "Patch base size does not match installed APK"
            }
            require(targetSize == expectedTargetSize) {
                "Patch target size does not match manifest"
            }
            require(targetSize in 1L..MAX_APK_SIZE) {
                "Invalid rebuilt APK size"
            }
            require(commandCount in 1..MAX_COMMANDS) {
                "Invalid patch command count"
            }

            var written = 0L

            RandomAccessFile(baseApk, "r").use { base ->
                FileOutputStream(outputApk, false).use { rawOutput ->
                    BufferedOutputStream(rawOutput).use { output ->
                        val buffer = ByteArray(BUFFER_SIZE)

                        repeat(commandCount) {
                            when (val command = input.readUnsignedByte()) {
                                COMMAND_COPY -> {
                                    val offset = input.readLong()
                                    val length = input.readInt()

                                    require(offset >= 0L) {
                                        "Negative copy offset"
                                    }
                                    require(length > 0) {
                                        "Invalid copy command length"
                                    }
                                    require(offset <= baseSize - length.toLong()) {
                                        "Copy command exceeds base APK"
                                    }
                                    require(written <= targetSize - length.toLong()) {
                                        "Copy command exceeds target APK"
                                    }

                                    base.seek(offset)

                                    var remaining = length
                                    while (remaining > 0) {
                                        val chunk = minOf(remaining, buffer.size)
                                        val count = base.read(buffer, 0, chunk)
                                        if (count <= 0) {
                                            throw IOException(
                                                "Unexpected end of base APK"
                                            )
                                        }
                                        output.write(buffer, 0, count)
                                        remaining -= count
                                        written += count
                                    }
                                }

                                COMMAND_LITERAL -> {
                                    val length = input.readInt()

                                    require(length > 0) {
                                        "Invalid literal command length"
                                    }
                                    require(written <= targetSize - length.toLong()) {
                                        "Literal command exceeds target APK"
                                    }

                                    var remaining = length
                                    while (remaining > 0) {
                                        val chunk = minOf(remaining, buffer.size)
                                        input.readFully(buffer, 0, chunk)
                                        output.write(buffer, 0, chunk)
                                        remaining -= chunk
                                        written += chunk
                                    }
                                }

                                else -> {
                                    throw IOException(
                                        "Unknown VLD1 command: $command"
                                    )
                                }
                            }
                        }

                        output.flush()
                        rawOutput.fd.sync()
                    }
                }
            }

            require(written == targetSize) {
                "Rebuilt APK size mismatch: expected $targetSize, got $written"
            }

            require(input.read() == -1) {
                "Unexpected trailing data in patch"
            }
        }

        require(outputApk.isFile && outputApk.length() == expectedTargetSize) {
            "Rebuilt APK file is incomplete"
        }
    }

    /**
     * Returns null when delta cannot safely be used.
     * The caller must then download the full APK.
     */
    /** Size of the delta patch if one applies to the installed version, else null. */
    suspend fun peekPatchSize(context: Context, manifestUrl: String?): Long? =
        withContext(Dispatchers.IO) {
            if (manifestUrl.isNullOrBlank() ||
                !manifestUrl.startsWith("https://", ignoreCase = true)
            ) {
                return@withContext null
            }

            val connection = try {
                URL(manifestUrl).openConnection() as HttpURLConnection
            } catch (_: Exception) {
                return@withContext null
            }

            try {
                connection.connectTimeout = 10_000
                connection.readTimeout = 10_000

                if (connection.responseCode !in 200..299) {
                    return@withContext null
                }

                if (connection.contentLengthLong > MAX_MANIFEST_SIZE) {
                    return@withContext null
                }

                val bytes = connection.inputStream.use { input ->
                    val output = ByteArrayOutputStream()
                    val buffer = ByteArray(4096)
                    var total = 0L

                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break

                        total += count
                        if (total > MAX_MANIFEST_SIZE) {
                            throw IOException("Manifest exceeds allowed size")
                        }

                        output.write(buffer, 0, count)
                    }

                    output.toByteArray()
                }

                val json = JSONObject(String(bytes, Charsets.UTF_8))

                if (json.optLong("baseVersionCode", -1L) !=
                    installedVersionCode(context)
                ) {
                    return@withContext null
                }

                val patchSize = json.optLong("patchSizeBytes", -1L)
                val apkSize = json.optLong("apkSizeBytes", -1L)

                if (patchSize !in 1L..MAX_PATCH_SIZE ||
                    apkSize <= 0L ||
                    patchSize.toDouble() >= apkSize.toDouble() * MAX_PATCH_RATIO
                ) {
                    return@withContext null
                }

                patchSize
            } catch (e: CancellationException) {
                throw e
            } catch (_: Exception) {
                null
            } finally {
                connection.disconnect()
            }
        }

    /**
     * Finds a previously rebuilt delta APK and verifies it again before reuse.
     */
    suspend fun completed(
        context: Context,
        manifestUrl: String?,
        expectedDevice: String
    ): File? = withContext(Dispatchers.IO) {
        if (manifestUrl.isNullOrBlank()) return@withContext null

        val key = MessageDigest.getInstance("SHA-256")
            .digest(manifestUrl.toByteArray())
            .joinToString("") { "%02x".format(Locale.ROOT, it) }

        val directory = File(context.filesDir, "updates")
        val manifestFile = File(directory, "delta-$key.json")
        val apkFile = File(directory, "delta-$key.apk")

        if (!manifestFile.isFile || !apkFile.isFile) {
            return@withContext null
        }

        try {
            val manifest = UpdateManifest.parse(
                manifestFile.readText(Charsets.UTF_8)
            )

            require(manifest.device.equals(expectedDevice, ignoreCase = true))
            require(manifest.packageName == context.packageName)
            require(installedVersionCode(context) == manifest.baseVersionCode)

            val installedApk = File(context.applicationInfo.sourceDir)
            require(installedApk.isFile && installedApk.length() > 0L)
            require(sha256(installedApk).equals(manifest.baseSha256, true))

            require(apkFile.length() == manifest.apkSizeBytes)
            require(sha256(apkFile).equals(manifest.targetApkSha256, true))

            ApkInstaller.validateUpdate(context, apkFile)

            val archive = context.packageManager.getPackageArchiveInfo(
                apkFile.absolutePath,
                0
            ) ?: throw InvalidUpdatePackageException()

            val archiveVersion = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                archive.longVersionCode
            } else {
                archive.versionCode.toLong()
            }

            require(archiveVersion == manifest.targetVersionCode)

            val certificateHash =
                ApkInstaller.signingCertificateSha256(context, apkFile)

            require(
                certificateHash.equals(
                    manifest.signingCertificateSha256,
                    ignoreCase = true
                )
            )

            apkFile
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            apkFile.delete()
            null
        }
    }

    suspend fun tryUpdate(
        context: Context,
        manifestUrl: String?,
        expectedDevice: String,
        onProgress: (Int) -> Unit
    ): DeltaResult? = withContext(Dispatchers.IO) {
        if (manifestUrl.isNullOrBlank()) return@withContext null

        val key = MessageDigest.getInstance("SHA-256")
            .digest(manifestUrl.toByteArray())
            .joinToString("") { "%02x".format(Locale.ROOT, it) }

        val directory = File(context.filesDir, "updates")
        val manifestFile = File(directory, "delta-$key.json")
        val patchFile = File(directory, "delta-$key.vld")
        val rebuiltApk = File(directory, "delta-$key.apk")

        try {
            require(manifestUrl.startsWith("https://", ignoreCase = true)) {
                "Manifest URL must use HTTPS"
            }

            if (!directory.isDirectory && !directory.mkdirs()) {
                throw IOException("Cannot create update directory")
            }

            // Reuse a previously completed and independently verified APK.
            completed(context, manifestUrl, expectedDevice)?.let { apk ->
                val manifest = UpdateManifest.parse(
                    manifestFile.readText(Charsets.UTF_8)
                )
                return@withContext DeltaResult(
                    apk = apk,
                    targetVersionCode = manifest.targetVersionCode
                )
            }

            log("Starting delta update")

            // Reuse the manifest across attempts.
            if (!manifestFile.isFile) {
                download(
                    url = manifestUrl,
                    destination = manifestFile,
                    maximumBytes = MAX_MANIFEST_SIZE,
                    onProgress = { }
                )
            }

            val manifest = UpdateManifest.parse(
                manifestFile.readText(Charsets.UTF_8)
            )

            require(manifest.device.equals(expectedDevice, ignoreCase = true)) {
                "Manifest device mismatch"
            }
            require(manifest.packageName == context.packageName) {
                "Manifest package name mismatch"
            }

            val currentVersion = installedVersionCode(context)
            require(currentVersion == manifest.baseVersionCode) {
                "Installed version does not match delta base version"
            }

            val installedApk = File(context.applicationInfo.sourceDir)
            require(installedApk.isFile && installedApk.length() > 0L) {
                "Installed APK cannot be read"
            }

            val baseHash = sha256(installedApk)
            require(baseHash.equals(manifest.baseSha256, ignoreCase = true)) {
                "Installed APK SHA-256 does not match delta base"
            }

            log("Base APK verified")

            // Reuse the patch only if its size and hash still match.
            val patchValid = patchFile.isFile &&
                patchFile.length() == manifest.patchSizeBytes &&
                sha256(patchFile).equals(manifest.patchSha256, true)

            if (!patchValid) {
                patchFile.delete()

                reportProgress(onProgress, 5)

                download(
                    url = manifest.patchUrl,
                    destination = patchFile,
                    maximumBytes = MAX_PATCH_SIZE,
                    onProgress = { progress ->
                        if (progress >= 0) {
                            reportProgress(
                                onProgress,
                                5 + (progress * 35 / 100)
                            )
                        }
                    }
                )
            }

            require(patchFile.length() == manifest.patchSizeBytes) {
                "Patch size does not match manifest"
            }

            val patchHash = sha256(patchFile)
            require(patchHash.equals(manifest.patchSha256, ignoreCase = true)) {
                "Patch SHA-256 verification failed"
            }

            log("Patch SHA-256 verified")

            // Never append to or reuse an incomplete rebuilt APK.
            rebuiltApk.delete()

            reportProgress(onProgress, 45)

            applyVld1(
                baseApk = installedApk,
                patchFile = patchFile,
                outputApk = rebuiltApk,
                expectedTargetSize = manifest.apkSizeBytes
            )

            reportProgress(onProgress, 75)

            val targetHash = sha256(rebuiltApk)
            require(targetHash.equals(manifest.targetApkSha256, ignoreCase = true)) {
                "Rebuilt APK SHA-256 verification failed"
            }

            log("Rebuilt APK SHA-256 verified")

            ApkInstaller.validateUpdate(context, rebuiltApk)

            val certificateHash =
                ApkInstaller.signingCertificateSha256(context, rebuiltApk)

            require(
                certificateHash.equals(
                    manifest.signingCertificateSha256,
                    ignoreCase = true
                )
            ) {
                "Signing certificate SHA-256 does not match manifest"
            }

            log("Package, version and signing certificate verified")

            // The manifest is retained so the APK can be verified after restart.
            // The patch is no longer needed once rebuilding succeeds.
            patchFile.delete()

            reportProgress(onProgress, 100)

            DeltaResult(
                apk = rebuiltApk,
                targetVersionCode = manifest.targetVersionCode
            )
        } catch (cancelled: CancellationException) {
            // A cancelled attempt must not leave a partially rebuilt APK.
            manifestFile.delete()
            patchFile.delete()
            rebuiltApk.delete()

            log("Delta update cancelled")
            throw cancelled
        } catch (error: Exception) {
            manifestFile.delete()
            patchFile.delete()
            rebuiltApk.delete()

            logError(
                "Delta update failed; caller must use full APK. Reason: " +
                    (error.message ?: error.javaClass.simpleName),
                error
            )

            null
        }
    }
}
