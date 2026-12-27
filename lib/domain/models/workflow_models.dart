import 'dart:convert';
import 'editor_enums_and_specs.dart';

/// User-selected video clip in explicit playback order (`01 -> 02 -> 03 -> ...`).
class WorkflowClipItem {
  const WorkflowClipItem({
    required this.id,
    required this.filePath,
    required this.displayName,
    this.durationMs = 0,
    this.width = 1920,
    this.height = 1080,
    this.fps = 30.0,
    this.hasAudio = true,
    this.fileSizeBytes = 0,
    this.thumbnailPath,
    this.codecName = 'h264',
    this.isSupported = true,
    this.errorNote,
  });

  final String id;
  final String filePath;
  final String displayName;
  final int durationMs;
  final int width;
  final int height;
  final double fps;
  final bool hasAudio;
  final int fileSizeBytes;
  final String? thumbnailPath;
  final String codecName;
  final bool isSupported;
  final String? errorNote;

  WorkflowClipItem copyWith({
    int? durationMs,
    int? width,
    int? height,
    double? fps,
    bool? hasAudio,
    int? fileSizeBytes,
    String? thumbnailPath,
    String? codecName,
    bool? isSupported,
    String? errorNote,
  }) =>
      WorkflowClipItem(
        id: id,
        filePath: filePath,
        displayName: displayName,
        durationMs: durationMs ?? this.durationMs,
        width: width ?? this.width,
        height: height ?? this.height,
        fps: fps ?? this.fps,
        hasAudio: hasAudio ?? this.hasAudio,
        fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
        thumbnailPath: thumbnailPath ?? this.thumbnailPath,
        codecName: codecName ?? this.codecName,
        isSupported: isSupported ?? this.isSupported,
        errorNote: errorNote ?? this.errorNote,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'file_path': filePath,
        'display_name': displayName,
        'duration_ms': durationMs,
        'width': width,
        'height': height,
        'fps': fps,
        'has_audio': hasAudio ? 1 : 0,
        'file_size_bytes': fileSizeBytes,
        'thumbnail_path': thumbnailPath,
        'codec_name': codecName,
      };

  factory WorkflowClipItem.fromMap(Map<String, dynamic> map) =>
      WorkflowClipItem(
        id: map['id'] as String,
        filePath: map['file_path'] as String,
        displayName: map['display_name'] as String,
        durationMs: map['duration_ms'] as int? ?? 0,
        width: map['width'] as int? ?? 1920,
        height: map['height'] as int? ?? 1080,
        fps: (map['fps'] as num?)?.toDouble() ?? 30.0,
        hasAudio: (map['has_audio'] as int? ?? 1) == 1,
        fileSizeBytes: map['file_size_bytes'] as int? ?? 0,
        thumbnailPath: map['thumbnail_path'] as String?,
        codecName: map['codec_name'] as String? ?? 'h264',
      );
}

enum ReferenceMediaType { video, image }

/// Optional creative reference media (1 reference video and/or multiple images).
class ReferenceMediaItem {
  const ReferenceMediaItem({
    required this.id,
    required this.filePath,
    required this.displayName,
    required this.type,
    this.durationMs = 0,
    this.thumbnailPath,
  });

  final String id;
  final String filePath;
  final String displayName;
  final ReferenceMediaType type;
  final int durationMs;
  final String? thumbnailPath;

  Map<String, dynamic> toMap() => {
        'id': id,
        'file_path': filePath,
        'display_name': displayName,
        'type': type.name,
        'duration_ms': durationMs,
        'thumbnail_path': thumbnailPath,
      };

  factory ReferenceMediaItem.fromMap(Map<String, dynamic> map) =>
      ReferenceMediaItem(
        id: map['id'] as String,
        filePath: map['file_path'] as String,
        displayName: map['display_name'] as String,
        type: ReferenceMediaType.values.firstWhere(
          (t) => t.name == map['type'],
          orElse: () => ReferenceMediaType.image,
        ),
        durationMs: map['duration_ms'] as int? ?? 0,
        thumbnailPath: map['thumbnail_path'] as String?,
      );
}

/// Exact 8 real processing stages reported honestly during AI Director analysis.
enum AnalysisStage {
  importingMedia(0, 'Importing media'),
  inspectingClips(1, 'Inspecting individual clips'),
  analyzingScenes(2, 'Analyzing scenes and important moments'),
  analyzingAudio(3, 'Analyzing dialogue and audio'),
  detectingLanguages(4, 'Detecting spoken languages'),
  analyzingReference(5, 'Analyzing reference media'),
  buildingStrategy(6, 'Building the editing strategy'),
  preparingPlan(7, 'Preparing the editing plan');

  const AnalysisStage(this.stepIndex, this.label);
  final int stepIndex;
  final String label;
}

class AnalysisProgressState {
  const AnalysisProgressState({
    this.isRunning = false,
    this.isCancelled = false,
    this.isComplete = false,
    this.currentStage,
    this.completedStages = const {},
    this.activeClipLabel = '',
    this.completedClips = 0,
    this.totalClips = 0,
    this.errorMessage,
    this.stageNotes = const [],
  });

  final bool isRunning;
  final bool isCancelled;
  final bool isComplete;
  final AnalysisStage? currentStage;
  final Set<AnalysisStage> completedStages;
  final String activeClipLabel;
  final int completedClips;
  final int totalClips;
  final String? errorMessage;
  final List<String> stageNotes;

