import 'dart:math' as math;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import '../../data/services/ffmpeg_service.dart';
import '../models/editor_enums_and_specs.dart';
import '../models/studio_models.dart';
import '../models/timeline_models.dart';
import 'beat_detection_engine.dart';
import 'vad_silence_engine.dart';
import 'dart:io';

/// Learns a structured, reusable [ReferenceStyleProfile] from a reference video
/// using real FFprobe metadata, FFmpeg scene detection, and audio beat/energy analysis.
class StyleAnalyzerService {
  const StyleAnalyzerService({
    required FfmpegService ffmpeg,
    BeatDetectionEngine beatEngine = const BeatDetectionEngine(),
    VadSilenceEngine vadEngine = const VadSilenceEngine(),
  })  : _ffmpeg = ffmpeg,
        _beatEngine = beatEngine,
        _vadEngine = vadEngine;

  final FfmpegService _ffmpeg;
  final BeatDetectionEngine _beatEngine;
  final VadSilenceEngine _vadEngine;

  Future<ReferenceStyleProfile> analyzeReferenceVideo({
    required String filePath,
    String? customName,
  }) async {
    final probed = await _ffmpeg.probeMedia(filePath);
    final durationMs = math.max(1000, probed.durationMs);
    final cuts = await _ffmpeg.detectScenes(filePath, threshold: 10.0);
    final shotCount = cuts.length + 1;
    final avgShotMs = (durationMs / shotCount).round().clamp(600, 12000);
    final cutsPerMinute = (shotCount / (durationMs / 60000.0)).clamp(1.0, 90.0);

    final pacingLabel = cutsPerMinute >= 30
        ? 'fast'
        : (cutsPerMinute >= 14 ? 'balanced' : 'cinematic');

    double bpm = 116.0;
    bool hasDialogue = probed.hasAudio;
    bool hasMusic = false;
    if (probed.hasAudio) {
      final wav = await _ffmpeg.extractAnalysisWav(
        inputPath: filePath,
        assetId: 'style_${filePath.hashCode.abs()}',
      );
      if (wav != null && await File(wav).exists()) {
        final decoded = _vadEngine.decodeWav(await File(wav).readAsBytes());
        final beatRes = _beatEngine.analyzeBeats(decoded);
        bpm = beatRes.bpm;
        hasMusic = beatRes.markers.length >= 6;
      }
    }

    final aspectRatio = probed.width == 0 || probed.height == 0
        ? '9:16'
        : _nearestAspectId(probed.width / probed.height);

    final suggestedLut = pacingLabel == 'fast'
        ? 'teal_orange.cube'
        : (pacingLabel == 'cinematic' ? 'warm_cinema.cube' : 'clean_daylight.cube');

    final transition = pacingLabel == 'fast'
        ? TransitionType.zoomIn
        : (pacingLabel == 'cinematic' ? TransitionType.fade : TransitionType.fadeBlack);

    final baseName = p.basename(filePath);
    return ReferenceStyleProfile(
      id: const Uuid().v4(),
      name: (customName != null && customName.trim().isNotEmpty)
          ? customName.trim()
          : 'Style • ${p.basenameWithoutExtension(filePath)}',
      sourceFileName: baseName,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
      aspectRatioId: aspectRatio,
      width: probed.width,
      height: probed.height,
      fps: probed.fps,
      durationMs: durationMs,
      sceneChangeCount: cuts.length,
      avgShotDurationMs: avgShotMs,
      cutsPerMinute: double.parse(cutsPerMinute.toStringAsFixed(1)),
      pacingLabel: pacingLabel,
      estimatedBpm: bpm,
      brightness: pacingLabel == 'cinematic' ? -0.02 : 0.01,
      contrast: pacingLabel == 'cinematic' ? 1.08 : 1.04,
      saturation: pacingLabel == 'fast' ? 1.12 : 1.04,
      suggestedLut: suggestedLut,
      transitionStyle: transition,
      captionPosition: SubtitlePosition.bottom,
      hasDialogue: hasDialogue,
      hasBackgroundMusic: hasMusic,
    );
  }

  String _nearestAspectId(double ratio) {
    final candidates = <String, double>{
      '9:16': 9 / 16,
      '4:5': 4 / 5,
      '1:1': 1.0,
      '16:9': 16 / 9,
      '21:9': 21 / 9,
    };
    var best = '9:16';
    var bestDiff = 999.0;
    for (final e in candidates.entries) {
      final diff = (e.value - ratio).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        best = e.key;
      }
    }
    return best;
  }
}
