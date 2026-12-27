import '../models/editor_enums_and_specs.dart';
import '../models/timeline_models.dart';

/// Result of parsing a user's audio instructions across one or more videos.
class AudioInstructionAnalysis {
  const AudioInstructionAnalysis({
    required this.updatedPolicies,
    required this.clarifications,
    required this.auditLog,
  });

  final Map<String, VideoAudioPolicy> updatedPolicies;
  final List<AudioClarificationQuestion> clarifications;
  final List<String> auditLog;

  bool get isClearToProceed => clarifications.isEmpty;
}

/// CRITICAL SAFEGUARD: Intelligent Audio Policy Guard.
///
/// Guarantees:
/// 1. Original dialogue is NEVER automatically removed, muted, replaced, or modified.
/// 2. Parses per-video instructions strictly (e.g., Video 1 preserve original audio,
///    Video 2 keep original dialogue but replace background music).
/// 3. Raises clarification questions whenever audio intent is ambiguous or destructive.
class AudioPolicyGuard {
  const AudioPolicyGuard();

  AudioInstructionAnalysis evaluateInstructions({
    required String rawInstruction,
    required List<MediaAsset> videos,
    required Map<String, VideoAudioPolicy> currentPolicies,
  }) {
    final updated = <String, VideoAudioPolicy>{};
    final clarifications = <AudioClarificationQuestion>[];
    final audit = <String>[];

    final videoList = videos
        .where((a) => a.kind == MediaKind.video)
        .toList(growable: false);

    // Initialize every video strictly preserving original audio by default.
    for (var i = 0; i < videoList.length; i++) {
      final asset = videoList[i];
      final existing = currentPolicies[asset.id] ??
          VideoAudioPolicy(
            mediaAssetId: asset.id,
            videoLabel: 'Video ${i + 1} (${asset.displayName})',
            mode: AudioActionMode.preserveOriginal,
            preserveDialogueLocked: true,
          );
      updated[asset.id] = existing;
    }

    final normalized = rawInstruction.trim();
    if (normalized.isEmpty) {
      for (final asset in videoList) {
        final p = updated[asset.id]!;
        audit.add(
          '${p.videoLabel}: ${p.mode.label} (Dialogue ${p.preserveDialogueLocked ? "LOCKED" : "unlocked"})',
        );
      }
      return AudioInstructionAnalysis(
        updatedPolicies: updated,
        clarifications: clarifications,
        auditLog: audit,
      );
    }

    // Detect per-video clauses like "Video 1: ... Video 2: ..." or "clip 2 - ..."
    final perVideoMatches = _extractPerVideoClauses(normalized, videoList);

    if (perVideoMatches.isNotEmpty) {
      for (var i = 0; i < videoList.length; i++) {
        final asset = videoList[i];
        final clause = perVideoMatches[i + 1];
        if (clause == null || clause.trim().isEmpty) {
          final existing = updated[asset.id]!;
          audit.add(
            '${existing.videoLabel}: No change requested — keeping ${existing.mode.label}.',
          );
          continue;
        }
        _applyClauseToPolicy(
          clause: clause,
          asset: asset,
          index: i + 1,
          updated: updated,
          clarifications: clarifications,
          audit: audit,
        );
      }
    } else {
      // Global instruction without explicit "Video N" scoping.
      final globalIntent = _classifyClause(normalized);
      if (globalIntent == _ClauseIntent.ambiguousAudioChange ||
          (globalIntent.isDestructive && videoList.length > 1) ||
          (globalIntent == _ClauseIntent.replaceMusicOnly &&
              videoList.length > 1)) {
        for (var i = 0; i < videoList.length; i++) {
          final asset = videoList[i];
          final p = updated[asset.id]!;
          clarifications.add(
            AudioClarificationQuestion(
              mediaAssetId: asset.id,
              videoLabel: p.videoLabel,
              reason: globalIntent == _ClauseIntent.ambiguousAudioChange
                  ? 'Your instruction mentions changing audio, but does not specify whether to preserve original dialogue.'
                  : 'Multiple videos are in this project, and the instruction does not specify which video(s) should change audio.',
              question:
                  'How should audio be handled for ${p.videoLabel}?',
              suggestedOptions: const [
                AudioActionMode.preserveOriginal,
                AudioActionMode.keepDialogueReplaceBgm,
                AudioActionMode.keepDialogueAddBgm,
                AudioActionMode.enhanceDialogueOnly,
              ],
            ),
          );
          audit.add(
            '${p.videoLabel}: Awaiting clarification — original audio stays PROTECTED.',
          );
        }
      } else {
        for (var i = 0; i < videoList.length; i++) {
          _applyClauseToPolicy(
            clause: normalized,
            asset: videoList[i],
            index: i + 1,
            updated: updated,
            clarifications: clarifications,
            audit: audit,
          );
        }
      }
    }

    return AudioInstructionAnalysis(
      updatedPolicies: updated,
      clarifications: clarifications,
      auditLog: audit,
    );
  }

