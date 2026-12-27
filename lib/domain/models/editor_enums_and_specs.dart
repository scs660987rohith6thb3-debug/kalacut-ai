import 'package:flutter/material.dart';

/// Strict per-video audio policy — CRITICAL requirement:
/// Original dialogue is NEVER automatically removed, muted, replaced, or modified
/// unless explicitly authorized by the user.
enum AudioActionMode {
  /// Preserve original audio completely untouched (default safest policy).
  preserveOriginal('preserve_original', 'Preserve Original Audio'),

  /// Keep original dialogue intact, replace ONLY the background music bed.
  keepDialogueReplaceBgm('keep_dialogue_replace_bgm', 'Keep Dialogue, Replace BGM'),

  /// Keep original dialogue intact, add background music mixed underneath (ducked).
  keepDialogueAddBgm('keep_dialogue_add_bgm', 'Keep Dialogue, Add BGM'),

  /// Keep original dialogue, apply gentle voice cleanup/noise reduction only.
  enhanceDialogueOnly('enhance_dialogue_only', 'Enhance Dialogue Only'),

  /// Replace entire audio track (REQUIRES explicit user confirmation).
  replaceAllAudio('replace_all_audio', 'Replace Entire Audio'),

  /// Mute clip audio completely (REQUIRES explicit user confirmation).
  muteAll('mute_all', 'Mute Clip Audio');

  const AudioActionMode(this.id, this.label);
  final String id;
  final String label;

  bool get preservesDialogue =>
      this == preserveOriginal ||
      this == keepDialogueReplaceBgm ||
      this == keepDialogueAddBgm ||
      this == enhanceDialogueOnly;

  bool get requiresExplicitConsent =>
      this == replaceAllAudio || this == muteAll;

  static AudioActionMode fromId(String id) {
    return AudioActionMode.values.firstWhere(
      (m) => m.id == id,
      orElse: () => AudioActionMode.preserveOriginal,
    );
  }
}

/// Per-clip/per-video audio policy stored in SQLite and enforced before export or AI edits.
class VideoAudioPolicy {
  const VideoAudioPolicy({
    required this.mediaAssetId,
    required this.videoLabel,
    this.mode = AudioActionMode.preserveOriginal,
    this.preserveDialogueLocked = true,
    this.hasDetectedDialogue = true,
    this.hasDetectedBgm = false,
    this.hasDetectedSfx = false,
    this.replacementMusicPath,
    this.bgmVolume = 0.28,
    this.dialogueVolume = 1.0,
    this.noiseReductionStrength = 0.0,
    this.fadeInMs = 0,
    this.fadeOutMs = 0,
    this.userInstruction = '',
    this.explicitlyConfirmed = false,
  });

  final String mediaAssetId;
  final String videoLabel;
  final AudioActionMode mode;
  final bool preserveDialogueLocked;
  final bool hasDetectedDialogue;
  final bool hasDetectedBgm;
  final bool hasDetectedSfx;
  final String? replacementMusicPath;
  final double bgmVolume;
  final double dialogueVolume;
  final double noiseReductionStrength;
  final int fadeInMs;
  final int fadeOutMs;
  final String userInstruction;
  final bool explicitlyConfirmed;

