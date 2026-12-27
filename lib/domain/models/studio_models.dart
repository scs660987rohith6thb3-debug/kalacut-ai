import 'dart:convert';
import '../../core/constants/app_constants.dart';
import 'editor_enums_and_specs.dart';
import 'timeline_models.dart';

/// Word-level caption timestamp entry used for word-by-word & keyword-highlighted captions.
class CaptionWord {
  const CaptionWord({
    required this.word,
    required this.startMs,
    required this.endMs,
    this.isKeyword = false,
  });

  final String word;
  final int startMs;
  final int endMs;
  final bool isKeyword;

  Map<String, dynamic> toMap() => {
        'w': word,
        's': startMs,
        'e': endMs,
        if (isKeyword) 'k': 1,
      };

  factory CaptionWord.fromMap(Map<String, dynamic> m) => CaptionWord(
        word: m['w'] as String? ?? '',
        startMs: m['s'] as int? ?? 0,
        endMs: m['e'] as int? ?? 0,
        isKeyword: (m['k'] as int? ?? 0) == 1,
      );

  /// Deterministic proportional word timestamps derived from a segment cue
  /// when the underlying speech engine emits segment-level spans.
  static List<CaptionWord> distributeFromSegment({
    required String text,
    required int startMs,
    required int endMs,
  }) {
    final tokens = text
        .trim()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return const [];
    final totalMs = (endMs - startMs).clamp(200, 3600000);
    final totalChars = tokens.fold<int>(0, (s, w) => s + w.length.clamp(1, 30));
    final out = <CaptionWord>[];
    var cursor = startMs;
    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      final clean = token.replaceAll(RegExp(r'[^\w\u0C00-\u0C7F\u0900-\u097F]'), '');
      final share = (token.length.clamp(1, 30) / totalChars) * totalMs;
      final wordEnd = i == tokens.length - 1
          ? endMs
          : (cursor + share.round()).clamp(cursor + 80, endMs);
      final isKeyword = clean.length >= 6 ||
          token.contains('!') ||
          token.contains('?') ||
          RegExp(r'\d').hasMatch(token);
      out.add(
        CaptionWord(
          word: token,
          startMs: cursor,
          endMs: wordEnd,
          isKeyword: isKeyword,
        ),
      );
      cursor = wordEnd;
    }
    return out;
  }
}

/// Caption presentation animation styles for preview & ASS export.
enum CaptionAnimationStyle {
  none('none', 'Static'),
  wordHighlight('word_highlight', 'Word Highlight'),
  pop('pop', 'Pop'),
  fade('fade', 'Fade');

  const CaptionAnimationStyle(this.id, this.label);
  final String id;
  final String label;

  static CaptionAnimationStyle fromId(String id) =>
      CaptionAnimationStyle.values.firstWhere(
        (e) => e.id == id,
        orElse: () => CaptionAnimationStyle.none,
      );
}

/// Learned, reusable Reference Video Style Profile (inspired by Claude Editor style learning).
/// Persisted in SQLite `style_profiles` table so users can reuse learned styles across projects.
class ReferenceStyleProfile {
  const ReferenceStyleProfile({
    required this.id,
    required this.name,
    required this.sourceFileName,
    required this.createdAtMs,
    this.aspectRatioId = '9:16',
    this.width = 1080,
    this.height = 1920,
    this.fps = 30.0,
    this.durationMs = 0,
    this.sceneChangeCount = 0,
    this.avgShotDurationMs = 2400,
    this.cutsPerMinute = 25.0,
    this.pacingLabel = 'balanced',
    this.estimatedBpm = 118.0,
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.saturation = 1.0,
    this.suggestedLut = 'warm_cinema.cube',
    this.transitionStyle = TransitionType.fade,
    this.captionPosition = SubtitlePosition.bottom,
    this.hasDialogue = true,
    this.hasBackgroundMusic = false,
  });

  final String id;
  final String name;
  final String sourceFileName;
  final int createdAtMs;
  final String aspectRatioId;
  final int width;
  final int height;
  final double fps;
  final int durationMs;
  final int sceneChangeCount;
  final int avgShotDurationMs;
  final double cutsPerMinute;
  final String pacingLabel; // fast | balanced | cinematic
  final double estimatedBpm;
  final double brightness; // normalized -0.25 .. +0.25
  final double contrast; // 0.75 .. 1.35
  final double saturation; // 0.65 .. 1.45
  final String suggestedLut;
  final TransitionType transitionStyle;
  final SubtitlePosition captionPosition;
  final bool hasDialogue;
  final bool hasBackgroundMusic;

