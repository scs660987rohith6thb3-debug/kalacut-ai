import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../core/constants/app_constants.dart';
import '../../domain/models/analysis_and_director_models.dart';
import '../../domain/services/color_grade_presets.dart';

/// Materializes bundled offline assets (Silero VAD ONNX, Noto Sans Telugu font, 6x 3D .cube LUTs)
/// into app documents storage, verifies SHA-256 integrity, and manages optional local/downloaded
/// Whisper.cpp multilingual models with HTTP Range resume, retries, and storage management.
class ModelAndAssetService {
  ModelAndAssetService();

  static const List<OfflineModelInfo> catalog = [
    OfflineModelInfo(
      id: 'silero_vad_v5',
      name: 'Silero VAD (ONNX)',
      engine: 'silero_vad',
      fileName: 'silero_vad.onnx',
      sizeLabel: '2.2 MB (Bundled)',
      teluguQuality: 'Language-agnostic',
      downloadUrl: '',
      isBundled: true,
      isInstalled: true,
      sha256: AppConstants.sileroVadSha256,
      description:
          'Bundled inside APK for instant 100% offline speech/silence detection across all languages and dialogue protection.',
    ),
    OfflineModelInfo(
      id: 'whisper_tiny',
      name: 'Whisper.cpp Tiny (Multilingual)',
      engine: 'whisper_ggml',
      fileName: 'ggml-tiny.bin',
      sizeLabel: '75 MB',
      teluguQuality: 'Basic (Best for 4GB RAM / English)',
      downloadUrl: AppConstants.whisperTinyUrl,
      description:
          'Fastest on-device transcription for 4GB RAM devices. Good for English & quick multilingual drafts.',
    ),
    OfflineModelInfo(
      id: 'whisper_base',
      name: 'Whisper.cpp Base (Multilingual)',
      engine: 'whisper_ggml',
      fileName: 'ggml-base.bin',
      sizeLabel: '142 MB',
      teluguQuality: 'Good (Global Balanced)',
      downloadUrl: AppConstants.whisperBaseUrl,
      description:
          'Balanced speed & accuracy for 99+ Whisper languages including English, Telugu, Hindi, Tamil, Japanese, Arabic, and more.',
    ),
    OfflineModelInfo(
      id: 'whisper_small',
      name: 'Whisper.cpp Small (Recommended)',
      engine: 'whisper_ggml',
      fileName: 'ggml-small.bin',
      sizeLabel: '466 MB',
      teluguQuality: 'High (Recommended Global + Indic)',
      downloadUrl: AppConstants.whisperSmallUrl,
      description:
          'Strong offline accuracy for Telugu, Hindi, Tamil, Kannada, Malayalam, Urdu, Japanese, Korean, French, Spanish, and code-switching.',
    ),
    OfflineModelInfo(
      id: 'whisper_medium',
      name: 'Whisper.cpp Medium (Studio)',
      engine: 'whisper_ggml',
      fileName: 'ggml-medium.bin',
      sizeLabel: '1.5 GB',
      teluguQuality: 'Studio Best (8GB+ RAM)',
      downloadUrl: AppConstants.whisperMediumUrl,
      description:
          'Highest offline multilingual accuracy and speech-to-English translation quality for flagship 8GB+ RAM devices.',
    ),
  ];

