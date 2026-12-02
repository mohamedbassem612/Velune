package com.nikhil.yt.utils

import org.json.JSONObject

data class UpdateManifest(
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
    val apkSizeBytes: Long,
) {
    companion object {
        fun parse(json: String): UpdateManifest {
            val o = JSONObject(json)
            return UpdateManifest(
                format = o.getString("format"),
                packageName = o.getString("packageName"),
                device = o.getString("device"),
                baseVersionCode = o.getLong("baseVersionCode"),
                targetVersionCode = o.getLong("targetVersionCode"),
                baseSha256 = o.getString("baseSha256").lowercase(),
                targetApkSha256 = o.getString("targetApkSha256").lowercase(),
                patchSha256 = o.getString("patchSha256").lowercase(),
                signingCertificateSha256 =
                    o.getString("signingCertificateSha256").lowercase(),
                patchUrl = o.getString("patchUrl"),
                patchSizeBytes = o.getLong("patchSizeBytes"),
                apkSizeBytes = o.getLong("apkSizeBytes"),
            ).also {
                require(it.format == "VLD1") { "Unsupported delta format" }
                require(it.packageName.isNotBlank())
                require(it.device == "mobile" || it.device == "tv")
                require(it.baseVersionCode > 0 && it.targetVersionCode > it.baseVersionCode)
                require(it.patchSizeBytes > 0 && it.apkSizeBytes > 0)
                require(it.patchUrl.startsWith("https://"))
                require(it.baseSha256.matches(Regex("[a-f0-9]{64}")))
                require(it.targetApkSha256.matches(Regex("[a-f0-9]{64}")))
                require(it.patchSha256.matches(Regex("[a-f0-9]{64}")))
                require(it.signingCertificateSha256.matches(Regex("[a-f0-9]{64}")))
            }
        }
    }
}
