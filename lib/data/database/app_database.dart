import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../../core/constants/app_constants.dart';

/// Singleton SQLite database manager for Steeve Flashedits.
///
/// Upgrade safety: keeps `AppConstants.dbName` (`kalacut_ai.db`) and performs
/// non-destructive v1 -> v2 schema migrations so existing Phase 1 user projects
/// and edits are preserved intact.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    final dir = await getDatabasesPath();
    final path = p.join(dir, AppConstants.dbName);
    _db = await openDatabase(
      path,
      version: AppConstants.dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: createSchema,
      onUpgrade: upgradeSchema,
    );
    return _db!;
  }

  /// Allows tests using sqflite_common_ffi to attach an isolated database.
  void attachTestDatabase(Database db) {
    _db = db;
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  static Future<void> createSchema(Database db, int version) async {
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
        plan_approved INTEGER NOT NULL DEFAULT 0,
        brand_preset_id TEXT,
        style_profile_id TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE media_assets (
        id TEXT PRIMARY KEY,
        project_id TEXT NOT NULL,
        file_path TEXT NOT NULL,
        display_name TEXT NOT NULL,
        kind TEXT NOT NULL DEFAULT 'video',
        duration_ms INTEGER NOT NULL DEFAULT 0,
        width INTEGER NOT NULL DEFAULT 1920,
        height INTEGER NOT NULL DEFAULT 1080,
        fps REAL NOT NULL DEFAULT 30.0,
        has_audio INTEGER NOT NULL DEFAULT 1,
        audio_sample_rate INTEGER NOT NULL DEFAULT 48000,
        audio_channels INTEGER NOT NULL DEFAULT 2,
        file_size_bytes INTEGER NOT NULL DEFAULT 0,
        thumbnail_path TEXT,
        extracted_wav_path TEXT,
        codec_name TEXT NOT NULL DEFAULT 'h264',
        imported_at_ms INTEGER NOT NULL,
        FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE tracks (
        id TEXT PRIMARY KEY,
        project_id TEXT NOT NULL,
        type TEXT NOT NULL,
        label TEXT NOT NULL,
        order_index INTEGER NOT NULL DEFAULT 0,
        is_muted INTEGER NOT NULL DEFAULT 0,
        is_solo INTEGER NOT NULL DEFAULT 0,
        is_locked INTEGER NOT NULL DEFAULT 0,
        volume REAL NOT NULL DEFAULT 1.0,
        FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE clips (
        id TEXT PRIMARY KEY,
        project_id TEXT NOT NULL,
        track_id TEXT NOT NULL,
        media_asset_id TEXT NOT NULL,
        label TEXT NOT NULL,
        timeline_start_ms INTEGER NOT NULL DEFAULT 0,
        source_start_ms INTEGER NOT NULL DEFAULT 0,
        source_end_ms INTEGER NOT NULL DEFAULT 0,
        speed REAL NOT NULL DEFAULT 1.0,
        volume REAL NOT NULL DEFAULT 1.0,
        is_muted INTEGER NOT NULL DEFAULT 0,
        is_dialogue_protected INTEGER NOT NULL DEFAULT 1,
        fade_in_ms INTEGER NOT NULL DEFAULT 0,
        fade_out_ms INTEGER NOT NULL DEFAULT 0,
        noise_reduction REAL NOT NULL DEFAULT 0.0,
        transition_json TEXT NOT NULL DEFAULT '{}',
        color_grade_json TEXT NOT NULL DEFAULT '{}',
        reframe_json TEXT NOT NULL DEFAULT '[]',
        effects_json TEXT NOT NULL DEFAULT '[]',
        hook_tag TEXT,
        emotion_tag TEXT,
        waveform_json TEXT NOT NULL DEFAULT '[]',
        FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE CASCADE,
        FOREIGN KEY (track_id) REFERENCES tracks(id) ON DELETE CASCADE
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
        is_hook_candidate INTEGER NOT NULL DEFAULT 0,
        words_json TEXT NOT NULL DEFAULT '[]',
        FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE audio_policies (
        media_asset_id TEXT PRIMARY KEY,
        video_label TEXT NOT NULL,
        mode TEXT NOT NULL DEFAULT 'preserve_original',
        preserve_dialogue_locked INTEGER NOT NULL DEFAULT 1,
        has_detected_dialogue INTEGER NOT NULL DEFAULT 1,
        has_detected_bgm INTEGER NOT NULL DEFAULT 0,
        has_detected_sfx INTEGER NOT NULL DEFAULT 0,
        replacement_music_path TEXT,
        bgm_volume REAL NOT NULL DEFAULT 0.28,
        dialogue_volume REAL NOT NULL DEFAULT 1.0,
        noise_reduction_strength REAL NOT NULL DEFAULT 0.0,
        fade_in_ms INTEGER NOT NULL DEFAULT 0,
        fade_out_ms INTEGER NOT NULL DEFAULT 0,
        user_instruction TEXT NOT NULL DEFAULT '',
        explicitly_confirmed INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE ai_analyses (
        media_asset_id TEXT PRIMARY KEY,
        analyzed_at_ms INTEGER NOT NULL,
        vad_engine TEXT NOT NULL,
        report_json TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE export_jobs (
        id TEXT PRIMARY KEY,
        project_id TEXT NOT NULL,
        output_path TEXT NOT NULL,
        width INTEGER NOT NULL,
        height INTEGER NOT NULL,
        fps INTEGER NOT NULL,
        status TEXT NOT NULL,
        progress REAL NOT NULL DEFAULT 0.0,
        audio_audit_summary TEXT NOT NULL DEFAULT '',
        created_at_ms INTEGER NOT NULL,
        error_message TEXT,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        file_size_bytes INTEGER NOT NULL DEFAULT 0,
        hw_accelerated INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE hooks (
        id TEXT PRIMARY KEY,
        project_id TEXT NOT NULL,
        role TEXT NOT NULL,
        start_ms INTEGER NOT NULL,
        end_ms INTEGER NOT NULL,
        headline TEXT NOT NULL,
        telugu_headline TEXT NOT NULL DEFAULT '',
        roman_telugu_headline TEXT NOT NULL DEFAULT '',
        rationale TEXT NOT NULL DEFAULT '',
        source_clip_id TEXT NOT NULL DEFAULT '',
        source_start_ms INTEGER NOT NULL DEFAULT 0,
        visual_treatment TEXT NOT NULL DEFAULT 'zoom_punch',
        score REAL NOT NULL DEFAULT 0.8,
        is_enabled INTEGER NOT NULL DEFAULT 1,
        FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE style_profiles (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        source_file_name TEXT NOT NULL DEFAULT '',
        created_at_ms INTEGER NOT NULL,
        aspect_ratio_id TEXT NOT NULL DEFAULT '9:16',
        width INTEGER NOT NULL DEFAULT 1080,
        height INTEGER NOT NULL DEFAULT 1920,
        fps REAL NOT NULL DEFAULT 30.0,
        duration_ms INTEGER NOT NULL DEFAULT 0,
        scene_change_count INTEGER NOT NULL DEFAULT 0,
        avg_shot_duration_ms INTEGER NOT NULL DEFAULT 2400,
        cuts_per_minute REAL NOT NULL DEFAULT 25.0,
        pacing_label TEXT NOT NULL DEFAULT 'balanced',
        estimated_bpm REAL NOT NULL DEFAULT 118.0,
        brightness REAL NOT NULL DEFAULT 0.0,
        contrast REAL NOT NULL DEFAULT 1.0,
        saturation REAL NOT NULL DEFAULT 1.0,
        suggested_lut TEXT NOT NULL DEFAULT 'warm_cinema.cube',
        transition_style TEXT NOT NULL DEFAULT 'crossfade',
        caption_position TEXT NOT NULL DEFAULT 'bottom',
        has_dialogue INTEGER NOT NULL DEFAULT 1,
        has_background_music INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE brand_presets (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        primary_color_hex INTEGER NOT NULL DEFAULT 4292448827,
        text_color_hex INTEGER NOT NULL DEFAULT 4294967295,
        background_box_hex INTEGER NOT NULL DEFAULT 3087007744,
        font_family TEXT NOT NULL DEFAULT 'Noto Sans Telugu',
        caption_font_size INTEGER NOT NULL DEFAULT 54,
        caption_position TEXT NOT NULL DEFAULT 'bottom',
        caption_animation TEXT NOT NULL DEFAULT 'word_highlight',
        show_background_box INTEGER NOT NULL DEFAULT 1,
        logo_path TEXT,
        default_aspect_ratio TEXT NOT NULL DEFAULT '9:16',
        preferred_pacing TEXT NOT NULL DEFAULT 'balanced',
        updated_at_ms INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('CREATE INDEX idx_assets_project ON media_assets(project_id)');
    await db.execute('CREATE INDEX idx_tracks_project ON tracks(project_id)');
    await db.execute('CREATE INDEX idx_clips_project ON clips(project_id)');
    await db.execute('CREATE INDEX idx_captions_project ON captions(project_id)');
    await db.execute('CREATE INDEX idx_exports_project ON export_jobs(project_id)');
  }

  /// Safe non-destructive v1 -> v2 -> v3 -> v4 upgrades preserving all existing projects & data.
  static Future<void> upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    Future<void> safeAlter(String sql) async {
      try {
        await db.execute(sql);
      } catch (_) {}
    }

    if (oldVersion < 2) {
      await safeAlter(
        "ALTER TABLE projects ADD COLUMN target_translation_language TEXT NOT NULL DEFAULT 'en'",
      );
      await safeAlter(
        "ALTER TABLE projects ADD COLUMN subtitle_style_json TEXT NOT NULL DEFAULT '{}'",
      );
      await safeAlter(
        "ALTER TABLE projects ADD COLUMN export_branding TEXT NOT NULL DEFAULT 'none'",
      );
      await safeAlter(
        "ALTER TABLE captions ADD COLUMN english_translation TEXT NOT NULL DEFAULT ''",
      );
      await safeAlter(
        "ALTER TABLE captions ADD COLUMN translated_text TEXT NOT NULL DEFAULT ''",
      );
      await safeAlter(
        "ALTER TABLE captions ADD COLUMN subtitle_track_id TEXT NOT NULL DEFAULT 'main'",
      );
      await db.execute('''
        CREATE TABLE IF NOT EXISTS app_settings (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )
      ''');
    }
    if (oldVersion < 3) {
      await safeAlter(
        'ALTER TABLE projects ADD COLUMN duration_ms INTEGER NOT NULL DEFAULT 0',
      );
      await safeAlter(
        "ALTER TABLE projects ADD COLUMN clip_order_json TEXT NOT NULL DEFAULT '[]'",
      );
      await safeAlter(
        "ALTER TABLE projects ADD COLUMN reference_media_json TEXT NOT NULL DEFAULT '[]'",
      );
      await safeAlter(
        "ALTER TABLE projects ADD COLUMN editing_plan_json TEXT NOT NULL DEFAULT ''",
      );
      await safeAlter(
        'ALTER TABLE projects ADD COLUMN plan_approved INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (oldVersion < 4) {
      await safeAlter('ALTER TABLE projects ADD COLUMN brand_preset_id TEXT');
      await safeAlter('ALTER TABLE projects ADD COLUMN style_profile_id TEXT');
      await safeAlter(
        "ALTER TABLE captions ADD COLUMN words_json TEXT NOT NULL DEFAULT '[]'",
      );
      await db.execute('''
        CREATE TABLE IF NOT EXISTS style_profiles (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          source_file_name TEXT NOT NULL DEFAULT '',
          created_at_ms INTEGER NOT NULL,
          aspect_ratio_id TEXT NOT NULL DEFAULT '9:16',
          width INTEGER NOT NULL DEFAULT 1080,
          height INTEGER NOT NULL DEFAULT 1920,
          fps REAL NOT NULL DEFAULT 30.0,
          duration_ms INTEGER NOT NULL DEFAULT 0,
          scene_change_count INTEGER NOT NULL DEFAULT 0,
          avg_shot_duration_ms INTEGER NOT NULL DEFAULT 2400,
          cuts_per_minute REAL NOT NULL DEFAULT 25.0,
          pacing_label TEXT NOT NULL DEFAULT 'balanced',
          estimated_bpm REAL NOT NULL DEFAULT 118.0,
          brightness REAL NOT NULL DEFAULT 0.0,
          contrast REAL NOT NULL DEFAULT 1.0,
          saturation REAL NOT NULL DEFAULT 1.0,
          suggested_lut TEXT NOT NULL DEFAULT 'warm_cinema.cube',
          transition_style TEXT NOT NULL DEFAULT 'crossfade',
          caption_position TEXT NOT NULL DEFAULT 'bottom',
          has_dialogue INTEGER NOT NULL DEFAULT 1,
          has_background_music INTEGER NOT NULL DEFAULT 0
        )
      ''');
      await db.execute('''
        CREATE TABLE IF NOT EXISTS brand_presets (
          id TEXT PRIMARY KEY,
          name TEXT NOT NULL,
          primary_color_hex INTEGER NOT NULL DEFAULT 4292448827,
          text_color_hex INTEGER NOT NULL DEFAULT 4294967295,
          background_box_hex INTEGER NOT NULL DEFAULT 3087007744,
          font_family TEXT NOT NULL DEFAULT 'Noto Sans Telugu',
          caption_font_size INTEGER NOT NULL DEFAULT 54,
          caption_position TEXT NOT NULL DEFAULT 'bottom',
          caption_animation TEXT NOT NULL DEFAULT 'word_highlight',
          show_background_box INTEGER NOT NULL DEFAULT 1,
          logo_path TEXT,
          default_aspect_ratio TEXT NOT NULL DEFAULT '9:16',
          preferred_pacing TEXT NOT NULL DEFAULT 'balanced',
          updated_at_ms INTEGER NOT NULL DEFAULT 0
        )
      ''');
    }
  }
}
