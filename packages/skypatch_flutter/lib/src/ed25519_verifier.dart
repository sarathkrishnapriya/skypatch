import 'package:skypatch_core/skypatch_core.dart';

/// Signature verification delegate taking raw canonical payload bytes/text,
/// base64 Ed25519 signature, and the raw 32-byte (or SPKI) public key string.
typedef RawEd25519VerifyFn = bool Function(
  String canonicalPayload,
  String signatureBase64,
  String publicKeyBase64,
);

/// Strict Ed25519 verifier for production Flutter apps.
///
/// Maps `publicKeyId` -> pinned public key base64 and rejects any unknown key ID,
/// empty signature, or invalid signature. Plug `package:cryptography`'s Ed25519
/// verify call (or a platform CryptoKit/JCA channel) via [verifyFn].
class PinnedEd25519SignatureVerifier implements SignatureVerifier {
  const PinnedEd25519SignatureVerifier({
    required this.pinnedPublicKeys,
    required this.verifyFn,
  });

  final Map<String, String> pinnedPublicKeys;
  final RawEd25519VerifyFn verifyFn;

  @override
  bool verify({
    required String canonicalPayload,
    required String signatureBase64,
    required String publicKeyId,
  }) {
    if (canonicalPayload.isEmpty || signatureBase64.isEmpty) {
      return false;
    }
    final publicKeyBase64 = pinnedPublicKeys[publicKeyId];
    if (publicKeyBase64 == null || publicKeyBase64.isEmpty) {
      return false;
    }
    return verifyFn(canonicalPayload, signatureBase64, publicKeyBase64);
  }
}