  VideoAudioPolicy copyWith({
    AudioActionMode? mode,
    bool? preserveDialogueLocked,
    bool? hasDetectedDialogue,
    bool? hasDetectedBgm,
    bool? hasDetectedSfx,
    String? replacementMusicPath,
    bool clearReplacementMusic = false,
    double? bgmVolume,
    double? dialogueVolume,
    double? noiseReductionStrength,
    int? fadeInMs,
    int? fadeOutMs,
    String? userInstruction,
    bool? explicitlyConfirmed,
  }) {
    return VideoAudioPolicy(
      mediaAssetId: mediaAssetId,
      videoLabel: videoLabel,
      mode: mode ?? this.mode,
      preserveDialogueLocked:
          preserveDialogueLocked ?? this.preserveDialogueLocked,
      hasDetectedDialogue: hasDetectedDialogue ?? this.hasDetectedDialogue,
      hasDetectedBgm: hasDetectedBgm ?? this.hasDetectedBgm,
      hasDetectedSfx: hasDetectedSfx ?? this.hasDetectedSfx,
      replacementMusicPath: clearReplacementMusic
          ? null
          : (replacementMusicPath ?? this.replacementMusicPath),
      bgmVolume: bgmVolume ?? this.bgmVolume,
      dialogueVolume: dialogueVolume ?? this.dialogueVolume,
      noiseReductionStrength:
          noiseReductionStrength ?? this.noiseReductionStrength,
      fadeInMs: fadeInMs ?? this.fadeInMs,
      fadeOutMs: fadeOutMs ?? this.fadeOutMs,
      userInstruction: userInstruction ?? this.userInstruction,
      explicitlyConfirmed: explicitlyConfirmed ?? this.explicitlyConfirmed,
    );
  }

  Map<String, dynamic> toMap() => {
        'media_asset_id': mediaAssetId,
        'video_label': videoLabel,
        'mode': mode.id,
        'preserve_dialogue_locked': preserveDialogueLocked ? 1 : 0,
        'has_detected_dialogue': hasDetectedDialogue ? 1 : 0,
        'has_detected_bgm': hasDetectedBgm ? 1 : 0,
        'has_detected_sfx': hasDetectedSfx ? 1 : 0,
        'replacement_music_path': replacementMusicPath,
        'bgm_volume': bgmVolume,
        'dialogue_volume': dialogueVolume,
        'noise_reduction_strength': noiseReductionStrength,
        'fade_in_ms': fadeInMs,
        'fade_out_ms': fadeOutMs,
        'user_instruction': userInstruction,
        'explicitly_confirmed': explicitlyConfirmed ? 1 : 0,
      };

  factory VideoAudioPolicy.fromMap(Map<String, dynamic> map) => VideoAudioPolicy(
        mediaAssetId: map['media_asset_id'] as String,
        videoLabel: map['video_label'] as String? ?? 'Video',
        mode: AudioActionMode.fromId(map['mode'] as String? ?? 'preserve_original'),
        preserveDialogueLocked: (map['preserve_dialogue_locked'] as int? ?? 1) == 1,
        hasDetectedDialogue: (map['has_detected_dialogue'] as int? ?? 1) == 1,
        hasDetectedBgm: (map['has_detected_bgm'] as int? ?? 0) == 1,
        hasDetectedSfx: (map['has_detected_sfx'] as int? ?? 0) == 1,
        replacementMusicPath: map['replacement_music_path'] as String?,
        bgmVolume: (map['bgm_volume'] as num?)?.toDouble() ?? 0.28,
        dialogueVolume: (map['dialogue_volume'] as num?)?.toDouble() ?? 1.0,
        noiseReductionStrength:
            (map['noise_reduction_strength'] as num?)?.toDouble() ?? 0.0,
        fadeInMs: map['fade_in_ms'] as int? ?? 0,
        fadeOutMs: map['fade_out_ms'] as int? ?? 0,
        userInstruction: map['user_instruction'] as String? ?? '',
        explicitlyConfirmed: (map['explicitly_confirmed'] as int? ?? 0) == 1,
      );
}

/// Clarification question raised by AudioPolicyGuard whenever user intent is ambiguous.
class AudioClarificationQuestion {
  const AudioClarificationQuestion({
    required this.mediaAssetId,
    required this.videoLabel,
    required this.reason,
    required this.question,
    required this.suggestedOptions,
  });

  final String mediaAssetId;
  final String videoLabel;
  final String reason;
  final String question;
  final List<AudioActionMode> suggestedOptions;
}

