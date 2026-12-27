import 'dart:math' as math;
import '../../core/constants/app_constants.dart';
import '../models/editor_enums_and_specs.dart';

/// Raw face/subject detection sample from on-device ML Kit or motion tracker.
class SubjectDetectionSample {
  const SubjectDetectionSample({
    required this.timeMs,
    required this.centerX, // normalized 0..1
    required this.centerY, // normalized 0..1
    required this.boxWidth,
    required this.boxHeight,
    this.confidence = 0.9,
    this.smileProbability = 0.0,
    this.headYawDeg = 0.0,
  });

  final int timeMs;
  final double centerX;
  final double centerY;
  final double boxWidth;
  final double boxHeight;
  final double confidence;
  final double smileProbability;
  final double headYawDeg;
}

/// Computes smooth cinematic Smart 9:16 (and 1:1, 4:5, 16:9) crop keyframes
/// using dead-zone + exponential moving average (EMA) stabilization so camera pans
/// never jitter like naive frame-by-frame face snapping.
class SmartReframeEngine {
  const SmartReframeEngine();

  List<ReframeKeyframe> buildSmoothTrajectory({
    required List<SubjectDetectionSample> samples,
    required int durationMs,
    double smoothingAlpha = 0.28,
    double deadZone = 0.04,
    double minZoom = 1.0,
    double maxZoom = 1.25,
  }) {
    if (samples.isEmpty) {
      return [
        const ReframeKeyframe(timeMs: 0, centerX: 0.5, centerY: 0.45, zoom: 1.0),
        ReframeKeyframe(
          timeMs: math.max(1000, durationMs),
          centerX: 0.5,
          centerY: 0.45,
          zoom: 1.0,
        ),
      ];
    }

    final sorted = [...samples]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
    final out = <ReframeKeyframe>[];

    double emaX = sorted.first.centerX.clamp(0.15, 0.85);
    double emaY = sorted.first.centerY.clamp(0.15, 0.85);
    double emaZoom = _zoomForSubject(sorted.first, minZoom, maxZoom);

    for (final s in sorted) {
      final targetX = s.centerX.clamp(0.15, 0.85);
      final targetY = s.centerY.clamp(0.15, 0.85);
      final dx = (targetX - emaX).abs();
      final dy = (targetY - emaY).abs();

      if (dx > deadZone) {
        emaX = emaX + smoothingAlpha * (targetX - emaX);
      }
      if (dy > deadZone) {
        emaY = emaY + smoothingAlpha * (targetY - emaY);
      }

      final targetZoom = _zoomForSubject(s, minZoom, maxZoom);
      emaZoom = emaZoom + (smoothingAlpha * 0.6) * (targetZoom - emaZoom);

      out.add(
        ReframeKeyframe(
          timeMs: s.timeMs,
          centerX: double.parse(emaX.toStringAsFixed(4)),
          centerY: double.parse(emaY.toStringAsFixed(4)),
          zoom: double.parse(emaZoom.toStringAsFixed(3)),
          confidence: s.confidence,
        ),
      );
    }

    // Decimate near-redundant keyframes to keep FFmpeg expressions compact & fast.
    return _decimate(out);
  }

  /// Generates an FFmpeg `scale + crop` filter fragment for converting source dimensions
  /// to the target aspect ratio while tracking the subject center.
  String buildFfmpegScaleAndCrop({
    required int sourceWidth,
    required int sourceHeight,
    required VideoAspectRatio targetRatio,
    required ExportResolution resolution,
    required List<ReframeKeyframe> keyframes,
  }) {
    final targetSize = targetRatio.dimensionsForTier(resolution);
    final tw = targetSize.width.round();
    final th = targetSize.height.round();

    if (sourceWidth <= 0 || sourceHeight <= 0) {
      return 'scale=$tw:$th:force_original_aspect_ratio=increase,crop=$tw:$th';
    }

    final srcAspect = sourceWidth / sourceHeight;
    final dstAspect = tw / th;

    // If aspect ratios match closely, just scale cleanly.
    if ((srcAspect - dstAspect).abs() < 0.03) {
      return 'scale=$tw:$th:flags=lanczos';
    }

    // Average weighted focus center from keyframes.
    double centerX = 0.5;
    double centerY = 0.45;
    if (keyframes.isNotEmpty) {
      centerX = keyframes.fold<double>(0.0, (a, k) => a + k.centerX) /
          keyframes.length;
      centerY = keyframes.fold<double>(0.0, (a, k) => a + k.centerY) /
          keyframes.length;
    }

    // Compute smooth pan expression if subject actually moves significantly across clip.
    if (keyframes.length >= 2) {
      final first = keyframes.first;
      final last = keyframes.last;
      final deltaX = (last.centerX - first.centerX).abs();
      if (srcAspect > dstAspect && deltaX > 0.08) {
        final durationSec = math.max(0.5, (last.timeMs - first.timeMs) / 1000.0);
        final c0 = first.centerX.toStringAsFixed(3);
        final dc = (last.centerX - first.centerX).toStringAsFixed(3);
        final xExpr =
            "max(0\\,min(iw-ow\\,(iw*($c0+($dc)*min(1\\,t/${durationSec.toStringAsFixed(2)})))-ow/2))";
        return 'scale=$tw:$th:force_original_aspect_ratio=increase:flags=lanczos,crop=$tw:$th:$xExpr:(ih-oh)*${centerY.toStringAsFixed(3)}';
      }
    }

    final xRatio = centerX.clamp(0.0, 1.0).toStringAsFixed(3);
    final yRatio = centerY.clamp(0.0, 1.0).toStringAsFixed(3);
    return 'scale=$tw:$th:force_original_aspect_ratio=increase:flags=lanczos,'
        'crop=$tw:$th:max(0\\,min(iw-ow\\,iw*$xRatio-ow/2)):max(0\\,min(ih-oh\\,ih*$yRatio-oh/2))';
  }

  double _zoomForSubject(
    SubjectDetectionSample s,
    double minZoom,
    double maxZoom,
  ) {
    // Slightly punch in when the subject is distant for tighter vertical framing.
    if (s.boxHeight < 0.22) return (minZoom + 0.14).clamp(minZoom, maxZoom);
    if (s.boxHeight > 0.55) return minZoom;
    return (minZoom + 0.06).clamp(minZoom, maxZoom);
  }

  List<ReframeKeyframe> _decimate(List<ReframeKeyframe> input) {
    if (input.length <= 2) return input;
    final out = <ReframeKeyframe>[input.first];
    for (var i = 1; i < input.length - 1; i++) {
      final prev = out.last;
      final cur = input[i];
      if ((cur.centerX - prev.centerX).abs() >= 0.025 ||
          (cur.centerY - prev.centerY).abs() >= 0.025 ||
          cur.timeMs - prev.timeMs >= 1500) {
        out.add(cur);
      }
    }
    out.add(input.last);
    return out;
  }
}
