import 'dart:async';
import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../domain/services/ffmpeg_command_builder.dart';
import '../../platform/media_platform_bridge.dart';

class ProbedMediaInfo {
  const ProbedMediaInfo({
    required this.durationMs,
    required this.width,
    required this.height,
    required this.fps,
    required this.hasAudio,
    required this.audioSampleRate,
    required this.audioChannels,
    required this.codecName,
    required this.fileSizeBytes,
  });

  final int durationMs;
  final int width;
  final int height;
  final double fps;
  final bool hasAudio;
  final int audioSampleRate;
  final int audioChannels;
  final String codecName;
  final int fileSizeBytes;
}

class FfmpegRunResult {
  const FfmpegRunResult({
    required this.success,
    required this.returnCode,
    required this.logs,
    this.errorMessage,
    this.outputPath,
    this.outputSizeBytes = 0,
    this.usedHardwareEncoder = false,
    this.wasCancelled = false,
  });

  final bool success;
  final int returnCode;
  final String logs;
  final String? errorMessage;
  final String? outputPath;
  final int outputSizeBytes;
  final bool usedHardwareEncoder;
  final bool wasCancelled;
}

/// Real on-device FFmpeg 9.1 Full GPL runner using `ffmpeg_kit_flutter_new`.
///
/// Phase 2 upgrades:
/// - True async execution (`executeWithArgumentsAsync`) with live StatisticsCallback progress %
/// - Real-time cancellation (`cancelActiveExport`)
/// - Memory-aware x264 presets + HW encoder -> libx264 automatic fallback
/// - Temporary cache cleanup (`cleanupTempCache`)
class FfmpegService {
  FfmpegService({
    FfmpegCommandBuilder? builder,
    MediaPlatformBridge? platformBridge,
  })  : _builder = builder ?? const FfmpegCommandBuilder(),
        _platform = platformBridge ?? const DefaultMediaPlatformBridge();

  final FfmpegCommandBuilder _builder;
  final MediaPlatformBridge _platform;
  int? _activeSessionId;
  bool _cancelRequested = false;

  /// Probes video/audio metadata via FFprobe (duration, resolution, fps, audio stream).
  Future<ProbedMediaInfo> probeMedia(String filePath) async {
    final file = File(filePath);
    final size = await file.exists() ? await file.length() : 0;

    try {
      final session = await FFprobeKit.getMediaInformation(filePath);
      final info = session.getMediaInformation();
      if (info == null) {
        return ProbedMediaInfo(
          durationMs: 10000,
          width: 1920,
          height: 1080,
          fps: 30.0,
          hasAudio: true,
          audioSampleRate: 48000,
          audioChannels: 2,
          codecName: 'unknown',
          fileSizeBytes: size,
        );
      }

      final durationSec = double.tryParse(info.getDuration() ?? '') ?? 10.0;
      int width = 0;
      int height = 0;
      double fps = 30.0;
      bool hasAudio = false;
      int sampleRate = 48000;
      int channels = 2;
      String codec = 'h264';

      for (final stream in info.getStreams()) {
        final type = stream.getType();
        if (type == 'video' && width == 0) {
          width = stream.getWidth() ?? 1920;
          height = stream.getHeight() ?? 1080;
          codec = stream.getCodec() ?? 'h264';
          final rFrame = stream.getRealFrameRate() ?? stream.getAverageFrameRate();
          if (rFrame != null && rFrame.contains('/')) {
            final parts = rFrame.split('/');
            final numVal = double.tryParse(parts[0]) ?? 30;
            final denVal = double.tryParse(parts[1]) ?? 1;
            if (denVal > 0) fps = (numVal / denVal).clamp(1.0, 120.0);
          }
        } else if (type == 'audio') {
          hasAudio = true;
          sampleRate = int.tryParse(stream.getSampleRate() ?? '') ?? 48000;
          final props = stream.getAllProperties();
          final ch = props?['channels'];
          if (ch is int) channels = ch;
        }
      }

      return ProbedMediaInfo(
        durationMs: (durationSec * 1000).round(),
        width: width == 0 ? 1920 : width,
        height: height == 0 ? 1080 : height,
        fps: fps,
        hasAudio: hasAudio,
        audioSampleRate: sampleRate,
        audioChannels: channels,
        codecName: codec,
        fileSizeBytes: size,
      );
    } catch (e) {
      debugPrint('FFprobe error on $filePath: $e');
      return ProbedMediaInfo(
        durationMs: 10000,
        width: 1920,
        height: 1080,
        fps: 30.0,
        hasAudio: true,
        audioSampleRate: 48000,
        audioChannels: 2,
        codecName: 'unknown',
        fileSizeBytes: size,
      );
    }
  }

