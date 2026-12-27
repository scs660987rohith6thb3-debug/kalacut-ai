import 'package:uuid/uuid.dart';
import '../../core/constants/app_constants.dart';
import '../models/studio_models.dart';
import '../models/timeline_models.dart';

/// Translates natural-language editing instructions into validated, target-scoped,
/// safety-checked, undoable [EdlPatchProposal] operations without mutating source files
/// or removing original dialogue automatically.
class EdlPatchEngine {
  const EdlPatchEngine();

  EdlPatchProposal interpret({
    required String rawCommand,
    required List<TimelineClip> videoClips,
    required TimelineClip? selectedClip,
    required int totalDurationMs,
    ReferenceStyleProfile? activeStyleProfile,
  }) {
    final cmd = rawCommand.trim();
    final lower = cmd.toLowerCase();
    final id = const Uuid().v4();

    if (cmd.isEmpty) {
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.unsupported,
        title: 'Enter an editing instruction',
        rationale: 'Describe a specific edit such as trimming pauses, speeding up pacing, switching to 9:16, or grading color.',
        affectedScope: 'No changes',
      );
    }

    final scopedToSelected = selectedClip != null &&
        (lower.contains('selected') ||
            lower.contains('this clip') ||
            lower.contains('only this'));

    final scopeLabel = scopedToSelected
        ? 'Selected clip: ${selectedClip.label}'
        : (videoClips.isEmpty
            ? 'Project settings'
            : 'All ${videoClips.length} video clip(s)');

