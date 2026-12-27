import 'dart:math' as math;
import 'dart:typed_data';
import '../models/analysis_and_director_models.dart';

/// Parsed mono 16-bit PCM WAV payload ready for Silero VAD, Whisper, and Beat DSP.
class DecodedWav {
  const DecodedWav({
    required this.sampleRate,
    required this.samples,
  });

  final int sampleRate;
  final Float32List samples; // normalized -1.0 .. 1.0

  int get durationMs =>
      sampleRate == 0 ? 0 : ((samples.length * 1000) / sampleRate).round();
}

/// Real offline PCM WAV decoder + adaptive VAD/silence analyzer + waveform peak extractor.
/// Works identically alongside native Silero VAD ONNX (`sherpa_onnx`) output and in pure Dart tests.
class VadSilenceEngine {
  const VadSilenceEngine();

  /// Decodes a standard 16-bit PCM WAV (mono or multi-channel downmixed to mono).
  DecodedWav decodeWav(Uint8List bytes) {
    if (bytes.length < 44) {
      return DecodedWav(sampleRate: 16000, samples: Float32List(0));
    }
    final bd = ByteData.sublistView(bytes);
    final riff = String.fromCharCodes(bytes.sublist(0, 4));
    final wave = String.fromCharCodes(bytes.sublist(8, 12));
    if (riff != 'RIFF' || wave != 'WAVE') {
      throw const FormatException('Not a valid RIFF/WAVE PCM file');
    }

    int channels = 1;
    int sampleRate = 16000;
    int bitsPerSample = 16;
    int dataOffset = -1;
    int dataSize = 0;

    int offset = 12;
    while (offset + 8 <= bytes.length) {
      final chunkId = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final chunkSize = bd.getUint32(offset + 4, Endian.little);
      final chunkStart = offset + 8;

      if (chunkId == 'fmt ' && chunkSize >= 16 && chunkStart + 16 <= bytes.length) {
        channels = bd.getUint16(chunkStart + 2, Endian.little).clamp(1, 8);
        sampleRate = bd.getUint32(chunkStart + 4, Endian.little);
        bitsPerSample = bd.getUint16(chunkStart + 14, Endian.little);
      } else if (chunkId == 'data') {
        dataOffset = chunkStart;
        dataSize = math.min(chunkSize, bytes.length - chunkStart);
        break;
      }
      offset = chunkStart + chunkSize + (chunkSize.isOdd ? 1 : 0);
    }

    if (dataOffset < 0 || dataSize <= 0 || bitsPerSample != 16) {
      return DecodedWav(sampleRate: sampleRate, samples: Float32List(0));
    }

    final bytesPerFrame = channels * 2;
    final frameCount = dataSize ~/ bytesPerFrame;
    final samples = Float32List(frameCount);

    for (var i = 0; i < frameCount; i++) {
      double sum = 0.0;
      final base = dataOffset + i * bytesPerFrame;
      for (var c = 0; c < channels; c++) {
        sum += bd.getInt16(base + c * 2, Endian.little) / 32768.0;
      }
      samples[i] = (sum / channels).clamp(-1.0, 1.0);
    }

    return DecodedWav(sampleRate: sampleRate, samples: samples);
  }