  /// Extracts a 16kHz mono 16-bit PCM WAV for Silero VAD, Whisper.cpp, and Beat DSP.
  Future<String?> extractAnalysisWav({
    required String inputPath,
    required String assetId,
  }) async {
    final cacheDir = await getTemporaryDirectory();
    final outPath = p.join(cacheDir.path, 'kalacut_wav', '$assetId.wav');
    await Directory(p.dirname(outPath)).create(recursive: true);

    final args = _builder.buildExtractWavArgs(
      inputPath: inputPath,
      outputWavPath: outPath,
    );
    final session = await FFmpegKit.executeWithArguments(args);
    final rc = await session.getReturnCode();
    if (ReturnCode.isSuccess(rc) && await File(outPath).exists()) {
      return outPath;
    }
    return null;
  }

  /// Extracts a single JPEG thumbnail frame using FFmpeg (Gradle-9 compatible, zero extra plugin).
  Future<String?> extractThumbnail({
    required String inputPath,
    required String assetId,
    double atSeconds = 0.5,
  }) async {
    final cacheDir = await getTemporaryDirectory();
    final outPath = p.join(cacheDir.path, 'kalacut_thumbs', '$assetId.jpg');
    await Directory(p.dirname(outPath)).create(recursive: true);

    final session = await FFmpegKit.executeWithArguments([
      '-y',
      '-ss', atSeconds.toStringAsFixed(2),
      '-i', inputPath,
      '-vframes', '1',
      '-vf', 'scale=320:-2',
      '-q:v', '4',
      outPath,
    ]);
    final rc = await session.getReturnCode();
    if (ReturnCode.isSuccess(rc) && await File(outPath).exists()) {
      return outPath;
    }
    return null;
  }

  /// Runs FFmpeg `scdet` to extract scene change timestamps in milliseconds.
  Future<List<({int timeMs, double score})>> detectScenes(
    String inputPath, {
    double threshold = 10.0,
  }) async {
    final args = _builder.buildSceneDetectArgs(
      inputPath: inputPath,
      threshold: threshold,
    );
    final session = await FFmpegKit.executeWithArguments(args);
    final logs = await session.getAllLogsAsString() ?? '';
    return parseScdetLogs(logs);
  }

  /// Parses FFmpeg `scdet` log lines (`lavfi.scd.score: ..., lavfi.scd.time: ...`).
  static List<({int timeMs, double score})> parseScdetLogs(String logs) {
    final regex = RegExp(
      r'lavfi\.scd\.score:\s*([0-9.]+).*?lavfi\.scd\.time:\s*([0-9.]+)',
    );
    final out = <({int timeMs, double score})>[];
    for (final match in regex.allMatches(logs)) {
      final score = double.tryParse(match.group(1) ?? '') ?? 0.0;
      final sec = double.tryParse(match.group(2) ?? '') ?? 0.0;
      out.add((timeMs: (sec * 1000).round(), score: (score / 100.0).clamp(0.0, 1.0)));
    }
    return out;
  }

  /// Samples JPEG frames across the clip for ML Kit face tracking & emotion scoring.
  Future<List<({int timeMs, String path})>> sampleFrames({
    required String inputPath,
    required String assetId,
    double fps = 0.5,
  }) async {
    final cacheDir = await getTemporaryDirectory();
    final dir = Directory(p.join(cacheDir.path, 'kalacut_frames', assetId));
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    await dir.create(recursive: true);

    final pattern = p.join(dir.path, 'frame_%04d.jpg');
    final args = _builder.buildSampleFramesArgs(
      inputPath: inputPath,
      outputPattern: pattern,
      fps: fps,
    );
    final session = await FFmpegKit.executeWithArguments(args);
    final rc = await session.getReturnCode();
    if (!ReturnCode.isSuccess(rc)) return const [];

    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.jpg'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

    final out = <({int timeMs, String path})>[];
    for (var i = 0; i < files.length; i++) {
      final timeMs = ((i / fps) * 1000).round();
      out.add((timeMs: timeMs, path: files[i].path));
    }
    return out;
  }

