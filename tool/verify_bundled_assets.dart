import 'dart:io';
import 'package:crypto/crypto.dart';

/// Build-time asset integrity gate for Steeve Flashedits.
/// Fails with non-zero exit code if any required offline AI model, font, or LUT
/// is missing, empty, or fails SHA-256 verification.
Future<void> main() async {
  final requiredModels = <String, ({int minBytes, String? sha256})>{
    'assets/models/silero_vad.onnx': (
      minBytes: 1000000,
      sha256: 'f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31',
    ),
    'assets/models/ggml-tiny-q5_1.bin': (
      minBytes: 25000000,
      sha256: '818710568da3ca15689e31a743197b520007872ff9576237bda97bd1b469c3d7',
    ),
    'assets/fonts/NotoSansTelugu-Regular.ttf': (
      minBytes: 500000,
      sha256: null,
    ),
    'assets/luts/clean_daylight.cube': (minBytes: 50000, sha256: null),
    'assets/luts/moody_noir.cube': (minBytes: 50000, sha256: null),
    'assets/luts/teal_orange.cube': (minBytes: 50000, sha256: null),
    'assets/luts/vibrant_andhra.cube': (minBytes: 50000, sha256: null),
    'assets/luts/vintage_film.cube': (minBytes: 50000, sha256: null),
    'assets/luts/warm_cinema.cube': (minBytes: 50000, sha256: null),
  };

  var failed = false;
  for (final entry in requiredModels.entries) {
    final file = File(entry.key);
    if (!await file.exists()) {
      stderr.writeln('FAIL: Missing required bundled asset: ${entry.key}');
      failed = true;
      continue;
    }
    final size = await file.length();
    if (size < entry.value.minBytes) {
      stderr.writeln(
        'FAIL: Asset too small (${entry.key}): $size bytes < ${entry.value.minBytes}',
      );
      failed = true;
      continue;
    }
    if (entry.value.sha256 != null) {
      final digest = await sha256.bind(file.openRead()).first;
      if (digest.toString() != entry.value.sha256) {
        stderr.writeln(
          'FAIL: SHA-256 mismatch for ${entry.key}: got $digest, expected ${entry.value.sha256}',
        );
        failed = true;
        continue;
      }
    }
    stdout.writeln('OK: ${entry.key} ($size bytes)');
  }

  // Verify Whisper GGML binary header magic (`lmgg` = 0x67676d6c LE)
  final ggml = File('assets/models/ggml-tiny-q5_1.bin');
  if (await ggml.exists()) {
    final raf = await ggml.open();
    final hdr = await raf.read(4);
    await raf.close();
    if (hdr.length != 4 ||
        hdr[0] != 0x6c ||
        hdr[1] != 0x6d ||
        hdr[2] != 0x67 ||
        hdr[3] != 0x67) {
      stderr.writeln('FAIL: Invalid GGML magic header in ggml-tiny-q5_1.bin');
      failed = true;
    } else {
      stdout.writeln('OK: GGML binary magic header verified (0x67676d6c)');
    }
  }

  if (failed) {
    stderr.writeln('Build-time bundled asset verification FAILED.');
    exit(1);
  }
  stdout.writeln('All required offline AI assets verified successfully.');
}