  ColorGradeSpec toColorGrade() => ColorGradeSpec(
        presetId: suggestedLut.replaceAll('.cube', ''),
        lutAssetName: suggestedLut,
        brightness: brightness.clamp(-0.25, 0.25),
        contrast: contrast.clamp(0.75, 1.35),
        saturation: saturation.clamp(0.65, 1.45),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'source_file_name': sourceFileName,
        'created_at_ms': createdAtMs,
        'aspect_ratio_id': aspectRatioId,
        'width': width,
        'height': height,
        'fps': fps,
        'duration_ms': durationMs,
        'scene_change_count': sceneChangeCount,
        'avg_shot_duration_ms': avgShotDurationMs,
        'cuts_per_minute': cutsPerMinute,
        'pacing_label': pacingLabel,
        'estimated_bpm': estimatedBpm,
        'brightness': brightness,
        'contrast': contrast,
        'saturation': saturation,
        'suggested_lut': suggestedLut,
        'transition_style': transitionStyle.id,
        'caption_position': captionPosition.id,
        'has_dialogue': hasDialogue ? 1 : 0,
        'has_background_music': hasBackgroundMusic ? 1 : 0,
      };

  factory ReferenceStyleProfile.fromMap(Map<String, dynamic> m) =>
      ReferenceStyleProfile(
        id: m['id'] as String,
        name: m['name'] as String? ?? 'Reference Style',
        sourceFileName: m['source_file_name'] as String? ?? '',
        createdAtMs: m['created_at_ms'] as int? ?? 0,
        aspectRatioId: m['aspect_ratio_id'] as String? ?? '9:16',
        width: m['width'] as int? ?? 1080,
        height: m['height'] as int? ?? 1920,
        fps: (m['fps'] as num?)?.toDouble() ?? 30.0,
        durationMs: m['duration_ms'] as int? ?? 0,
        sceneChangeCount: m['scene_change_count'] as int? ?? 0,
        avgShotDurationMs: m['avg_shot_duration_ms'] as int? ?? 2400,
        cutsPerMinute: (m['cuts_per_minute'] as num?)?.toDouble() ?? 25.0,
        pacingLabel: m['pacing_label'] as String? ?? 'balanced',
        estimatedBpm: (m['estimated_bpm'] as num?)?.toDouble() ?? 118.0,
        brightness: (m['brightness'] as num?)?.toDouble() ?? 0.0,
        contrast: (m['contrast'] as num?)?.toDouble() ?? 1.0,
        saturation: (m['saturation'] as num?)?.toDouble() ?? 1.0,
        suggestedLut: m['suggested_lut'] as String? ?? 'warm_cinema.cube',
        transitionStyle:
            TransitionType.fromId(m['transition_style'] as String? ?? 'crossfade'),
        captionPosition:
            SubtitlePosition.fromId(m['caption_position'] as String? ?? 'bottom'),
        hasDialogue: (m['has_dialogue'] as int? ?? 1) == 1,
        hasBackgroundMusic: (m['has_background_music'] as int? ?? 0) == 1,
      );

  String toJson() => jsonEncode(toMap());
}

/// Reusable Brand Preset (colors, fonts, caption animation & position, logo, aspect ratio, pacing).
/// Persisted in SQLite `brand_presets` table and reusable across projects.
class BrandPreset {
  const BrandPreset({
    required this.id,
    required this.name,
    this.primaryColorHex = 0xFFD9923B,
    this.textColorHex = 0xFFFFFFFF,
    this.backgroundBoxHex = 0xB8000000,
    this.fontFamily = 'Noto Sans Telugu',
    this.captionFontSize = 54,
    this.captionPosition = SubtitlePosition.bottom,
    this.captionAnimation = CaptionAnimationStyle.wordHighlight,
    this.showBackgroundBox = true,
    this.logoPath,
    this.defaultAspectRatio = VideoAspectRatio.vertical9x16,
    this.preferredPacing = 'balanced',
    this.updatedAtMs = 0,
  });