  /// Validates that an export or AI edit does not silently violate dialogue locks.
  List<AudioClarificationQuestion> auditBeforeExport({
    required List<TimelineClip> videoClips,
    required Map<String, VideoAudioPolicy> policies,
  }) {
    final questions = <AudioClarificationQuestion>[];
    final seenAssets = <String>{};

    for (final clip in videoClips) {
      if (!seenAssets.add(clip.mediaAssetId)) continue;
      final policy = policies[clip.mediaAssetId];
      if (policy == null) continue;

      final wantsDestructive = policy.mode.requiresExplicitConsent ||
          (clip.isMuted && clip.isDialogueProtected);

      if (wantsDestructive && !policy.explicitlyConfirmed) {
        questions.add(
          AudioClarificationQuestion(
            mediaAssetId: clip.mediaAssetId,
            videoLabel: policy.videoLabel,
            reason:
                'Original dialogue is marked protected, but the selected mode (${policy.mode.label}) would remove or mute it.',
            question:
                'Confirm audio change for ${policy.videoLabel} before exporting:',
            suggestedOptions: const [
              AudioActionMode.preserveOriginal,
              AudioActionMode.keepDialogueReplaceBgm,
              AudioActionMode.replaceAllAudio,
              AudioActionMode.muteAll,
            ],
          ),
        );
      }
    }
    return questions;
  }

  /// Generates a human-readable audit checklist for the Export screen.
  String summarizeExportAudioAudit({
    required List<MediaAsset> assets,
    required Map<String, VideoAudioPolicy> policies,
  }) {
    final lines = <String>[];
    final videos = assets.where((a) => a.kind == MediaKind.video).toList();
    for (var i = 0; i < videos.length; i++) {
      final asset = videos[i];
      final policy = policies[asset.id];
      if (policy == null) {
        lines.add('Video ${i + 1} (${asset.displayName}): Preserve original audio');
      } else {
        final lockTag =
            policy.preserveDialogueLocked ? 'Dialogue LOCKED' : 'Confirmed Override';
        lines.add(
          '${policy.videoLabel}: ${policy.mode.label} [$lockTag]',
        );
      }
    }
    return lines.isEmpty ? 'No video clips' : lines.join(' | ');
  }

  Map<int, String> _extractPerVideoClauses(
    String input,
    List<MediaAsset> videos,
  ) {
    final result = <int, String>{};
    // Match patterns like "Video 1: ...", "video 2 - ...", "clip 1: ...", "V1: ..."
    final regex = RegExp(
      r'(?:video|clip|v)\s*(\d+)\s*[:\-–—]\s*',
      caseSensitive: false,
    );
    final matches = regex.allMatches(input).toList();
    if (matches.isEmpty) return result;

    for (var i = 0; i < matches.length; i++) {
      final current = matches[i];
      final videoNum = int.tryParse(current.group(1) ?? '');
      if (videoNum == null || videoNum < 1 || videoNum > videos.length) {
        continue;
      }
      final start = current.end;
      final end =
          i + 1 < matches.length ? matches[i + 1].start : input.length;
      final clause = input.substring(start, end).trim();
      result[videoNum] = clause.replaceAll(RegExp(r'[.;,\n]+$'), '').trim();
    }
    return result;
  }

