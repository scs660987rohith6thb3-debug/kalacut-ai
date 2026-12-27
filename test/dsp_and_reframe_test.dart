import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalacut_ai/core/constants/app_constants.dart';
import 'package:kalacut_ai/domain/services/beat_detection_engine.dart';
import 'package:kalacut_ai/domain/services/smart_reframe_engine.dart';
import 'package:kalacut_ai/domain/services/vad_silence_engine.dart';

/// Builds a real 16-bit mono PCM WAV buffer from float samples.
Uint8List encodeWav(List<double> samples, int sampleRate) {
  final dataLen = samples.length * 2;
  final out = Uint8List(44 + dataLen);
  final bd = ByteData.sublistView(out);
  out.setRange(0, 4, 'RIFF'.codeUnits);
  bd.setUint32(4, 36 + dataLen, Endian.little);
  out.setRange(8, 12, 'WAVE'.codeUnits);
  out.setRange(12, 16, 'fmt '.codeUnits);
  bd.setUint32(16, 16, Endian.little);
  bd.setUint16(20, 1, Endian.little); // PCM
  bd.setUint16(22, 1, Endian.little); // mono
  bd.setUint32(24, sampleRate, Endian.little);
  bd.setUint32(28, sampleRate * 2, Endian.little);
  bd.setUint16(32, 2, Endian.little);
  bd.setUint16(34, 16, Endian.little);
  out.setRange(36, 40, 'data'.codeUnits);
  bd.setUint32(40, dataLen, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    final v = (samples[i].clamp(-1.0, 1.0) * 32767).round();
    bd.setInt16(44 + i * 2, v, Endian.little);
  }
  return out;
}

void main() {
  const vad = VadSilenceEngine();
  const beat = BeatDetectionEngine();
  const reframe = SmartReframeEngine();

  test('VadSilenceEngine decodes real WAV and separates speech bursts from silence', () {
    const sr = 16000;
    final samples = <double>[];
    // 0.8s silence -> 1.2s speech-like tone -> 0.8s silence -> 1.0s tone
    void addSilence(double sec) =>
        samples.addAll(List.filled((sec * sr).round(), 0.0002));
    void addTone(double sec) {
      final count = (sec * sr).round();
      for (var i = 0; i < count; i++) {
        final t = i / sr;
        samples.add(0.45 * math.sin(2 * math.pi * 240 * t) +
            0.2 * math.sin(2 * math.pi * 720 * t));
      }
    }

    addSilence(0.8);
    addTone(1.2);
    addSilence(0.8);
    addTone(1.0);

    final wavBytes = encodeWav(samples, sr);
    final decoded = vad.decodeWav(wavBytes);
    expect(decoded.sampleRate, sr);
    expect(decoded.durationMs, inInclusiveRange(3750, 3850));

    final segs = vad.detectSpeechSegments(decoded);
    final speech = segs.where((s) => s.isSpeech).toList();
    final silence = segs.where((s) => !s.isSpeech).toList();
    expect(speech.length, equals(2));
    expect(silence.length, greaterThanOrEqualTo(2));

    final peaks = vad.extractWaveformPeaks(decoded, bars: 60);
    expect(peaks.length, equals(60));
    expect(peaks.reduce(math.max), closeTo(1.0, 0.05));
  });

  test('BeatDetectionEngine detects 120 BPM pulsed track accurately', () {
    const sr = 16000;
    const totalSec = 6.0;
    final totalSamples = (sr * totalSec).round();
    final samples = List<double>.filled(totalSamples, 0.0);

    // Kick impulse every 0.5s => 120 BPM!
    for (double beatSec = 0.0; beatSec < totalSec; beatSec += 0.5) {
      final start = (beatSec * sr).round();
      final hitLen = (0.09 * sr).round();
      for (var i = 0; i < hitLen && start + i < totalSamples; i++) {
        final env = math.exp(-i / (0.025 * sr));
        samples[start + i] = 0.85 * env * math.sin(2 * math.pi * 110 * (i / sr));
      }
    }

    final decoded = vad.decodeWav(encodeWav(samples, sr));
    final result = beat.analyzeBeats(decoded);
    expect(result.markers.length, greaterThanOrEqualTo(8));
    expect(result.bpm, inInclusiveRange(112.0, 128.0));
  });

  test('SmartReframeEngine smooths noisy subject tracking into stable 9:16 crop filter', () {
    final trajectory = reframe.buildSmoothTrajectory(
      samples: const [
        SubjectDetectionSample(timeMs: 0, centerX: 0.28, centerY: 0.42, boxWidth: 0.2, boxHeight: 0.35),
        SubjectDetectionSample(timeMs: 1000, centerX: 0.50, centerY: 0.44, boxWidth: 0.2, boxHeight: 0.35),
        SubjectDetectionSample(timeMs: 2000, centerX: 0.72, centerY: 0.45, boxWidth: 0.2, boxHeight: 0.35),
      ],
      durationMs: 2500,
    );
    expect(trajectory.length, greaterThanOrEqualTo(2));

    final filter = reframe.buildFfmpegScaleAndCrop(
      sourceWidth: 1920,
      sourceHeight: 1080,
      targetRatio: VideoAspectRatio.vertical9x16,
      resolution: ExportResolution.fullHd1080p,
      keyframes: trajectory,
    );
    expect(filter, contains('scale=1080:1920'));
    expect(filter, contains('crop=1080:1920'));
  });
}