  /// Detects speech vs silence segments using RMS dBFS + zero-crossing rate (ZCR)
  /// with hangover padding (matching Silero VAD framing semantics).
  List<SpeechSegment> detectSpeechSegments(
    DecodedWav wav, {
    double thresholdDb = -34.0,
    int frameMs = 30,
    int minSilenceMs = 420,
    int minSpeechMs = 180,
    int speechPadMs = 100,
  }) {
    if (wav.samples.isEmpty || wav.sampleRate <= 0) return const [];

    final frameSamples = math.max(1, (wav.sampleRate * frameMs) ~/ 1000);
    final frameCount = wav.samples.length ~/ frameSamples;
    if (frameCount == 0) return const [];

    final rmsDbs = List<double>.filled(frameCount, -90.0);
    final zcrs = List<double>.filled(frameCount, 0.0);

    for (var f = 0; f < frameCount; f++) {
      final start = f * frameSamples;
      final end = start + frameSamples;
      double sumSq = 0.0;
      int crossings = 0;
      double prev = wav.samples[start];
      for (var i = start; i < end; i++) {
        final s = wav.samples[i];
        sumSq += s * s;
        if ((s >= 0 && prev < 0) || (s < 0 && prev >= 0)) {
          crossings++;
        }
        prev = s;
      }
      final rms = math.sqrt(sumSq / frameSamples);
      rmsDbs[f] = rms <= 1e-7 ? -90.0 : 20.0 * (math.log(rms) / math.ln10);
      zcrs[f] = crossings / frameSamples;
    }

    // Adaptive noise floor estimate (15th percentile of frame energy).
    final sortedDb = [...rmsDbs]..sort();
    final noiseFloorDb = sortedDb[(sortedDb.length * 0.15).floor()];
    final effectiveThresholdDb =
        math.max(thresholdDb, (noiseFloorDb + 10.0).clamp(-55.0, -18.0));

    final isSpeechFrame = List<bool>.generate(frameCount, (f) {
      final energyOk = rmsDbs[f] >= effectiveThresholdDb;
      // Speech ZCR is typically 0.01..0.38; pure DC hum or harsh hiss sits outside.
      final zcrOk = zcrs[f] >= 0.004 && zcrs[f] <= 0.45;
      return energyOk && zcrOk;
    });

    // Bridge short pauses shorter than minSilenceMs.
    final minSilenceFrames = math.max(1, (minSilenceMs / frameMs).ceil());
    int silenceRun = 0;
    for (var f = 0; f < frameCount; f++) {
      if (!isSpeechFrame[f]) {
        silenceRun++;
      } else {
        if (silenceRun > 0 && silenceRun < minSilenceFrames && f - silenceRun > 0) {
          for (var k = f - silenceRun; k < f; k++) {
            isSpeechFrame[k] = true;
          }
        }
        silenceRun = 0;
      }
    }

    // Convert frame runs into contiguous segments with speech padding.
    final segments = <SpeechSegment>[];
    int runStart = 0;
    bool runState = isSpeechFrame[0];

    void emitSegment(int startFrame, int endFrame, bool speech) {
      final startMs = startFrame * frameMs;
      final endMs = endFrame * frameMs;
      if (speech && endMs - startMs < minSpeechMs) {
        speech = false;
      }
      double sumDb = 0.0;
      for (var i = startFrame; i < endFrame; i++) {
        sumDb += rmsDbs[i];
      }
      final avgDb = sumDb / math.max(1, endFrame - startFrame);
      final conf = speech
          ? ((avgDb - effectiveThresholdDb + 8.0) / 22.0).clamp(0.55, 0.99)
          : (1.0 - ((avgDb - -65.0) / 40.0)).clamp(0.50, 0.98);
      final paddedStart =
          speech ? math.max(0, startMs - speechPadMs) : startMs;
      final paddedEnd =
          speech ? math.min(wav.durationMs, endMs + speechPadMs) : endMs;
      segments.add(
        SpeechSegment(
          startMs: paddedStart,
          endMs: math.max(paddedStart + frameMs, paddedEnd),
          isSpeech: speech,
          confidence: conf,
          avgRmsDb: avgDb,
        ),
      );
    }

    for (var f = 1; f < frameCount; f++) {
      if (isSpeechFrame[f] != runState) {
        emitSegment(runStart, f, runState);
        runStart = f;
        runState = isSpeechFrame[f];
      }
    }
    emitSegment(runStart, frameCount, runState);

    return _mergeAdjacentSameState(segments);
  }