  void _applyClauseToPolicy({
    required String clause,
    required MediaAsset asset,
    required int index,
    required Map<String, VideoAudioPolicy> updated,
    required List<AudioClarificationQuestion> clarifications,
    required List<String> audit,
  }) {
    final current = updated[asset.id]!;
    final intent = _classifyClause(clause);

    switch (intent) {
      case _ClauseIntent.preserveOriginal:
        updated[asset.id] = current.copyWith(
          mode: AudioActionMode.preserveOriginal,
          preserveDialogueLocked: true,
          userInstruction: clause,
          explicitlyConfirmed: true,
        );
        audit.add(
          'Video $index (${asset.displayName}): PRESERVE original audio untouched.',
        );
      case _ClauseIntent.keepDialogueReplaceBgm:
        updated[asset.id] = current.copyWith(
          mode: AudioActionMode.keepDialogueReplaceBgm,
          preserveDialogueLocked: true,
          userInstruction: clause,
          explicitlyConfirmed: true,
        );
        audit.add(
          'Video $index (${asset.displayName}): KEEP original dialogue, replace BGM only.',
        );
      case _ClauseIntent.keepDialogueAddBgm:
        updated[asset.id] = current.copyWith(
          mode: AudioActionMode.keepDialogueAddBgm,
          preserveDialogueLocked: true,
          userInstruction: clause,
          explicitlyConfirmed: true,
        );
        audit.add(
          'Video $index (${asset.displayName}): KEEP original dialogue, add ducked BGM.',
        );
      case _ClauseIntent.enhanceDialogueOnly:
        updated[asset.id] = current.copyWith(
          mode: AudioActionMode.enhanceDialogueOnly,
          preserveDialogueLocked: true,
          noiseReductionStrength:
              current.noiseReductionStrength > 0 ? current.noiseReductionStrength : 0.45,
          userInstruction: clause,
          explicitlyConfirmed: true,
        );
        audit.add(
          'Video $index (${asset.displayName}): KEEP dialogue, apply gentle noise cleanup.',
        );
      case _ClauseIntent.replaceAllExplicit:
        updated[asset.id] = current.copyWith(
          mode: AudioActionMode.replaceAllAudio,
          preserveDialogueLocked: false,
          userInstruction: clause,
          explicitlyConfirmed: false,
        );
        clarifications.add(
          AudioClarificationQuestion(
            mediaAssetId: asset.id,
            videoLabel: current.videoLabel,
            reason:
                'Replacing the entire audio track will remove original dialogue.',
            question:
                'Please confirm: Do you really want to replace ALL audio including dialogue on Video $index (${asset.displayName})?',
            suggestedOptions: const [
              AudioActionMode.keepDialogueReplaceBgm,
              AudioActionMode.preserveOriginal,
              AudioActionMode.replaceAllAudio,
            ],
          ),
        );
        audit.add(
          'Video $index (${asset.displayName}): Pending explicit confirmation before replacing dialogue.',
        );
      case _ClauseIntent.muteAllExplicit:
        updated[asset.id] = current.copyWith(
          mode: AudioActionMode.muteAll,
          preserveDialogueLocked: false,
          userInstruction: clause,
          explicitlyConfirmed: false,
        );
        clarifications.add(
          AudioClarificationQuestion(
            mediaAssetId: asset.id,
            videoLabel: current.videoLabel,
            reason: 'Muting will silence original dialogue on this video.',
            question:
                'Confirm muting Video $index (${asset.displayName}), or choose to keep dialogue?',
            suggestedOptions: const [
              AudioActionMode.preserveOriginal,
              AudioActionMode.muteAll,
            ],
          ),
        );
        audit.add(
          'Video $index (${asset.displayName}): Pending explicit confirmation before muting.',
        );
      case _ClauseIntent.replaceMusicOnly:
        updated[asset.id] = current.copyWith(
          mode: AudioActionMode.keepDialogueReplaceBgm,
          preserveDialogueLocked: true,
          userInstruction: clause,
          explicitlyConfirmed: true,
        );
        audit.add(
          'Video $index (${asset.displayName}): Replacing BGM only; original dialogue kept LOCKED.',
        );
      case _ClauseIntent.ambiguousAudioChange:
        clarifications.add(
          AudioClarificationQuestion(
            mediaAssetId: asset.id,
            videoLabel: current.videoLabel,
            reason:
                'Ambiguous audio instruction ("$clause"). Original dialogue is protected by default.',
            question:
                'What should happen to the original dialogue in Video $index (${asset.displayName})?',
            suggestedOptions: const [
              AudioActionMode.preserveOriginal,
              AudioActionMode.keepDialogueReplaceBgm,
              AudioActionMode.keepDialogueAddBgm,
              AudioActionMode.replaceAllAudio,
            ],
          ),
        );
        audit.add(
          'Video $index (${asset.displayName}): Ambiguous instruction — keeping original audio until clarified.',
        );
      case _ClauseIntent.noAudioMention:
        audit.add(
          'Video $index (${asset.displayName}): No audio edit requested — original audio preserved.',
        );
    }
  }

