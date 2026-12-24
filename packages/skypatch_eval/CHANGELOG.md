# Changelog

## 0.1.0

- Initial release of `skypatch_eval`.
- Compiles Dart source patches to `.evc` + gzip bytecode (`SkyPatchEval.compileDartSource`).
- Verifies SHA-256 integrity before loading raw or compressed bytecode.
- Hot-swaps real Dart functions live via `execute(...)` with zero restart and no C++ engine fork.

