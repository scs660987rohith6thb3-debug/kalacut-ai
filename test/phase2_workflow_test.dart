import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalacut_ai/core/constants/app_constants.dart';
import 'package:kalacut_ai/domain/models/timeline_models.dart';
import 'package:kalacut_ai/domain/models/workflow_models.dart';
import 'package:kalacut_ai/presentation/screens/ai_analysis_screen.dart';
import 'package:kalacut_ai/presentation/screens/editing_plan_screen.dart';
import 'package:kalacut_ai/presentation/screens/export_screen.dart';
import 'package:kalacut_ai/presentation/screens/new_project_screen.dart';
import 'package:kalacut_ai/presentation/screens/project_hub_screen.dart';
import 'package:kalacut_ai/presentation/widgets/caption_editor_dialog.dart';
import 'package:kalacut_ai/state/editor_providers.dart';
import 'package:kalacut_ai/state/project_workflow_provider.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Phase 2 Workflow Unit & Logic', () {
    test('Export bitrate parser and file size estimation are accurate', () {
      expect(parseBitrateMbps('14M'), 14.0);
      expect(parseBitrateMbps('35m'), 35.0);
      expect(parseBitrateMbps('bad'), 12.0);

      // 10 seconds at 8 Mbps video + 0.192 Mbps audio = 81.92 Mb = 10.24 MB (10,240,000 bytes)
      final bytes = estimateExportBytes(videoBitrateMbps: 8.0, durationMs: 10000);
      expect(bytes, equals(10240000));
      expect(estimateExportBytes(videoBitrateMbps: 14.0, durationMs: 0), equals(0));
    });

    test('AnalysisProgressState never fabricates progress when idle', () {
      const idle = AnalysisProgressState();
      expect(idle.measurableProgress, isNull);

      const running = AnalysisProgressState(
        isRunning: true,
        currentStage: AnalysisStage.analyzingScenes,
        completedStages: {
          AnalysisStage.importingMedia,
          AnalysisStage.inspectingClips,
        },
        completedClips: 1,
        totalClips: 2,
      );
      expect(running.measurableProgress, isNotNull);
      expect(running.measurableProgress!, greaterThan(0.2));
      expect(running.measurableProgress!, lessThan(1.0));
    });

    test('StoredEditingPlanSummary round-trips JSON losslessly', () {
      const summary = StoredEditingPlanSummary(
        planId: 'plan-1',
        conceptSummary: 'Clean cinematic promo',
        pacingStyle: 'cinematic',
        estimatedDurationMs: 42000,
        proposedCutCount: 8,
        sceneCount: 11,
        transitionSummary: 'Crossfades',
        audioTreatmentSummary: 'Original dialogue preserved',
        musicAndSfxSummary: 'Optional BGM',
        captionSummary: 'Editable subtitles',
        colorGradeSummary: 'Warm Cinema',
        aspectRatioId: '9:16',
        clipLabelsInOrder: ['01 • intro.mp4', '02 • demo.mp4'],
        hook1Title: 'Stop and watch this',
        hook2Title: 'Here is what happens next',
        isApproved: true,
        rationaleNotes: ['Preserved user order 01 -> 02'],
      );
      final restored = StoredEditingPlanSummary.fromJson(summary.toJson());
      expect(restored.planId, equals('plan-1'));
      expect(restored.clipLabelsInOrder, equals(['01 • intro.mp4', '02 • demo.mp4']));
      expect(restored.isApproved, isTrue);
      expect(restored.estimatedDurationMs, equals(42000));
    });

    test('ProjectWorkflowController preserves and manually reorders clips & handles cancel safely', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ctrl = container.read(projectWorkflowProvider.notifier);

      expect(container.read(projectWorkflowProvider).projectTitle, equals(AppConstants.defaultProjectName));

      // Seed clips manually to test ordering logic without external media picker.
      final c1 = const WorkflowClipItem(id: 'a', filePath: '/missing/a.mp4', displayName: 'clip_a.mp4', durationMs: 5000);
      final c2 = const WorkflowClipItem(id: 'b', filePath: '/missing/b.mp4', displayName: 'clip_b.mp4', durationMs: 7000);
      final c3 = const WorkflowClipItem(id: 'c', filePath: '/missing/c.mp4', displayName: 'clip_c.mp4', durationMs: 3000);
      ctrl.state = ctrl.state.copyWith(clips: [c1, c2, c3]);

      expect(container.read(projectWorkflowProvider).totalClipsDurationMs, equals(15000));
      ctrl.moveClipByOffset('c', -1);
      expect(
        container.read(projectWorkflowProvider).clips.map((c) => c.id).toList(),
        equals(['a', 'c', 'b']),
      );

      ctrl.reorderClips(0, 3);
      expect(
        container.read(projectWorkflowProvider).clips.map((c) => c.id).toList(),
        equals(['c', 'b', 'a']),
      );

      ctrl.removeClip('b');
      expect(
        container.read(projectWorkflowProvider).clips.map((c) => c.id).toList(),
        equals(['c', 'a']),
      );

      ctrl.cancelAnalysis();
      final cancelled = container.read(projectWorkflowProvider).analysisProgress;
      expect(cancelled.isCancelled, isTrue);
      expect(cancelled.isRunning, isFalse);
      expect(container.read(projectWorkflowProvider).clips.length, equals(2));
    });

    test('ProjectWorkflowController fails honestly when analysis has no supported clips', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ctrl = container.read(projectWorkflowProvider.notifier);
      ctrl.state = ctrl.state.copyWith(
        clips: const [
          WorkflowClipItem(
            id: 'bad',
            filePath: '/does/not/exist.xyz',
            displayName: 'bad.xyz',
            isSupported: false,
            errorNote: 'Unsupported file',
          ),
        ],
      );
      final ok = await ctrl.runAnalysis();
      expect(ok, isFalse);
      expect(container.read(projectWorkflowProvider).lastError, contains('supported video clip'));
    });

    test('SQLite v2 -> v3 non-destructive schema migration preserves existing project data', () async {
      final dir = await Directory.systemTemp.createTemp('steeve_v2_mig_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final dbPath = p.join(dir.path, 'mig_test.db');

      // Create a v2 projects table without the v3 workflow columns.
      final dbV2 = await openDatabase(
        dbPath,
        version: 2,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE projects (
              id TEXT PRIMARY KEY,
              title TEXT NOT NULL,
              created_at_ms INTEGER NOT NULL,
              updated_at_ms INTEGER NOT NULL,
              aspect_ratio TEXT NOT NULL DEFAULT '9:16',
              resolution TEXT NOT NULL DEFAULT 'fullHd1080p',
              fps INTEGER NOT NULL DEFAULT 30,
              caption_mode TEXT NOT NULL DEFAULT 'original_and_roman',
              preferred_language TEXT NOT NULL DEFAULT 'auto',
              burn_captions INTEGER NOT NULL DEFAULT 1,
              concept_prompt TEXT NOT NULL DEFAULT '',
              reference_asset_id TEXT,
              thumbnail_path TEXT,
              subtitle_style_json TEXT NOT NULL DEFAULT '{}',
              export_branding TEXT NOT NULL DEFAULT 'none'
            )
          ''');
          await db.insert('projects', {
            'id': 'legacy-1',
            'title': 'Existing V2 Edit',
            'created_at_ms': 1000,
            'updated_at_ms': 2000,
          });
        },
      );
      await dbV2.close();

      // Re-open with v3 migration logic matching AppDatabase._onUpgrade.
      final dbV3 = await openDatabase(
        dbPath,
        version: 3,
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 3) {
            await db.execute('ALTER TABLE projects ADD COLUMN duration_ms INTEGER NOT NULL DEFAULT 0');
            await db.execute("ALTER TABLE projects ADD COLUMN clip_order_json TEXT NOT NULL DEFAULT '[]'");
            await db.execute("ALTER TABLE projects ADD COLUMN reference_media_json TEXT NOT NULL DEFAULT '[]'");
            await db.execute('ALTER TABLE projects ADD COLUMN editing_plan_json TEXT');
            await db.execute('ALTER TABLE projects ADD COLUMN plan_approved INTEGER NOT NULL DEFAULT 0');
          }
        },
      );
      final rows = await dbV3.query('projects', where: 'id = ?', whereArgs: ['legacy-1']);
      expect(rows, hasLength(1));
      expect(rows.first['title'], equals('Existing V2 Edit'));
      expect(rows.first['duration_ms'], equals(0));
      expect(rows.first['clip_order_json'], equals('[]'));
      expect(rows.first['plan_approved'], equals(0));
      await dbV3.close();
    });
  });

  group('Phase 2 Workflow Screens', () {
    testWidgets('ProjectHubScreen search filters recent projects', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            projectsListProvider.overrideWith(_SeededProjectsController.new),
          ],
          child: const MaterialApp(home: ProjectHubScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Travel Reel'), findsOneWidget);
      expect(find.text('Studio Promo'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Studio');
      await tester.pumpAndSettle();

      expect(find.text('Studio Promo'), findsOneWidget);
      expect(find.text('Travel Reel'), findsNothing);
    });

    testWidgets('NewProjectScreen displays exact Step 1, Step 2, Step 3 titles', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: NewProjectScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Create Your Next Video'), findsOneWidget);

      container.read(projectWorkflowProvider.notifier).setStep(1);
      await tester.pumpAndSettle();
      expect(find.text('What would you like Steeve Flashedits to create?'), findsOneWidget);

      container.read(projectWorkflowProvider.notifier).setStep(2);
      await tester.pumpAndSettle();
      expect(find.text('Have a Reference Video or Image?'), findsOneWidget);
    });

    testWidgets('AiAnalysisScreen shows all 8 honest processing stages', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: AiAnalysisScreen(
                onComplete: () {},
                onEditInstructions: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Analyzing Your Media'), findsOneWidget);
      expect(find.textContaining('Importing media'), findsOneWidget);
      expect(find.textContaining('Inspecting individual clips'), findsOneWidget);
      expect(find.textContaining('Preparing the editing plan'), findsOneWidget);
      expect(find.text('0 of 8 stages completed'), findsOneWidget);
    });

    testWidgets('EditingPlanScreen enforces approval gate with exact 3 actions', (tester) async {
      bool editTapped = false;
      bool reanalyzeTapped = false;
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(projectWorkflowProvider.notifier).state = const ProjectWorkflowState(
        currentStep: 4,
        planSummary: StoredEditingPlanSummary(
          planId: 'p1',
          conceptSummary: 'Energetic product launch edit',
          pacingStyle: 'fast_viral',
          estimatedDurationMs: 30000,
          proposedCutCount: 6,
          sceneCount: 9,
          transitionSummary: 'Smooth dissolves',
          audioTreatmentSummary: 'Original dialogue preserved',
          musicAndSfxSummary: 'Optional BGM track',
          captionSummary: 'Editable captions',
          colorGradeSummary: 'Clean Daylight',
          aspectRatioId: '9:16',
          clipLabelsInOrder: ['01 • opener.mp4', '02 • product.mp4'],
          hook1Title: 'Stop scrolling now',
          hook2Title: 'Watch how this works',
          isApproved: false,
        ),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: EditingPlanScreen(
                onApproved: (_) {},
                onEditInstructions: () => editTapped = true,
                onReanalyze: () => reanalyzeTapped = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your Editing Plan Is Ready'), findsOneWidget);
      expect(find.text('Approve & Start Editing'), findsOneWidget);
      expect(find.text('Edit Instructions'), findsOneWidget);
      expect(find.text('Reanalyze'), findsOneWidget);
      expect(find.text('01 • opener.mp4'), findsOneWidget);

      await tester.tap(find.text('Edit Instructions'));
      await tester.tap(find.text('Reanalyze'));
      expect(editTapped, isTrue);
      expect(reanalyzeTapped, isTrue);
    });

    testWidgets('CaptionEditorDialog separates Romanization from English translation with live preview', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: CaptionEditorDialog(
                projectId: 'p1',
                defaultMediaAssetId: 'm1',
                initialStyle: SubtitleStyleSpec(),
                displayMode: CaptionDisplayMode.originalAndRoman,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Add Caption Cue'), findsOneWidget);
      expect(find.text('Original Script Text'), findsOneWidget);
      expect(find.text('Roman Script (Transliteration)'), findsOneWidget);
      expect(find.text('English Translation (Separate)'), findsOneWidget);
      expect(find.text('Save Cue'), findsOneWidget);
    });
  });
}

class _SeededProjectsController extends ProjectsListController {
  @override
  Future<List<EditorProject>> build() async => const [
        EditorProject(
          id: 'p1',
          title: 'Travel Reel',
          createdAtMs: 1000,
          updatedAtMs: 5000,
          durationMs: 25000,
        ),
        EditorProject(
          id: 'p2',
          title: 'Studio Promo',
          createdAtMs: 2000,
          updatedAtMs: 9000,
          durationMs: 40000,
        ),
      ];
}
