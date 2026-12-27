import 'dart:math' as math;
import 'package:uuid/uuid.dart';
import '../models/analysis_and_director_models.dart';
import '../models/editor_enums_and_specs.dart';
import '../models/timeline_models.dart';
import 'audio_policy_guard.dart';
import 'beat_detection_engine.dart';
import 'color_grade_presets.dart';
import 'two_hook_engine.dart';

/// Offline AI Director Engine.
///
/// Orchestrates:
/// 1. Multi-video scene, emotion, dialogue & audio-stem inspection.
/// 2. User concept intent parsing (cinematic, fast viral reel, story/vlog, devotional/warm, documentary).
/// 3. Reference video matching (pacing cut length, BPM rhythm, color mood/LUT).
/// 4. Strict AudioPolicyGuard enforcement — NEVER modifies original dialogue without clear consent.
/// 5. Two-Hook Engine placement (Hook 1 scroll-stop + Hook 2 curiosity bridge).
/// 6. Fully editable timeline cut plan synchronized to detected music beats & silence removal.
class AiDirectorEngine {
  const AiDirectorEngine({
    AudioPolicyGuard? audioGuard,
    TwoHookEngine? hookEngine,
    BeatDetectionEngine? beatEngine,
  })  : _audioGuard = audioGuard ?? const AudioPolicyGuard(),
        _hookEngine = hookEngine ?? const TwoHookEngine(),
        _beatEngine = beatEngine ?? const BeatDetectionEngine();

  final AudioPolicyGuard _audioGuard;
  final TwoHookEngine _hookEngine;
  final BeatDetectionEngine _beatEngine;