/// Track categories in the editable multi-track NLE timeline.
enum TrackType {
  video('video', 'Video', Color(0xFF3B82F6)),
  overlay('overlay', 'B-Roll / Overlay', Color(0xFFFB923C)),
  originalAudio('original_audio', 'Dialogue (Original)', Color(0xFF22D3EE)),
  music('music', 'Music / BGM', Color(0xFF14B8A6)),
  sfx('sfx', 'SFX', Color(0xFFF472B6)),
  captions('captions', 'Captions', Color(0xFFE89B2D)),
  effects('effects', 'Effects / LUT', Color(0xFFA78BFA));

  const TrackType(this.id, this.label, this.color);
  final String id;
  final String label;
  final Color color;

  static TrackType fromId(String id) {
    return TrackType.values.firstWhere(
      (t) => t.id == id,
      orElse: () => TrackType.video,
    );
  }
}

/// FFmpeg xfade cinematic transitions supported on export and preview.
enum TransitionType {
  none('none', 'Cut (None)', ''),
  fade('fade', 'Crossfade', 'fade'),
  fadeBlack('fadeblack', 'Dip to Black', 'fadeblack'),
  fadeWhite('fadewhite', 'Flash White', 'fadewhite'),
  wipeLeft('wipeleft', 'Wipe Left', 'wipeleft'),
  wipeRight('wiperight', 'Wipe Right', 'wiperight'),
  slideLeft('slideleft', 'Slide Left', 'slideleft'),
  slideUp('slideup', 'Slide Up', 'slideup'),
  smoothLeft('smoothleft', 'Smooth Whip Left', 'smoothleft'),
  circleOpen('circleopen', 'Iris Open', 'circleopen'),
  dissolve('dissolve', 'Film Dissolve', 'dissolve'),
  zoomIn('zoomin', 'Zoom Punch', 'zoomin');

  const TransitionType(this.id, this.label, this.ffmpegName);
  final String id;
  final String label;
  final String ffmpegName;

  static TransitionType fromId(String id) {
    return TransitionType.values.firstWhere(
      (t) => t.id == id,
      orElse: () => TransitionType.none,
    );
  }
}

class TransitionSpec {
  const TransitionSpec({
    this.type = TransitionType.none,
    this.durationMs = 450,
  });

  final TransitionType type;
  final int durationMs;

  TransitionSpec copyWith({TransitionType? type, int? durationMs}) =>
      TransitionSpec(
        type: type ?? this.type,
        durationMs: durationMs ?? this.durationMs,
      );

  Map<String, dynamic> toMap() => {
        'type': type.id,
        'duration_ms': durationMs,
      };

  factory TransitionSpec.fromMap(Map<String, dynamic> map) => TransitionSpec(
        type: TransitionType.fromId(map['type'] as String? ?? 'none'),
        durationMs: map['duration_ms'] as int? ?? 450,
      );
}

/// Parametric color grading controls + optional bundled 3D .cube LUT.
class ColorGradeSpec {
  const ColorGradeSpec({
    this.presetId = 'neutral',
    this.lutAssetName,
    this.brightness = 0.0, // -0.5 .. 0.5
    this.contrast = 1.0, // 0.5 .. 2.0
    this.saturation = 1.0, // 0.0 .. 2.0
    this.temperature = 0.0, // -1.0 (cool) .. 1.0 (warm)
    this.tint = 0.0, // -1.0 (green) .. 1.0 (magenta)
    this.highlights = 0.0, // -0.5 .. 0.5
    this.shadows = 0.0, // -0.5 .. 0.5
    this.vignette = 0.0, // 0.0 .. 1.0
    this.sharpen = 0.0, // 0.0 .. 1.0
  });

  final String presetId;
  final String? lutAssetName;
  final double brightness;
  final double contrast;
  final double saturation;
  final double temperature;
  final double tint;
  final double highlights;
  final double shadows;
  final double vignette;
  final double sharpen;

