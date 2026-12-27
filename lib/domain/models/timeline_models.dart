import 'dart:convert';
import '../../core/constants/app_constants.dart';
import 'editor_enums_and_specs.dart';

enum MediaKind {
  video,
  audio,
  image,
  referenceVideo;

  static MediaKind fromId(String id) =>
      MediaKind.values.firstWhere((e) => e.name == id, orElse: () => MediaKind.video);
}

class MediaAsset {
  const MediaAsset({
    required this.id,
    required this.projectId,
    required this.filePath,
    required this.displayName,
    required this.kind,
    required this.durationMs,
    this.width = 1920,
    this.height = 1080,
    this.fps = 30.0,
    this.hasAudio = true,
    this.audioSampleRate = 48000,
    this.audioChannels = 2,
    this.fileSizeBytes = 0,
    this.thumbnailPath,
    this.extractedWavPath,
    this.codecName = 'h264',
    required this.importedAtMs,
  });

  final String id;
  final String projectId;
  final String filePath;
  final String displayName;
  final MediaKind kind;
  final int durationMs;
  final int width;
  final int height;
  final double fps;
  final bool hasAudio;
  final int audioSampleRate;
  final int audioChannels;
  final int fileSizeBytes;
  final String? thumbnailPath;
  final String? extractedWavPath;
  final String codecName;
  final int importedAtMs;

  double get aspectRatio => height == 0 ? 16 / 9 : width / height;

  MediaAsset copyWith({
    String? displayName,
    int? durationMs,
    int? width,
    int? height,
    double? fps,
    bool? hasAudio,
    String? thumbnailPath,
    String? extractedWavPath,
  }) =>
      MediaAsset(
        id: id,
        projectId: projectId,
        filePath: filePath,
        displayName: displayName ?? this.displayName,
        kind: kind,
        durationMs: durationMs ?? this.durationMs,
        width: width ?? this.width,
        height: height ?? this.height,
        fps: fps ?? this.fps,
        hasAudio: hasAudio ?? this.hasAudio,
        audioSampleRate: audioSampleRate,
        audioChannels: audioChannels,
        fileSizeBytes: fileSizeBytes,
        thumbnailPath: thumbnailPath ?? this.thumbnailPath,
        extractedWavPath: extractedWavPath ?? this.extractedWavPath,
        codecName: codecName,
        importedAtMs: importedAtMs,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'project_id': projectId,
        'file_path': filePath,
        'display_name': displayName,
        'kind': kind.name,
        'duration_ms': durationMs,
        'width': width,
        'height': height,
        'fps': fps,
        'has_audio': hasAudio ? 1 : 0,
        'audio_sample_rate': audioSampleRate,
        'audio_channels': audioChannels,
        'file_size_bytes': fileSizeBytes,
        'thumbnail_path': thumbnailPath,
        'extracted_wav_path': extractedWavPath,
        'codec_name': codecName,
        'imported_at_ms': importedAtMs,
      };

  factory MediaAsset.fromMap(Map<String, dynamic> map) => MediaAsset(
        id: map['id'] as String,
        projectId: map['project_id'] as String,
        filePath: map['file_path'] as String,
        displayName: map['display_name'] as String,
        kind: MediaKind.fromId(map['kind'] as String? ?? 'video'),
        durationMs: map['duration_ms'] as int? ?? 0,
        width: map['width'] as int? ?? 1920,
        height: map['height'] as int? ?? 1080,
        fps: (map['fps'] as num?)?.toDouble() ?? 30.0,
        hasAudio: (map['has_audio'] as int? ?? 1) == 1,
        audioSampleRate: map['audio_sample_rate'] as int? ?? 48000,
        audioChannels: map['audio_channels'] as int? ?? 2,
        fileSizeBytes: map['file_size_bytes'] as int? ?? 0,
        thumbnailPath: map['thumbnail_path'] as String?,
        extractedWavPath: map['extracted_wav_path'] as String?,
        codecName: map['codec_name'] as String? ?? 'h264',
        importedAtMs: map['imported_at_ms'] as int? ?? 0,
      );
}