  AiDirectorPlan buildEditablePlan({
    required EditorProject project,
    required List<MediaAsset> assets,
    required Map<String, MediaAnalysisReport> analyses,
    required List<CaptionCue> captions,
    required Map<String, VideoAudioPolicy> currentAudioPolicies,
    required String userConceptPrompt,
    String audioInstructionPrompt = '',
    MediaAsset? referenceVideo,
    bool removeSilences = true,
    bool syncToBeats = true,
  }) {
    final videos = assets.where((a) => a.kind == MediaKind.video).toList();
    final refReport =
        referenceVideo != null ? analyses[referenceVideo.id] : null;

    // 1. Evaluate strict audio rules FIRST (raises clarifications if ambiguous!).
    final combinedAudioPrompt = audioInstructionPrompt.trim().isNotEmpty
        ? audioInstructionPrompt.trim()
        : userConceptPrompt;
    final audioEvaluation = _audioGuard.evaluateInstructions(
      rawInstruction: combinedAudioPrompt,
      videos: videos,
      currentPolicies: currentAudioPolicies,
    );

    // 2. Infer pacing & visual grade from concept + optional reference video.
    final style = _inferPacingAndGrade(
      concept: userConceptPrompt,
      referenceReport: refReport,
    );

    // 3. Gather beat grid (prefer reference video BPM/beats if supplied, else first video beats).
    final beatSource = refReport?.beatMarkers.isNotEmpty == true
        ? refReport!.beatMarkers
        : videos
            .map((v) => analyses[v.id]?.beatMarkers ?? const <BeatMarker>[])
            .firstWhere((list) => list.isNotEmpty, orElse: () => const []);

    // 4. Generate content-grounded Two-Hook Engine anchors.
    final hooks = _hookEngine.generateHooks(
      assets: videos,
      analyses: analyses,
      captions: captions,
      conceptPrompt: userConceptPrompt,
    );

    // 5. Build editable clip cut plan preserving speech segments & syncing cuts to beats.
    final plannedClips = <PlannedClipEdit>[];
    final rationale = <String>[
      'Pacing mode: ${style.pacingLabel} (~${(style.targetCutMs / 1000).toStringAsFixed(1)}s per shot).',
      'Color look: ${ColorGradePresets.byId(style.grade.presetId).name}.',
    ];
    if (refReport != null) {
      rationale.add(
        'Matched reference video "${referenceVideo!.displayName}": '
        'avg cut ${(refReport.avgCutDurationMs / 1000).toStringAsFixed(1)}s, '
        '${refReport.estimatedBpm.round()} BPM, LUT ${refReport.suggestedLut}.',
      );
    }

    for (var vi = 0; vi < videos.length; vi++) {
      final asset = videos[vi];
      final report = analyses[asset.id];
      final policy = audioEvaluation.updatedPolicies[asset.id];

      if (report == null || report.speechSegments.isEmpty) {
        // Whole clip kept cleanly, subdivided smoothly if very long.
        final cutSlices = _sliceByTargetDuration(
          durationMs: math.max(1000, asset.durationMs),
          targetMs: style.targetCutMs,
          beats: syncToBeats ? beatSource : const [],
        );
        for (var ci = 0; ci < cutSlices.length; ci++) {
          final slice = cutSlices[ci];
          plannedClips.add(
            PlannedClipEdit(
              mediaAssetId: asset.id,
              label: '${asset.displayName} #${ci + 1}',
              sourceStartMs: slice.start,
              sourceEndMs: slice.end,
              transitionIn: _pickTransition(ci, style.pacingId),
              colorGrade: style.grade,
              emotionTag: report?.dominantEmotion ?? 'neutral',
              reason: ci == 0
                  ? 'Opening shot (${policy?.mode.label ?? "Preserve Audio"})'
                  : 'Rhythmic cut aligned to ${style.pacingLabel}',
              hookTag: vi == 0 && ci == 0 ? 'hook1' : null,
              reframeKeyframes: report?.reframeKeyframes ?? const [],
            ),
          );
        }
        continue;
      }

      // Use real VAD speech segments to remove dead silence while NEVER cutting inside dialogue.
      final activeRanges = removeSilences
          ? report.speechSegments
              .where((s) => s.isSpeech && s.durationMs >= 250)
              .map((s) => (start: s.startMs, end: s.endMs))
              .toList()
          : [(start: 0, end: asset.durationMs)];

      final rangesToUse = activeRanges.isNotEmpty
          ? activeRanges
          : [(start: 0, end: math.max(1000, asset.durationMs))];

      int clipIndex = 0;
      for (final range in rangesToUse) {
        var endMs = range.end;
        if (syncToBeats && beatSource.isNotEmpty) {
          endMs = _beatEngine
              .snapToBeat(endMs, beatSource, toleranceMs: 160)
              .clamp(range.start + 350, asset.durationMs);
        }
        final matchingScene = report.scenes.firstWhere(
          (s) => s.startMs <= range.start && s.endMs >= range.start,
          orElse: () => SceneSegment(index: 0, startMs: range.start, endMs: endMs),
        );
        final isHook1 =
            hooks.hook1.sourceClipId == asset.id &&
            (hooks.hook1.sourceStartMs >= range.start &&
                hooks.hook1.sourceStartMs <= endMs);
        final isHook2 =
            !isHook1 &&
            hooks.hook2.sourceClipId == asset.id &&
            (hooks.hook2.sourceStartMs >= range.start &&
                hooks.hook2.sourceStartMs <= endMs);

        plannedClips.add(
          PlannedClipEdit(
            mediaAssetId: asset.id,
            label: '${asset.displayName} • ${matchingScene.emotion}',
            sourceStartMs: range.start,
            sourceEndMs: math.max(range.start + 300, endMs),
            transitionIn: _pickTransition(clipIndex, style.pacingId),
            colorGrade: style.grade,
            emotionTag: matchingScene.emotion,
            hookTag: isHook1 ? 'hook1' : (isHook2 ? 'hook2' : null),
            reason: isHook1
                ? 'Hook 1 (Scroll Stopper) — kept full dialogue intact'
                : (isHook2
                    ? 'Hook 2 (Curiosity Bridge) — emotional tension'
                    : 'Active speech preserved, silence trimmed'),
            reframeKeyframes: report.reframeKeyframes
                .where((k) => k.timeMs >= range.start && k.timeMs <= endMs)
                .toList(),
          ),
        );
        clipIndex++;
      }
    }

    if (plannedClips.isNotEmpty) {
      rationale.add(
        'Generated ${plannedClips.length} editable clips across ${videos.length} source video(s). '
        'Every cut, transition, caption, grade, and audio track remains editable.',
      );
    }

    return AiDirectorPlan(
      id: const Uuid().v4(),
      projectId: project.id,
      conceptSummary: userConceptPrompt.trim().isEmpty
          ? 'Auto-paced engaging story cut with preserved original dialogue'
          : userConceptPrompt.trim(),
      pacingStyle: style.pacingId,
      targetCutDurationMs: style.targetCutMs,
      recommendedGrade: style.grade,
      hook1: hooks.hook1,
      hook2: hooks.hook2,
      rationaleNotes: rationale,
      audioPolicySummary: audioEvaluation.auditLog,
      clarificationQuestions: audioEvaluation.clarifications,
      suggestedClips: plannedClips,
      beatMarkers: beatSource,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
      referenceApplied: refReport != null,
    );
  }