  List<SpeechSegment> _mergeAdjacentSameState(List<SpeechSegment> input) {
    if (input.isEmpty) return input;
    final out = <SpeechSegment>[input.first];
    for (var i = 1; i < input.length; i++) {
      final prev = out.last;
      final cur = input[i];
      if (prev.isSpeech == cur.isSpeech && cur.startMs <= prev.endMs + 40) {
        out[out.length - 1] = SpeechSegment(
          startMs: prev.startMs,
          endMs: math.max(prev.endMs, cur.endMs),
          isSpeech: prev.isSpeech,
          confidence: (prev.confidence + cur.confidence) / 2.0,
          avgRmsDb: (prev.avgRmsDb + cur.avgRmsDb) / 2.0,
        );
      } else {
        out.add(cur);
      }
    }
    return out;
  }

  /// Extracts normalized waveform peak bars (0..1) for timeline rendering.
  List<double> extractWaveformPeaks(DecodedWav wav, {int bars = 120}) {
    if (wav.samples.isEmpty || bars <= 0) return List.filled(0, 0.0);
    final chunk = math.max(1, wav.samples.length ~/ bars);
    final peaks = <double>[];
    double maxPeak = 1e-6;
    for (var b = 0; b < bars; b++) {
      final start = b * chunk;
      if (start >= wav.samples.length) break;
      final end = math.min(wav.samples.length, start + chunk);
      double peak = 0.0;
      for (var i = start; i < end; i++) {
        final a = wav.samples[i].abs();
        if (a > peak) peak = a;
      }
      peaks.add(peak);
      if (peak > maxPeak) maxPeak = peak;
    }
    return peaks.map((p) => (p / maxPeak).clamp(0.05, 1.0)).toList();
  }

  /// Classifies whether an audio track contains dialogue, continuous background music bed,
  /// and/or transient SFX peaks based on speech ratio and non-speech floor energy.
  AudioStemProfile classifyAudioStems(
    DecodedWav wav,
    List<SpeechSegment> segments,
  ) {
    final totalMs = math.max(1, wav.durationMs);
    final speechMs = segments
        .where((s) => s.isSpeech)
        .fold<int>(0, (acc, s) => acc + s.durationMs);
    final speechRatio = speechMs / totalMs;

    final nonSpeech = segments.where((s) => !s.isSpeech).toList();
    final nonSpeechAvgDb = nonSpeech.isEmpty
        ? -60.0
        : nonSpeech.fold<double>(0.0, (a, s) => a + s.avgRmsDb) / nonSpeech.length;

    // Detect sharp transient spikes indicating claps/whooshes/SFX.
    int sfxSpikes = 0;
    final hop = math.max(1, wav.sampleRate ~/ 50); // 20ms
    double prevRms = 0.0;
    for (var i = 0; i + hop <= wav.samples.length; i += hop) {
      double sq = 0;
      for (var j = i; j < i + hop; j++) {
        sq += wav.samples[j] * wav.samples[j];
      }
      final rms = math.sqrt(sq / hop);
      if (rms > 0.35 && rms > prevRms * 2.8) sfxSpikes++;
      prevRms = rms;
    }

    return AudioStemProfile(
      hasDialogue: speechRatio >= 0.08,
      hasBackgroundMusic: nonSpeechAvgDb > -38.0 || (speechRatio < 0.15 && wav.samples.isNotEmpty),
      hasSfx: sfxSpikes >= 2,
      speechRatio: speechRatio.clamp(0.0, 1.0),
      noiseFloorDb: nonSpeechAvgDb,
    );
  }
}

class AudioStemProfile {
  const AudioStemProfile({
    required this.hasDialogue,
    required this.hasBackgroundMusic,
    required this.hasSfx,
    required this.speechRatio,
    required this.noiseFloorDb,
  });

  final bool hasDialogue;
  final bool hasBackgroundMusic;
  final bool hasSfx;
  final double speechRatio;
  final double noiseFloorDb;
}