class TimelineTrack {
  const TimelineTrack({
    required this.id,
    required this.projectId,
    required this.type,
    required this.label,
    required this.orderIndex,
    this.isMuted = false,
    this.isSolo = false,
    this.isLocked = false,
    this.volume = 1.0,
  });

  final String id;
  final String projectId;
  final TrackType type;
  final String label;
  final int orderIndex;
  final bool isMuted;
  final bool isSolo;
  final bool isLocked;
  final double volume;

  TimelineTrack copyWith({
    String? label,
    int? orderIndex,
    bool? isMuted,
    bool? isSolo,
    bool? isLocked,
    double? volume,
  }) =>
      TimelineTrack(
        id: id,
        projectId: projectId,
        type: type,
        label: label ?? this.label,
        orderIndex: orderIndex ?? this.orderIndex,
        isMuted: isMuted ?? this.isMuted,
        isSolo: isSolo ?? this.isSolo,
        isLocked: isLocked ?? this.isLocked,
        volume: volume ?? this.volume,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'project_id': projectId,
        'type': type.id,
        'label': label,
        'order_index': orderIndex,
        'is_muted': isMuted ? 1 : 0,
        'is_solo': isSolo ? 1 : 0,
        'is_locked': isLocked ? 1 : 0,
        'volume': volume,
      };

  factory TimelineTrack.fromMap(Map<String, dynamic> map) => TimelineTrack(
        id: map['id'] as String,
        projectId: map['project_id'] as String,
        type: TrackType.fromId(map['type'] as String? ?? 'video'),
        label: map['label'] as String? ?? 'Track',
        orderIndex: map['order_index'] as int? ?? 0,
        isMuted: (map['is_muted'] as int? ?? 0) == 1,
        isSolo: (map['is_solo'] as int? ?? 0) == 1,
        isLocked: (map['is_locked'] as int? ?? 0) == 1,
        volume: (map['volume'] as num?)?.toDouble() ?? 1.0,
      );
}

class TimelineClip {
  const TimelineClip({
    required this.id,
    required this.projectId,
    required this.trackId,
    required this.mediaAssetId,
    required this.label,
    required this.timelineStartMs,
    required this.sourceStartMs,
    required this.sourceEndMs,
    this.speed = 1.0,
    this.volume = 1.0,
    this.isMuted = false,
    this.isDialogueProtected = true,
    this.fadeInMs = 0,
    this.fadeOutMs = 0,
    this.noiseReduction = 0.0,
    this.transitionIn = const TransitionSpec(),
    this.colorGrade = const ColorGradeSpec(),
    this.reframeKeyframes = const [],
    this.effects = const [],
    this.hookTag,
    this.emotionTag,
    this.waveformPeaks = const [],
  });

  final String id;
  final String projectId;
  final String trackId;
  final String mediaAssetId;
  final String label;
  final int timelineStartMs;
  final int sourceStartMs;
  final int sourceEndMs;
  final double speed;
  final double volume;
  final bool isMuted;
  final bool isDialogueProtected;
  final int fadeInMs;
  final int fadeOutMs;
  final double noiseReduction; // 0.0 .. 1.0 (FFmpeg afftdn)
  final TransitionSpec transitionIn;
  final ColorGradeSpec colorGrade;
  final List<ReframeKeyframe> reframeKeyframes;
  final List<String> effects;
  final String? hookTag; // 'hook1' | 'hook2' | null
  final String? emotionTag;
  final List<double> waveformPeaks;

  int get sourceDurationMs => (sourceEndMs - sourceStartMs).clamp(0, 86400000);
  int get timelineDurationMs =>
      speed <= 0 ? sourceDurationMs : (sourceDurationMs / speed).round();
  int get timelineEndMs => timelineStartMs + timelineDurationMs;