  /// Converts an approved AI Director Plan into editable `TimelineClip`s.
  List<TimelineClip> materializeClips({
    required AiDirectorPlan plan,
    required String projectId,
    required String videoTrackId,
    required Map<String, VideoAudioPolicy> policies,
    required Map<String, MediaAnalysisReport> analyses,
  }) {
    final out = <TimelineClip>[];
    int cursorMs = 0;

    for (final edit in plan.suggestedClips) {
      final policy = policies[edit.mediaAssetId];
      final peaks = analyses[edit.mediaAssetId]?.waveformPeaks ?? const [];
      final clip = TimelineClip(
        id: const Uuid().v4(),
        projectId: projectId,
        trackId: videoTrackId,
        mediaAssetId: edit.mediaAssetId,
        label: edit.label,
        timelineStartMs: cursorMs,
        sourceStartMs: edit.sourceStartMs,
        sourceEndMs: edit.sourceEndMs,
        speed: edit.speed,
        volume: policy?.dialogueVolume ?? 1.0,
        isMuted: policy?.mode == AudioActionMode.muteAll &&
            (policy?.explicitlyConfirmed ?? false),
        isDialogueProtected: policy?.preserveDialogueLocked ?? true,
        fadeInMs: policy?.fadeInMs ?? 0,
        fadeOutMs: policy?.fadeOutMs ?? 0,
        noiseReduction: policy?.noiseReductionStrength ?? 0.0,
        transitionIn: edit.transitionIn,
        colorGrade: edit.colorGrade,
        reframeKeyframes: edit.reframeKeyframes,
        hookTag: edit.hookTag,
        emotionTag: edit.emotionTag,
        waveformPeaks: peaks,
      );
      out.add(clip);
      cursorMs = clip.timelineEndMs;
    }

    return out;
  }

  ({String pacingId, String pacingLabel, int targetCutMs, ColorGradeSpec grade})
      _inferPacingAndGrade({
    required String concept,
    MediaAnalysisReport? referenceReport,
  }) {
    final s = concept.toLowerCase();

    String pacingId = 'rhythmic_story';
    String pacingLabel = 'Rhythmic Story';
    int targetCutMs = 2600;
    ColorGradePreset preset = ColorGradePresets.byId('vibrant_andhra');

    if (RegExp(r'(viral|reel|short|fast|hype|energy|promo|teaser|beat|mass)').hasMatch(s)) {
      pacingId = 'fast_viral';
      pacingLabel = 'Fast Viral Reel';
      targetCutMs = 1700;
      preset = ColorGradePresets.byId('teal_orange');
    } else if (RegExp(r'(cinema|cinematic|film|movie|moody|noir|thriller|dark|mystery)').hasMatch(s)) {
      pacingId = 'cinematic';
      pacingLabel = 'Cinematic Drama';
      targetCutMs = 3400;
      preset = RegExp(r'(noir|b&w|black and white|dark|mystery)').hasMatch(s)
          ? ColorGradePresets.byId('moody_noir')
          : ColorGradePresets.byId('teal_orange');
    } else if (RegExp(r'(wedding|family|warm|vintage|memory|emotional|vlog|travel|temple|festival)').hasMatch(s)) {
      pacingId = 'rhythmic_story';
      pacingLabel = 'Warm Story';
      targetCutMs = 2800;
      preset = RegExp(r'(vintage|retro|old|classic)').hasMatch(s)
          ? ColorGradePresets.byId('vintage_film')
          : ColorGradePresets.byId('warm_cinema');
    } else if (RegExp(r'(documentary|tutorial|review|news|podcast|talk|explain|tech|education)').hasMatch(s)) {
      pacingId = 'documentary';
      pacingLabel = 'Clean Documentary / Talk';
      targetCutMs = 4200;
      preset = ColorGradePresets.byId('clean_daylight');
    }

    if (referenceReport != null) {
      targetCutMs = referenceReport.avgCutDurationMs.clamp(1200, 5000);
      final lutPreset = ColorGradePresets.all.firstWhere(
        (p) => p.spec.lutAssetName == referenceReport.suggestedLut,
        orElse: () => preset,
      );
      preset = lutPreset;
    }

    return (
      pacingId: pacingId,
      pacingLabel: pacingLabel,
      targetCutMs: targetCutMs,
      grade: preset.spec,
    );
  }

  List<({int start, int end})> _sliceByTargetDuration({
    required int durationMs,
    required int targetMs,
    required List<BeatMarker> beats,
  }) {
    if (durationMs <= targetMs * 1.4) {
      return [(start: 0, end: durationMs)];
    }
    final out = <({int start, int end})>[];
    int cursor = 0;
    while (cursor < durationMs) {
      var next = math.min(durationMs, cursor + targetMs);
      if (beats.isNotEmpty && next < durationMs) {
        next = _beatEngine
            .snapToBeat(next, beats, toleranceMs: 220)
            .clamp(cursor + 800, durationMs);
      }
      if (durationMs - next < 900) next = durationMs;
      out.add((start: cursor, end: next));
      cursor = next;
    }
    return out;
  }

  TransitionSpec _pickTransition(int index, String pacingId) {
    if (index == 0) return const TransitionSpec(type: TransitionType.none);
    return switch (pacingId) {
      'fast_viral' => TransitionSpec(
          type: index.isEven ? TransitionType.smoothLeft : TransitionType.zoomIn,
          durationMs: 320,
        ),
      'cinematic' => const TransitionSpec(
          type: TransitionType.fadeBlack,
          durationMs: 550,
        ),
      'documentary' => const TransitionSpec(
          type: TransitionType.fade,
          durationMs: 300,
        ),
      _ => TransitionSpec(
          type: index.isEven ? TransitionType.fade : TransitionType.dissolve,
          durationMs: 420,
        ),
    };
  }
}
