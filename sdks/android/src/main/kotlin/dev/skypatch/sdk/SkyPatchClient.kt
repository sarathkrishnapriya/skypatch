package dev.skypatch.sdk

import android.content.Context
import android.net.Uri
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.security.KeyFactory
import java.security.MessageDigest
import java.security.Signature
import java.security.spec.X509EncodedKeySpec
import java.util.Base64

data class SkyPatchAsset(
    val logicalKey: String,
    val assetType: String,
    val url: String,
    val sha256: String,
    val sizeBytes: Long,
    val version: Int
)

data class SkyPatchManifest(
    val releaseId: String,
    val versionLabel: String,
    val releaseType: String,
    val updateMode: String,
    val minAppVersion: String,
    val featureFlags: Map<String, Boolean>,
    val publicKeyId: String,
    val signature: String,
    val rawJson: JSONObject
)

enum class BootState {
    IDLE, TRIAL_BOOT, VERIFIED_STABLE, ROLLED_BACK
}

/**
 * Store-safe Android OTA SDK (Kotlin).
 * Uses JCA SHA-256 / Ed25519 verification + Compose SDUI / QuickJS interpreted runtime.
 */
class SkyPatchClient(
    private val context: Context,
    private val endpoint: String,
    private val appId: String,
    private val appVersion: String,
    private val channel: String = "production"
) {
    private val prefs = context.getSharedPreferences("skypatch_store", Context.MODE_PRIVATE)
    var featureFlags: Map<String, Boolean> = emptyMap()
        private set

    fun checkTrialBootOnLaunch(): BootState {
        val pending = prefs.getBoolean(KEY_PENDING, false)
        if (pending) {
            val prev = prefs.getString(KEY_PREV_RELEASE, null)
            prefs.edit()
                .putString(KEY_ACTIVE_RELEASE, prev)
                .putBoolean(KEY_PENDING, false)
                .apply()
            return BootState.ROLLED_BACK
        }
        return BootState.VERIFIED_STABLE
    }

    fun markHealthy() {
        prefs.edit().putBoolean(KEY_PENDING, false).apply()
    }

    fun verifySha256(bytes: ByteArray, expectedHex: String): Boolean {
        val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
        val hex = digest.joinToString("") { "%02x".format(it) }
        return hex.equals(expectedHex, ignoreCase = true)
    }

    fun verifyEd25519Signature(
        canonicalPayload: ByteArray,
        signatureBase64: String,
        spkiPublicKeyBase64: String
    ): Boolean {
        return try {
            val keyBytes = Base64.getDecoder().decode(spkiPublicKeyBase64)
            val sigBytes = Base64.getDecoder().decode(signatureBase64)
            val pubKey = KeyFactory.getInstance("Ed25519").generatePublic(X509EncodedKeySpec(keyBytes))
            val verifier = Signature.getInstance("Ed25519")
            verifier.initVerify(pubKey)
            verifier.update(canonicalPayload)
            verifier.verify(sigBytes)
        } catch (_: Exception) {
            false
        }
    }

    fun parsePreviewReleaseId(uri: Uri): String? {
        if (uri.scheme == "skypatch" && uri.host == "preview") {
            return uri.getQueryParameter("release_id")
        }
        return null
    }

    suspend fun sync(deviceHash: String, previewReleaseId: String? = null): SkyPatchManifest? =
        withContext(Dispatchers.IO) {
            val url = URL("${endpoint.trimEnd('/')}/sync")
            val conn = (url.openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                setRequestProperty("Content-Type", "application/json")
                doOutput = true
                connectTimeout = 8000
                readTimeout = 8000
            }

            val body = JSONObject().apply {
                put("app_id", appId)
                put("platform", "android")
                put("channel", channel)
                put("app_version", appVersion)
                put("device_hash", deviceHash)
                prefs.getString(KEY_ACTIVE_RELEASE, null)?.let { put("current_release_id", it) }
                previewReleaseId?.let { put("preview_release_id", it) }
            }

            OutputStreamWriter(conn.outputStream).use { it.write(body.toString()) }
            if (conn.responseCode !in 200..299) return@withContext null

            val responseText = conn.inputStream.bufferedReader().readText()
            val envelope = JSONObject(responseText)
            val flagsJson = envelope.optJSONObject("feature_flags")
            if (flagsJson != null) {
                featureFlags = flagsJson.keys().asSequence().associateWith { flagsJson.optBoolean(it) }
            }

            if (!envelope.optBoolean("update_available", false)) return@withContext null
            val manifestObj = envelope.optJSONObject("manifest") ?: return@withContext null

            val releaseId = manifestObj.getString("release_id")
            val prev = prefs.getString(KEY_ACTIVE_RELEASE, null)
            prefs.edit()
                .putString(KEY_PREV_RELEASE, prev)
                .putString(KEY_ACTIVE_RELEASE, releaseId)
                .putBoolean(KEY_PENDING, true)
                .apply()

            SkyPatchManifest(
                releaseId = releaseId,
                versionLabel = manifestObj.optString("version_label", "0.0.0"),
                releaseType = manifestObj.optString("release_type", "config"),
                updateMode = manifestObj.optString("update_mode", "silent"),
                minAppVersion = manifestObj.optString("min_app_version", "1.0.0"),
                featureFlags = featureFlags,
                publicKeyId = manifestObj.optString("public_key_id", ""),
                signature = manifestObj.optString("signature", ""),
                rawJson = manifestObj
            )
        }

    companion object {
        private const val KEY_ACTIVE_RELEASE = "active_release_id"
        private const val KEY_PREV_RELEASE = "previous_release_id"
        private const val KEY_PENDING = "trial_pending"
    }
}