  TimelineClip copyWith({
    String? trackId,
    String? label,
    int? timelineStartMs,
    int? sourceStartMs,
    int? sourceEndMs,
    double? speed,
    double? volume,
    bool? isMuted,
    bool? isDialogueProtected,
    int? fadeInMs,
    int? fadeOutMs,
    double? noiseReduction,
    TransitionSpec? transitionIn,
    ColorGradeSpec? colorGrade,
    List<ReframeKeyframe>? reframeKeyframes,
    List<String>? effects,
    String? hookTag,
    bool clearHookTag = false,
    String? emotionTag,
    List<double>? waveformPeaks,
  }) =>
      TimelineClip(
        id: id,
        projectId: projectId,
        trackId: trackId ?? this.trackId,
        mediaAssetId: mediaAssetId,
        label: label ?? this.label,
        timelineStartMs: timelineStartMs ?? this.timelineStartMs,
        sourceStartMs: sourceStartMs ?? this.sourceStartMs,
        sourceEndMs: sourceEndMs ?? this.sourceEndMs,
        speed: speed ?? this.speed,
        volume: volume ?? this.volume,
        isMuted: isMuted ?? this.isMuted,
        isDialogueProtected: isDialogueProtected ?? this.isDialogueProtected,
        fadeInMs: fadeInMs ?? this.fadeInMs,
        fadeOutMs: fadeOutMs ?? this.fadeOutMs,
        noiseReduction: noiseReduction ?? this.noiseReduction,
        transitionIn: transitionIn ?? this.transitionIn,
        colorGrade: colorGrade ?? this.colorGrade,
        reframeKeyframes: reframeKeyframes ?? this.reframeKeyframes,
        effects: effects ?? this.effects,
        hookTag: clearHookTag ? null : (hookTag ?? this.hookTag),
        emotionTag: emotionTag ?? this.emotionTag,
        waveformPeaks: waveformPeaks ?? this.waveformPeaks,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'project_id': projectId,
        'track_id': trackId,
        'media_asset_id': mediaAssetId,
        'label': label,
        'timeline_start_ms': timelineStartMs,
        'source_start_ms': sourceStartMs,
        'source_end_ms': sourceEndMs,
        'speed': speed,
        'volume': volume,
        'is_muted': isMuted ? 1 : 0,
        'is_dialogue_protected': isDialogueProtected ? 1 : 0,
        'fade_in_ms': fadeInMs,
        'fade_out_ms': fadeOutMs,
        'noise_reduction': noiseReduction,
        'transition_json': jsonEncode(transitionIn.toMap()),
        'color_grade_json': jsonEncode(colorGrade.toMap()),
        'reframe_json':
            jsonEncode(reframeKeyframes.map((e) => e.toMap()).toList()),
        'effects_json': jsonEncode(effects),
        'hook_tag': hookTag,
        'emotion_tag': emotionTag,
        'waveform_json': jsonEncode(waveformPeaks),
      };

  factory TimelineClip.fromMap(Map<String, dynamic> map) {
    final reframeRaw =
        jsonDecode(map['reframe_json'] as String? ?? '[]') as List<dynamic>;
    final effectsRaw =
        jsonDecode(map['effects_json'] as String? ?? '[]') as List<dynamic>;
    final peaksRaw =
        jsonDecode(map['waveform_json'] as String? ?? '[]') as List<dynamic>;
    return TimelineClip(
      id: map['id'] as String,
      projectId: map['project_id'] as String,
      trackId: map['track_id'] as String,
      mediaAssetId: map['media_asset_id'] as String,
      label: map['label'] as String? ?? 'Clip',
      timelineStartMs: map['timeline_start_ms'] as int? ?? 0,
      sourceStartMs: map['source_start_ms'] as int? ?? 0,
      sourceEndMs: map['source_end_ms'] as int? ?? 0,
      speed: (map['speed'] as num?)?.toDouble() ?? 1.0,
      volume: (map['volume'] as num?)?.toDouble() ?? 1.0,
      isMuted: (map['is_muted'] as int? ?? 0) == 1,
      isDialogueProtected: (map['is_dialogue_protected'] as int? ?? 1) == 1,
      fadeInMs: map['fade_in_ms'] as int? ?? 0,
      fadeOutMs: map['fade_out_ms'] as int? ?? 0,
      noiseReduction: (map['noise_reduction'] as num?)?.toDouble() ?? 0.0,
      transitionIn: TransitionSpec.fromMap(
        jsonDecode(map['transition_json'] as String? ?? '{}')
            as Map<String, dynamic>,
      ),
      colorGrade: ColorGradeSpec.fromMap(
        jsonDecode(map['color_grade_json'] as String? ?? '{}')
            as Map<String, dynamic>,
      ),
      reframeKeyframes: reframeRaw
          .map((e) => ReframeKeyframe.fromMap(e as Map<String, dynamic>))
          .toList(),
      effects: effectsRaw.map((e) => e.toString()).toList(),
      hookTag: map['hook_tag'] as String?,
      emotionTag: map['emotion_tag'] as String?,
      waveformPeaks: peaksRaw.map((e) => (e as num).toDouble()).toList(),
    );
  }
}