  bool get isNeutral =>
      lutAssetName == null &&
      brightness == 0.0 &&
      contrast == 1.0 &&
      saturation == 1.0 &&
      temperature == 0.0 &&
      tint == 0.0 &&
      highlights == 0.0 &&
      shadows == 0.0 &&
      vignette == 0.0 &&
      sharpen == 0.0;

  ColorGradeSpec copyWith({
    String? presetId,
    String? lutAssetName,
    bool clearLut = false,
    double? brightness,
    double? contrast,
    double? saturation,
    double? temperature,
    double? tint,
    double? highlights,
    double? shadows,
    double? vignette,
    double? sharpen,
  }) {
    return ColorGradeSpec(
      presetId: presetId ?? this.presetId,
      lutAssetName: clearLut ? null : (lutAssetName ?? this.lutAssetName),
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      saturation: saturation ?? this.saturation,
      temperature: temperature ?? this.temperature,
      tint: tint ?? this.tint,
      highlights: highlights ?? this.highlights,
      shadows: shadows ?? this.shadows,
      vignette: vignette ?? this.vignette,
      sharpen: sharpen ?? this.sharpen,
    );
  }

  /// Generates a 4x5 Flutter ColorMatrix for real-time live preview approximation.
  List<double> toColorMatrix() {
    final c = contrast;
    final t = (1.0 - c) * 128.0 + brightness * 255.0;
    final s = saturation;
    final lumR = 0.2126 * (1 - s);
    final lumG = 0.7152 * (1 - s);
    final lumB = 0.0722 * (1 - s);

    final warmR = 1.0 + temperature * 0.14;
    final warmB = 1.0 - temperature * 0.14;
    final tintG = 1.0 - tint * 0.08;

    return [
      (lumR + s) * c * warmR, lumG * c * warmR, lumB * c * warmR, 0, t + shadows * 22,
      lumR * c * tintG, (lumG + s) * c * tintG, lumB * c * tintG, 0, t + shadows * 22,
      lumR * c * warmB, lumG * c * warmB, (lumB + s) * c * warmB, 0, t + shadows * 22,
      0, 0, 0, 1, 0,
    ];
  }

  Map<String, dynamic> toMap() => {
        'preset_id': presetId,
        'lut_asset_name': lutAssetName,
        'brightness': brightness,
        'contrast': contrast,
        'saturation': saturation,
        'temperature': temperature,
        'tint': tint,
        'highlights': highlights,
        'shadows': shadows,
        'vignette': vignette,
        'sharpen': sharpen,
      };

  factory ColorGradeSpec.fromMap(Map<String, dynamic> map) => ColorGradeSpec(
        presetId: map['preset_id'] as String? ?? 'neutral',
        lutAssetName: map['lut_asset_name'] as String?,
        brightness: (map['brightness'] as num?)?.toDouble() ?? 0.0,
        contrast: (map['contrast'] as num?)?.toDouble() ?? 1.0,
        saturation: (map['saturation'] as num?)?.toDouble() ?? 1.0,
        temperature: (map['temperature'] as num?)?.toDouble() ?? 0.0,
        tint: (map['tint'] as num?)?.toDouble() ?? 0.0,
        highlights: (map['highlights'] as num?)?.toDouble() ?? 0.0,
        shadows: (map['shadows'] as num?)?.toDouble() ?? 0.0,
        vignette: (map['vignette'] as num?)?.toDouble() ?? 0.0,
        sharpen: (map['sharpen'] as num?)?.toDouble() ?? 0.0,
      );
}

/// Crop / Smart 9:16 Reframe keyframe at a specific clip timestamp.
class ReframeKeyframe {
  const ReframeKeyframe({
    required this.timeMs,
    required this.centerX, // normalized 0.0 .. 1.0
    required this.centerY, // normalized 0.0 .. 1.0
    this.zoom = 1.0,
    this.confidence = 1.0,
  });

  final int timeMs;
  final double centerX;
  final double centerY;
  final double zoom;
  final double confidence;

