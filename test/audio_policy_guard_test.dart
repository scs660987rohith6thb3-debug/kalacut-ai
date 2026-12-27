import 'package:flutter_test/flutter_test.dart';
import 'package:kalacut_ai/domain/models/editor_enums_and_specs.dart';
import 'package:kalacut_ai/domain/models/timeline_models.dart';
import 'package:kalacut_ai/domain/services/audio_policy_guard.dart';

void main() {
  const guard = AudioPolicyGuard();

  MediaAsset makeVideo(String id, String name) => MediaAsset(
        id: id,
        projectId: 'p1',
        filePath: '/tmp/$name',
        displayName: name,
        kind: MediaKind.video,
        durationMs: 10000,
        importedAtMs: 0,
      );

  group('AudioPolicyGuard — CRITICAL audio preservation', () {
    test('handles exact per-video rule: V1 preserve, V2 keep dialogue replace BGM', () {
      final v1 = makeVideo('v1', 'clip1.mp4');
      final v2 = makeVideo('v2', 'clip2.mp4');

      final res = guard.evaluateInstructions(
        rawInstruction:
            'Video 1: Preserve original audio. Video 2: Keep original dialogue but replace background music.',
        videos: [v1, v2],
        currentPolicies: const {},
      );

      expect(res.isClearToProceed, isTrue);
      expect(res.clarifications, isEmpty);

      final p1 = res.updatedPolicies['v1']!;
      expect(p1.mode, AudioActionMode.preserveOriginal);
      expect(p1.preserveDialogueLocked, isTrue);

      final p2 = res.updatedPolicies['v2']!;
      expect(p2.mode, AudioActionMode.keepDialogueReplaceBgm);
      expect(p2.preserveDialogueLocked, isTrue);
    });

    test('asks for clarification when instruction is ambiguous', () {
      final v1 = makeVideo('v1', 'interview.mp4');
      final res = guard.evaluateInstructions(
        rawInstruction: 'Change audio to something better',
        videos: [v1],
        currentPolicies: const {},
      );

      expect(res.isClearToProceed, isFalse);
      expect(res.clarifications, hasLength(1));
      // Default policy must stay protected until answered.
      expect(res.updatedPolicies['v1']!.preserveDialogueLocked, isTrue);
      expect(res.updatedPolicies['v1']!.mode, AudioActionMode.preserveOriginal);
    });

    test('asks which video when replacing BGM globally across multiple videos', () {
      final v1 = makeVideo('v1', 'one.mp4');
      final v2 = makeVideo('v2', 'two.mp4');
      final res = guard.evaluateInstructions(
        rawInstruction: 'Replace background music',
        videos: [v1, v2],
        currentPolicies: const {},
      );

      expect(res.isClearToProceed, isFalse);
      expect(res.clarifications, hasLength(2));
    });

    test('blocks unconfirmed destructive mute/replace during export audit', () {
      final clip = TimelineClip(
        id: 'c1',
        projectId: 'p1',
        trackId: 't1',
        mediaAssetId: 'v1',
        label: 'Main',
        timelineStartMs: 0,
        sourceStartMs: 0,
        sourceEndMs: 5000,
        isDialogueProtected: true,
      );
      final policies = {
        'v1': const VideoAudioPolicy(
          mediaAssetId: 'v1',
          videoLabel: 'Video 1',
          mode: AudioActionMode.replaceAllAudio,
          preserveDialogueLocked: false,
          explicitlyConfirmed: false,
        ),
      };

      final blocks = guard.auditBeforeExport(
        videoClips: [clip],
        policies: policies,
      );
      expect(blocks, hasLength(1));

      // Once explicitly confirmed by user, export is unblocked.
      final confirmedBlocks = guard.auditBeforeExport(
        videoClips: [clip],
        policies: {
          'v1': policies['v1']!.copyWith(explicitlyConfirmed: true),
        },
      );
      expect(confirmedBlocks, isEmpty);
    });
  });
}
