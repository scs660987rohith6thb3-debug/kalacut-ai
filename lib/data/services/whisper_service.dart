import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:whisper_ggml_plus/whisper_ggml_plus.dart';
import '../../domain/models/studio_models.dart';
import '../../domain/models/timeline_models.dart';
import '../../domain/services/telugu_intelligence.dart';
import 'ffmpeg_service.dart';

class _FfmpegWhisperConverter implements WhisperAudioConverter {
  _FfmpegWhisperConverter(this._ffmpeg);
  final FfmpegService _ffmpeg;

  @override
  Future<File?> convert(File input) async {
    final wavPath = await _ffmpeg.extractAnalysisWav(
      inputPath: input.path,
      assetId: 'whisper_${input.path.hashCode.abs()}',
    );
    if (wavPath == null) return null;
    return File(wavPath);
  }
}

class TranscriptionResult {
  const TranscriptionResult({
    required this.success,
    required this.cues,
    required this.engineLabel,
    this.errorMessage,
    this.elapsedMs = 0,
    this.limitationNote,
  });

  final bool success;
  final List<CaptionCue> cues;
  final String engineLabel;
  final String? errorMessage;
  final int elapsedMs;
  final String? limitationNote;
}

/// Real offline Whisper.cpp transcription & speech-to-English translation service.
/// Supports all languages covered by installed multilingual Whisper GGML models
/// (English, Telugu, Hindi, Tamil, Kannada, Malayalam, Bengali, Marathi, Gujarati,
/// Punjabi, Urdu, Japanese, Chinese, Korean, Arabic, French, Spanish, German, etc.).
class WhisperService {
  WhisperService({
    required FfmpegService ffmpeg,
    TeluguIntelligenceEngine? telugu,
  })  : _ffmpeg = ffmpeg,
        _telugu = telugu ?? const TeluguIntelligenceEngine() {
    WhisperController.registerAudioConverter(_FfmpegWhisperConverter(_ffmpeg));
  }

  final FfmpegService _ffmpeg;
  final TeluguIntelligenceEngine _telugu;

  /// Transcribes (or translates speech directly to English when [translateToEnglish] is true)
  /// completely offline using an installed Whisper.cpp GGML model.
  Future<TranscriptionResult> transcribeOffline({
    required String projectId,
    required String mediaAssetId,
    required String mediaOrWavPath,
    required String modelPath,
    required WhisperModel model,
    String language = 'auto',
    bool translateToEnglish = false,
    int threads = 4,
    String? sileroVadModelPath,
  }) async {
    if (!await File(modelPath).exists()) {
      return const TranscriptionResult(
        success: false,
        cues: [],
        engineLabel: 'On-device Speech Engine',
        errorMessage:
            'On-device speech engine assets are unavailable. Restart the app to re-initialize bundled assets.',
      );
    }

    final start = DateTime.now();
    try {
      String wavPath = mediaOrWavPath;
      if (!mediaOrWavPath.toLowerCase().endsWith('.wav')) {
        final extracted = await _ffmpeg.extractAnalysisWav(
          inputPath: mediaOrWavPath,
          assetId: mediaAssetId,
        );
        if (extracted == null) {
          return const TranscriptionResult(
            success: false,
            cues: [],
            engineLabel: 'On-device Speech Engine',
            errorMessage: 'Failed to prepare audio stream for transcription.',
          );
        }
        wavPath = extracted;
      }

      final whisper = Whisper(model: model);
      final response = await whisper.transcribe(
        transcribeRequest: TranscribeRequest(
          audio: wavPath,
          language: language,
          isTranslate: translateToEnglish,
          isNoTimestamps: false,
          splitOnWord: true,
          threads: threads.clamp(1, 8),
          vadMode: sileroVadModelPath != null
              ? WhisperVadMode.enabled
              : WhisperVadMode.auto,
          vadModelPath: sileroVadModelPath,
        ),
        modelPath: modelPath,
      );

      final cues = <CaptionCue>[];
      final segments = response.segments ?? const [];
      String? limitation;

      for (final seg in segments) {
        final text = seg.text.trim();
        if (text.isEmpty) continue;
        final insight = _telugu.analyzeDialogueLine(text);
        limitation ??= insight.romanizationLimitation;
        final sMs = seg.fromTs.inMilliseconds;
        final eMs = seg.toTs.inMilliseconds > sMs ? seg.toTs.inMilliseconds : sMs + 1500;
        final words = CaptionWord.distributeFromSegment(
          text: text,
          startMs: sMs,
          endMs: eMs,
        );
        cues.add(
          CaptionCue(
            id: const Uuid().v4(),
            projectId: projectId,
            mediaAssetId: mediaAssetId,
            startMs: sMs,
            endMs: eMs,
            text: text,
            romanTeluguText: translateToEnglish ? '' : insight.romanTelugu,
            englishTranslation: translateToEnglish ? text : '',
            languageCode: translateToEnglish ? 'en' : language,
            importanceScore: insight.importanceScore,
            emotion: insight.emotion,
            isHookCandidate: insight.isHookCandidate,
            wordsJson: jsonEncode(words.map((w) => w.toMap()).toList()),
          ),
        );
      }

      if (cues.isEmpty && response.text.trim().isNotEmpty) {
        final raw = response.text.trim();
        final insight = _telugu.analyzeDialogueLine(raw);
        limitation ??= insight.romanizationLimitation;
        final words = CaptionWord.distributeFromSegment(
          text: raw,
          startMs: 0,
          endMs: 4000,
        );
        cues.add(
          CaptionCue(
            id: const Uuid().v4(),
            projectId: projectId,
            mediaAssetId: mediaAssetId,
            startMs: 0,
            endMs: 4000,
            text: raw,
            romanTeluguText: translateToEnglish ? '' : insight.romanTelugu,
            englishTranslation: translateToEnglish ? raw : '',
            languageCode: translateToEnglish ? 'en' : language,
            importanceScore: insight.importanceScore,
            emotion: insight.emotion,
            isHookCandidate: insight.isHookCandidate,
            wordsJson: jsonEncode(words.map((w) => w.toMap()).toList()),
          ),
        );
      }

      return TranscriptionResult(
        success: true,
        cues: cues,
        engineLabel: 'whisper.cpp (${model.modelName})',
        elapsedMs: DateTime.now().difference(start).inMilliseconds,
        limitationNote: limitation,
      );
    } catch (e) {
      debugPrint('Whisper offline transcription error: $e');
      return TranscriptionResult(
        success: false,
        cues: [],
        engineLabel: 'whisper.cpp (${model.modelName})',
        errorMessage: 'Offline transcription failed: $e',
        elapsedMs: DateTime.now().difference(start).inMilliseconds,
      );
    }
  }
}