    // 1. Undo command
    if (lower.contains('undo')) {
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.undoLastEdit,
        title: 'Undo previous edit',
        rationale: 'Reverts the timeline to the snapshot saved before the last operation.',
        affectedScope: 'Timeline history',
      );
    }

    // 2. Safety gate: block ambiguous or destructive dialogue deletion/muting/replacement!
    final mentionsDeleteOrMute = RegExp(
      r'\b(delete|remove|mute|replace|strip|drop)\b',
    ).hasMatch(lower);
    final mentionsAudioOrVoice = RegExp(
      r'\b(dialogue|voice|speech|original audio|audio)\b',
    ).hasMatch(lower);
    final explicitlyPreserves = lower.contains('keep') ||
        lower.contains('preserve') ||
        lower.contains('underneath');

    if (mentionsDeleteOrMute &&
        mentionsAudioOrVoice &&
        !explicitlyPreserves &&
        !lower.contains('pause') &&
        !lower.contains('silence')) {
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.clarificationRequired,
        title: 'Clarification needed for original audio',
        rationale:
            'Steeve Flashedits protects original dialogue by default and will not mute, remove, or replace spoken audio without explicit per-clip confirmation.',
        affectedScope: scopeLabel,
        targetClipId: scopedToSelected ? selectedClip.id : null,
        isDestructive: true,
        requiresClarification: true,
        clarificationPrompt:
            'Do you want to preserve original dialogue and only adjust/replace background music, or explicitly modify original audio on $scopeLabel?',
      );
    }

    // 3. Explicit dialogue protection reinforcement
    if (lower.contains('keep') && (lower.contains('dialogue') || lower.contains('original audio'))) {
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.preserveDialogue,
        title: 'Lock & preserve original dialogue',
        rationale: 'Locks dialogue protection flags across target video clips so future edits never overwrite speech.',
        affectedScope: scopeLabel,
        targetClipId: scopedToSelected ? selectedClip.id : null,
      );
    }

    // 4. Silence / pause removal
    if (lower.contains('pause') || lower.contains('silence') || lower.contains('dead air')) {
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.removePauses,
        title: 'Remove silent pauses (reversible)',
        rationale: 'Tightens dead air between detected speech segments using Silero VAD without cutting inside spoken dialogue.',
        affectedScope: videoClips.isEmpty ? 'No clips yet' : 'Main video track (${videoClips.length} clips)',
        affectedStartMs: 0,
        affectedEndMs: totalDurationMs,
      );
    }

    // 5. Opening hook
    if (lower.contains('hook') || lower.contains('opening')) {
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.addOpeningHook,
        title: 'Create opening Hook 1 & Hook 2',
        rationale: 'Places a scroll-stopping Hook 1 on the opening beat and a curiosity-bridge Hook 2 from your highest-energy segment.',
        affectedScope: 'Opening 0:00–0:03 + mid-video hook marker',
        affectedStartMs: 0,
        affectedEndMs: totalDurationMs.clamp(0, 3000),
      );
    }

    // 6. Shorten to target duration FIRST (prevents 'shorten' matching 'short' reel!)
    final secMatch = RegExp(r'(\d+)\s*(?:s|sec|second|seconds)\b').firstMatch(lower);
    if ((lower.contains('shorten') || lower.contains('trim to') || lower.contains('cut to')) &&
        secMatch != null) {
      final secs = (int.tryParse(secMatch.group(1)!) ?? 30).clamp(5, 600);
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.shortenToDuration,
        title: 'Shorten edit to ${secs}s',
        rationale: 'Proportionally trims excess tail time across video clips to reach ~${secs}s while preserving clip order.',
        affectedScope: 'All ${videoClips.length} video clip(s)',
        affectedStartMs: 0,
        affectedEndMs: secs * 1000,
        targetDurationMs: secs * 1000,
      );
    }

    // 7. Aspect ratio switch (strict word boundaries)
    if (RegExp(r'\b(9:16|vertical|reel|reels|short|shorts)\b').hasMatch(lower)) {
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.setAspectRatio,
        title: 'Switch canvas to 9:16 Vertical',
        rationale: 'Updates project output dimensions to 9:16 portrait while keeping clips editable.',
        affectedScope: 'Project canvas',
        targetAspectRatio: VideoAspectRatio.vertical9x16,
      );
    }
    if (RegExp(r'\b(16:9|landscape|youtube)\b').hasMatch(lower)) {
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.setAspectRatio,
        title: 'Switch canvas to 16:9 Landscape',
        rationale: 'Updates project output dimensions to 16:9 widescreen.',
        affectedScope: 'Project canvas',
        targetAspectRatio: VideoAspectRatio.landscape16x9,
      );
    }
    if (RegExp(r'\b(1:1|square)\b').hasMatch(lower)) {
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.setAspectRatio,
        title: 'Switch canvas to 1:1 Square',
        rationale: 'Updates project output dimensions to 1:1 square.',
        affectedScope: 'Project canvas',
        targetAspectRatio: VideoAspectRatio.square1x1,
      );
    }

    // 7. Reference pacing
    if (lower.contains('reference') && (lower.contains('pacing') || lower.contains('style') || lower.contains('match'))) {
      final profileDesc = activeStyleProfile != null
          ? '${activeStyleProfile.name} (${activeStyleProfile.cutsPerMinute.toStringAsFixed(0)} cuts/min, ${activeStyleProfile.pacingLabel})'
          : 'saved reference style metrics';
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.applyReferencePacing,
        title: 'Apply reference video style & pacing',
        rationale: 'Matches shot rhythm, transition style, and color mood from $profileDesc without replacing your dialogue.',
        affectedScope: scopeLabel,
        lutPresetId: activeStyleProfile?.suggestedLut.replaceAll('.cube', '') ?? 'warm_cinema',
      );
    }

    // 8. Faster / slower pacing
    if (lower.contains('fast') || lower.contains('quicker') || lower.contains('energetic') || lower.contains('speed up')) {
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.speedUpPacing,
        title: 'Increase clip pacing (1.15×)',
        rationale: 'Gently accelerates target clip playback to tighten energy while preserving pitch/readability.',
        affectedScope: scopeLabel,
        targetClipId: scopedToSelected ? selectedClip.id : null,
        affectedStartMs: scopedToSelected ? selectedClip.timelineStartMs : 0,
        affectedEndMs: scopedToSelected ? selectedClip.timelineEndMs : totalDurationMs,
        speedMultiplier: 1.15,
      );
    }

    // 9. Cinematic color grade
    if (lower.contains('cinematic') || lower.contains('color') || lower.contains('colour') || lower.contains('grade') || lower.contains('lut')) {
      final preset = lower.contains('moody') || lower.contains('dark')
          ? 'moody_noir'
          : (lower.contains('teal') ? 'teal_orange' : (lower.contains('vintage') ? 'vintage_film' : 'warm_cinema'));
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.cinematicColorGrade,
        title: 'Apply ${preset.replaceAll('_', ' ')} look',
        rationale: 'Applies a calibrated 3D LUT and subtle cinematic tone curve to the target clip(s).',
        affectedScope: scopeLabel,
        targetClipId: scopedToSelected ? selectedClip.id : null,
        lutPresetId: preset,
      );
    }

    // 11. Zoom in on important moments
    if (lower.contains('zoom')) {
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.zoomKeyMoment,
        title: 'Add subtle zoom-in emphasis',
        rationale: 'Applies a gentle 1.0→1.12 push-in transition on the target clip to emphasize key dialogue.',
        affectedScope: scopeLabel,
        targetClipId: scopedToSelected ? selectedClip.id : null,
      );
    }

    // 12. Captions to spoken words
    if (lower.contains('caption') || lower.contains('subtitle') || lower.contains('transcribe')) {
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.generateWordCaptions,
        title: 'Generate editable word-level captions',
        rationale: 'Runs the bundled offline multilingual speech engine to build editable caption cues and word highlights.',
        affectedScope: 'Captions track (T1)',
      );
    }

    // 13. Background music underneath dialogue
    if (lower.contains('music') || lower.contains('bgm') || lower.contains('song')) {
      return EdlPatchProposal(
        id: id,
        instruction: cmd,
        action: EdlPatchAction.addBackgroundMusicHint,
        title: 'Add background music track (ducked)',
        rationale: 'Opens local audio selection to add music on track A2 underneath protected dialogue.',
        affectedScope: 'Music track (A2)',
      );
    }

    return EdlPatchProposal(
      id: id,
      instruction: cmd,
      action: EdlPatchAction.unsupported,
      title: 'Instruction needs more detail',
      rationale:
          'Try a concrete edit such as: "Remove pauses", "Make the edit faster", "Apply cinematic color", "Switch to 9:16", "Shorten to 30 seconds", or "Create an opening hook".',
      affectedScope: 'No changes',
    );
  }
}
