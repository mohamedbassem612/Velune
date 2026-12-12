package com.nikhil.yt.utils

import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

object ApkInstaller {
    fun canInstall(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            context.packageManager.canRequestPackageInstalls()

    fun openInstallPermissionSettings(context: Context) {
        val intent = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:${context.packageName}")
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    }

    private fun directory(context: Context) = File(context.filesDir, "updates")

    private fun version(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode else info.versionCode.toLong()

    @Suppress("DEPRECATION")
    private fun matchesSigningCertificate(installed: PackageInfo, archive: PackageInfo): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val installedSigners = installed.signingInfo?.apkContentsSigners?.toSet().orEmpty()
            val archiveSigning = archive.signingInfo ?: return false
            val archiveSigners = archiveSigning.apkContentsSigners?.toSet().orEmpty()
            if (installedSigners.isEmpty() || archiveSigners.isEmpty()) return false
            return installedSigners == archiveSigners ||
                (installedSigners.size == 1 && !archiveSigning.hasMultipleSigners() &&
                    archiveSigning.signingCertificateHistory?.contains(installedSigners.single()) == true)
        }
        val installedSigners = installed.signatures?.toSet().orEmpty()
        return installedSigners.isNotEmpty() && installedSigners == archive.signatures?.toSet()
    }

    @Suppress("DEPRECATION")
    internal fun validateUpdate(context: Context, file: File) {
        val manager = context.packageManager
        val signingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            PackageManager.GET_SIGNATURES
        }
        val installed = manager.getPackageInfo(context.packageName, signingFlags)
        val archive = manager.getPackageArchiveInfo(file.absolutePath, signingFlags)
        if (archive == null || !isCompatibleUpdatePackage(
                installed.packageName, version(installed), archive.packageName, version(archive)) ||
            !matchesSigningCertificate(installed, archive)
        ) {
            throw InvalidUpdatePackageException()
        }
    }

    @Suppress("DEPRECATION")
    internal fun signingCertificateSha256(context: Context, file: File): String {
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            PackageManager.GET_SIGNATURES
        }
        val archive = context.packageManager.getPackageArchiveInfo(file.absolutePath, flags)
            ?: throw InvalidUpdatePackageException()
        val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            archive.signingInfo?.apkContentsSigners
        } else {
            archive.signatures
        } ?: throw InvalidUpdatePackageException()
        require(signatures.size == 1) { "Multiple APK signers are not supported" }
        val digest = java.security.MessageDigest.getInstance("SHA-256")
            .digest(signatures.single().toByteArray())
        return digest.joinToString("") { "%02x".format(it) }
    }

    suspend fun cleanupInstalledUpdates(context: Context) = withContext(Dispatchers.IO) {
        val manager = context.packageManager
        val installed = manager.getPackageInfo(context.packageName, 0)
        val updateDirectory = directory(context)

        val pending = updateDirectory.listFiles()
            ?.filter { it.extension == "apk" }
            ?.mapNotNull { file ->
                val archive = runCatching {
                    manager.getPackageArchiveInfo(file.absolutePath, 0)
                }.getOrNull() ?: return@mapNotNull null

                if (archive.packageName != installed.packageName) {
                    return@mapNotNull null
                }

                val targetVersion = version(archive)
                if (targetVersion <= version(installed)) {
                    return@mapNotNull null
                }

                file to targetVersion
            }
            ?.maxByOrNull { it.second }
            ?.first

        val pendingPrefix = pending?.name?.removeSuffix(".apk")

        updateDirectory.listFiles()?.forEach { file ->
            val belongsToPending = pendingPrefix != null &&
                file.nameWithoutExtension == pendingPrefix

            if (!belongsToPending) {
                file.delete()
            }
        }
    }

    fun downloaded(context: Context, url: String): File? {
        val file = ResumableUpdateDownload.completed(directory(context), url) ?: return null
        return try { validateUpdate(context, file); file } catch (_: InvalidUpdatePackageException) { file.delete(); null }
    }

    suspend fun download(context: Context, url: String, onProgress: (Int) -> Unit): File =
        ResumableUpdateDownload.download(directory(context), url) { progress ->
            withContext(Dispatchers.Main) { onProgress(progress) }
        }.also { file ->
            withContext(Dispatchers.IO) {
                try { validateUpdate(context, file) } catch (e: InvalidUpdatePackageException) { file.delete(); throw e }
            }
        }

    fun install(context: Context, file: File) {
        try { validateUpdate(context, file) } catch (e: InvalidUpdatePackageException) {
            if (file.parentFile == directory(context)) file.delete()
            throw e
        }
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.FileProvider", file)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(intent)
    }
}
