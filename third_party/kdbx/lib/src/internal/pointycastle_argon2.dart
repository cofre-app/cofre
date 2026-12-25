import 'dart:isolate';
import 'dart:typed_data';

import 'package:argon2_ffi_base/argon2_ffi_base.dart';
import 'package:pointycastle/export.dart' as pc;

/// Dart-only implementation using pointycastle's Argon KDF.
class PointyCastleArgon2 extends Argon2 {
  const PointyCastleArgon2();

  @override
  bool get isFfi => false;

  @override
  bool get isImplemented => true;

  // Static, so the closure sent to the isolate captures only [args].
  static Future<Uint8List> _inBackground(Argon2Arguments args) =>
      Isolate.run(() => const PointyCastleArgon2().argon2(args));

  pc.KeyDerivator argon2Kdf() => pc.Argon2BytesGenerator();

  @override
  Uint8List argon2(Argon2Arguments args) {
    final kdf = argon2Kdf();
    kdf.init(
      pc.Argon2Parameters(
        args.type,
        args.salt,
        desiredKeyLength: args.length,
        iterations: args.iterations,
        memory: args.memory,
        lanes: args.parallelism,
        version: args.version,
      ),
    );
    return kdf.process(args.key);
  }

  @override
  Future<Uint8List> argon2Async(Argon2Arguments args) {
    // On a background isolate: at common settings this takes about half a
    // second, which would freeze the app's window.
    return _inBackground(args);
  }
}
