import 'package:flutter_test/flutter_test.dart';
import 'package:kalacut_ai/core/constants/app_constants.dart';
import 'package:kalacut_ai/data/database/app_database.dart';
import 'package:kalacut_ai/domain/models/timeline_models.dart';
import 'package:kalacut_ai/domain/services/ffmpeg_command_builder.dart';
import 'package:kalacut_ai/domain/services/multilingual_registry.dart';
import 'package:kalacut_ai/domain/services/telugu_intelligence.dart';
import 'package:kalacut_ai/domain/services/translation_engine.dart';
import 'package:kalacut_ai/domain/services/universal_romanization_engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  const romanizer = UniversalRomanizationEngine();
  const translator = OfflineTranslationEngine();
  const subtitleEngine = TeluguIntelligenceEngine();

  group('UniversalRomanizationEngine (Transliteration)', () {
    test('transliterates Telugu, Hindi, Tamil, Kannada, Malayalam, Bengali, Gujarati, Punjabi, Arabic, Japanese Kana, Korean Hangul', () {
      expect(romanizer.romanize('నమస్కారం').text, equals('Namaskaram'));
      expect(romanizer.romanize('नमस्ते').text, equals('Namaste'));
      expect(romanizer.romanize('வணக்கம்').text, equals('Vanakkam'));
      expect(romanizer.romanize('ನಮಸ್ಕಾರ').text, equals('Namaskara'));
      expect(romanizer.romanize('നമസ്കാരം').text, equals('Namaskaram'));
      expect(romanizer.romanize('নমস্কার').text, equals('Namaskar'));
      expect(romanizer.romanize('નમસ્તે').text, equals('Namaste'));
      expect(romanizer.romanize('ਸਤ ਸ੍ਰੀ ਅਕਾਲ').text, equals('Sat sri akal'));
      expect(romanizer.romanize('مرحبا').text, equals('Marhaban'));
      expect(romanizer.romanize('こんにちは').text, equals('Konnichiwa'));
      expect(romanizer.romanize('안녕하세요').text, equals('Annyeonghaseyo'));
      expect(romanizer.romanize('Привет').text, equals('Privet'));
    });

    test('preserves punctuation, whitespace, and Latin words in code-switching', () {
      final res = romanizer.romanize('Hello! నమస్కారం అందరికీ?');
      expect(res.text, equals('Hello! Namaskaram andariki?'));
      expect(res.isComplete, isTrue);
    });

    test('honestly reports limitation for Chinese Hanzi instead of fabricating output', () {
      final res = romanizer.romanize('你好世界');
      expect(res.isComplete, isFalse);
      expect(res.text, equals('你好世界'));
      expect(res.limitationNote, contains('Pinyin'));
    });
  });

  group('OfflineTranslationEngine & 6 Subtitle Modes', () {
    test('keeps translation separate from Romanization and preserves timestamps', () async {
      final cues = [
        const CaptionCue(
          id: '1',
          projectId: 'p1',
          mediaAssetId: 'm1',
          startMs: 1200,
          endMs: 3800,
          text: 'నమస్కారం అందరికీ',
          romanTeluguText: 'Namaskaram andariki',
          languageCode: 'te',
        ),
        const CaptionCue(
          id: '2',
          projectId: 'p1',
          mediaAssetId: 'm1',
          startMs: 4000,
          endMs: 6500,
          text: 'ఒక ప్రత్యేకమైన అప్లికేషన్',
          romanTeluguText: 'oka pratyekamaina application',
          languageCode: 'te',
        ),
      ];

      final res = await translator.translateCues(cues: cues, targetLang: 'en');
      expect(res.translatedCount, equals(1));
      expect(res.unavailableCount, equals(1));
      expect(res.cues.first.englishTranslation, equals('Hello everyone'));
      expect(res.cues.first.startMs, equals(1200));
      expect(res.cues.first.endMs, equals(3800));
      expect(res.cues.first.romanText, equals('Namaskaram andariki'));
      expect(res.cues[1].englishTranslation, isEmpty);

      // Verify all 6 display modes cleanly
      final c = res.cues.first;
      expect(c.displayText(CaptionDisplayMode.originalScript), 'నమస్కారం అందరికీ');
      expect(c.displayText(CaptionDisplayMode.romanScript), 'Namaskaram andariki');
      expect(c.displayText(CaptionDisplayMode.englishTranslation), 'Hello everyone');
      expect(c.displayText(CaptionDisplayMode.originalAndRoman), 'నమస్కారం అందరికీ\nNamaskaram andariki');
      expect(c.displayText(CaptionDisplayMode.originalAndEnglish), 'నమస్కారం అందరికీ\nHello everyone');
      expect(c.displayText(CaptionDisplayMode.romanAndEnglish), 'Namaskaram andariki\nHello everyone');
    });

    test('preserves backwards compatibility for Phase 1 caption mode ids', () {
      expect(CaptionDisplayMode.fromId('roman_telugu'), CaptionDisplayMode.romanScript);
      expect(CaptionDisplayMode.fromId('bilingual'), CaptionDisplayMode.originalAndRoman);
    });

    test('exports styled ASS with Steeve Flashedits title, position, box, and timing offset', () {
      final ass = subtitleEngine.buildAss(
        const [
          CaptionCue(
            id: 'c1',
            projectId: 'p1',
            mediaAssetId: 'm1',
            startMs: 1000,
            endMs: 2500,
            text: 'नमस्ते',
            romanTeluguText: 'Namaste',
            englishTranslation: 'Hello',
          ),
        ],
        playResX: 1080,
        playResY: 1920,
        mode: CaptionDisplayMode.romanAndEnglish,
        style: const SubtitleStyleSpec(
          position: SubtitlePosition.top,
          fontSize: 64,
          showBackgroundBox: true,
          timingOffsetMs: 500,
        ),
      );
      expect(ass, contains('Title: Steeve Flashedits Subtitles'));
      expect(ass, contains(',64,'));
      expect(ass, contains(',3,')); // BorderStyle = 3 (box)
      expect(ass, contains(',8,60,60,')); // Top alignment = 8
      expect(ass, contains('0:00:01.50,0:00:03.00')); // +500ms offset applied
      expect(ass, contains(r'Namaste\NHello'));
    });
  });

  group('MultilingualRegistry & Branding / Watermark Rules', () {
    test('includes global languages and English UI default independent of speech', () {
      final codes = MultilingualRegistry.languages.map((l) => l.code).toSet();
      for (final expected in ['en', 'te', 'hi', 'ta', 'kn', 'ml', 'bn', 'mr', 'gu', 'pa', 'ur', 'ja', 'zh', 'ko', 'ar', 'fr', 'es', 'de']) {
        expect(codes, contains(expected));
      }
      expect(AppConstants.appName, equals('Steeve Flashedits'));
      expect(AppConstants.developerAttribution, equals('Developed By Steeve Rohith'));
      expect(AppConstants.defaultUiLanguage, equals('en'));
      expect(AppConstants.defaultSpokenLanguage, equals('auto'));
    });

    test('FFmpeg export includes ZERO watermark by default, and opt-in tag when chosen', () {
      const builder = FfmpegCommandBuilder();
      final baseAssets = {
        'v1': const MediaAsset(
          id: 'v1',
          projectId: 'p1',
          filePath: '/tmp/v1.mp4',
          displayName: 'v1.mp4',
          kind: MediaKind.video,
          durationMs: 4000,
          importedAtMs: 0,
        ),
      };
      final clips = const [
        TimelineClip(
          id: 'c1',
          projectId: 'p1',
          trackId: 't1',
          mediaAssetId: 'v1',
          label: 'Clip',
          timelineStartMs: 0,
          sourceStartMs: 0,
          sourceEndMs: 4000,
        ),
      ];
      final noWatermarkArgs = builder.buildExportArgs(
        ExportRenderRequest(
          project: const EditorProject(id: 'p1', title: 'T', createdAtMs: 0, updatedAtMs: 0),
          assetsById: baseAssets,
          videoClips: clips,
          musicClips: const [],
          sfxClips: const [],
          audioPolicies: const {},
          outputPath: '/tmp/out.mp4',
        ),
      );
      expect(noWatermarkArgs.join(' '), isNot(contains('drawtext')));

      final brandedArgs = builder.buildExportArgs(
        ExportRenderRequest(
          project: const EditorProject(id: 'p1', title: 'T', createdAtMs: 0, updatedAtMs: 0),
          assetsById: baseAssets,
          videoClips: clips,
          musicClips: const [],
          sfxClips: const [],
          audioPolicies: const {},
          outputPath: '/tmp/out.mp4',
          exportBranding: ExportBrandingOption.subtleCorner,
        ),
      );
      expect(brandedArgs.join(' '), contains('Steeve Flashedits'));
    });
  });

  test('SQLite v1 -> v2 upgrade migration preserves existing Phase 1 projects & captions', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    // Simulate legacy Phase 1 v1 tables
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
        preferred_language TEXT NOT NULL DEFAULT 'te',
        caption_mode TEXT NOT NULL DEFAULT 'bilingual',
        burn_captions INTEGER NOT NULL DEFAULT 1,
        reference_asset_id TEXT,
        thumbnail_path TEXT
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
        language_code TEXT NOT NULL DEFAULT 'te',
        speaker TEXT NOT NULL DEFAULT 'Speaker 1',
        importance_score REAL NOT NULL DEFAULT 0.5,
        emotion TEXT NOT NULL DEFAULT 'neutral',
        is_hook_candidate INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.insert('projects', {
      'id': 'legacy_1',
      'title': 'Old Project',
      'created_at_ms': 1,
      'updated_at_ms': 2,
      'caption_mode': 'bilingual',
    });
    await db.insert('captions', {
      'id': 'cap_1',
      'project_id': 'legacy_1',
      'start_ms': 0,
      'end_ms': 1000,
      'text': 'నమస్కారం',
      'roman_telugu_text': 'Namaskaram',
    });

    // Run real v1 -> v2 upgrade
    await AppDatabase.upgradeSchema(db, 1, 2);

    final projRow = (await db.query('projects', where: 'id = ?', whereArgs: ['legacy_1'])).first;
    final migrated = EditorProject.fromMap(projRow);
    expect(migrated.title, 'Old Project');
    expect(migrated.captionMode, CaptionDisplayMode.originalAndRoman);
    expect(migrated.exportBranding, ExportBrandingOption.none);

    final capRow = (await db.query('captions', where: 'id = ?', whereArgs: ['cap_1'])).first;
    final migratedCue = CaptionCue.fromMap(capRow);
    expect(migratedCue.text, 'నమస్కారం');
    expect(migratedCue.englishTranslation, isEmpty);

    await db.insert('app_settings', {'key': 'ram_profile', 'value': 'low4gb'});
    final setting = await db.query('app_settings', where: 'key = ?', whereArgs: ['ram_profile']);
    expect(setting.first['value'], 'low4gb');

    await db.close();
  });
}
