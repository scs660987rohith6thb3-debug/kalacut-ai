import 'dart:convert';
import 'editor_enums_and_specs.dart';

/// Speech / silence segment detected by Silero VAD + PCM DSP pipeline.
class SpeechSegment {
  const SpeechSegment({
    required this.startMs,
    required this.endMs,
    required this.isSpeech,
    required this.confidence,
    this.avgRmsDb = -40.0,
  });

  final int startMs;
  final int endMs;
  final bool isSpeech;
  final double confidence; // 0..1
  final double avgRmsDb;

  int get durationMs => (endMs - startMs).clamp(0, 86400000);

  Map<String, dynamic> toMap() => {
        'start_ms': startMs,
        'end_ms': endMs,
        'is_speech': isSpeech ? 1 : 0,
        'confidence': confidence,
        'avg_rms_db': avgRmsDb,
      };

  factory SpeechSegment.fromMap(Map<String, dynamic> map) => SpeechSegment(
        startMs: map['start_ms'] as int? ?? 0,
        endMs: map['end_ms'] as int? ?? 0,
        isSpeech: (map['is_speech'] as int? ?? 0) == 1,
        confidence: (map['confidence'] as num?)?.toDouble() ?? 0.5,
        avgRmsDb: (map['avg_rms_db'] as num?)?.toDouble() ?? -40.0,
      );
}

/// Detected scene/shot with motion, brightness, emotion, and action scoring.
class SceneSegment {
  const SceneSegment({
    required this.index,
    required this.startMs,
    required this.endMs,
    this.changeScore = 0.0,
    this.motionEnergy = 0.4,
    this.emotion = 'neutral',
    this.emotionScore = 0.5,
    this.actionLabel = 'dialogue',
    this.hasFace = false,
    this.faceCenterX = 0.5,
    this.faceCenterY = 0.42,
    this.smileProbability = 0.0,
    this.speechDensity = 0.5,
  });

  final int index;
  final int startMs;
  final int endMs;
  final double changeScore;
  final double motionEnergy;
  final String emotion; // excited, happy, dramatic, focused, calm, neutral
  final double emotionScore;
  final String actionLabel; // hook_moment, key_dialogue, reaction, b_roll, action_peak
  final bool hasFace;
  final double faceCenterX;
  final double faceCenterY;
  final double smileProbability;
  final double speechDensity;

  int get durationMs => (endMs - startMs).clamp(0, 86400000);

  /// Composite visual+emotional salience score used by AI Director & Two-Hook Engine.
  double get salienceScore =>
      (motionEnergy * 0.30 +
              emotionScore * 0.30 +
              speechDensity * 0.25 +
              (hasFace ? 0.15 : 0.0))
          .clamp(0.0, 1.0);

  Map<String, dynamic> toMap() => {
        'index': index,
        'start_ms': startMs,
        'end_ms': endMs,
        'change_score': changeScore,
        'motion_energy': motionEnergy,
        'emotion': emotion,
        'emotion_score': emotionScore,
        'action_label': actionLabel,
        'has_face': hasFace ? 1 : 0,
        'face_center_x': faceCenterX,
        'face_center_y': faceCenterY,
        'smile_probability': smileProbability,
        'speech_density': speechDensity,
      };

  factory SceneSegment.fromMap(Map<String, dynamic> map) => SceneSegment(
        index: map['index'] as int? ?? 0,
        startMs: map['start_ms'] as int? ?? 0,
        endMs: map['end_ms'] as int? ?? 0,
        changeScore: (map['change_score'] as num?)?.toDouble() ?? 0.0,
        motionEnergy: (map['motion_energy'] as num?)?.toDouble() ?? 0.4,
        emotion: map['emotion'] as String? ?? 'neutral',
        emotionScore: (map['emotion_score'] as num?)?.toDouble() ?? 0.5,
        actionLabel: map['action_label'] as String? ?? 'dialogue',
        hasFace: (map['has_face'] as int? ?? 0) == 1,
        faceCenterX: (map['face_center_x'] as num?)?.toDouble() ?? 0.5,
        faceCenterY: (map['face_center_y'] as num?)?.toDouble() ?? 0.42,
        smileProbability: (map['smile_probability'] as num?)?.toDouble() ?? 0.0,
        speechDensity: (map['speech_density'] as num?)?.toDouble() ?? 0.5,
      );
}

class BeatMarker {
  const BeatMarker({
    required this.timeMs,
    required this.strength,
    this.isDownbeat = false,
  });

  final int timeMs;
  final double strength; // 0..1
  final bool isDownbeat;

  Map<String, dynamic> toMap() => {
        'time_ms': timeMs,
        'strength': strength,
        'is_downbeat': isDownbeat ? 1 : 0,
      };

  factory BeatMarker.fromMap(Map<String, dynamic> map) => BeatMarker(
        timeMs: map['time_ms'] as int? ?? 0,
        strength: (map['strength'] as num?)?.toDouble() ?? 0.5,
        isDownbeat: (map['is_downbeat'] as int? ?? 0) == 1,
      );
}

