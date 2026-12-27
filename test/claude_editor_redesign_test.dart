import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalacut_ai/core/constants/app_constants.dart';
import 'package:kalacut_ai/data/database/app_database.dart';
import 'package:kalacut_ai/data/services/model_and_asset_service.dart';
import 'package:kalacut_ai/domain/models/analysis_and_director_models.dart';
import 'package:kalacut_ai/domain/models/editor_enums_and_specs.dart';
import 'package:kalacut_ai/domain/models/studio_models.dart';
import 'package:kalacut_ai/domain/models/timeline_models.dart';
import 'package:kalacut_ai/domain/services/edl_patch_engine.dart';
import 'package:kalacut_ai/presentation/screens/editor_screen.dart';
import 'package:kalacut_ai/presentation/screens/models_settings_screen.dart';
import 'package:kalacut_ai/presentation/screens/project_hub_screen.dart';
import 'package:kalacut_ai/state/editor_providers.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Part A: Bundled Models & Automatic RAM-Tier Selection', () {
    test('ModelSelectionPolicy selects compact model on 4GB and upgrades on 6GB/8GB+ when provisioned', () {
      final tiny = const OfflineModelInfo(
        id: 'whisper_tiny_q5',
        name: 'Compact Q5',
        engine: 'whisper_ggml',
        fileName: 'ggml-tiny-q5_1.bin',
        sizeLabel: '30.7 MB',
        teluguQuality: 'Compact',
        downloadUrl: '',
        isBundled: true,
        isInstalled: true,
      );
      final base = const OfflineModelInfo(
        id: 'whisper_base_q5',
        name: 'Balanced Q5',
        engine: 'whisper_ggml',
        fileName: 'ggml-base-q5_1.bin',
        sizeLabel: '57 MB',
        teluguQuality: 'Balanced',
        downloadUrl: '',
        isInstalled: true,
      );

      expect(
        ModelSelectionPolicy.selectForDevice(
          ramProfile: RenderMemoryProfile.low4gb,
          installedWhisperModels: [tiny, base],
        ).id,
        equals('whisper_tiny_q5'),
      );
      expect(
        ModelSelectionPolicy.selectForDevice(
          ramProfile: RenderMemoryProfile.balanced6gb,
          installedWhisperModels: [tiny, base],
        ).id,
        equals('whisper_base_q5'),
      );
      // Falls back honestly to bundled tiny when higher tier is not provisioned
      expect(
        ModelSelectionPolicy.selectForDevice(
          ramProfile: RenderMemoryProfile.pro8gb,
          installedWhisperModels: [tiny],
        ).id,
        equals('whisper_tiny_q5'),
      );
    });

    testWidgets('AI Engine & Capabilities screen has ZERO download buttons, Hugging Face URLs, or .bin filenames', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            engineCapabilitiesProvider.overrideWith(
              (_) async => const EngineCapabilitySnapshot(
                aiEngineReady: true,
                offlineTranscriptionReady: true,
                videoAnalysisReady: true,
                speechRecognitionReady: true,
                sceneDetectionReady: true,
                smartReframingReady: true,
                activeTierLabel: 'Multilingual Offline (4GB+ Safe)',
                storageUsedBytes: 34356776,
                supportedLanguageCount: 21,
                diagnostics: ['ggml-tiny-q5_1.bin: VERIFIED ON DISK'],
              ),
            ),
          ],
          child: const MaterialApp(home: ModelsSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AI Engine & Capabilities'), findsOneWidget);
      expect(find.text('AI Engine'), findsOneWidget);
      expect(find.text('Offline Transcription'), findsOneWidget);
      expect(find.text('Video Analysis'), findsOneWidget);
      expect(find.text('Speech Recognition'), findsOneWidget);
      expect(find.text('Scene Detection'), findsOneWidget);
      expect(find.text('Smart Reframing'), findsOneWidget);
      expect(find.text('Ready'), findsNWidgets(6));

      // ZERO user-facing download UI, URLs, or raw model filenames!
      expect(find.textContaining('Download'), findsNothing);
      expect(find.textContaining('huggingface'), findsNothing);
      expect(find.textContaining('ggml-'), findsNothing);
      expect(find.textContaining('SocketException'), findsNothing);
    });
  });

  group('Parts C–F: Style Profiles, Brand Presets, Word Timestamps & EDL Patch Engine', () {
    test('CaptionWord.distributeFromSegment creates ordered word-level timestamps & flags keywords', () {
      final words = CaptionWord.distributeFromSegment(
        text: 'Stop scrolling! Watch this extraordinary reveal',
        startMs: 1000,
        endMs: 4000,
      );
      expect(words, hasLength(6));
      expect(words.first.startMs, equals(1000));
      expect(words.last.endMs, equals(4000));
      expect(words.any((w) => w.isKeyword && w.word.contains('extraordinary')), isTrue);
      for (var i = 1; i < words.length; i++) {
        expect(words[i].startMs, greaterThanOrEqualTo(words[i - 1].startMs));
      }
    });

    test('ReferenceStyleProfile and BrandPreset round-trip maps losslessly', () {
      const style = ReferenceStyleProfile(
        id: 'sp-1',
        name: 'Fast Reel Style',
        sourceFileName: 'ref.mp4',
        createdAtMs: 12345,
        cutsPerMinute: 34.5,
        pacingLabel: 'fast',
        suggestedLut: 'teal_orange.cube',
        transitionStyle: TransitionType.zoomIn,
      );
      final s2 = ReferenceStyleProfile.fromMap(style.toMap());
      expect(s2.name, equals('Fast Reel Style'));
      expect(s2.cutsPerMinute, equals(34.5));
      expect(s2.transitionStyle, equals(TransitionType.zoomIn));

      const brand = BrandPreset(
        id: 'bp-1',
        name: 'Creator Brand',
        captionAnimation: CaptionAnimationStyle.wordHighlight,
        captionPosition: SubtitlePosition.middle,
        defaultAspectRatio: VideoAspectRatio.vertical9x16,
      );
      final b2 = BrandPreset.fromMap(brand.toMap());
      expect(b2.name, equals('Creator Brand'));
      expect(b2.captionAnimation, equals(CaptionAnimationStyle.wordHighlight));
      expect(b2.captionPosition, equals(SubtitlePosition.middle));
    });

    test('EdlPatchEngine protects original dialogue and targets intended scope', () {
      const engine = EdlPatchEngine();
      final clip = const TimelineClip(
        id: 'c1',
        projectId: 'p1',
        trackId: 't1',
        mediaAssetId: 'm1',
        label: 'opener.mp4',
        timelineStartMs: 0,
        sourceStartMs: 0,
        sourceEndMs: 12000,
      );

      // Ambiguous destructive audio delete MUST request clarification!
      final blocked = engine.interpret(
        rawCommand: 'delete the original audio on this clip',
        videoClips: [clip],
        selectedClip: clip,
        totalDurationMs: 12000,
      );
      expect(blocked.requiresClarification, isTrue);
      expect(blocked.action, equals(EdlPatchAction.clarificationRequired));

      // Safe selected-clip color grade scopes strictly to selected clip!
      final scoped = engine.interpret(
        rawCommand: 'make only this clip more cinematic',
        videoClips: [clip],
        selectedClip: clip,
        totalDurationMs: 12000,
      );
      expect(scoped.action, equals(EdlPatchAction.cinematicColorGrade));
      expect(scoped.targetClipId, equals('c1'));

      // Duration shortening parses exact seconds
      final shorten = engine.interpret(
        rawCommand: 'shorten this video to 30 seconds',
        videoClips: [clip],
        selectedClip: clip,
        totalDurationMs: 60000,
      );
      expect(shorten.action, equals(EdlPatchAction.shortenToDuration));
      expect(shorten.targetDurationMs, equals(30000));

      // Undo
      final undoPatch = engine.interpret(
        rawCommand: 'undo the previous edit',
        videoClips: [clip],
        selectedClip: clip,
        totalDurationMs: 12000,
      );
      expect(undoPatch.action, equals(EdlPatchAction.undoLastEdit));
    });

    test('SQLite v3 -> v4 non-destructive migration creates style_profiles, brand_presets & captions.words_json', () async {
      final dir = await Directory.systemTemp.createTemp('steeve_v3_v4_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final dbPath = p.join(dir.path, 'mig_v4.db');

      final dbV3 = await openDatabase(
        dbPath,
        version: 3,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE projects (
              id TEXT PRIMARY KEY,
              title TEXT NOT NULL,
              created_at_ms INTEGER NOT NULL,
              updated_at_ms INTEGER NOT NULL,
              aspect_ratio TEXT NOT NULL DEFAULT '9:16',
              fps INTEGER NOT NULL DEFAULT 30,
              resolution TEXT NOT NULL DEFAULT 'fullHd1080p',
              concept_prompt TEXT NOT NULL DEFAULT '',
              preferred_language TEXT NOT NULL DEFAULT 'auto',
              target_translation_language TEXT NOT NULL DEFAULT 'en',
              caption_mode TEXT NOT NULL DEFAULT 'original',
              burn_captions INTEGER NOT NULL DEFAULT 1,
              subtitle_style_json TEXT NOT NULL DEFAULT '{}',
              export_branding TEXT NOT NULL DEFAULT 'none',
              reference_asset_id TEXT,
              thumbnail_path TEXT,
              duration_ms INTEGER NOT NULL DEFAULT 0,
              clip_order_json TEXT NOT NULL DEFAULT '[]',
              reference_media_json TEXT NOT NULL DEFAULT '[]',
              editing_plan_json TEXT NOT NULL DEFAULT '',
              plan_approved INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.execute('''
            CREATE TABLE captions (
              id TEXT PRIMARY KEY,
              project_id TEXT NOT NULL,
              media_asset_id TEXT NOT NULL DEFAULT '',
              start_ms INTEGER NOT NULL,
              end_ms INTEGER NOT NULL,
              text TEXT NOT NULL,
              roman_telugu_text TEXT NOT NULL DEFAULT '',
              english_translation TEXT NOT NULL DEFAULT '',
              translated_text TEXT NOT NULL DEFAULT '',
              language_code TEXT NOT NULL DEFAULT 'auto',
              speaker TEXT NOT NULL DEFAULT 'Speaker 1',
              subtitle_track_id TEXT NOT NULL DEFAULT 'main',
              importance_score REAL NOT NULL DEFAULT 0.5,
              emotion TEXT NOT NULL DEFAULT 'neutral',
              is_hook_candidate INTEGER NOT NULL DEFAULT 0
            )
          ''');
          await db.insert('projects', {
            'id': 'v3-proj',
            'title': 'Keep Me Safe',
            'created_at_ms': 100,
            'updated_at_ms': 200,
          });
        },
      );
      await dbV3.close();

      final dbV4 = await openDatabase(
        dbPath,
        version: AppConstants.dbVersion,
        onUpgrade: AppDatabase.upgradeSchema,
      );
      final projRows = await dbV4.query('projects', where: 'id = ?', whereArgs: ['v3-proj']);
      expect(projRows.first['title'], equals('Keep Me Safe'));

      await dbV4.insert('style_profiles', const ReferenceStyleProfile(
        id: 'sp1',
        name: 'Cinema',
        sourceFileName: 'ref.mp4',
        createdAtMs: 1,
      ).toMap());
      await dbV4.insert('brand_presets', const BrandPreset(id: 'bp1', name: 'Studio').toMap());
      expect((await dbV4.query('style_profiles')), hasLength(1));
      expect((await dbV4.query('brand_presets')), hasLength(1));
      await dbV4.close();
    });
  });

  group('Part H / UI Redesign: Responsive Screen Sizes & Zero Overflow', () {
    for (final size in const [
      Size(360, 640), // Compact Android phone
      Size(390, 844), // Standard Android phone
      Size(430, 932), // Large Android phone
      Size(800, 1280), // Tablet layout (side-by-side preview + dock)
    ]) {
      testWidgets('EditorScreen & ProjectHubScreen render cleanly at ${size.width.round()}x${size.height.round()}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('hub'),
            overrides: [
              projectsListProvider.overrideWith(_EmptyList.new),
            ],
            child: const MaterialApp(home: ProjectHubScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Steeve Flashedits'), findsOneWidget);
        expect(find.text('New Project'), findsAtLeastNWidgets(1));

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('editor'),
            overrides: [
              activeEditorProvider.overrideWith(_SeededEditor.new),
              brandPresetsProvider.overrideWith(_EmptyBrands.new),
              styleProfilesProvider.overrideWith(_EmptyStyles.new),
            ],
            child: const MaterialApp(home: EditorScreen()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Export'), findsOneWidget);
        expect(find.text('Inspector'), findsOneWidget);
        expect(find.text('Media'), findsOneWidget);
        expect(find.text('AI Director'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

class _EmptyList extends ProjectsListController {
  @override
  Future<List<EditorProject>> build() async => const [];
}

class _EmptyBrands extends BrandPresetsController {
  @override
  Future<List<BrandPreset>> build() async => const [];
}

class _EmptyStyles extends StyleProfilesController {
  @override
  Future<List<ReferenceStyleProfile>> build() async => const [];
}

class _SeededEditor extends ActiveEditorController {
  @override
  ActiveEditorState build() => const ActiveEditorState(
        project: EditorProject(
          id: 'demo',
          title: 'Demo Edit',
          createdAtMs: 1,
          updatedAtMs: 2,
          aspectRatio: VideoAspectRatio.vertical9x16,
          fps: 30,
        ),
        tracks: [
          TimelineTrack(id: 't1', projectId: 'demo', type: TrackType.video, label: 'Main Video', orderIndex: 0),
          TimelineTrack(id: 't2', projectId: 'demo', type: TrackType.originalAudio, label: 'Original Audio', orderIndex: 1, isLocked: true),
          TimelineTrack(id: 't3', projectId: 'demo', type: TrackType.captions, label: 'Captions', orderIndex: 2),
        ],
        clips: [
          TimelineClip(
            id: 'c1',
            projectId: 'demo',
            trackId: 't1',
            mediaAssetId: 'm1',
            label: 'Intro.mp4',
            timelineStartMs: 0,
            sourceStartMs: 0,
            sourceEndMs: 5000,
          ),
        ],
        selectedClipId: 'c1',
      );
}
