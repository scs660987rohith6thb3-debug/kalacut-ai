import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalacut_ai/domain/models/analysis_and_director_models.dart';
import 'package:kalacut_ai/domain/models/editor_enums_and_specs.dart';
import 'package:kalacut_ai/domain/models/timeline_models.dart';
import 'package:kalacut_ai/main.dart';
import 'package:kalacut_ai/presentation/screens/project_hub_screen.dart';
import 'package:kalacut_ai/presentation/widgets/audio_clarification_dialog.dart';
import 'package:kalacut_ai/presentation/widgets/timeline_view.dart';
import 'package:kalacut_ai/state/editor_providers.dart';

void main() {
  testWidgets('ProjectHubScreen renders Steeve Flashedits branding, tagline, attribution, and empty state', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          projectsListProvider.overrideWith(_EmptyProjectsController.new),
        ],
        child: const SteeveFlasheditsApp(homeOverride: ProjectHubScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Steeve Flashedits'), findsOneWidget);
    expect(find.text('Developed By Steeve Rohith'), findsOneWidget);
    expect(find.textContaining('Create Without Limits. Edit Anywhere.'), findsOneWidget);
    expect(find.text('New Project'), findsAtLeastNWidgets(1));
    expect(find.text('Recent Projects'), findsOneWidget);
    expect(find.text('No projects yet'), findsOneWidget);
  });

  testWidgets('AudioClarificationDialog blocks destructive edits and returns chosen mode', (tester) async {
    AudioActionMode? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AudioClarificationDialog(
            question: const AudioClarificationQuestion(
              mediaAssetId: 'v2',
              videoLabel: 'Video 2 (clip2.mp4)',
              reason: 'Ambiguous audio instruction.',
              question: 'How should audio be handled for Video 2?',
              suggestedOptions: [
                AudioActionMode.preserveOriginal,
                AudioActionMode.keepDialogueReplaceBgm,
              ],
            ),
            onChoose: (m) => chosen = m,
          ),
        ),
      ),
    );

    expect(find.text('Audio Preservation Check'), findsOneWidget);
    expect(find.text('Video 2 (clip2.mp4)'), findsOneWidget);
    await tester.tap(find.text('Keep Dialogue, Replace BGM'));
    await tester.pumpAndSettle();
    expect(chosen, equals(AudioActionMode.keepDialogueReplaceBgm));
  });

  testWidgets('MultiTrackTimelineView renders 7 tracks, Roman Script cues, effects lane, and locked dialogue track', (tester) async {
    String? selectedId;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 400,
            child: MultiTrackTimelineView(
              tracks: const [
                TimelineTrack(id: 't1', projectId: 'p1', type: TrackType.video, label: 'Main Video', orderIndex: 0),
                TimelineTrack(id: 't2', projectId: 'p1', type: TrackType.overlay, label: 'Overlay / B-Roll', orderIndex: 1),
                TimelineTrack(id: 't3', projectId: 'p1', type: TrackType.originalAudio, label: 'Original Audio', orderIndex: 2, isLocked: true),
                TimelineTrack(id: 't4', projectId: 'p1', type: TrackType.music, label: 'Music / BGM', orderIndex: 3),
                TimelineTrack(id: 't5', projectId: 'p1', type: TrackType.sfx, label: 'SFX', orderIndex: 4),
                TimelineTrack(id: 't6', projectId: 'p1', type: TrackType.captions, label: 'Captions', orderIndex: 5),
                TimelineTrack(id: 't7', projectId: 'p1', type: TrackType.effects, label: 'Effects / LUT', orderIndex: 6),
              ],
              clips: const [
                TimelineClip(
                  id: 'c1',
                  projectId: 'p1',
                  trackId: 't1',
                  mediaAssetId: 'm1',
                  label: 'Intro.mp4',
                  timelineStartMs: 0,
                  sourceStartMs: 0,
                  sourceEndMs: 4000,
                  isDialogueProtected: true,
                  colorGrade: ColorGradeSpec(presetId: 'warm_cinema'),
                  waveformPeaks: [0.2, 0.7, 0.5, 0.9, 0.4],
                ),
              ],
              captions: const [
                CaptionCue(
                  id: 'cap1',
                  projectId: 'p1',
                  mediaAssetId: 'm1',
                  startMs: 200,
                  endMs: 2200,
                  text: 'నమస్కారం అందరికీ',
                  romanTeluguText: 'Namaskaram andariki',
                  isHookCandidate: true,
                ),
              ],
              hooks: const [],
              beatMarkers: const [BeatMarker(timeMs: 1000, strength: 0.9, isDownbeat: true)],
              selectedClipId: 'c1',
              playheadMs: 500,
              totalDurationMs: 4000,
              zoom: 1.0,
              captionMode: CaptionDisplayMode.romanScript,
              onSelectClip: (id) => selectedId = id,
              onScrub: (_) {},
              onToggleTrackMute: (_) {},
              onToggleTrackLock: (_) {},
              onZoomChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('7 Tracks • 1 Clips'), findsOneWidget);
    expect(find.text('Intro.mp4'), findsOneWidget);
    expect(find.text('LUT: warm_cinema'), findsOneWidget);
    expect(find.text('Namaskaram andariki'), findsOneWidget);
    expect(find.text('1 beats'), findsOneWidget);

    await tester.tap(find.text('Intro.mp4'));
    expect(selectedId, equals('c1'));
  });
}

class _EmptyProjectsController extends ProjectsListController {
  @override
  Future<List<EditorProject>> build() async => const [];
}