  /// Only returns a numeric fraction when measurable from real completed stages/clips.
  double? get measurableProgress {
    if (isComplete) return 1.0;
    if (currentStage == null) return null;
    final base = completedStages.length / AnalysisStage.values.length;
    final clipBonus = (totalClips > 0 && completedClips <= totalClips)
        ? (completedClips / totalClips) * (1.0 / AnalysisStage.values.length)
        : 0.0;
    return (base + clipBonus).clamp(0.0, 0.99);
  }

  AnalysisProgressState copyWith({
    bool? isRunning,
    bool? isCancelled,
    bool? isComplete,
    AnalysisStage? currentStage,
    Set<AnalysisStage>? completedStages,
    String? activeClipLabel,
    int? completedClips,
    int? totalClips,
    String? errorMessage,
    bool clearError = false,
    List<String>? stageNotes,
  }) =>
      AnalysisProgressState(
        isRunning: isRunning ?? this.isRunning,
        isCancelled: isCancelled ?? this.isCancelled,
        isComplete: isComplete ?? this.isComplete,
        currentStage: currentStage ?? this.currentStage,
        completedStages: completedStages ?? this.completedStages,
        activeClipLabel: activeClipLabel ?? this.activeClipLabel,
        completedClips: completedClips ?? this.completedClips,
        totalClips: totalClips ?? this.totalClips,
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
        stageNotes: stageNotes ?? this.stageNotes,
      );
}

/// Persisted snapshot of the Editing Plan shown on `EditingPlanScreen` prior to approval.
class StoredEditingPlanSummary {
  const StoredEditingPlanSummary({
    required this.planId,
    required this.conceptSummary,
    required this.pacingStyle,
    required this.estimatedDurationMs,
    required this.proposedCutCount,
    required this.sceneCount,
    required this.transitionSummary,
    required this.audioTreatmentSummary,
    required this.musicAndSfxSummary,
    required this.captionSummary,
    required this.colorGradeSummary,
    required this.aspectRatioId,
    required this.clipLabelsInOrder,
    required this.hook1Title,
    required this.hook2Title,
    required this.isApproved,
    this.rationaleNotes = const [],
  });

  final String planId;
  final String conceptSummary;
  final String pacingStyle;
  final int estimatedDurationMs;
  final int proposedCutCount;
  final int sceneCount;
  final String transitionSummary;
  final String audioTreatmentSummary;
  final String musicAndSfxSummary;
  final String captionSummary;
  final String colorGradeSummary;
  final String aspectRatioId;
  final List<String> clipLabelsInOrder;
  final String hook1Title;
  final String hook2Title;
  final bool isApproved;
  final List<String> rationaleNotes;

  String toJson() => jsonEncode({
        'plan_id': planId,
        'concept_summary': conceptSummary,
        'pacing_style': pacingStyle,
        'estimated_duration_ms': estimatedDurationMs,
        'proposed_cut_count': proposedCutCount,
        'scene_count': sceneCount,
        'transition_summary': transitionSummary,
        'audio_treatment_summary': audioTreatmentSummary,
        'music_and_sfx_summary': musicAndSfxSummary,
        'caption_summary': captionSummary,
        'color_grade_summary': colorGradeSummary,
        'aspect_ratio_id': aspectRatioId,
        'clip_labels_in_order': clipLabelsInOrder,
        'hook1_title': hook1Title,
        'hook2_title': hook2Title,
        'is_approved': isApproved,
        'rationale_notes': rationaleNotes,
      });

  factory StoredEditingPlanSummary.fromJson(String raw) {
    final m = jsonDecode(raw) as Map<String, dynamic>;
    return StoredEditingPlanSummary(
      planId: m['plan_id'] as String? ?? '',
      conceptSummary: m['concept_summary'] as String? ?? '',
      pacingStyle: m['pacing_style'] as String? ?? 'rhythmic_story',
      estimatedDurationMs: m['estimated_duration_ms'] as int? ?? 0,
      proposedCutCount: m['proposed_cut_count'] as int? ?? 0,
      sceneCount: m['scene_count'] as int? ?? 0,
      transitionSummary: m['transition_summary'] as String? ?? 'Cut / Crossfade',
      audioTreatmentSummary: m['audio_treatment_summary'] as String? ?? 'Original dialogue preserved',
      musicAndSfxSummary: m['music_and_sfx_summary'] as String? ?? 'Optional user track',
      captionSummary: m['caption_summary'] as String? ?? 'Editable subtitles',
      colorGradeSummary: m['color_grade_summary'] as String? ?? 'Original',
      aspectRatioId: m['aspect_ratio_id'] as String? ?? '9:16',
      clipLabelsInOrder:
          (m['clip_labels_in_order'] as List<dynamic>? ?? []).map((e) => '$e').toList(),
      hook1Title: m['hook1_title'] as String? ?? '',
      hook2Title: m['hook2_title'] as String? ?? '',
      isApproved: m['is_approved'] as bool? ?? false,
      rationaleNotes:
          (m['rationale_notes'] as List<dynamic>? ?? []).map((e) => '$e').toList(),
    );
  }
}

/// Extension for 7th track category (Effects & Adjustments) without breaking existing tracks.
class TrackDefaults {
  TrackDefaults._();

  static const List<TrackType> standardEditorTracks = [
    TrackType.video,
    TrackType.overlay,
    TrackType.originalAudio,
    TrackType.music,
    TrackType.sfx,
    TrackType.captions,
    TrackType.effects,
  ];
}
