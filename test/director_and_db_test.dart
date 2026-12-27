import 'package:flutter_test/flutter_test.dart';
import 'package:kalacut_ai/core/constants/app_constants.dart';
import 'package:kalacut_ai/data/database/app_database.dart';
import 'package:kalacut_ai/data/database/project_repository.dart';
import 'package:kalacut_ai/domain/models/analysis_and_director_models.dart';
import 'package:kalacut_ai/domain/models/editor_enums_and_specs.dart';
import 'package:kalacut_ai/domain/models/timeline_models.dart';
import 'package:kalacut_ai/domain/services/ai_director_engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('AiDirectorEngine builds content-grounded Two-Hook plan honoring strict per-video audio rules', () {
    const director = AiDirectorEngine();
    const project = EditorProject(
      id: 'p1',
      title: 'Vizag Food Reel',
      createdAtMs: 0,
      updatedAtMs: 0,
      aspectRatio: VideoAspectRatio.vertical9x16,
    );
    const v1 = MediaAsset(
      id: 'v1',
      projectId: 'p1',
      filePath: '/tmp/v1.mp4',
      displayName: 'vizag_opening.mp4',
      kind: MediaKind.video,
      durationMs: 6000,
      importedAtMs: 0,
    );
    const v2 = MediaAsset(
      id: 'v2',
      projectId: 'p1',
      filePath: '/tmp/v2.mp4',
      displayName: 'vizag_food.mp4',
      kind: MediaKind.video,
      durationMs: 6000,
      importedAtMs: 1,
    );
    const refVideo = MediaAsset(
      id: 'ref1',
      projectId: 'p1',
      filePath: '/tmp/ref.mp4',
      displayName: 'viral_ref.mp4',
      kind: MediaKind.referenceVideo,
      durationMs: 15000,
      importedAtMs: 2,
    );
    final analyses = {
      'v1': const MediaAnalysisReport(
        mediaAssetId: 'v1',
        analyzedAtMs: 0,
        vadEngine: 'silero-vad-onnx',
        speechSegments: [
          SpeechSegment(startMs: 400, endMs: 2600, isSpeech: true, confidence: 0.94),
          SpeechSegment(startMs: 2600, endMs: 3600, isSpeech: false, confidence: 0.90),
          SpeechSegment(startMs: 3600, endMs: 5600, isSpeech: true, confidence: 0.93),
        ],
        scenes: [
          SceneSegment(index: 0, startMs: 0, endMs: 6000, emotion: 'excited', emotionScore: 0.88, speechDensity: 0.7),
        ],
        beatMarkers: [
          BeatMarker(timeMs: 2550, strength: 0.9, isDownbeat: true),
        ],
        estimatedBpm: 124,
        waveformPeaks: [0.2, 0.8, 0.6],
      ),
      'ref1': const MediaAnalysisReport(
        mediaAssetId: 'ref1',
        analyzedAtMs: 0,
        vadEngine: 'silero-vad-onnx',
        speechSegments: [],
        scenes: [],
        beatMarkers: [BeatMarker(timeMs: 1500, strength: 0.9)],
        estimatedBpm: 128,
        waveformPeaks: [],
        avgCutDurationMs: 1500,
        suggestedLut: 'teal_orange.cube',
      ),
    };
    const captions = [
      CaptionCue(
        id: 'c1',
        projectId: 'p1',
        mediaAssetId: 'v1',
        startMs: 400,
        endMs: 2500,
        text: 'అసలు నిజం మీకు తెలుసా?',
        romanTeluguText: 'asalu nijam meeku telusa?',
        importanceScore: 0.9,
      ),
      CaptionCue(
        id: 'c2',
        projectId: 'p1',
        mediaAssetId: 'v1',
        startMs: 3600,
        endMs: 5500,
        text: 'ఈరోజు భలే సూపర్ టేస్ట్!',
        romanTeluguText: 'ee roju bhale super taste!',
        importanceScore: 0.84,
      ),
    ];

    final plan = director.buildEditablePlan(
      project: project,
      assets: const [v1, v2, refVideo],
      analyses: analyses,
      captions: captions,
      currentAudioPolicies: const {},
      userConceptPrompt: 'Fast viral reel about Vizag street food',
      audioInstructionPrompt:
          'Video 1: Preserve original audio. Video 2: Keep original dialogue but replace background music.',
      referenceVideo: refVideo,
    );

    expect(plan.referenceApplied, isTrue);
    expect(plan.recommendedGrade.lutAssetName, equals('teal_orange.cube'));
    expect(plan.hook1.teluguHeadline, contains('నిజం'));
    expect(plan.hook2.teluguHeadline, contains('సూపర్'));
    expect(plan.needsAudioClarification, isFalse);
    expect(plan.suggestedClips.length, greaterThanOrEqualTo(3));

    final clips = director.materializeClips(
      plan: plan,
      projectId: 'p1',
      videoTrackId: 'track_v',
      policies: const {},
      analyses: analyses,
    );
    expect(clips.every((c) => c.isDialogueProtected), isTrue);
  });

  test('SQLite ProjectRepository persists and restores projects, tracks, clips, captions, and audio policies', () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (d) async => d.execute('PRAGMA foreign_keys = ON'),
        onCreate: AppDatabase.createSchema,
      ),
    );
    AppDatabase.instance.attachTestDatabase(db);
    final repo = ProjectRepository(AppDatabase.instance);

    const project = EditorProject(
      id: 'proj_sql',
      title: 'అమ్మ కథ',
      createdAtMs: 100,
      updatedAtMs: 200,
      aspectRatio: VideoAspectRatio.landscape16x9,
    );
    await repo.upsertProject(project);
    final loaded = await repo.getProject('proj_sql');
    expect(loaded?.title, equals('అమ్మ కథ'));
    expect(loaded?.aspectRatio, equals(VideoAspectRatio.landscape16x9));

    await repo.replaceTracks('proj_sql', const [
      TimelineTrack(
        id: 't1',
        projectId: 'proj_sql',
        type: TrackType.video,
        label: 'Main Video',
        orderIndex: 0,
      ),
    ]);
    await repo.replaceClips('proj_sql', const [
      TimelineClip(
        id: 'cl1',
        projectId: 'proj_sql',
        trackId: 't1',
        mediaAssetId: 'a1',
        label: 'Opening',
        timelineStartMs: 0,
        sourceStartMs: 0,
        sourceEndMs: 3000,
        colorGrade: ColorGradeSpec(
          presetId: 'vibrant_andhra',
          lutAssetName: 'vibrant_andhra.cube',
          contrast: 1.1,
        ),
        transitionIn: TransitionSpec(type: TransitionType.fadeBlack, durationMs: 450),
      ),
    ]);

    final clips = await repo.listClips('proj_sql');
    expect(clips, hasLength(1));
    expect(clips.first.colorGrade.lutAssetName, equals('vibrant_andhra.cube'));
    expect(clips.first.transitionIn.type, equals(TransitionType.fadeBlack));

    await repo.upsertAudioPolicy(const VideoAudioPolicy(
      mediaAssetId: 'a1',
      videoLabel: 'Video 1',
      mode: AudioActionMode.keepDialogueReplaceBgm,
      preserveDialogueLocked: true,
    ));
    final policy = await repo.getAudioPolicy('a1');
    expect(policy?.mode, equals(AudioActionMode.keepDialogueReplaceBgm));
    expect(policy?.preserveDialogueLocked, isTrue);

    await db.close();
  });
}