  _ClauseIntent _classifyClause(String raw) {
    final s = raw.toLowerCase();

    final mentionsKeepDialogue = RegExp(
      r'(keep|preserve|retain|protect|don.?t touch|do not touch|unchanged|same|unna|unchandi|marchoddu).*(original\s+)?(dialogue|dialog|voice|speech|audio|sound|maata|voiceover)',
    ).hasMatch(s) ||
        RegExp(r'(dialogue|voice|speech).*(keep|preserve|intact|unchanged)').hasMatch(s);

    final mentionsPreserveAll = RegExp(
      r'(preserve|keep|retain|don.?t touch|do not remove|leave|protect).*(original\s+)?(audio|sound)',
    ).hasMatch(s) &&
        !RegExp(r'(replace|change|swap|new|remove).*(bgm|background music|music|song)').hasMatch(s);

    final mentionsReplaceBgm = RegExp(
      r'(replace|change|swap|new|remove|update).*(bgm|background\s*music|bg\s*music|music\s*bed|song)',
    ).hasMatch(s);

    final mentionsAddBgm = RegExp(
      r'(add|put|mix|layer|overlay).*(bgm|background\s*music|music|beat|song)',
    ).hasMatch(s);

    final mentionsEnhance = RegExp(
      r'(noise|clean|denoise|enhance|clear|boost|clarity|loudness)',
    ).hasMatch(s);

    final mentionsMute = RegExp(r'\b(mute|silent|silence\s+audio|remove\s+all\s+audio)\b').hasMatch(s);

    final mentionsReplaceAll = RegExp(
      r'(replace|overwrite|remove|delete|drop)\s+(all|entire|full|whole|original)\s+(audio|sound|dialogue|voice)',
    ).hasMatch(s);

    final mentionsGenericAudioChange = RegExp(
      r'\b(change\s+audio|replace\s+audio|fix\s+audio|edit\s+audio|new\s+audio|swap\s+audio|audio\s+marchu)\b',
    ).hasMatch(s);

    if (mentionsKeepDialogue && mentionsReplaceBgm) {
      return _ClauseIntent.keepDialogueReplaceBgm;
    }
    if (mentionsKeepDialogue && mentionsAddBgm) {
      return _ClauseIntent.keepDialogueAddBgm;
    }
    if (mentionsKeepDialogue && mentionsEnhance) {
      return _ClauseIntent.enhanceDialogueOnly;
    }
    if (mentionsPreserveAll) {
      return _ClauseIntent.preserveOriginal;
    }
    if (mentionsReplaceAll) {
      return _ClauseIntent.replaceAllExplicit;
    }
    if (mentionsMute) {
      return _ClauseIntent.muteAllExplicit;
    }
    if (mentionsReplaceBgm) {
      return _ClauseIntent.replaceMusicOnly;
    }
    if (mentionsAddBgm) {
      return _ClauseIntent.keepDialogueAddBgm;
    }
    if (mentionsEnhance) {
      return _ClauseIntent.enhanceDialogueOnly;
    }
    if (mentionsGenericAudioChange) {
      return _ClauseIntent.ambiguousAudioChange;
    }
    return _ClauseIntent.noAudioMention;
  }
}

enum _ClauseIntent {
  preserveOriginal,
  keepDialogueReplaceBgm,
  keepDialogueAddBgm,
  enhanceDialogueOnly,
  replaceMusicOnly,
  replaceAllExplicit,
  muteAllExplicit,
  ambiguousAudioChange,
  noAudioMention;

  bool get isDestructive =>
      this == replaceAllExplicit || this == muteAllExplicit;
}
