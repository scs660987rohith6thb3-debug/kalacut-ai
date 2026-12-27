import 'package:sqflite/sqflite.dart';
import '../../domain/models/analysis_and_director_models.dart';
import '../../domain/models/editor_enums_and_specs.dart';
import '../../domain/models/studio_models.dart';
import '../../domain/models/timeline_models.dart';
import 'app_database.dart';

/// Complete offline SQLite repository for projects, timeline tracks/clips,
/// captions, audio policies, AI analysis reports, hooks, and export history.
class ProjectRepository {
  ProjectRepository([AppDatabase? db]) : _dbProvider = db ?? AppDatabase.instance;

  final AppDatabase _dbProvider;

  Future<Database> get _db => _dbProvider.database;

  // --- Projects ---

  Future<List<EditorProject>> listProjects() async {
    final db = await _db;
    final rows = await db.query('projects', orderBy: 'updated_at_ms DESC');
    return rows.map(EditorProject.fromMap).toList();
  }

  Future<EditorProject?> getProject(String id) async {
    final db = await _db;
    final rows = await db.query('projects', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return EditorProject.fromMap(rows.first);
  }

  Future<void> upsertProject(EditorProject project) async {
    final db = await _db;
    await db.insert(
      'projects',
      project.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteProject(String id) async {
    final db = await _db;
    await db.delete('projects', where: 'id = ?', whereArgs: [id]);
  }

  // --- Media Assets ---

  Future<List<MediaAsset>> listMediaAssets(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      'media_assets',
      where: 'project_id = ?',
      whereArgs: [projectId],
      orderBy: 'imported_at_ms ASC',
    );
    return rows.map(MediaAsset.fromMap).toList();
  }

  Future<void> upsertMediaAsset(MediaAsset asset) async {
    final db = await _db;
    await db.insert(
      'media_assets',
      asset.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteMediaAsset(String id) async {
    final db = await _db;
    await db.delete('media_assets', where: 'id = ?', whereArgs: [id]);
  }

  // --- Tracks ---

  Future<List<TimelineTrack>> listTracks(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      'tracks',
      where: 'project_id = ?',
      whereArgs: [projectId],
      orderBy: 'order_index ASC',
    );
    return rows.map(TimelineTrack.fromMap).toList();
  }

  Future<void> replaceTracks(String projectId, List<TimelineTrack> tracks) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('tracks', where: 'project_id = ?', whereArgs: [projectId]);
      for (final track in tracks) {
        await txn.insert(
          'tracks',
          track.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> upsertTrack(TimelineTrack track) async {
    final db = await _db;
    await db.insert(
      'tracks',
      track.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // --- Clips ---

  Future<List<TimelineClip>> listClips(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      'clips',
      where: 'project_id = ?',
      whereArgs: [projectId],
      orderBy: 'timeline_start_ms ASC',
    );
    return rows.map(TimelineClip.fromMap).toList();
  }

  Future<void> replaceClips(String projectId, List<TimelineClip> clips) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('clips', where: 'project_id = ?', whereArgs: [projectId]);
      for (final clip in clips) {
        await txn.insert(
          'clips',
          clip.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> upsertClip(TimelineClip clip) async {
    final db = await _db;
    await db.insert(
      'clips',
      clip.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteClip(String clipId) async {
    final db = await _db;
    await db.delete('clips', where: 'id = ?', whereArgs: [clipId]);
  }

  // --- Captions ---

  Future<List<CaptionCue>> listCaptions(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      'captions',
      where: 'project_id = ?',
      whereArgs: [projectId],
      orderBy: 'start_ms ASC',
    );
    return rows.map(CaptionCue.fromMap).toList();
  }

  Future<void> replaceCaptions(String projectId, List<CaptionCue> cues) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('captions', where: 'project_id = ?', whereArgs: [projectId]);
      for (final cue in cues) {
        await txn.insert(
          'captions',
          cue.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  // --- Audio Policies ---

  Future<VideoAudioPolicy?> getAudioPolicy(String mediaAssetId) async {
    final db = await _db;
    final rows = await db.query(
      'audio_policies',
      where: 'media_asset_id = ?',
      whereArgs: [mediaAssetId],
    );
    if (rows.isEmpty) return null;
    return VideoAudioPolicy.fromMap(rows.first);
  }

  Future<Map<String, VideoAudioPolicy>> getAudioPoliciesForAssets(
    List<String> assetIds,
  ) async {
    if (assetIds.isEmpty) return {};
    final db = await _db;
    final placeholders = List.filled(assetIds.length, '?').join(',');
    final rows = await db.query(
      'audio_policies',
      where: 'media_asset_id IN ($placeholders)',
      whereArgs: assetIds,
    );
    final result = <String, VideoAudioPolicy>{};
    for (final row in rows) {
      final policy = VideoAudioPolicy.fromMap(row);
      result[policy.mediaAssetId] = policy;
    }
    return result;
  }

  Future<void> upsertAudioPolicy(VideoAudioPolicy policy) async {
    final db = await _db;
    await db.insert(
      'audio_policies',
      policy.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // --- AI Analyses ---

  Future<MediaAnalysisReport?> getAnalysis(String mediaAssetId) async {
    final db = await _db;
    final rows = await db.query(
      'ai_analyses',
      where: 'media_asset_id = ?',
      whereArgs: [mediaAssetId],
    );
    if (rows.isEmpty) return null;
    return MediaAnalysisReport.fromMap(rows.first);
  }

  Future<void> upsertAnalysis(MediaAnalysisReport report) async {
    final db = await _db;
    await db.insert(
      'ai_analyses',
      report.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // --- Hooks (Two-Hook Engine) ---

  Future<List<HookSpec>> listHooks(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      'hooks',
      where: 'project_id = ?',
      whereArgs: [projectId],
      orderBy: 'start_ms ASC',
    );
    return rows.map(HookSpec.fromMap).toList();
  }

  Future<void> replaceHooks(String projectId, List<HookSpec> hooks) async {
    final db = await _db;
    await db.transaction((txn) async {
      await txn.delete('hooks', where: 'project_id = ?', whereArgs: [projectId]);
      for (final hook in hooks) {
        await txn.insert(
          'hooks',
          {
            'id': '${projectId}_${hook.role.name}',
            'project_id': projectId,
            ...hook.toMap(),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  // --- Export Jobs ---

  Future<List<ExportJobRecord>> listExportJobs(String projectId) async {
    final db = await _db;
    final rows = await db.query(
      'export_jobs',
      where: 'project_id = ?',
      whereArgs: [projectId],
      orderBy: 'created_at_ms DESC',
    );
    return rows.map(ExportJobRecord.fromMap).toList();
  }

  Future<void> upsertExportJob(ExportJobRecord job) async {
    final db = await _db;
    await db.insert(
      'export_jobs',
      job.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Crash recovery: marks any export jobs still stuck in 'running' state after a restart.
  Future<int> recoverInterruptedExports() async {
    final db = await _db;
    return db.update(
      'export_jobs',
      {
        'status': 'failed',
        'error_message': 'Interrupted by app restart — safe to re-export.',
      },
      where: "status = 'running'",
    );
  }

  // --- Persistent App Settings ---

  Future<String?> getSetting(String key) async {
    final db = await _db;
    final rows = await db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [key],
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String value) async {
    final db = await _db;
    await db.insert(
      'app_settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // --- Reusable Reference Style Profiles ---

  Future<List<ReferenceStyleProfile>> listStyleProfiles() async {
    final db = await _db;
    final rows = await db.query('style_profiles', orderBy: 'created_at_ms DESC');
    return rows.map(ReferenceStyleProfile.fromMap).toList();
  }

  Future<void> upsertStyleProfile(ReferenceStyleProfile profile) async {
    final db = await _db;
    await db.insert(
      'style_profiles',
      profile.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteStyleProfile(String id) async {
    final db = await _db;
    await db.delete('style_profiles', where: 'id = ?', whereArgs: [id]);
  }

  // --- Reusable Brand Presets ---

  Future<List<BrandPreset>> listBrandPresets() async {
    final db = await _db;
    final rows = await db.query('brand_presets', orderBy: 'updated_at_ms DESC');
    return rows.map(BrandPreset.fromMap).toList();
  }

  Future<void> upsertBrandPreset(BrandPreset preset) async {
    final db = await _db;
    await db.insert(
      'brand_presets',
      preset.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteBrandPreset(String id) async {
    final db = await _db;
    await db.delete('brand_presets', where: 'id = ?', whereArgs: [id]);
  }
}
