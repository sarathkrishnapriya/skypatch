# skypatch_eval

Real, **store-safe Dart code push** for **SkyPatch** powered by [`dart_eval`](https://pub.dev/packages/dart_eval) bytecode (`.evc.gz`) — zero C++ Flutter engine fork required.

## Usage

```dart
import 'package:skypatch_eval/skypatch_eval.dart';

// 1. Compile Dart patch -> tiny .evc.gz bytecode
final patch = SkyPatchEval.compileDartSource('''
  double finalPrice(double amount) => amount * 0.80;
''');

// 2. Verify SHA-256 and load live (zero restart)
final runner = SkyPatchEval();
runner.loadCompressedEvc(
  patch.gzippedBytes,
  expectedGzipSha256: patch.gzipSha256Hex,
);

// 3. Call the patched Dart function immediately
final price = runner.execute('package:patch/main.dart', 'finalPrice', [100.0]);
print(price); // 80.0
```

