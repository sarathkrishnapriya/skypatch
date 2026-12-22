import CryptoKit
import Foundation
import JavaScriptCore

public struct SkyPatchAsset: Codable, Sendable {
    public let logicalKey: String
    public let assetType: String
    public let url: URL
    public let sha256: String
    public let sizeBytes: Int
    public let version: Int

    enum CodingKeys: String, CodingKey {
        case logicalKey = "logical_key"
        case assetType = "asset_type"
        case url
        case sha256
        case sizeBytes = "size_bytes"
        case version
    }
}

public struct SkyPatchBundle: Codable, Sendable {
    public let runtime: String
    public let url: URL
    public let sha256: String
    public let sizeBytes: Int
    public let compression: String
    public let entryPoint: String?

    enum CodingKeys: String, CodingKey {
        case runtime, url, sha256, compression
        case sizeBytes = "size_bytes"
        case entryPoint = "entry_point"
    }
}

public struct SkyPatchManifest: Codable, Sendable {
    public let manifestVersion: String
    public let appId: String
    public let platform: String
    public let releaseId: String
    public let versionLabel: String
    public let releaseType: String
    public let updateMode: String
    public let minAppVersion: String
    public let bundle: SkyPatchBundle?
    public let assets: [SkyPatchAsset]
    public let featureFlags: [String: Bool]
    public let publicKeyId: String
    public let signature: String

    enum CodingKeys: String, CodingKey {
        case manifestVersion = "manifest_version"
        case appId = "app_id"
        case platform
        case releaseId = "release_id"
        case versionLabel = "version_label"
        case releaseType = "release_type"
        case updateMode = "update_mode"
        case minAppVersion = "min_app_version"
        case bundle, assets
        case featureFlags = "feature_flags"
        case publicKeyId = "public_key_id"
        case signature
    }
}

public enum SkyPatchBootState: String, Codable {
    case idle
    case trialBoot = "trial_boot"
    case verifiedStable = "verified_stable"
    case rolledBack = "rolled_back"
}

/// Store-safe iOS OTA Client using CryptoKit (Ed25519 + SHA-256) and built-in JavaScriptCore.
/// Complies with Apple App Store guidelines (2.5.2 / 3.3.2): interprets JS only, never native code.
public final class SkyPatchClient {
    public struct Config {
        public let endpoint: URL
        public let appId: String
        public let appVersion: String
        public let channel: String
        public let publicKeyBase64: String?
        public init(
            endpoint: URL,
            appId: String,
            appVersion: String,
            channel: String = "production",
            publicKeyBase64: String? = nil
        ) {
            self.endpoint = endpoint
            self.appId = appId
            self.appVersion = appVersion
            self.channel = channel
            self.publicKeyBase64 = publicKeyBase64
        }
    }

    private let config: Config
    private let defaults: UserDefaults
    private let fileManager = FileManager.default
    private let jsContext = JSContext()

    private let activeReleaseKey = "skypatch.active_release_id"
    private let previousReleaseKey = "skypatch.previous_release_id"
    private let pendingFlagKey = "skypatch.trial_pending"

    public private(set) var featureFlags: [String: Bool] = [:]

    public init(config: Config, defaults: UserDefaults = .standard) {
        self.config = config
        self.defaults = defaults
        jsContext?.exceptionHandler = { _, exception in
            print("[SkyPatch][JSC] Exception: \(exception?.toString() ?? "unknown")")
        }
    }

    /// Run at app launch: detects crashed trial boot and rolls back automatically.
    @discardableResult
    public func checkTrialBootOnLaunch() -> SkyPatchBootState {
        if defaults.bool(forKey: pendingFlagKey) {
            // Previous launch did not call markHealthy() before terminating -> auto-rollback.
            let prev = defaults.string(forKey: previousReleaseKey)
            defaults.set(prev, forKey: activeReleaseKey)
            defaults.set(false, forKey: pendingFlagKey)
            return .rolledBack
        }
        return .verifiedStable
    }

    /// Call 3–5 seconds after first frame renders successfully.
    public func markHealthy() {
        defaults.set(false, forKey: pendingFlagKey)
    }

    /// Verifies SHA-256 hex digest of downloaded artifact bytes.
    public func verifySHA256(data: Data, expectedHex: String) -> Bool {
        let digest = SHA256.hash(data: data)
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return hex.caseInsensitiveCompare(expectedHex) == .orderedSame
    }

    /// Verifies Ed25519 signature over canonical JSON bytes using CryptoKit.
    public func verifyEd25519Signature(payload: Data, signatureBase64: String, publicKeyBase64: String) -> Bool {
        guard
            let keyData = Data(base64Encoded: publicKeyBase64),
            let sigData = Data(base64Encoded: signatureBase64),
            let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: keyData)
        else { return false }
        return publicKey.isValidSignature(sigData, for: payload)
    }

    /// Executes a verified store-safe JavaScriptCore patch function.
    public func evaluateScript(_ script: String, entryFunction: String? = nil, args: [Any] = []) -> JSValue? {
        jsContext?.evaluateScript(script)
        if let entry = entryFunction {
            return jsContext?.objectForKeyedSubscript(entry)?.call(withArguments: args)
        }
        return nil
    }

    /// Handles `skypatch://preview?release_id=...` QR QA preview deep links.
    public func parsePreviewReleaseId(from url: URL) -> String? {
        guard url.scheme == "skypatch", url.host == "preview" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first(where: { $0.name == "release_id" })?
            .value
    }

    /// Syncs against the Supabase `/sync` Edge Function.
    public func sync(deviceHash: String, previewReleaseId: String? = nil) async throws -> SkyPatchManifest? {
        var req = URLRequest(url: config.endpoint.appendingPathComponent("sync"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var payload: [String: Any] = [
            "app_id": config.appId,
            "platform": "ios",
            "channel": config.channel,
            "app_version": config.appVersion,
            "device_hash": deviceHash
        ]
        if let current = defaults.string(forKey: activeReleaseKey) {
            payload["current_release_id"] = current
        }
        if let preview = previewReleaseId {
            payload["preview_release_id"] = preview
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            return nil
        }

        struct SyncEnvelope: Codable {
            let update_available: Bool
            let manifest: SkyPatchManifest?
            let feature_flags: [String: Bool]?
        }

        let envelope = try JSONDecoder().decode(SyncEnvelope.self, from: data)
        if let flags = envelope.feature_flags {
            self.featureFlags = flags
        }
        guard envelope.update_available, let manifest = envelope.manifest else {
            return nil
        }

        // Stage release for trial boot on next launch.
        let prev = defaults.string(forKey: activeReleaseKey)
        defaults.set(prev, forKey: previousReleaseKey)
        defaults.set(manifest.releaseId, forKey: activeReleaseKey)
        defaults.set(true, forKey: pendingFlagKey)
        return manifest
    }
}