enum CaptionDisplayMode {
  originalScript('original', 'Original / Telugu Script'),
  romanTelugu('roman_telugu', 'Roman Telugu (English letters)'),
  bilingual('bilingual', 'Bilingual (తెలుగు + Roman)');

  const CaptionDisplayMode(this.id, this.label);
  final String id;
  final String label;

  static CaptionDisplayMode fromId(String id) =>
      CaptionDisplayMode.values.firstWhere(
        (m) => m.id == id,
        orElse: () => CaptionDisplayMode.originalScript,
      );
}

class CaptionCue {
  const CaptionCue({
    required this.id,
    required this.projectId,
    required this.mediaAssetId,
    required this.startMs,
    required this.endMs,
    required this.text,
    this.romanTeluguText = '',
    this.languageCode = 'te',
    this.speaker = 'Speaker 1',
    this.importanceScore = 0.5,
    this.emotion = 'neutral',
    this.isHookCandidate = false,
  });

  final String id;
  final String projectId;
  final String mediaAssetId;
  final int startMs;
  final int endMs;
  final String text;
  final String romanTeluguText;
  final String languageCode;
  final String speaker;
  final double importanceScore;
  final String emotion;
  final bool isHookCandidate;

  String displayText(CaptionDisplayMode mode) {
    switch (mode) {
      case CaptionDisplayMode.originalScript:
        return text;
      case CaptionDisplayMode.romanTelugu:
        return romanTeluguText.isNotEmpty ? romanTeluguText : text;
      case CaptionDisplayMode.bilingual:
        if (romanTeluguText.isEmpty || romanTeluguText == text) return text;
        return '$text\n$romanTeluguText';
    }
  }

  CaptionCue copyWith({
    int? startMs,
    int? endMs,
    String? text,
    String? romanTeluguText,
    String? languageCode,
    String? speaker,
    double? importanceScore,
    String? emotion,
    bool? isHookCandidate,
  }) =>
      CaptionCue(
        id: id,
        projectId: projectId,
        mediaAssetId: mediaAssetId,
        startMs: startMs ?? this.startMs,
        endMs: endMs ?? this.endMs,
        text: text ?? this.text,
        romanTeluguText: romanTeluguText ?? this.romanTeluguText,
        languageCode: languageCode ?? this.languageCode,
        speaker: speaker ?? this.speaker,
        importanceScore: importanceScore ?? this.importanceScore,
        emotion: emotion ?? this.emotion,
        isHookCandidate: isHookCandidate ?? this.isHookCandidate,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'project_id': projectId,
        'media_asset_id': mediaAssetId,
        'start_ms': startMs,
        'end_ms': endMs,
        'text': text,
        'roman_telugu_text': romanTeluguText,
        'language_code': languageCode,
        'speaker': speaker,
        'importance_score': importanceScore,
        'emotion': emotion,
        'is_hook_candidate': isHookCandidate ? 1 : 0,
      };