  /// Purges stale temporary WAV/frame/thumbnail caches to reclaim device storage.
  Future<int> cleanupTempCache({Duration olderThan = const Duration(hours: 24)}) async {
    final cacheDir = await getTemporaryDirectory();
    final cutoff = DateTime.now().subtract(olderThan);
    int deletedBytes = 0;

    for (final folder in ['kalacut_wav', 'kalacut_frames', 'kalacut_thumbs']) {
      final dir = Directory(p.join(cacheDir.path, folder));
      if (!await dir.exists()) continue;
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is File) {
          final stat = await entity.stat();
          if (stat.modified.isBefore(cutoff)) {
            deletedBytes += stat.size;
            try {
              await entity.delete();
            } catch (_) {}
          }
        }
      }
    }
    return deletedBytes;
  }

  /// Returns platform hardware H.264 encoder name via cross-platform bridge.
  String? get preferredHardwareEncoder => _platform.preferredHardwareH264Encoder;

  /// Runs a full multi-track 720p/1080p/4K export with live async progress, cancellation,
  /// and automatic HW -> libx264 fallback.
  Future<FfmpegRunResult> runExport({
    required ExportRenderRequest request,
    required int expectedDurationMs,
    void Function(double progress, String statusLine)? onProgress,
    void Function(String logLine)? onLog,
  }) async {
    _cancelRequested = false;
    final hwEncoder = request.useHardwareAcceleration
        ? preferredHardwareEncoder
        : null;

    var result = await _executeExportPass(
      request: request,
      expectedDurationMs: expectedDurationMs,
      hwEncoder: hwEncoder,
      onProgress: onProgress,
      onLog: onLog,
    );

    if (result.wasCancelled || _cancelRequested) {
      return result;
    }

    // Gracefully fall back from hardware encoder to libx264 if a chipset rejects MediaCodec params.
    if (!result.success && hwEncoder != null) {
      onLog?.call(
        'Hardware encoder ($hwEncoder) unavailable on this device; switching to libx264 (${request.x264Preset}).',
      );
      onProgress?.call(0.02, 'Retrying with software libx264…');
      result = await _executeExportPass(
        request: request,
        expectedDurationMs: expectedDurationMs,
        hwEncoder: null,
        onProgress: onProgress,
        onLog: onLog,
      );
    }

    return result;
  }

  Future<FfmpegRunResult> _executeExportPass({
    required ExportRenderRequest request,
    required int expectedDurationMs,
    required String? hwEncoder,
    void Function(double progress, String statusLine)? onProgress,
    void Function(String logLine)? onLog,
  }) async {
    final args = _builder.buildExportArgs(
      request,
      hwEncoderOverride: hwEncoder,
    );

    await Directory(p.dirname(request.outputPath)).create(recursive: true);

    final logBuffer = StringBuffer();
    final safeExpected = expectedDurationMs <= 0 ? 1000 : expectedDurationMs;
    final encoderLabel = hwEncoder ?? 'libx264';
    final completer = Completer<FfmpegRunResult>();

    final session = await FFmpegKit.executeWithArgumentsAsync(
      args,
      (completedSession) async {
        final rc = await completedSession.getReturnCode();
        final cancelled = ReturnCode.isCancel(rc) || _cancelRequested;
        final exists = await File(request.outputPath).exists();
        final ok = !cancelled && ReturnCode.isSuccess(rc) && exists;
        final size = ok ? await File(request.outputPath).length() : 0;

        // Clean up partial corrupt file if cancelled or failed.
        if (!ok && exists) {
          try {
            await File(request.outputPath).delete();
          } catch (_) {}
        }

        if (ok) onProgress?.call(1.0, 'Export complete');
        _activeSessionId = null;
        if (!completer.isCompleted) {
          completer.complete(
            FfmpegRunResult(
              success: ok,
              returnCode: rc?.getValue() ?? -1,
              logs: logBuffer.toString(),
              errorMessage: cancelled
                  ? 'Export cancelled by user.'
                  : (ok ? null : 'FFmpeg exited with code ${rc?.getValue()}'),
              outputPath: ok ? request.outputPath : null,
              outputSizeBytes: size,
              usedHardwareEncoder: ok && hwEncoder != null,
              wasCancelled: cancelled,
            ),
          );
        }
      },
      (log) {
        final msg = log.getMessage();
        if (msg.trim().isNotEmpty) {
          logBuffer.writeln(msg);
          onLog?.call(msg);
        }
      },
      (stats) {
        final timeMs = stats.getTime();
        if (timeMs > 0) {
          final pct = (timeMs / safeExpected).clamp(0.01, 0.99);
          final speed = stats.getSpeed();
          final speedLabel = speed > 0 ? ' • ${speed.toStringAsFixed(1)}x' : '';
          onProgress?.call(pct, 'Encoding $encoderLabel$speedLabel');
        }
      },
    );

    _activeSessionId = session.getSessionId();
    return completer.future;
  }

  Future<void> cancelActiveExport() async {
    _cancelRequested = true;
    final id = _activeSessionId;
    if (id != null) {
      await FFmpegKit.cancel(id);
      _activeSessionId = null;
    }
  }
}