/// Complete offline AI analysis snapshot of an imported video asset.
class MediaAnalysisReport {
  const MediaAnalysisReport({
    required this.mediaAssetId,
    required this.analyzedAtMs,
    required this.vadEngine,
    required this.speechSegments,
    required this.scenes,
    required this.beatMarkers,
    required this.estimatedBpm,
    required this.waveformPeaks,
    this.dominantEmotion = 'neutral',
    this.hasDialogue = false,
    this.hasBackgroundMusic = false,
    this.hasSfx = false,
    this.detectedLanguage = 'te',
    this.reframeKeyframes = const [],
    this.avgCutDurationMs = 2400,
    this.avgBrightness = 0.5,
    this.suggestedLut = 'vibrant_andhra.cube',
  });

  final String mediaAssetId;
  final int analyzedAtMs;
  final String vadEngine;
  final List<SpeechSegment> speechSegments;
  final List<SceneSegment> scenes;
  final List<BeatMarker> beatMarkers;
  final double estimatedBpm;
  final List<double> waveformPeaks;
  final String dominantEmotion;
  final bool hasDialogue;
  final bool hasBackgroundMusic;
  final bool hasSfx;
  final String detectedLanguage;
  final List<ReframeKeyframe> reframeKeyframes;
  final int avgCutDurationMs;
  final double avgBrightness;
  final String suggestedLut;

  List<SpeechSegment> get silenceSegments =>
      speechSegments.where((s) => !s.isSpeech).toList();

  Map<String, dynamic> toMap() => {
        'media_asset_id': mediaAssetId,
        'analyzed_at_ms': analyzedAtMs,
        'vad_engine': vadEngine,
        'report_json': jsonEncode({
          'speech_segments': speechSegments.map((e) => e.toMap()).toList(),
          'scenes': scenes.map((e) => e.toMap()).toList(),
          'beat_markers': beatMarkers.map((e) => e.toMap()).toList(),
          'estimated_bpm': estimatedBpm,
          'waveform_peaks': waveformPeaks,
          'dominant_emotion': dominantEmotion,
          'has_dialogue': hasDialogue,
          'has_background_music': hasBackgroundMusic,
          'has_sfx': hasSfx,
          'detected_language': detectedLanguage,
          'reframe_keyframes': reframeKeyframes.map((e) => e.toMap()).toList(),
          'avg_cut_duration_ms': avgCutDurationMs,
          'avg_brightness': avgBrightness,
          'suggested_lut': suggestedLut,
        }),
      };

  factory MediaAnalysisReport.fromMap(Map<String, dynamic> map) {
    final json =
        jsonDecode(map['report_json'] as String? ?? '{}') as Map<String, dynamic>;
    return MediaAnalysisReport(
      mediaAssetId: map['media_asset_id'] as String,
      analyzedAtMs: map['analyzed_at_ms'] as int? ?? 0,
      vadEngine: map['vad_engine'] as String? ?? 'silero-vad-onnx',
      speechSegments: (json['speech_segments'] as List<dynamic>? ?? [])
          .map((e) => SpeechSegment.fromMap(e as Map<String, dynamic>))
          .toList(),
      scenes: (json['scenes'] as List<dynamic>? ?? [])
          .map((e) => SceneSegment.fromMap(e as Map<String, dynamic>))
          .toList(),
      beatMarkers: (json['beat_markers'] as List<dynamic>? ?? [])
          .map((e) => BeatMarker.fromMap(e as Map<String, dynamic>))
          .toList(),
      estimatedBpm: (json['estimated_bpm'] as num?)?.toDouble() ?? 110.0,
      waveformPeaks: (json['waveform_peaks'] as List<dynamic>? ?? [])
          .map((e) => (e as num).toDouble())
          .toList(),
      dominantEmotion: json['dominant_emotion'] as String? ?? 'neutral',
      hasDialogue: json['has_dialogue'] as bool? ?? false,
      hasBackgroundMusic: json['has_background_music'] as bool? ?? false,
      hasSfx: json['has_sfx'] as bool? ?? false,
      detectedLanguage: json['detected_language'] as String? ?? 'te',
      reframeKeyframes: (json['reframe_keyframes'] as List<dynamic>? ?? [])
          .map((e) => ReframeKeyframe.fromMap(e as Map<String, dynamic>))
          .toList(),
      avgCutDurationMs: json['avg_cut_duration_ms'] as int? ?? 2400,
      avgBrightness: (json['avg_brightness'] as num?)?.toDouble() ?? 0.5,
      suggestedLut: json['suggested_lut'] as String? ?? 'vibrant_andhra.cube',
    );
  }
}

/// Offline AI edit plan produced by the AI Director.
class AiDirectorPlan {
  const AiDirectorPlan({
    required this.id,
    required this.projectId,
    required this.conceptSummary,
    required this.pacingStyle,
    required this.targetCutDurationMs,
    required this.recommendedGrade,
    required this.hook1,
    required this.hook2,
    required this.rationaleNotes,
    required this.audioPolicySummary,
    required this.clarificationQuestions,
    required this.suggestedClips,
    required this.beatMarkers,
    required this.createdAtMs,
    this.referenceApplied = false,
  });