  factory CaptionCue.fromMap(Map<String, dynamic> map) => CaptionCue(
        id: map['id'] as String,
        projectId: map['project_id'] as String,
        mediaAssetId: map['media_asset_id'] as String? ?? '',
        startMs: map['start_ms'] as int? ?? 0,
        endMs: map['end_ms'] as int? ?? 0,
        text: map['text'] as String? ?? '',
        romanTeluguText: map['roman_telugu_text'] as String? ?? '',
        languageCode: map['language_code'] as String? ?? 'te',
        speaker: map['speaker'] as String? ?? 'Speaker 1',
        importanceScore: (map['importance_score'] as num?)?.toDouble() ?? 0.5,
        emotion: map['emotion'] as String? ?? 'neutral',
        isHookCandidate: (map['is_hook_candidate'] as int? ?? 0) == 1,
      );
}

class EditorProject {
  const EditorProject({
    required this.id,
    required this.title,
    required this.createdAtMs,
    required this.updatedAtMs,
    this.aspectRatio = VideoAspectRatio.vertical9x16,
    this.fps = 30,
    this.resolution = ExportResolution.fullHd1080p,
    this.conceptPrompt = '',
    this.preferredLanguage = 'te',
    this.captionMode = CaptionDisplayMode.originalScript,
    this.burnCaptions = true,
    this.referenceAssetId,
    this.thumbnailPath,
  });

  final String id;
  final String title;
  final int createdAtMs;
  final int updatedAtMs;
  final VideoAspectRatio aspectRatio;
  final int fps;
  final ExportResolution resolution;
  final String conceptPrompt;
  final String preferredLanguage; // 'te', 'en', 'auto'
  final CaptionDisplayMode captionMode;
  final bool burnCaptions;
  final String? referenceAssetId;
  final String? thumbnailPath;

  EditorProject copyWith({
    String? title,
    int? updatedAtMs,
    VideoAspectRatio? aspectRatio,
    int? fps,
    ExportResolution? resolution,
    String? conceptPrompt,
    String? preferredLanguage,
    CaptionDisplayMode? captionMode,
    bool? burnCaptions,
    String? referenceAssetId,
    String? thumbnailPath,
  }) =>
      EditorProject(
        id: id,
        title: title ?? this.title,
        createdAtMs: createdAtMs,
        updatedAtMs: updatedAtMs ?? this.updatedAtMs,
        aspectRatio: aspectRatio ?? this.aspectRatio,
        fps: fps ?? this.fps,
        resolution: resolution ?? this.resolution,
        conceptPrompt: conceptPrompt ?? this.conceptPrompt,
        preferredLanguage: preferredLanguage ?? this.preferredLanguage,
        captionMode: captionMode ?? this.captionMode,
        burnCaptions: burnCaptions ?? this.burnCaptions,
        referenceAssetId: referenceAssetId ?? this.referenceAssetId,
        thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'created_at_ms': createdAtMs,
        'updated_at_ms': updatedAtMs,
        'aspect_ratio': aspectRatio.id,
        'fps': fps,
        'resolution': resolution.name,
        'concept_prompt': conceptPrompt,
        'preferred_language': preferredLanguage,
        'caption_mode': captionMode.id,
        'burn_captions': burnCaptions ? 1 : 0,
        'reference_asset_id': referenceAssetId,
        'thumbnail_path': thumbnailPath,
      };

  factory EditorProject.fromMap(Map<String, dynamic> map) => EditorProject(
        id: map['id'] as String,
        title: map['title'] as String? ?? 'Untitled Project',
        createdAtMs: map['created_at_ms'] as int? ?? 0,
        updatedAtMs: map['updated_at_ms'] as int? ?? 0,
        aspectRatio:
            VideoAspectRatio.fromId(map['aspect_ratio'] as String? ?? '9:16'),
        fps: map['fps'] as int? ?? 30,
        resolution: ExportResolution.values.firstWhere(
          (e) => e.name == map['resolution'],
          orElse: () => ExportResolution.fullHd1080p,
        ),
        conceptPrompt: map['concept_prompt'] as String? ?? '',
        preferredLanguage: map['preferred_language'] as String? ?? 'te',
        captionMode:
            CaptionDisplayMode.fromId(map['caption_mode'] as String? ?? 'original'),
        burnCaptions: (map['burn_captions'] as int? ?? 1) == 1,
        referenceAssetId: map['reference_asset_id'] as String?,
        thumbnailPath: map['thumbnail_path'] as String?,
      );
}