  final String id;
  final String name;
  final int primaryColorHex;
  final int textColorHex;
  final int backgroundBoxHex;
  final String fontFamily;
  final int captionFontSize;
  final SubtitlePosition captionPosition;
  final CaptionAnimationStyle captionAnimation;
  final bool showBackgroundBox;
  final String? logoPath;
  final VideoAspectRatio defaultAspectRatio;
  final String preferredPacing;
  final int updatedAtMs;

  SubtitleStyleSpec toSubtitleStyle() => SubtitleStyleSpec(
        fontFamily: fontFamily,
        fontSize: captionFontSize,
        position: captionPosition,
        primaryColorHex: textColorHex,
        showBackgroundBox: showBackgroundBox,
        bold: true,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'primary_color_hex': primaryColorHex,
        'text_color_hex': textColorHex,
        'background_box_hex': backgroundBoxHex,
        'font_family': fontFamily,
        'caption_font_size': captionFontSize,
        'caption_position': captionPosition.id,
        'caption_animation': captionAnimation.id,
        'show_background_box': showBackgroundBox ? 1 : 0,
        'logo_path': logoPath,
        'default_aspect_ratio': defaultAspectRatio.id,
        'preferred_pacing': preferredPacing,
        'updated_at_ms': updatedAtMs,
      };

  factory BrandPreset.fromMap(Map<String, dynamic> m) => BrandPreset(
        id: m['id'] as String,
        name: m['name'] as String? ?? 'Default Brand',
        primaryColorHex: m['primary_color_hex'] as int? ?? 0xFFD9923B,
        textColorHex: m['text_color_hex'] as int? ?? 0xFFFFFFFF,
        backgroundBoxHex: m['background_box_hex'] as int? ?? 0xB8000000,
        fontFamily: m['font_family'] as String? ?? 'Noto Sans Telugu',
        captionFontSize: m['caption_font_size'] as int? ?? 54,
        captionPosition:
            SubtitlePosition.fromId(m['caption_position'] as String? ?? 'bottom'),
        captionAnimation: CaptionAnimationStyle.fromId(
          m['caption_animation'] as String? ?? 'word_highlight',
        ),
        showBackgroundBox: (m['show_background_box'] as int? ?? 1) == 1,
        logoPath: m['logo_path'] as String?,
        defaultAspectRatio:
            VideoAspectRatio.fromId(m['default_aspect_ratio'] as String? ?? '9:16'),
        preferredPacing: m['preferred_pacing'] as String? ?? 'balanced',
        updatedAtMs: m['updated_at_ms'] as int? ?? 0,
      );
}

enum EdlPatchAction {
  removePauses,
  preserveDialogue,
  addOpeningHook,
  speedUpPacing,
  applyReferencePacing,
  setAspectRatio,
  cinematicColorGrade,
  zoomKeyMoment,
  shortenToDuration,
  generateWordCaptions,
  addBackgroundMusicHint,
  undoLastEdit,
  clarificationRequired,
  unsupported,
}

/// Structured, validated, target-scoped EDL patch proposal returned by the AI Editing Assistant.
/// Applied ONLY after validation and (when destructive/ambiguous) explicit user confirmation.
class EdlPatchProposal {
  const EdlPatchProposal({
    required this.id,
    required this.instruction,
    required this.action,
    required this.title,
    required this.rationale,
    required this.affectedScope,
    this.targetClipId,
    this.affectedStartMs,
    this.affectedEndMs,
    this.isDestructive = false,
    this.requiresClarification = false,
    this.clarificationPrompt,
    this.speedMultiplier,
    this.targetDurationMs,
    this.targetAspectRatio,
    this.lutPresetId,
  });

  final String id;
  final String instruction;
  final EdlPatchAction action;
  final String title;
  final String rationale;
  final String affectedScope; // e.g., "Selected clip: intro.mp4" or "All video clips (0:00–0:24)"
  final String? targetClipId;
  final int? affectedStartMs;
  final int? affectedEndMs;
  final bool isDestructive;
  final bool requiresClarification;
  final String? clarificationPrompt;
  final double? speedMultiplier;
  final int? targetDurationMs;
  final VideoAspectRatio? targetAspectRatio;
  final String? lutPresetId;
}