  final String id;
  final String projectId;
  final String conceptSummary;
  final String pacingStyle; // fast_viral, rhythmic_story, documentary, cinematic
  final int targetCutDurationMs;
  final ColorGradeSpec recommendedGrade;
  final HookSpec hook1;
  final HookSpec hook2;
  final List<String> rationaleNotes;
  final List<String> audioPolicySummary;
  final List<AudioClarificationQuestion> clarificationQuestions;
  final List<PlannedClipEdit> suggestedClips;
  final List<BeatMarker> beatMarkers;
  final int createdAtMs;
  final bool referenceApplied;

  bool get needsAudioClarification => clarificationQuestions.isNotEmpty;
}

class PlannedClipEdit {
  const PlannedClipEdit({
    required this.mediaAssetId,
    required this.label,
    required this.sourceStartMs,
    required this.sourceEndMs,
    required this.transitionIn,
    required this.colorGrade,
    required this.emotionTag,
    required this.reason,
    this.hookTag,
    this.reframeKeyframes = const [],
    this.speed = 1.0,
  });

  final String mediaAssetId;
  final String label;
  final int sourceStartMs;
  final int sourceEndMs;
  final TransitionSpec transitionIn;
  final ColorGradeSpec colorGrade;
  final String emotionTag;
  final String reason;
  final String? hookTag;
  final List<ReframeKeyframe> reframeKeyframes;
  final double speed;
}

class ExportJobRecord {
  const ExportJobRecord({
    required this.id,
    required this.projectId,
    required this.outputPath,
    required this.width,
    required this.height,
    required this.fps,
    required this.status, // queued, running, succeeded, failed, cancelled
    required this.progress,
    required this.audioAuditSummary,
    required this.createdAtMs,
    this.errorMessage,
    this.durationMs = 0,
    this.fileSizeBytes = 0,
    this.hwAccelerated = false,
  });

  final String id;
  final String projectId;
  final String outputPath;
  final int width;
  final int height;
  final int fps;
  final String status;
  final double progress;
  final String audioAuditSummary;
  final int createdAtMs;
  final String? errorMessage;
  final int durationMs;
  final int fileSizeBytes;
  final bool hwAccelerated;

  Map<String, dynamic> toMap() => {
        'id': id,
        'project_id': projectId,
        'output_path': outputPath,
        'width': width,
        'height': height,
        'fps': fps,
        'status': status,
        'progress': progress,
        'audio_audit_summary': audioAuditSummary,
        'created_at_ms': createdAtMs,
        'error_message': errorMessage,
        'duration_ms': durationMs,
        'file_size_bytes': fileSizeBytes,
        'hw_accelerated': hwAccelerated ? 1 : 0,
      };

  factory ExportJobRecord.fromMap(Map<String, dynamic> map) => ExportJobRecord(
        id: map['id'] as String,
        projectId: map['project_id'] as String,
        outputPath: map['output_path'] as String,
        width: map['width'] as int? ?? 1080,
        height: map['height'] as int? ?? 1920,
        fps: map['fps'] as int? ?? 30,
        status: map['status'] as String? ?? 'queued',
        progress: (map['progress'] as num?)?.toDouble() ?? 0.0,
        audioAuditSummary: map['audio_audit_summary'] as String? ?? '',
        createdAtMs: map['created_at_ms'] as int? ?? 0,
        errorMessage: map['error_message'] as String?,
        durationMs: map['duration_ms'] as int? ?? 0,
        fileSizeBytes: map['file_size_bytes'] as int? ?? 0,
        hwAccelerated: (map['hw_accelerated'] as int? ?? 0) == 1,
      );
}

/// Offline model registry entry for Silero VAD & Whisper.cpp GGML models.
class OfflineModelInfo {
  const OfflineModelInfo({
    required this.id,
    required this.name,
    required this.engine, // silero_vad | whisper_ggml
    required this.fileName,
    required this.sizeLabel,
    required this.teluguQuality,
    required this.downloadUrl,
    this.isBundled = false,
    this.isInstalled = false,
    this.localPath,
    this.sha256,
    this.description = '',
  });

  final String id;
  final String name;
  final String engine;
  final String fileName;
  final String sizeLabel;
  final String teluguQuality;
  final String downloadUrl;
  final bool isBundled;
  final bool isInstalled;
  final String? localPath;
  final String? sha256;
  final String description;

  OfflineModelInfo copyWith({
    bool? isInstalled,
    String? localPath,
  }) =>
      OfflineModelInfo(
        id: id,
        name: name,
        engine: engine,
        fileName: fileName,
        sizeLabel: sizeLabel,
        teluguQuality: teluguQuality,
        downloadUrl: downloadUrl,
        isBundled: isBundled,
        isInstalled: isInstalled ?? this.isInstalled,
        localPath: localPath ?? this.localPath,
        sha256: sha256,
        description: description,
      );
}
