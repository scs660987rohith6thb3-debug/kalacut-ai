import 'dart:math' as math;
import '../models/analysis_and_director_models.dart';
import 'vad_silence_engine.dart';

/// Result of offline onset-flux beat detection & tempo estimation.
class BeatAnalysisResult {
  const BeatAnalysisResult({
    required this.bpm,
    required this.markers,
  });

  final double bpm;
  final List<BeatMarker> markers;
}

/// Real DSP Beat Synchronization Engine.
/// Uses energy-onset novelty curve + local adaptive thresholding + autocorrelation BPM estimation.
class BeatDetectionEngine {
  const BeatDetectionEngine();

  BeatAnalysisResult analyzeBeats(
    DecodedWav wav, {
    double minBpm = 70,
    double maxBpm = 180,
    int hopMs = 20,
  }) {
    if (wav.samples.isEmpty || wav.sampleRate <= 0 || wav.durationMs < 500) {
      return const BeatAnalysisResult(bpm: 120.0, markers: []);
    }

    final hopSamples = math.max(1, (wav.sampleRate * hopMs) ~/ 1000);
    final frameCount = wav.samples.length ~/ hopSamples;
    if (frameCount < 10) {
      return const BeatAnalysisResult(bpm: 120.0, markers: []);
    }

    // 1. Log-compressed RMS energy envelope.
    final energy = List<double>.filled(frameCount, 0.0);
    for (var f = 0; f < frameCount; f++) {
      final start = f * hopSamples;
      final end = start + hopSamples;
      double sumSq = 0.0;
      for (var i = start; i < end; i++) {
        sumSq += wav.samples[i] * wav.samples[i];
      }
      final rms = math.sqrt(sumSq / hopSamples);
      energy[f] = math.log(1.0 + 10.0 * rms);
    }

    // 2. Half-wave rectified positive spectral-energy flux (onset strength).
    final onset = List<double>.filled(frameCount, 0.0);
    double maxOnset = 1e-6;
    for (var f = 1; f < frameCount; f++) {
      final diff = energy[f] - energy[f - 1];
      if (diff > 0) {
        onset[f] = diff;
        if (diff > maxOnset) maxOnset = diff;
      }
    }
    for (var f = 0; f < frameCount; f++) {
      onset[f] /= maxOnset;
    }

    // 3. Peak-pick beat candidates with local adaptive threshold + minimum refractory gap.
    final minBeatGapFrames = math.max(1, ((60000 / maxBpm) / hopMs).round());
    final markers = <BeatMarker>[];
    const windowRadius = 8;
    int lastPeak = -minBeatGapFrames;

    for (var f = 1; f < frameCount - 1; f++) {
      final val = onset[f];
      if (val < 0.28) continue;
      if (val < onset[f - 1] || val < onset[f + 1]) continue;
      if (f - lastPeak < minBeatGapFrames) continue;

      final wStart = math.max(0, f - windowRadius);
      final wEnd = math.min(frameCount - 1, f + windowRadius);
      double localSum = 0.0;
      for (var k = wStart; k <= wEnd; k++) {
        localSum += onset[k];
      }
      final localMean = localSum / (wEnd - wStart + 1);
      if (val > localMean * 1.45) {
        markers.add(
          BeatMarker(
            timeMs: f * hopMs,
            strength: val.clamp(0.0, 1.0),
            isDownbeat: markers.length % 4 == 0,
          ),
        );
        lastPeak = f;
      }
    }

    // 4. Autocorrelation BPM estimation over onset envelope.
    final minLag = math.max(1, ((60000 / maxBpm) / hopMs).round());
    final maxLag = math.min(
      frameCount ~/ 2,
      ((60000 / minBpm) / hopMs).round(),
    );

    double bestScore = -1.0;
    int bestLag = ((60000 / 120.0) / hopMs).round();

    if (maxLag > minLag) {
      for (var lag = minLag; lag <= maxLag; lag++) {
        double corr = 0.0;
        final limit = frameCount - lag;
        for (var f = 0; f < limit; f++) {
          corr += onset[f] * onset[f + lag];
        }
        final norm = corr / math.max(1, limit);
        if (norm > bestScore) {
          bestScore = norm;
          bestLag = lag;
        }
      }
    }

    double estimatedBpm = 60000.0 / (bestLag * hopMs);
    // Keep within natural music tempo range.
    while (estimatedBpm < minBpm) {
      estimatedBpm *= 2;
    }
    while (estimatedBpm > maxBpm) {
      estimatedBpm /= 2;
    }

    return BeatAnalysisResult(
      bpm: double.parse(estimatedBpm.toStringAsFixed(1)),
      markers: markers,
    );
  }

  /// Snaps a candidate cut timestamp to the nearest beat marker within [toleranceMs].
  int snapToBeat(
    int candidateMs,
    List<BeatMarker> beats, {
    int toleranceMs = 180,
  }) {
    if (beats.isEmpty) return candidateMs;
    BeatMarker? best;
    int bestDist = toleranceMs + 1;
    for (final b in beats) {
      final d = (b.timeMs - candidateMs).abs();
      if (d <= toleranceMs && d < bestDist) {
        best = b;
        bestDist = d;
      }
    }
    return best?.timeMs ?? candidateMs;
  }
}