  // Preserves existing directory names so Phase 1 -> Phase 2 upgrades keep installed models.
  Future<Directory> getModelsDirectory() async {
    final doc = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(doc.path, 'kalacut_models'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> getLutsDirectory() async {
    final doc = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(doc.path, 'kalacut_luts'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> getFontsDirectory() async {
    final doc = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(doc.path, 'kalacut_fonts'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Copies all bundled offline assets out of APK assets so FFmpeg, Silero VAD, and libass
  /// can read them via native POSIX file paths with zero internet access.
  Future<BundledAssetPaths> ensureBundledAssetsExtracted() async {
    final modelsDir = await getModelsDirectory();
    final lutsDir = await getLutsDirectory();
    final fontsDir = await getFontsDirectory();

    final vadPath = await _copyAssetIfMissing(
      AppConstants.sileroVadAssetPath,
      p.join(modelsDir.path, 'silero_vad.onnx'),
    );

    final fontPath = await _copyAssetIfMissing(
      AppConstants.teluguFontAssetPath,
      p.join(fontsDir.path, 'NotoSansTelugu-Regular.ttf'),
    );

    final lutPaths = <String, String>{};
    for (final preset in ColorGradePresets.all) {
      final lutName = preset.spec.lutAssetName;
      if (lutName == null) continue;
      final outPath = await _copyAssetIfMissing(
        'assets/luts/$lutName',
        p.join(lutsDir.path, lutName),
      );
      lutPaths[lutName] = outPath;
    }

    return BundledAssetPaths(
      sileroVadPath: vadPath,
      fontsDir: fontsDir.path,
      teluguFontPath: fontPath,
      lutPaths: lutPaths,
    );
  }

  Future<String> _copyAssetIfMissing(String assetPath, String destPath) async {
    final file = File(destPath);
    if (await file.exists() && await file.length() > 0) {
      return destPath;
    }
    final data = await rootBundle.load(assetPath);
    await file.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      flush: true,
    );
    return destPath;
  }

  /// Checks which models exist on disk right now.
  Future<List<OfflineModelInfo>> listInstalledStatus() async {
    final dir = await getModelsDirectory();
    final out = <OfflineModelInfo>[];
    for (final m in catalog) {
      final localPath = p.join(dir.path, m.fileName);
      final exists = await File(localPath).exists();
      out.add(
        m.copyWith(
          isInstalled: m.isBundled || exists,
          localPath: exists ? localPath : null,
        ),
      );
    }
    return out;
  }

  /// Calculates total disk space occupied by installed models & partial downloads.
  Future<int> totalModelsStorageBytes() async {
    final dir = await getModelsDirectory();
    if (!await dir.exists()) return 0;
    int total = 0;
    for (final entity in dir.listSync()) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
  }

  /// Computes SHA-256 hex digest of any local file for verification.
  Future<String> computeFileSha256(String filePath) async {
    final file = File(filePath);
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  /// Verifies SHA-256 of the bundled Silero VAD ONNX model.
  Future<bool> verifySileroVadIntegrity(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) return false;
    final actual = await computeFileSha256(filePath);
    return actual == AppConstants.sileroVadSha256;
  }

  /// Deletes a downloaded/imported non-bundled Whisper model to free device storage.
  Future<void> deleteModel(OfflineModelInfo model) async {
    if (model.isBundled) return;
    final dir = await getModelsDirectory();
    final dest = File(p.join(dir.path, model.fileName));
    final part = File('${dest.path}.part');
    if (await dest.exists()) await dest.delete();
    if (await part.exists()) await part.delete();
  }

  /// Allows importing a user-supplied offline `.bin` Whisper model without any internet.
  Future<OfflineModelInfo> importLocalModel({
    required OfflineModelInfo target,
    required String sourceFilePath,
  }) async {
    final dir = await getModelsDirectory();
    final destPath = p.join(dir.path, target.fileName);
    await File(sourceFilePath).copy(destPath);
    return target.copyWith(isInstalled: true, localPath: destPath);
  }

  /// Optional one-time download of a free open-source Whisper.cpp GGML model
  /// with HTTP `Range` resume support on `.part` files and automatic retry.
  Future<OfflineModelInfo> downloadModelOnce({
    required OfflineModelInfo model,
    required void Function(double progress) onProgress,
    int maxAttempts = 3,
  }) async {
    if (model.downloadUrl.isEmpty) {
      throw StateError('${model.name} is already bundled offline.');
    }
    final dir = await getModelsDirectory();
    final destPath = p.join(dir.path, model.fileName);
    final partFile = File('$destPath.part');

    Object? lastError;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      final client = http.Client();
      try {
        final existingBytes =
            await partFile.exists() ? await partFile.length() : 0;
        final req = http.Request('GET', Uri.parse(model.downloadUrl));
        if (existingBytes > 0) {
          req.headers['Range'] = 'bytes=$existingBytes-';
        }

        final resp = await client.send(req);
        if (resp.statusCode != 200 && resp.statusCode != 206) {
          throw HttpException('Download failed with HTTP ${resp.statusCode}');
        }

        final isResuming = resp.statusCode == 206 && existingBytes > 0;
        final contentLen = resp.contentLength ?? 0;
        final totalBytes =
            isResuming ? existingBytes + contentLen : contentLen;
        int received = isResuming ? existingBytes : 0;

        final sink = partFile.openWrite(
          mode: isResuming ? FileMode.append : FileMode.write,
        );
        try {
          await for (final chunk in resp.stream) {
            sink.add(chunk);
            received += chunk.length;
            if (totalBytes > 0) {
              onProgress((received / totalBytes).clamp(0.0, 1.0));
            }
          }
          await sink.flush();
        } finally {
          await sink.close();
        }

        if (model.sha256 != null && model.sha256!.isNotEmpty) {
          final actual = await computeFileSha256(partFile.path);
          if (actual != model.sha256) {
            await partFile.delete();
            throw const FormatException('SHA-256 checksum mismatch on downloaded model.');
          }
        }

        await partFile.rename(destPath);
        onProgress(1.0);
        return model.copyWith(isInstalled: true, localPath: destPath);
      } catch (e) {
        lastError = e;
        debugPrint('Model download attempt $attempt/$maxAttempts failed: $e');
        if (attempt < maxAttempts) {
          await Future<void>.delayed(Duration(seconds: attempt * 2));
        }
      } finally {
        client.close();
      }
    }

    throw lastError ?? const HttpException('Model download failed after retries.');
  }
}

class BundledAssetPaths {
  const BundledAssetPaths({
    required this.sileroVadPath,
    required this.fontsDir,
    required this.teluguFontPath,
    required this.lutPaths,
  });

  final String sileroVadPath;
  final String fontsDir;
  final String teluguFontPath;
  final Map<String, String> lutPaths;
}
