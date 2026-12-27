import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import '../../domain/services/smart_reframe_engine.dart';

class FrameVisionSummary {
  const FrameVisionSummary({
    required this.samples,
    required this.dominantEmotion,
    required this.avgSmileProbability,
    required this.facePresenceRatio,
  });

  final List<SubjectDetectionSample> samples;
  final String dominantEmotion;
  final double avgSmileProbability;
  final double facePresenceRatio;
}

/// Real on-device ML Kit Face & Expression Tracker powering:
/// - Smart 9:16 Reframing (tracks primary subject centerX/centerY across frames)
/// - Motion Tracking crop pan stabilization
/// - Facial expression & smile emotion detection for AI Director & Two-Hook Engine
class VisionTrackingService {
  const VisionTrackingService();

  Future<FrameVisionSummary> analyzeSampledFrames({
    required List<({int timeMs, String path})> frames,
    int sampleFrameWidth = 480,
    int sampleFrameHeight = 270,
  }) async {
    if (frames.isEmpty) {
      return const FrameVisionSummary(
        samples: [],
        dominantEmotion: 'neutral',
        avgSmileProbability: 0.0,
        facePresenceRatio: 0.0,
      );
    }

    // ML Kit is supported on Android & iOS.
    if (!Platform.isAndroid && !Platform.isIOS) {
      return const FrameVisionSummary(
        samples: [],
        dominantEmotion: 'neutral',
        avgSmileProbability: 0.0,
        facePresenceRatio: 0.0,
      );
    }

    final detector = FaceDetector(
      options: FaceDetectorOptions(
        enableClassification: true,
        enableTracking: true,
        performanceMode: FaceDetectorMode.fast,
        minFaceSize: 0.08,
      ),
    );

    final samples = <SubjectDetectionSample>[];
    int framesWithFace = 0;
    double smileSum = 0.0;
    int smileCount = 0;

    try {
      for (final frame in frames) {
        final file = File(frame.path);
        if (!await file.exists()) continue;
        final input = InputImage.fromFilePath(frame.path);
        final faces = await detector.processImage(input);
        if (faces.isEmpty) continue;

        framesWithFace++;
        // Choose the most prominent (largest area) face as primary speaker/subject.
        faces.sort((a, b) =>
            (b.boundingBox.width * b.boundingBox.height)
                .compareTo(a.boundingBox.width * a.boundingBox.height));
        final primary = faces.first;
        final box = primary.boundingBox;

        final smile = primary.smilingProbability ?? 0.0;
        if (primary.smilingProbability != null) {
          smileSum += smile;
          smileCount++;
        }

        // Normalize bounding box coordinates against sampled frame size.
        final w = sampleFrameWidth.toDouble();
        final h = sampleFrameHeight.toDouble();
        samples.add(
          SubjectDetectionSample(
            timeMs: frame.timeMs,
            centerX: (box.center.dx / w).clamp(0.05, 0.95),
            centerY: (box.center.dy / h).clamp(0.05, 0.95),
            boxWidth: (box.width / w).clamp(0.05, 1.0),
            boxHeight: (box.height / h).clamp(0.05, 1.0),
            confidence: 0.92,
            smileProbability: smile,
            headYawDeg: primary.headEulerAngleY ?? 0.0,
          ),
        );
      }
    } catch (e) {
      debugPrint('ML Kit face tracking error: $e');
    } finally {
      await detector.close();
    }

    final avgSmile = smileCount == 0 ? 0.0 : smileSum / smileCount;
    final emotion = avgSmile >= 0.65
        ? 'happy'
        : avgSmile >= 0.35
            ? 'excited'
            : framesWithFace > 0
                ? 'focused'
                : 'neutral';

    return FrameVisionSummary(
      samples: samples,
      dominantEmotion: emotion,
      avgSmileProbability: avgSmile,
      facePresenceRatio: framesWithFace / frames.length,
    );
  }
}
