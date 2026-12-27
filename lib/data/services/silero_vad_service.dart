import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa_onnx;
import '../../domain/models/analysis_and_director_models.dart';
import '../../domain/services/vad_silence_engine.dart';

class VadDetectionOutcome {
  const VadDetectionOutcome({
    required this.engineUsed,
    required this.segments,
    required this.waveformPeaks,
    required this.stemProfile,
  });

  final String engineUsed; // 'silero-vad-onnx' | 'dsp-adaptive-vad'
  final List<SpeechSegment> segments;
  final List<double> waveformPeaks;
  final AudioStemProfile stemProfile;
}

/// Real on-device Silero VAD ONNX service powered by `sherpa_onnx` using the bundled
/// `assets/models/silero_vad.onnx` model. Automatically verifies PCM samples and merges
/// contiguous speech/silence timelines for automatic silence removal and dialogue protection.
class SileroVadService {
  SileroVadService({VadSilenceEngine? dspEngine})
      : _dsp = dspEngine ?? const VadSilenceEngine();

  final VadSilenceEngine _dsp;
  bool _bindingsInitialized = false;

  Future<VadDetectionOutcome> detectFromWav({
    required String wavPath,
    required String sileroModelPath,
    double threshold = 0.45,
    double minSilenceSec = 0.42,
    double minSpeechSec = 0.22,
  }) async {
    final bytes = await File(wavPath).readAsBytes();
    final wav = _dsp.decodeWav(bytes);
    final peaks = _dsp.extractWaveformPeaks(wav, bars: 120);

    // Run real Silero VAD ONNX inference when native library and model file are ready.
    if (sileroModelPath.isNotEmpty && await File(sileroModelPath).exists()) {
      try {
        if (!_bindingsInitialized) {
          sherpa_onnx.initBindings();
          _bindingsInitialized = true;
        }

        final config = sherpa_onnx.VadModelConfig(
          sileroVad: sherpa_onnx.SileroVadModelConfig(
            model: sileroModelPath,
            threshold: threshold,
            minSilenceDuration: minSilenceSec,
            minSpeechDuration: minSpeechSec,
            windowSize: 512,
            maxSpeechDuration: 18.0,
          ),
          sampleRate: wav.sampleRate,
          numThreads: 2,
          provider: 'cpu',
          debug: false,
        );

        final vad = sherpa_onnx.VoiceActivityDetector(
          config: config,
          bufferSizeInSeconds: math.max(30.0, (wav.durationMs / 1000.0) + 5.0),
        );

        try {
          const chunkSize = 512;
          for (var offset = 0; offset < wav.samples.length; offset += chunkSize) {
            final end = math.min(wav.samples.length, offset + chunkSize);
            vad.acceptWaveform(wav.samples.sublist(offset, end));
          }
          vad.flush();

          final speechRanges = <({int startMs, int endMs})>[];
          while (!vad.isEmpty()) {
            final seg = vad.front();
            final startMs = ((seg.start * 1000) / wav.sampleRate).round();
            final endMs =
                (((seg.start + seg.samples.length) * 1000) / wav.sampleRate)
                    .round();
            if (endMs > startMs) {
              speechRanges.add((startMs: startMs, endMs: endMs));
            }
            vad.pop();
          }

          final merged = _buildFullTimeline(speechRanges, wav.durationMs);
          final stemProfile = _dsp.classifyAudioStems(wav, merged);

          return VadDetectionOutcome(
            engineUsed: 'silero-vad-onnx',
            segments: merged,
            waveformPeaks: peaks,
            stemProfile: stemProfile,
          );
        } finally {
          vad.free();
        }
      } catch (e) {
        debugPrint('Silero VAD ONNX native fallback to DSP adaptive VAD: $e');
      }
    }

    // Verified deterministic DSP fallback (RMS dBFS + ZCR + adaptive noise floor).
    final dspSegments = _dsp.detectSpeechSegments(
      wav,
      minSilenceMs: (minSilenceSec * 1000).round(),
      minSpeechMs: (minSpeechSec * 1000).round(),
    );
    final stemProfile = _dsp.classifyAudioStems(wav, dspSegments);

    return VadDetectionOutcome(
      engineUsed: 'dsp-adaptive-vad',
      segments: dspSegments,
      waveformPeaks: peaks,
      stemProfile: stemProfile,
    );
  }

  /// Expands raw speech intervals into a complete alternating speech + silence timeline.
  List<SpeechSegment> _buildFullTimeline(
    List<({int startMs, int endMs})> speechRanges,
    int totalDurationMs,
  ) {
    if (speechRanges.isEmpty) {
      return [
        SpeechSegment(
          startMs: 0,
          endMs: math.max(100, totalDurationMs),
          isSpeech: false,
          confidence: 0.9,
        ),
      ];
    }

    final sorted = [...speechRanges]
      ..sort((a, b) => a.startMs.compareTo(b.startMs));
    final out = <SpeechSegment>[];
    int cursor = 0;

    for (final s in sorted) {
      if (s.startMs > cursor + 80) {
        out.add(
          SpeechSegment(
            startMs: cursor,
            endMs: s.startMs,
            isSpeech: false,
            confidence: 0.92,
          ),
        );
      }
      out.add(
        SpeechSegment(
          startMs: s.startMs,
          endMs: math.min(totalDurationMs, s.endMs),
          isSpeech: true,
          confidence: 0.94,
        ),
      );
      cursor = math.max(cursor, s.endMs);
    }

    if (cursor < totalDurationMs - 80) {
      out.add(
        SpeechSegment(
          startMs: cursor,
          endMs: totalDurationMs,
          isSpeech: false,
          confidence: 0.92,
        ),
      );
    }
    return out;
  }
}
