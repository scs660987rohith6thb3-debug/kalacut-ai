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
/// into app documents storage, verifies integrity, and manages optional local/downloaded Whisper.cpp models.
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
          'Bundled inside APK for instant 100% offline speech/silence detection and dialogue protection.',
    ),
    OfflineModelInfo(
      id: 'whisper_tiny',
      name: 'Whisper.cpp Tiny (Multilingual)',
      engine: 'whisper_ggml',
      fileName: 'ggml-tiny.bin',
      sizeLabel: '75 MB',
      teluguQuality: 'Basic',
      downloadUrl: AppConstants.whisperTinyUrl,
      description:
          'Fastest on-device transcription for low-RAM phones. Best for quick English/mixed drafts.',
    ),
    OfflineModelInfo(
      id: 'whisper_base',
      name: 'Whisper.cpp Base (Multilingual)',
      engine: 'whisper_ggml',
      fileName: 'ggml-base.bin',
      sizeLabel: '142 MB',
      teluguQuality: 'Good',
      downloadUrl: AppConstants.whisperBaseUrl,
      description:
          'Balanced speed & accuracy for spoken Telugu, Andhra accents, and bilingual reels.',
    ),
    OfflineModelInfo(
      id: 'whisper_small',
      name: 'Whisper.cpp Small (Recommended for Telugu)',
      engine: 'whisper_ggml',
      fileName: 'ggml-small.bin',
      sizeLabel: '466 MB',
      teluguQuality: 'High (Recommended)',
      downloadUrl: AppConstants.whisperSmallUrl,
      description:
          'Strong Andhra Telugu pronunciation accuracy and natural sentence punctuation completely offline.',
    ),
    OfflineModelInfo(
      id: 'whisper_medium',
      name: 'Whisper.cpp Medium (Studio)',
      engine: 'whisper_ggml',
      fileName: 'ggml-medium.bin',
      sizeLabel: '1.5 GB',
      teluguQuality: 'Studio Best',
      downloadUrl: AppConstants.whisperMediumUrl,
      description:
          'Highest offline Telugu transcription quality for flagship devices with 8GB+ RAM.',
    ),
  ];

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

  /// Verifies SHA-256 of the bundled Silero VAD ONNX model.
  Future<bool> verifySileroVadIntegrity(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) return false;
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString() == AppConstants.sileroVadSha256;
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

  /// Optional one-time download of a free open-source Whisper.cpp GGML model.
  /// Never required at launch or during normal offline editing.
  Future<OfflineModelInfo> downloadModelOnce({
    required OfflineModelInfo model,
    required void Function(double progress) onProgress,
  }) async {
    if (model.downloadUrl.isEmpty) {
      throw StateError('${model.name} is already bundled offline.');
    }
    final dir = await getModelsDirectory();
    final destPath = p.join(dir.path, model.fileName);
    final tempPath = '$destPath.part';

    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(model.downloadUrl));
      final resp = await client.send(req);
      if (resp.statusCode != 200) {
        throw HttpException('Download failed with HTTP ${resp.statusCode}');
      }
      final total = resp.contentLength ?? 0;
      int received = 0;
      final sink = File(tempPath).openWrite();
      await for (final chunk in resp.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      await sink.close();
      await File(tempPath).rename(destPath);
      onProgress(1.0);
      return model.copyWith(isInstalled: true, localPath: destPath);
    } catch (e) {
      debugPrint('Model download failed: $e');
      if (await File(tempPath).exists()) await File(tempPath).delete();
      rethrow;
    } finally {
      client.close();
    }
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
