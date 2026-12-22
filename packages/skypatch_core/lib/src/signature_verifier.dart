/// Pluggable Ed25519 signature verifier interface so `skypatch_core` remains
/// zero-dependency while Flutter/CLI/Server apps plug `cryptography` / WebCrypto / CryptoKit.
abstract class SignatureVerifier {
  bool verify({
    required String canonicalPayload,
    required String signatureBase64,
    required String publicKeyId,
  });
}

/// Verifier that checks format only (for offline schema/structure checks in CLI/MVP dev).
class StructuralSignatureVerifier implements SignatureVerifier {
  const StructuralSignatureVerifier();

  @override
  bool verify({
    required String canonicalPayload,
    required String signatureBase64,
    required String publicKeyId,
  }) {
    return canonicalPayload.isNotEmpty &&
        signatureBase64.isNotEmpty &&
        publicKeyId.isNotEmpty;
  }
}

