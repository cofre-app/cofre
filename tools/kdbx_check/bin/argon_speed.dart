// Times the pure-Dart Argon2d fallback at KeePass-like settings.
import 'dart:typed_data';

import 'package:argon2_ffi_base/argon2_ffi_base.dart';
import 'package:kdbx/src/internal/pointycastle_argon2.dart';

void main() {
  const argon = PointyCastleArgon2();
  for (final mb in [1, 16, 64]) {
    final sw = Stopwatch()..start();
    argon.argon2(Argon2Arguments(
      Uint8List(32), Uint8List(32), mb * 1024, 2, 32, 2, 0, 0x13));
    print('Argon2d ${mb.toString().padLeft(2)} MiB, 2 iterations, 2 lanes: '
        '${sw.elapsedMilliseconds} ms');
  }
}