  Map<String, dynamic> toMap() => {
        'time_ms': timeMs,
        'center_x': centerX,
        'center_y': centerY,
        'zoom': zoom,
        'confidence': confidence,
      };

  factory ReframeKeyframe.fromMap(Map<String, dynamic> map) => ReframeKeyframe(
        timeMs: map['time_ms'] as int? ?? 0,
        centerX: (map['center_x'] as num?)?.toDouble() ?? 0.5,
        centerY: (map['center_y'] as num?)?.toDouble() ?? 0.5,
        zoom: (map['zoom'] as num?)?.toDouble() ?? 1.0,
        confidence: (map['confidence'] as num?)?.toDouble() ?? 1.0,
      );
}

/// Hook 1 (scroll stopper) or Hook 2 (curiosity bridge) from Two-Hook Engine.
enum HookRole { hook1ScrollStop, hook2Curiosity }

class HookSpec {
  const HookSpec({
    required this.role,
    required this.startMs,
    required this.endMs,
    required this.headline,
    required this.teluguHeadline,
    required this.romanTeluguHeadline,
    required this.rationale,
    required this.sourceClipId,
    required this.sourceStartMs,
    required this.visualTreatment,
    required this.score,
    this.isEnabled = true,
  });

  final HookRole role;
  final int startMs;
  final int endMs;
  final String headline;
  final String teluguHeadline;
  final String romanTeluguHeadline;
  final String rationale;
  final String sourceClipId;
  final int sourceStartMs;
  final String visualTreatment;
  final double score; // 0..1 content-grounded retention estimate
  final bool isEnabled;

  HookSpec copyWith({
    int? startMs,
    int? endMs,
    String? headline,
    String? teluguHeadline,
    String? romanTeluguHeadline,
    String? rationale,
    String? visualTreatment,
    bool? isEnabled,
  }) =>
      HookSpec(
        role: role,
        startMs: startMs ?? this.startMs,
        endMs: endMs ?? this.endMs,
        headline: headline ?? this.headline,
        teluguHeadline: teluguHeadline ?? this.teluguHeadline,
        romanTeluguHeadline: romanTeluguHeadline ?? this.romanTeluguHeadline,
        rationale: rationale ?? this.rationale,
        sourceClipId: sourceClipId,
        sourceStartMs: sourceStartMs,
        visualTreatment: visualTreatment ?? this.visualTreatment,
        score: score,
        isEnabled: isEnabled ?? this.isEnabled,
      );

  Map<String, dynamic> toMap() => {
        'role': role.name,
        'start_ms': startMs,
        'end_ms': endMs,
        'headline': headline,
        'telugu_headline': teluguHeadline,
        'roman_telugu_headline': romanTeluguHeadline,
        'rationale': rationale,
        'source_clip_id': sourceClipId,
        'source_start_ms': sourceStartMs,
        'visual_treatment': visualTreatment,
        'score': score,
        'is_enabled': isEnabled ? 1 : 0,
      };

  factory HookSpec.fromMap(Map<String, dynamic> map) => HookSpec(
        role: HookRole.values.firstWhere(
          (r) => r.name == map['role'],
          orElse: () => HookRole.hook1ScrollStop,
        ),
        startMs: map['start_ms'] as int? ?? 0,
        endMs: map['end_ms'] as int? ?? 2500,
        headline: map['headline'] as String? ?? '',
        teluguHeadline: map['telugu_headline'] as String? ?? '',
        romanTeluguHeadline: map['roman_telugu_headline'] as String? ?? '',
        rationale: map['rationale'] as String? ?? '',
        sourceClipId: map['source_clip_id'] as String? ?? '',
        sourceStartMs: map['source_start_ms'] as int? ?? 0,
        visualTreatment: map['visual_treatment'] as String? ?? 'zoom_punch',
        score: (map['score'] as num?)?.toDouble() ?? 0.8,
        isEnabled: (map['is_enabled'] as int? ?? 1) == 1,
      );
}
