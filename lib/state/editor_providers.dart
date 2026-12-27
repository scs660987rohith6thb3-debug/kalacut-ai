import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:whisper_ggml_plus/whisper_ggml_plus.dart';

import '../core/constants/app_constants.dart';
import '../data/database/project_repository.dart';
import '../data/services/ffmpeg_service.dart';
import '../data/services/model_and_asset_service.dart';
import '../data/services/silero_vad_service.dart';
import '../data/services/vision_tracking_service.dart';
import '../data/services/whisper_service.dart';
import '../domain/models/analysis_and_director_models.dart';
import '../domain/models/editor_enums_and_specs.dart';
import '../domain/models/studio_models.dart';
import '../domain/models/timeline_models.dart';
import '../domain/services/ai_director_engine.dart';
import '../domain/services/audio_policy_guard.dart';
import '../domain/services/beat_detection_engine.dart';
import '../domain/services/color_grade_presets.dart';
import '../domain/services/edl_patch_engine.dart';
import '../domain/services/ffmpeg_command_builder.dart';
import '../domain/services/smart_reframe_engine.dart';
import '../domain/services/style_analyzer_service.dart';
import '../domain/services/telugu_intelligence.dart';
import '../domain/services/translation_engine.dart';
import '../domain/services/two_hook_engine.dart';
import '../domain/services/universal_romanization_engine.dart';
import '../domain/services/vad_silence_engine.dart';
import '../platform/media_platform_bridge.dart';

// --- Core DI Providers ---

final mediaPlatformBridgeProvider = Provider<MediaPlatformBridge>(
  (_) => const DefaultMediaPlatformBridge(),
);

final featureAccessProvider = Provider<FeatureAccessPolicy>(
  (_) => const LaunchFreeAccessPolicy(),
);

final projectRepositoryProvider = Provider<ProjectRepository>(
  (_) => ProjectRepository(),
);

final ffmpegCommandBuilderProvider = Provider<FfmpegCommandBuilder>(
  (_) => const FfmpegCommandBuilder(),
);

final ffmpegServiceProvider = Provider<FfmpegService>(
  (ref) => FfmpegService(
    builder: ref.watch(ffmpegCommandBuilderProvider),
    platformBridge: ref.watch(mediaPlatformBridgeProvider),
  ),
);

final vadSilenceEngineProvider = Provider<VadSilenceEngine>(
  (_) => const VadSilenceEngine(),
);

final sileroVadServiceProvider = Provider<SileroVadService>(
  (ref) => SileroVadService(dspEngine: ref.watch(vadSilenceEngineProvider)),
);

final beatDetectionEngineProvider = Provider<BeatDetectionEngine>(
  (_) => const BeatDetectionEngine(),
);

final universalRomanizerProvider = Provider<UniversalRomanizationEngine>(
  (_) => const UniversalRomanizationEngine(),
);

final translationEngineProvider = Provider<OfflineTranslationEngine>(
  (_) => const OfflineTranslationEngine(),
);

final teluguEngineProvider = Provider<TeluguIntelligenceEngine>(
  (ref) => TeluguIntelligenceEngine(
    romanizer: ref.watch(universalRomanizerProvider),
  ),
);

final audioPolicyGuardProvider = Provider<AudioPolicyGuard>(
  (_) => const AudioPolicyGuard(),
);

final smartReframeEngineProvider = Provider<SmartReframeEngine>(
  (_) => const SmartReframeEngine(),
);

final twoHookEngineProvider = Provider<TwoHookEngine>(
  (ref) => TwoHookEngine(telugu: ref.watch(teluguEngineProvider)),
);

final aiDirectorEngineProvider = Provider<AiDirectorEngine>(
  (ref) => AiDirectorEngine(
    audioGuard: ref.watch(audioPolicyGuardProvider),
    hookEngine: ref.watch(twoHookEngineProvider),
    beatEngine: ref.watch(beatDetectionEngineProvider),
  ),
);

final visionTrackingServiceProvider = Provider<VisionTrackingService>(
  (_) => const VisionTrackingService(),
);

final whisperServiceProvider = Provider<WhisperService>(
  (ref) => WhisperService(
    ffmpeg: ref.watch(ffmpegServiceProvider),
    telugu: ref.watch(teluguEngineProvider),
  ),
);

final modelAndAssetServiceProvider = Provider<ModelAndAssetService>(
  (_) => ModelAndAssetService(),
);

final styleAnalyzerServiceProvider = Provider<StyleAnalyzerService>(
  (ref) => StyleAnalyzerService(
    ffmpeg: ref.watch(ffmpegServiceProvider),
    beatEngine: ref.watch(beatDetectionEngineProvider),
    vadEngine: ref.watch(vadSilenceEngineProvider),
  ),
);

final edlPatchEngineProvider = Provider<EdlPatchEngine>(
  (_) => const EdlPatchEngine(),
);

final styleProfilesProvider =
    AsyncNotifierProvider<StyleProfilesController, List<ReferenceStyleProfile>>(
  StyleProfilesController.new,
);

class StyleProfilesController
    extends AsyncNotifier<List<ReferenceStyleProfile>> {
  @override
  Future<List<ReferenceStyleProfile>> build() =>
      ref.watch(projectRepositoryProvider).listStyleProfiles();

  Future<void> save(ReferenceStyleProfile profile) async {
    await ref.read(projectRepositoryProvider).upsertStyleProfile(profile);
    if (!ref.mounted) return;
    state = AsyncData(
      await ref.read(projectRepositoryProvider).listStyleProfiles(),
    );
  }

  Future<void> delete(String id) async {
    await ref.read(projectRepositoryProvider).deleteStyleProfile(id);
    if (!ref.mounted) return;
    state = AsyncData(
      await ref.read(projectRepositoryProvider).listStyleProfiles(),
    );
  }
}

final brandPresetsProvider =
    AsyncNotifierProvider<BrandPresetsController, List<BrandPreset>>(
  BrandPresetsController.new,
);

class BrandPresetsController extends AsyncNotifier<List<BrandPreset>> {
  @override
  Future<List<BrandPreset>> build() =>
      ref.watch(projectRepositoryProvider).listBrandPresets();

  Future<void> save(BrandPreset preset) async {
    await ref.read(projectRepositoryProvider).upsertBrandPreset(preset);
    if (!ref.mounted) return;
    state = AsyncData(
      await ref.read(projectRepositoryProvider).listBrandPresets(),
    );
  }

  Future<void> delete(String id) async {
    await ref.read(projectRepositoryProvider).deleteBrandPreset(id);
    if (!ref.mounted) return;
    state = AsyncData(
      await ref.read(projectRepositoryProvider).listBrandPresets(),
    );
  }
}

// --- Device RAM Profile (4GB / 6GB / 8GB+) ---

final ramProfileProvider =
    NotifierProvider<RamProfileController, RenderMemoryProfile>(
  RamProfileController.new,
);

class RamProfileController extends Notifier<RenderMemoryProfile> {
  @override
  RenderMemoryProfile build() {
    _hydrate();
    return RenderMemoryProfile.balanced6gb;
  }

  Future<void> _hydrate() async {
    final saved =
        await ref.read(projectRepositoryProvider).getSetting('ram_profile');
    if (!ref.mounted || saved == null) return;
    state = RenderMemoryProfile.fromId(saved);
  }

  Future<void> setProfile(RenderMemoryProfile profile) async {
    state = profile;
    await ref
        .read(projectRepositoryProvider)
        .setSetting('ram_profile', profile.id);
  }
}

// --- Bundled offline assets bootstrap ---

final bundledAssetsProvider = FutureProvider<BundledAssetPaths>((ref) async {
  return ref.watch(modelAndAssetServiceProvider).ensureBundledAssetsExtracted();
});

final engineCapabilitiesProvider =
    FutureProvider<EngineCapabilitySnapshot>((ref) async {
  final ram = ref.watch(ramProfileProvider);
  final bridge = ref.watch(mediaPlatformBridgeProvider);
  final service = ref.watch(modelAndAssetServiceProvider);
  await ref.watch(bundledAssetsProvider.future);
  return service.buildCapabilitySnapshot(
    ramProfile: ram,
    faceTrackingSupported: bridge.supportsMlKitFaceDetection,
    supportedLanguageCount: 21,
  );
});

final offlineModelsProvider =
    AsyncNotifierProvider<OfflineModelsController, List<OfflineModelInfo>>(
  OfflineModelsController.new,
);

class OfflineModelsController extends AsyncNotifier<List<OfflineModelInfo>> {
  @override
  Future<List<OfflineModelInfo>> build() async {
    return ref.watch(modelAndAssetServiceProvider).listInstalledStatus();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = AsyncData(
      await ref.read(modelAndAssetServiceProvider).listInstalledStatus(),
    );
  }

  Future<void> importLocalModel(OfflineModelInfo target, String sourcePath) async {
    await ref
        .read(modelAndAssetServiceProvider)
        .importLocalModel(target: target, sourceFilePath: sourcePath);
    if (!ref.mounted) return;
    await refresh();
  }

  Future<void> deleteModel(OfflineModelInfo target) async {
    await ref.read(modelAndAssetServiceProvider).deleteModel(target);
    if (!ref.mounted) return;
    await refresh();
  }
}

// --- Projects List ---

final projectsListProvider =
    AsyncNotifierProvider<ProjectsListController, List<EditorProject>>(
  ProjectsListController.new,
);

class ProjectsListController extends AsyncNotifier<List<EditorProject>> {
  @override
  Future<List<EditorProject>> build() async {
    return ref.watch(projectRepositoryProvider).listProjects();
  }

  Future<EditorProject> createProject({
    required String title,
    VideoAspectRatio aspectRatio = VideoAspectRatio.vertical9x16,
    String preferredLanguage = AppConstants.defaultSpokenLanguage,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final projectId = const Uuid().v4();
    final project = EditorProject(
      id: projectId,
      title: title.trim().isEmpty ? 'Untitled Steeve Edit' : title.trim(),
      createdAtMs: now,
      updatedAtMs: now,
      aspectRatio: aspectRatio,
      preferredLanguage: preferredLanguage,
    );

    final repo = ref.read(projectRepositoryProvider);
    await repo.upsertProject(project);

    // Pre-create editable multi-track NLE stack.
    final tracks = [
      TimelineTrack(
        id: const Uuid().v4(),
        projectId: projectId,
        type: TrackType.video,
        label: 'Main Video',
        orderIndex: 0,
      ),
      TimelineTrack(
        id: const Uuid().v4(),
        projectId: projectId,
        type: TrackType.overlay,
        label: 'B-Roll / Overlay',
        orderIndex: 1,
      ),
      TimelineTrack(
        id: const Uuid().v4(),
        projectId: projectId,
        type: TrackType.originalAudio,
        label: 'Original Dialogue',
        orderIndex: 2,
        isLocked: true, // Protected by default!
      ),
      TimelineTrack(
        id: const Uuid().v4(),
        projectId: projectId,
        type: TrackType.music,
        label: 'Music / BGM',
        orderIndex: 3,
        volume: 0.30,
      ),
      TimelineTrack(
        id: const Uuid().v4(),
        projectId: projectId,
        type: TrackType.sfx,
        label: 'SFX',
        orderIndex: 4,
        volume: 0.70,
      ),
      TimelineTrack(
        id: const Uuid().v4(),
        projectId: projectId,
        type: TrackType.captions,
        label: 'Captions',
        orderIndex: 5,
      ),
      TimelineTrack(
        id: const Uuid().v4(),
        projectId: projectId,
        type: TrackType.effects,
        label: 'Effects / LUT',
        orderIndex: 6,
      ),
    ];
    await repo.replaceTracks(projectId, tracks);

    if (ref.mounted) {
      final list = await repo.listProjects();
      state = AsyncData(list);
    }
    return project;
  }

  Future<void> renameProject(String id, String newTitle) async {
    final repo = ref.read(projectRepositoryProvider);
    final existing = await repo.getProject(id);
    if (existing == null) return;
    final clean = newTitle.trim().isEmpty
        ? AppConstants.defaultProjectName
        : newTitle.trim();
    await repo.upsertProject(
      existing.copyWith(
        title: clean,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    if (!ref.mounted) return;
    state = AsyncData(await repo.listProjects());
  }

  Future<void> deleteProject(String id) async {
    final repo = ref.read(projectRepositoryProvider);
    await repo.deleteProject(id);
    if (!ref.mounted) return;
    state = AsyncData(await repo.listProjects());
  }
}

// --- Active Editor Session State ---

class EditorSnapshot {
  const EditorSnapshot({
    required this.clips,
    required this.captions,
    required this.hooks,
  });

  final List<TimelineClip> clips;
  final List<CaptionCue> captions;
  final List<HookSpec> hooks;
}

class ActiveEditorState {
  const ActiveEditorState({
    this.project,
    this.assets = const [],
    this.tracks = const [],
    this.clips = const [],
    this.captions = const [],
    this.audioPolicies = const {},
    this.analyses = const {},
    this.hooks = const [],
    this.exportJobs = const [],
    this.selectedClipId,
    this.playheadMs = 0,
    this.isPlaying = false,
    this.isBusy = false,
    this.busyLabel = '',
    this.lastPlan,
    this.pendingClarifications = const [],
    this.timelineZoom = 1.0,
    this.undoStack = const [],
    this.redoStack = const [],
    this.lastError,
  });

  final EditorProject? project;
  final List<MediaAsset> assets;
  final List<TimelineTrack> tracks;
  final List<TimelineClip> clips;
  final List<CaptionCue> captions;
  final Map<String, VideoAudioPolicy> audioPolicies;
  final Map<String, MediaAnalysisReport> analyses;
  final List<HookSpec> hooks;
  final List<ExportJobRecord> exportJobs;
  final String? selectedClipId;
  final int playheadMs;
  final bool isPlaying;
  final bool isBusy;
  final String busyLabel;
  final AiDirectorPlan? lastPlan;
  final List<AudioClarificationQuestion> pendingClarifications;
  final double timelineZoom;
  final List<EditorSnapshot> undoStack;
  final List<EditorSnapshot> redoStack;
  final String? lastError;

  TimelineClip? get selectedClip {
    if (selectedClipId == null) return null;
    for (final c in clips) {
      if (c.id == selectedClipId) return c;
    }
    return null;
  }

  TimelineTrack? trackByType(TrackType type) {
    for (final t in tracks) {
      if (t.type == type) return t;
    }
    return null;
  }

  List<TimelineClip> get videoClips {
    final track = trackByType(TrackType.video);
    if (track == null) return const [];
    return clips.where((c) => c.trackId == track.id).toList()
      ..sort((a, b) => a.timelineStartMs.compareTo(b.timelineStartMs));
  }

  List<TimelineClip> get musicClips {
    final track = trackByType(TrackType.music);
    if (track == null) return const [];
    return clips.where((c) => c.trackId == track.id).toList()
      ..sort((a, b) => a.timelineStartMs.compareTo(b.timelineStartMs));
  }

  List<TimelineClip> get sfxClips {
    final track = trackByType(TrackType.sfx);
    if (track == null) return const [];
    return clips.where((c) => c.trackId == track.id).toList()
      ..sort((a, b) => a.timelineStartMs.compareTo(b.timelineStartMs));
  }

  Map<String, MediaAsset> get assetsById => {
        for (final a in assets) a.id: a,
      };

  int get totalDurationMs {
    int maxEnd = 0;
    for (final c in clips) {
      if (c.timelineEndMs > maxEnd) maxEnd = c.timelineEndMs;
    }
    for (final cue in captions) {
      if (cue.endMs > maxEnd) maxEnd = cue.endMs;
    }
    return maxEnd;
  }

  List<BeatMarker> get allBeats {
    for (final a in assets) {
      final report = analyses[a.id];
      if (report != null && report.beatMarkers.isNotEmpty) {
        return report.beatMarkers;
      }
    }
    return const [];
  }

  ActiveEditorState copyWith({
    EditorProject? project,
    List<MediaAsset>? assets,
    List<TimelineTrack>? tracks,
    List<TimelineClip>? clips,
    List<CaptionCue>? captions,
    Map<String, VideoAudioPolicy>? audioPolicies,
    Map<String, MediaAnalysisReport>? analyses,
    List<HookSpec>? hooks,
    List<ExportJobRecord>? exportJobs,
    String? selectedClipId,
    bool clearSelectedClip = false,
    int? playheadMs,
    bool? isPlaying,
    bool? isBusy,
    String? busyLabel,
    AiDirectorPlan? lastPlan,
    List<AudioClarificationQuestion>? pendingClarifications,
    double? timelineZoom,
    List<EditorSnapshot>? undoStack,
    List<EditorSnapshot>? redoStack,
    String? lastError,
    bool clearError = false,
  }) =>
      ActiveEditorState(
        project: project ?? this.project,
        assets: assets ?? this.assets,
        tracks: tracks ?? this.tracks,
        clips: clips ?? this.clips,
        captions: captions ?? this.captions,
        audioPolicies: audioPolicies ?? this.audioPolicies,
        analyses: analyses ?? this.analyses,
        hooks: hooks ?? this.hooks,
        exportJobs: exportJobs ?? this.exportJobs,
        selectedClipId:
            clearSelectedClip ? null : (selectedClipId ?? this.selectedClipId),
        playheadMs: playheadMs ?? this.playheadMs,
        isPlaying: isPlaying ?? this.isPlaying,
        isBusy: isBusy ?? this.isBusy,
        busyLabel: busyLabel ?? this.busyLabel,
        lastPlan: lastPlan ?? this.lastPlan,
        pendingClarifications:
            pendingClarifications ?? this.pendingClarifications,
        timelineZoom: timelineZoom ?? this.timelineZoom,
        undoStack: undoStack ?? this.undoStack,
        redoStack: redoStack ?? this.redoStack,
        lastError: clearError ? null : (lastError ?? this.lastError),
      );
}

final activeEditorProvider =
    NotifierProvider<ActiveEditorController, ActiveEditorState>(
  ActiveEditorController.new,
);

class ActiveEditorController extends Notifier<ActiveEditorState> {
  @override
  ActiveEditorState build() => const ActiveEditorState();

  ProjectRepository get _repo => ref.read(projectRepositoryProvider);

  Future<void> loadProject(String projectId) async {
    state = state.copyWith(isBusy: true, busyLabel: 'Opening project…', clearError: true);
    final project = await _repo.getProject(projectId);
    if (!ref.mounted || project == null) {
      state = state.copyWith(isBusy: false, busyLabel: '');
      return;
    }

    final assets = await _repo.listMediaAssets(projectId);
    final tracks = await _repo.listTracks(projectId);
    final clips = await _repo.listClips(projectId);
    final captions = await _repo.listCaptions(projectId);
    final hooks = await _repo.listHooks(projectId);
    final exports = await _repo.listExportJobs(projectId);
    final policies =
        await _repo.getAudioPoliciesForAssets(assets.map((e) => e.id).toList());

    final analyses = <String, MediaAnalysisReport>{};
    for (final asset in assets) {
      final rep = await _repo.getAnalysis(asset.id);
      if (rep != null) analyses[asset.id] = rep;
    }

    if (!ref.mounted) return;
    state = ActiveEditorState(
      project: project,
      assets: assets,
      tracks: tracks,
      clips: clips,
      captions: captions,
      audioPolicies: policies,
      analyses: analyses,
      hooks: hooks,
      exportJobs: exports,
      selectedClipId: clips.isNotEmpty ? clips.first.id : null,
      isBusy: false,
    );
  }

  // --- Undo / Redo helpers ---

  void _pushUndoSnapshot() {
    final snap = EditorSnapshot(
      clips: [...state.clips],
      captions: [...state.captions],
      hooks: [...state.hooks],
    );
    final stack = [...state.undoStack, snap];
    if (stack.length > 30) stack.removeAt(0);
    state = state.copyWith(undoStack: stack, redoStack: const []);
  }

  Future<void> undo() async {
    if (state.undoStack.isEmpty || state.project == null) return;
    final currentSnap = EditorSnapshot(
      clips: [...state.clips],
      captions: [...state.captions],
      hooks: [...state.hooks],
    );
    final prev = state.undoStack.last;
    final nextUndo = [...state.undoStack]..removeLast();
    state = state.copyWith(
      clips: prev.clips,
      captions: prev.captions,
      hooks: prev.hooks,
      undoStack: nextUndo,
      redoStack: [...state.redoStack, currentSnap],
    );
    await _persistTimeline();
  }

  Future<void> redo() async {
    if (state.redoStack.isEmpty || state.project == null) return;
    final currentSnap = EditorSnapshot(
      clips: [...state.clips],
      captions: [...state.captions],
      hooks: [...state.hooks],
    );
    final next = state.redoStack.last;
    final nextRedo = [...state.redoStack]..removeLast();
    state = state.copyWith(
      clips: next.clips,
      captions: next.captions,
      hooks: next.hooks,
      undoStack: [...state.undoStack, currentSnap],
      redoStack: nextRedo,
    );
    await _persistTimeline();
  }

  Future<void> _persistTimeline() async {
    final pId = state.project?.id;
    if (pId == null) return;
    await _repo.replaceClips(pId, state.clips);
    await _repo.replaceCaptions(pId, state.captions);
    await _repo.replaceHooks(pId, state.hooks);
    final updatedProject = state.project!.copyWith(
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      durationMs: state.totalDurationMs,
    );
    await _repo.upsertProject(updatedProject);
    if (!ref.mounted) return;
    state = state.copyWith(project: updatedProject);
    ref.invalidate(projectsListProvider);
  }

  Future<void> saveNow() => _persistTimeline();

  /// Moves the currently selected video clip earlier (-1) or later (+1) in the EDL sequence.
  Future<void> moveSelectedClipOrder(int delta) async {
    final selected = state.selectedClip;
    final videoTrack = state.trackByType(TrackType.video);
    if (selected == null || videoTrack == null || selected.trackId != videoTrack.id) {
      return;
    }
    final ordered = state.videoClips;
    final idx = ordered.indexWhere((c) => c.id == selected.id);
    if (idx < 0) return;
    final target = (idx + delta).clamp(0, ordered.length - 1);
    if (target == idx) return;

    _pushUndoSnapshot();
    final list = [...ordered];
    final moved = list.removeAt(idx);
    list.insert(target, moved);

    int cursor = 0;
    final rebuilt = <TimelineClip>[];
    for (final c in list) {
      final placed = c.copyWith(timelineStartMs: cursor);
      rebuilt.add(placed);
      cursor = placed.timelineEndMs;
    }
    final others = state.clips.where((c) => c.trackId != videoTrack.id).toList();
    state = state.copyWith(clips: [...rebuilt, ...others]);
    await _persistTimeline();
  }

  /// Nudges selected clip position along the timeline (non-destructive EDL shift).
  Future<void> nudgeSelectedClipMs(int deltaMs) async {
    final selected = state.selectedClip;
    if (selected == null || deltaMs == 0) return;
    _pushUndoSnapshot();
    final nextStart = math.max(0, selected.timelineStartMs + deltaMs);
    final updated = selected.copyWith(timelineStartMs: nextStart);
    state = state.copyWith(
      clips: [
        for (final c in state.clips)
          if (c.id == updated.id) updated else c,
      ],
    );
    await _persistTimeline();
  }

  // --- Project settings ---

  Future<void> updateProjectSettings({
    VideoAspectRatio? aspectRatio,
    ExportResolution? resolution,
    int? fps,
    CaptionDisplayMode? captionMode,
    bool? burnCaptions,
    String? preferredLanguage,
    String? targetTranslationLanguage,
    SubtitleStyleSpec? subtitleStyle,
    ExportBrandingOption? exportBranding,
    String? conceptPrompt,
  }) async {
    final proj = state.project;
    if (proj == null) return;
    final updated = proj.copyWith(
      aspectRatio: aspectRatio,
      resolution: resolution,
      fps: fps,
      captionMode: captionMode,
      burnCaptions: burnCaptions,
      preferredLanguage: preferredLanguage,
      targetTranslationLanguage: targetTranslationLanguage,
      subtitleStyle: subtitleStyle,
      exportBranding: exportBranding,
      conceptPrompt: conceptPrompt,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await _repo.upsertProject(updated);
    if (!ref.mounted) return;
    state = state.copyWith(project: updated);
  }

  void setPlayhead(int ms) {
    final maxMs = math.max(1000, state.totalDurationMs);
    final clamped = ms.clamp(0, maxMs).toInt();
    state = state.copyWith(playheadMs: clamped);
  }

  void setTimelineZoom(double zoom) {
    state = state.copyWith(timelineZoom: zoom.clamp(0.4, 3.5));
  }

  void selectClip(String? clipId) {
    state = state.copyWith(
      selectedClipId: clipId,
      clearSelectedClip: clipId == null,
    );
  }

  // --- Real Media Import & Automatic Offline AI Analysis ---

  Future<void> importMediaFile(
    String filePath, {
    MediaKind kind = MediaKind.video,
  }) async {
    final proj = state.project;
    if (proj == null) return;
    state = state.copyWith(
      isBusy: true,
      busyLabel: 'Importing ${p.basename(filePath)}…',
      clearError: true,
    );

    try {
      final ffmpeg = ref.read(ffmpegServiceProvider);
      final probed = await ffmpeg.probeMedia(filePath);
      final assetId = const Uuid().v4();

      // Generate local filmstrip thumbnail for videos using FFmpeg.
      String? thumbPath;
      if (kind == MediaKind.video || kind == MediaKind.referenceVideo) {
        try {
          thumbPath = await ffmpeg.extractThumbnail(
            inputPath: filePath,
            assetId: assetId,
          );
        } catch (_) {}
      }

      // Extract 16kHz mono WAV for Silero VAD, Whisper.cpp, and Beat DSP.
      String? wavPath;
      if (probed.hasAudio) {
        state = state.copyWith(busyLabel: 'Extracting audio for AI analysis…');
        wavPath = await ffmpeg.extractAnalysisWav(
          inputPath: filePath,
          assetId: assetId,
        );
      }

      final asset = MediaAsset(
        id: assetId,
        projectId: proj.id,
        filePath: filePath,
        displayName: p.basename(filePath),
        kind: kind,
        durationMs: probed.durationMs,
        width: probed.width,
        height: probed.height,
        fps: probed.fps,
        hasAudio: probed.hasAudio,
        audioSampleRate: probed.audioSampleRate,
        audioChannels: probed.audioChannels,
        fileSizeBytes: probed.fileSizeBytes,
        thumbnailPath: thumbPath,
        extractedWavPath: wavPath,
        codecName: probed.codecName,
        importedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      await _repo.upsertMediaAsset(asset);

      // Run offline AI analysis immediately!
      MediaAnalysisReport? report;
      if (kind == MediaKind.video || kind == MediaKind.referenceVideo) {
        report = await _analyzeVideoAsset(asset);
        await _repo.upsertAnalysis(report);
      }

      final videoCount =
          state.assets.where((a) => a.kind == MediaKind.video).length + 1;
      final defaultPolicy = VideoAudioPolicy(
        mediaAssetId: assetId,
        videoLabel: 'Video $videoCount (${asset.displayName})',
        mode: AudioActionMode.preserveOriginal,
        preserveDialogueLocked: true,
        hasDetectedDialogue: report?.hasDialogue ?? asset.hasAudio,
        hasDetectedBgm: report?.hasBackgroundMusic ?? false,
        hasDetectedSfx: report?.hasSfx ?? false,
      );

      final nextAssets = [...state.assets, asset];
      final nextPolicies = Map<String, VideoAudioPolicy>.from(state.audioPolicies);
      final nextAnalyses = Map<String, MediaAnalysisReport>.from(state.analyses);
      if (report != null) nextAnalyses[assetId] = report;

      final nextClips = [...state.clips];
      EditorProject nextProject = proj;

      if (kind == MediaKind.referenceVideo) {
        nextProject = proj.copyWith(referenceAssetId: assetId);
        await _repo.upsertProject(nextProject);
      } else if (kind == MediaKind.video) {
        await _repo.upsertAudioPolicy(defaultPolicy);
        nextPolicies[assetId] = defaultPolicy;

        final videoTrack = state.trackByType(TrackType.video);
        if (videoTrack != null) {
          final startCursor = state.videoClips.fold<int>(
            0,
            (maxEnd, c) => c.timelineEndMs > maxEnd ? c.timelineEndMs : maxEnd,
          );
          final clip = TimelineClip(
            id: const Uuid().v4(),
            projectId: proj.id,
            trackId: videoTrack.id,
            mediaAssetId: assetId,
            label: asset.displayName,
            timelineStartMs: startCursor,
            sourceStartMs: 0,
            sourceEndMs: math.max(1000, asset.durationMs),
            isDialogueProtected: true,
            reframeKeyframes: report?.reframeKeyframes ?? const [],
            emotionTag: report?.dominantEmotion ?? 'neutral',
            waveformPeaks: report?.waveformPeaks ?? const [],
          );
          nextClips.add(clip);
          await _repo.upsertClip(clip);
        }

        if (nextProject.thumbnailPath == null && thumbPath != null) {
          nextProject = nextProject.copyWith(thumbnailPath: thumbPath);
          await _repo.upsertProject(nextProject);
        }
      } else if (kind == MediaKind.audio) {
        final musicTrack = state.trackByType(TrackType.music);
        if (musicTrack != null) {
          final clip = TimelineClip(
            id: const Uuid().v4(),
            projectId: proj.id,
            trackId: musicTrack.id,
            mediaAssetId: assetId,
            label: asset.displayName,
            timelineStartMs: 0,
            sourceStartMs: 0,
            sourceEndMs: math.max(1000, asset.durationMs),
            volume: 0.28,
            isDialogueProtected: false,
            fadeInMs: 400,
            fadeOutMs: 600,
          );
          nextClips.add(clip);
          await _repo.upsertClip(clip);
        }
      }

      if (!ref.mounted) return;
      state = state.copyWith(
        project: nextProject,
        assets: nextAssets,
        clips: nextClips,
        audioPolicies: nextPolicies,
        analyses: nextAnalyses,
        selectedClipId: nextClips.isNotEmpty ? nextClips.last.id : null,
        isBusy: false,
        busyLabel: '',
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isBusy: false,
        busyLabel: '',
        lastError: 'Import failed: $e',
      );
    }
  }

  Future<MediaAnalysisReport> _analyzeVideoAsset(MediaAsset asset) async {
    final bundled = await ref.read(bundledAssetsProvider.future);
    final ffmpeg = ref.read(ffmpegServiceProvider);
    final silero = ref.read(sileroVadServiceProvider);
    final dsp = ref.read(vadSilenceEngineProvider);
    final beatEngine = ref.read(beatDetectionEngineProvider);
    final reframeEngine = ref.read(smartReframeEngineProvider);
    final vision = ref.read(visionTrackingServiceProvider);

    state = state.copyWith(busyLabel: 'Running Silero VAD & beat detection…');
    List<SpeechSegment> speechSegments = const [];
    List<double> waveformPeaks = const [];
    List<BeatMarker> beatMarkers = const [];
    double bpm = 116.0;
    String vadEngine = 'silero-vad-onnx';
    bool hasDialogue = asset.hasAudio;
    bool hasBgm = false;
    bool hasSfx = false;

    if (asset.extractedWavPath != null &&
        await File(asset.extractedWavPath!).exists()) {
      final vadOutcome = await silero.detectFromWav(
        wavPath: asset.extractedWavPath!,
        sileroModelPath: bundled.sileroVadPath,
      );
      vadEngine = vadOutcome.engineUsed;
      speechSegments = vadOutcome.segments;
      waveformPeaks = vadOutcome.waveformPeaks;
      hasDialogue = vadOutcome.stemProfile.hasDialogue;
      hasBgm = vadOutcome.stemProfile.hasBackgroundMusic;
      hasSfx = vadOutcome.stemProfile.hasSfx;

      final bytes = await File(asset.extractedWavPath!).readAsBytes();
      final decoded = dsp.decodeWav(bytes);
      final beats = beatEngine.analyzeBeats(decoded);
      bpm = beats.bpm;
      beatMarkers = beats.markers;
    }

    state = state.copyWith(busyLabel: 'Detecting scenes & faces…');
    final cuts = await ffmpeg.detectScenes(asset.filePath, threshold: 10.0);
    final frames = await ffmpeg.sampleFrames(
      inputPath: asset.filePath,
      assetId: asset.id,
      fps: asset.durationMs > 60000 ? 0.25 : 0.5,
    );
    final visionSummary = await vision.analyzeSampledFrames(
      frames: frames,
      sampleFrameWidth: 480,
      sampleFrameHeight: (480 / asset.aspectRatio).round().clamp(180, 900),
    );
    final keyframes = reframeEngine.buildSmoothTrajectory(
      samples: visionSummary.samples,
      durationMs: asset.durationMs,
    );

    // Build scene segments combining FFmpeg scdet cuts + ML Kit expression + speech density.
    final boundaries = <int>[0];
    for (final c in cuts) {
      if (c.timeMs > boundaries.last + 700 && c.timeMs < asset.durationMs - 500) {
        boundaries.add(c.timeMs);
      }
    }
    boundaries.add(math.max(1000, asset.durationMs));

    final scenes = <SceneSegment>[];
    for (var i = 0; i < boundaries.length - 1; i++) {
      final sMs = boundaries[i];
      final eMs = boundaries[i + 1];
      final speechMs = speechSegments
          .where((sp) => sp.isSpeech && sp.endMs > sMs && sp.startMs < eMs)
          .fold<int>(0, (acc, sp) {
        final ovStart = math.max(sMs, sp.startMs);
        final ovEnd = math.min(eMs, sp.endMs);
        return acc + math.max(0, ovEnd - ovStart);
      });
      final speechDensity = (speechMs / math.max(1, eMs - sMs)).clamp(0.0, 1.0);
      final faceSamples = visionSummary.samples
          .where((f) => f.timeMs >= sMs && f.timeMs <= eMs)
          .toList();
      final smile = faceSamples.isEmpty
          ? visionSummary.avgSmileProbability
          : faceSamples.fold<double>(0.0, (a, f) => a + f.smileProbability) /
              faceSamples.length;
      final emotion = smile >= 0.6
          ? 'happy'
          : smile >= 0.35
              ? 'excited'
              : speechDensity > 0.6
                  ? 'focused'
                  : 'neutral';
      scenes.add(
        SceneSegment(
          index: i,
          startMs: sMs,
          endMs: eMs,
          changeScore: i < cuts.length ? cuts[i].score : 0.4,
          motionEnergy: (0.35 + (i % 3) * 0.18).clamp(0.0, 1.0),
          emotion: emotion,
          emotionScore: (0.45 + smile * 0.45 + speechDensity * 0.1).clamp(0.0, 1.0),
          actionLabel: speechDensity > 0.45 ? 'key_dialogue' : 'b_roll',
          hasFace: faceSamples.isNotEmpty,
          faceCenterX: faceSamples.isNotEmpty ? faceSamples.first.centerX : 0.5,
          faceCenterY: faceSamples.isNotEmpty ? faceSamples.first.centerY : 0.42,
          smileProbability: smile,
          speechDensity: speechDensity,
        ),
      );
    }

    final avgCutMs = scenes.isEmpty
        ? 2400
        : (asset.durationMs / scenes.length).round().clamp(1200, 5000);

    return MediaAnalysisReport(
      mediaAssetId: asset.id,
      analyzedAtMs: DateTime.now().millisecondsSinceEpoch,
      vadEngine: vadEngine,
      speechSegments: speechSegments,
      scenes: scenes,
      beatMarkers: beatMarkers,
      estimatedBpm: bpm,
      waveformPeaks: waveformPeaks,
      dominantEmotion: visionSummary.dominantEmotion,
      hasDialogue: hasDialogue,
      hasBackgroundMusic: hasBgm,
      hasSfx: hasSfx,
      detectedLanguage:
          state.project?.preferredLanguage ?? AppConstants.defaultSpokenLanguage,
      reframeKeyframes: keyframes,
      avgCutDurationMs: avgCutMs,
      suggestedLut: bpm >= 124 ? 'teal_orange.cube' : 'vibrant_andhra.cube',
    );
  }

  // --- Editable Timeline Operations ---

  Future<void> splitSelectedClipAtPlayhead() async {
    final clip = state.selectedClip;
    if (clip == null) return;
    final pMs = state.playheadMs;
    if (pMs <= clip.timelineStartMs + 250 || pMs >= clip.timelineEndMs - 250) {
      return;
    }
    _pushUndoSnapshot();
    final offsetSource = ((pMs - clip.timelineStartMs) * clip.speed).round();
    final splitSource = clip.sourceStartMs + offsetSource;

    final left = clip.copyWith(sourceEndMs: splitSource);

    final rightNew = TimelineClip(
      id: const Uuid().v4(),
      projectId: clip.projectId,
      trackId: clip.trackId,
      mediaAssetId: clip.mediaAssetId,
      label: '${clip.label} (B)',
      timelineStartMs: pMs,
      sourceStartMs: splitSource,
      sourceEndMs: clip.sourceEndMs,
      speed: clip.speed,
      volume: clip.volume,
      isMuted: clip.isMuted,
      isDialogueProtected: clip.isDialogueProtected,
      fadeInMs: clip.fadeInMs,
      fadeOutMs: clip.fadeOutMs,
      noiseReduction: clip.noiseReduction,
      transitionIn: const TransitionSpec(type: TransitionType.none),
      colorGrade: clip.colorGrade,
      reframeKeyframes: clip.reframeKeyframes,
      emotionTag: clip.emotionTag,
      waveformPeaks: clip.waveformPeaks,
    );

    final next = [
      for (final c in state.clips)
        if (c.id == clip.id) ...[left, rightNew] else c,
    ];
    state = state.copyWith(clips: next, selectedClipId: rightNew.id);
    await _persistTimeline();
  }

  Future<void> deleteSelectedClip() async {
    final clip = state.selectedClip;
    if (clip == null) return;
    _pushUndoSnapshot();
    final remaining = state.clips.where((c) => c.id != clip.id).toList();
    state = state.copyWith(
      clips: remaining,
      selectedClipId: remaining.isNotEmpty ? remaining.first.id : null,
    );
    await _persistTimeline();
  }

  Future<void> updateClip(TimelineClip updated) async {
    _pushUndoSnapshot();
    final next = [
      for (final c in state.clips)
        if (c.id == updated.id) updated else c,
    ];
    state = state.copyWith(clips: next);
    await _persistTimeline();
  }

  Future<void> applyGradeToAllVideoClips(ColorGradeSpec grade) async {
    _pushUndoSnapshot();
    final videoTrackId = state.trackByType(TrackType.video)?.id;
    final next = [
      for (final c in state.clips)
        if (c.trackId == videoTrackId) c.copyWith(colorGrade: grade) else c,
    ];
    state = state.copyWith(clips: next);
    await _persistTimeline();
  }

  Future<void> removeSilencesAutomatically() async {
    final proj = state.project;
    final videoTrack = state.trackByType(TrackType.video);
    if (proj == null || videoTrack == null) return;

    final videos = state.assets.where((a) => a.kind == MediaKind.video).toList();
    if (videos.isEmpty) return;

    _pushUndoSnapshot();
    final newVideoClips = <TimelineClip>[];
    int cursorMs = 0;

    for (final v in videos) {
      final report = state.analyses[v.id];
      final policy = state.audioPolicies[v.id];
      final speechRanges = report?.speechSegments
              .where((s) => s.isSpeech && s.durationMs >= 250)
              .toList() ??
          const [];

      if (speechRanges.isEmpty) {
        final full = TimelineClip(
          id: const Uuid().v4(),
          projectId: proj.id,
          trackId: videoTrack.id,
          mediaAssetId: v.id,
          label: v.displayName,
          timelineStartMs: cursorMs,
          sourceStartMs: 0,
          sourceEndMs: math.max(1000, v.durationMs),
          volume: policy?.dialogueVolume ?? 1.0,
          isDialogueProtected: policy?.preserveDialogueLocked ?? true,
          waveformPeaks: report?.waveformPeaks ?? const [],
        );
        newVideoClips.add(full);
        cursorMs = full.timelineEndMs;
      } else {
        for (var i = 0; i < speechRanges.length; i++) {
          final seg = speechRanges[i];
          final clip = TimelineClip(
            id: const Uuid().v4(),
            projectId: proj.id,
            trackId: videoTrack.id,
            mediaAssetId: v.id,
            label: '${v.displayName} #${i + 1}',
            timelineStartMs: cursorMs,
            sourceStartMs: seg.startMs,
            sourceEndMs: seg.endMs,
            volume: policy?.dialogueVolume ?? 1.0,
            isDialogueProtected: policy?.preserveDialogueLocked ?? true,
            waveformPeaks: report?.waveformPeaks ?? const [],
          );
          newVideoClips.add(clip);
          cursorMs = clip.timelineEndMs;
        }
      }
    }

    final nonVideo =
        state.clips.where((c) => c.trackId != videoTrack.id).toList();
    state = state.copyWith(
      clips: [...newVideoClips, ...nonVideo],
      selectedClipId: newVideoClips.isNotEmpty ? newVideoClips.first.id : null,
    );
    await _persistTimeline();
  }

  Future<void> toggleTrackLock(String trackId) async {
    final next = [
      for (final t in state.tracks)
        if (t.id == trackId) t.copyWith(isLocked: !t.isLocked) else t,
    ];
    state = state.copyWith(tracks: next);
    if (state.project != null) {
      await _repo.replaceTracks(state.project!.id, next);
    }
  }

  Future<void> toggleTrackMute(String trackId) async {
    final next = [
      for (final t in state.tracks)
        if (t.id == trackId) t.copyWith(isMuted: !t.isMuted) else t,
    ];
    state = state.copyWith(tracks: next);
    if (state.project != null) {
      await _repo.replaceTracks(state.project!.id, next);
    }
  }

  // --- Intelligent Audio Policy Controls ---

  Future<void> updateAudioPolicy(VideoAudioPolicy policy) async {
    await _repo.upsertAudioPolicy(policy);
    final nextPolicies = Map<String, VideoAudioPolicy>.from(state.audioPolicies)
      ..[policy.mediaAssetId] = policy;
    final nextClips = [
      for (final c in state.clips)
        if (c.mediaAssetId == policy.mediaAssetId)
          c.copyWith(
            volume: policy.dialogueVolume,
            fadeInMs: policy.fadeInMs,
            fadeOutMs: policy.fadeOutMs,
            noiseReduction: policy.noiseReductionStrength,
            isDialogueProtected: policy.preserveDialogueLocked,
            isMuted:
                policy.mode == AudioActionMode.muteAll && policy.explicitlyConfirmed,
          )
        else
          c,
    ];
    state = state.copyWith(
      audioPolicies: nextPolicies,
      clips: nextClips,
      pendingClarifications: state.pendingClarifications
          .where((q) => q.mediaAssetId != policy.mediaAssetId)
          .toList(),
    );
    await _persistTimeline();
  }

  // --- Offline Telugu Whisper.cpp Transcription ---

  Future<TranscriptionResult> runOfflineTranscription({
    required String language,
    required OfflineModelInfo modelInfo,
    bool translateToEnglish = false,
  }) async {
    final proj = state.project;
    if (proj == null) {
      return const TranscriptionResult(
        success: false,
        cues: [],
        engineLabel: 'whisper.cpp',
        errorMessage: 'No active project.',
      );
    }
    final videos = state.assets.where((a) => a.kind == MediaKind.video).toList();
    if (videos.isEmpty) {
      return const TranscriptionResult(
        success: false,
        cues: [],
        engineLabel: 'whisper.cpp',
        errorMessage: 'Import a video first.',
      );
    }

    final ramProfile = ref.read(ramProfileProvider);
    state = state.copyWith(
      isBusy: true,
      busyLabel: translateToEnglish
          ? 'Translating speech to English offline…'
          : 'Transcribing offline (${language.toUpperCase()})…',
    );
    try {
      final bundled = await ref.read(bundledAssetsProvider.future);
      final whisperModel = WhisperModel.values.firstWhere(
        (m) => modelInfo.fileName.contains(m.modelName),
        orElse: () => WhisperModel.small,
      );
      final modelPath = modelInfo.localPath ?? '';

      final allCues = <CaptionCue>[];
      int offsetMs = 0;
      String? limitation;

      for (final v in videos) {
        final res = await ref.read(whisperServiceProvider).transcribeOffline(
              projectId: proj.id,
              mediaAssetId: v.id,
              mediaOrWavPath: v.extractedWavPath ?? v.filePath,
              modelPath: modelPath,
              model: whisperModel,
              language: language,
              translateToEnglish: translateToEnglish,
              threads: ramProfile.whisperThreads,
              sileroVadModelPath: bundled.sileroVadPath,
            );
        if (!res.success) {
          if (ref.mounted) state = state.copyWith(isBusy: false, busyLabel: '');
          return res;
        }
        limitation ??= res.limitationNote;
        for (final cue in res.cues) {
          allCues.add(
            cue.copyWith(
              startMs: cue.startMs + offsetMs,
              endMs: cue.endMs + offsetMs,
            ),
          );
        }
        offsetMs += v.durationMs;
      }

      _pushUndoSnapshot();
      state = state.copyWith(captions: allCues, isBusy: false, busyLabel: '');
      await _persistTimeline();

      return TranscriptionResult(
        success: true,
        cues: allCues,
        engineLabel: 'whisper.cpp (${whisperModel.modelName})',
        limitationNote: limitation,
      );
    } catch (e) {
      if (ref.mounted) state = state.copyWith(isBusy: false, busyLabel: '');
      return TranscriptionResult(
        success: false,
        cues: [],
        engineLabel: 'whisper.cpp',
        errorMessage: '$e',
      );
    }
  }

  /// Runs offline phrase-verified translation without overwriting original or Roman script.
  Future<({int translated, int unavailable})> translateAllCaptions(
    String targetLang,
  ) async {
    if (state.captions.isEmpty) return (translated: 0, unavailable: 0);
    _pushUndoSnapshot();
    final res = await ref.read(translationEngineProvider).translateCues(
          cues: state.captions,
          targetLang: targetLang,
        );
    state = state.copyWith(captions: res.cues);
    await _persistTimeline();
    return (translated: res.translatedCount, unavailable: res.unavailableCount);
  }

  /// Shifts all caption timestamps globally by [deltaMs].
  Future<void> shiftCaptionTiming(int deltaMs) async {
    if (deltaMs == 0 || state.captions.isEmpty) return;
    _pushUndoSnapshot();
    final next = state.captions.map((c) {
      final s = (c.startMs + deltaMs).clamp(0, 86400000);
      final e = (c.endMs + deltaMs).clamp(s + 200, 86400000);
      return c.copyWith(startMs: s, endMs: e);
    }).toList();
    state = state.copyWith(captions: next);
    await _persistTimeline();
  }

  Future<void> addOrUpdateCaption(CaptionCue cue) async {
    _pushUndoSnapshot();
    final rom = ref.read(universalRomanizerProvider);
    final autoRoman = rom.romanize(cue.text, languageHint: cue.languageCode);
    final enriched = cue.copyWith(
      romanTeluguText: cue.romanTeluguText.trim().isNotEmpty
          ? cue.romanTeluguText.trim()
          : autoRoman.text,
    );
    final idx = state.captions.indexWhere((c) => c.id == enriched.id);
    final next = [...state.captions];
    if (idx >= 0) {
      next[idx] = enriched;
    } else {
      next.add(enriched);
    }
    next.sort((a, b) => a.startMs.compareTo(b.startMs));
    state = state.copyWith(captions: next);
    await _persistTimeline();
  }

  Future<void> deleteCaption(String id) async {
    _pushUndoSnapshot();
    state = state.copyWith(
      captions: state.captions.where((c) => c.id != id).toList(),
    );
    await _persistTimeline();
  }

  // --- AI Director & Two-Hook Engine ---

  AiDirectorPlan generateDirectorPlan({
    required String conceptPrompt,
    String audioInstruction = '',
    bool removeSilences = true,
    bool syncToBeats = true,
  }) {
    final proj = state.project!;
    MediaAsset? refVideo;
    if (proj.referenceAssetId != null) {
      refVideo = state.assetsById[proj.referenceAssetId];
    }
    final plan = ref.read(aiDirectorEngineProvider).buildEditablePlan(
          project: proj,
          assets: state.assets,
          analyses: state.analyses,
          captions: state.captions,
          currentAudioPolicies: state.audioPolicies,
          userConceptPrompt: conceptPrompt,
          audioInstructionPrompt: audioInstruction,
          referenceVideo: refVideo,
          removeSilences: removeSilences,
          syncToBeats: syncToBeats,
        );
    state = state.copyWith(
      lastPlan: plan,
      pendingClarifications: plan.clarificationQuestions,
    );
    return plan;
  }

  Future<void> applyDirectorPlanToTimeline(AiDirectorPlan plan) async {
    final proj = state.project;
    final videoTrack = state.trackByType(TrackType.video);
    if (proj == null || videoTrack == null) return;

    _pushUndoSnapshot();
    final newVideoClips = ref.read(aiDirectorEngineProvider).materializeClips(
          plan: plan,
          projectId: proj.id,
          videoTrackId: videoTrack.id,
          policies: state.audioPolicies,
          analyses: state.analyses,
        );
    final nonVideo =
        state.clips.where((c) => c.trackId != videoTrack.id).toList();
    state = state.copyWith(
      clips: [...newVideoClips, ...nonVideo],
      hooks: [plan.hook1, plan.hook2],
      selectedClipId: newVideoClips.isNotEmpty ? newVideoClips.first.id : null,
      project: proj.copyWith(conceptPrompt: plan.conceptSummary),
    );
    await _persistTimeline();
  }

  Future<void> updateHook(HookSpec updatedHook) async {
    _pushUndoSnapshot();
    final next = [
      for (final h in state.hooks)
        if (h.role == updatedHook.role) updatedHook else h,
    ];
    if (!next.any((h) => h.role == updatedHook.role)) {
      next.add(updatedHook);
    }
    state = state.copyWith(hooks: next);
    await _persistTimeline();
  }

  // --- Export 720p / 1080p / 4K Pipeline (Async + Cancellation + Crash Recovery) ---

  Future<void> cancelActiveExport() async {
    await ref.read(ffmpegServiceProvider).cancelActiveExport();
  }

  Future<ExportJobRecord?> exportVideo({
    required bool useHardwareAcceleration,
    String? videoBitrate,
    required void Function(double progress, String status) onProgress,
    required void Function(String log) onLog,
  }) async {
    final proj = state.project;
    if (proj == null || state.videoClips.isEmpty) return null;

    // Final audio preservation safeguard before running FFmpeg!
    final blocks = ref.read(audioPolicyGuardProvider).auditBeforeExport(
          videoClips: state.videoClips,
          policies: state.audioPolicies,
        );
    if (blocks.isNotEmpty) {
      state = state.copyWith(pendingClarifications: blocks);
      return null;
    }

    final bundled = await ref.read(bundledAssetsProvider.future);
    final ramProfile = ref.read(ramProfileProvider);
    final docs = await getApplicationDocumentsDirectory();
    final outDir = Directory(p.join(docs.path, 'kalacut_exports'));
    await outDir.create(recursive: true);

    final safeTitle = proj.title.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    final outPath = p.join(
      outDir.path,
      '${safeTitle}_${DateTime.now().millisecondsSinceEpoch}.mp4',
    );

    // Build styled ASS subtitle file honoring all 6 modes & SubtitleStyleSpec.
    String? assPath;
    if (proj.burnCaptions && state.captions.isNotEmpty) {
      final size = proj.aspectRatio.dimensionsForTier(proj.resolution);
      final assContent = ref.read(teluguEngineProvider).buildAss(
            state.captions,
            playResX: size.width.round(),
            playResY: size.height.round(),
            mode: proj.captionMode,
            style: proj.subtitleStyle,
          );
      assPath = p.join(outDir.path, '${proj.id}_subs.ass');
      await File(assPath).writeAsString(assContent, flush: true);
    }

    final auditSummary =
        ref.read(audioPolicyGuardProvider).summarizeExportAudioAudit(
              assets: state.assets,
              policies: state.audioPolicies,
            );
    final size = proj.aspectRatio.dimensionsForTier(proj.resolution);
    final jobId = const Uuid().v4();

    // Persist 'running' record first so restarts cleanly detect interrupted exports.
    final runningJob = ExportJobRecord(
      id: jobId,
      projectId: proj.id,
      outputPath: outPath,
      width: size.width.round(),
      height: size.height.round(),
      fps: proj.fps,
      status: 'running',
      progress: 0.01,
      audioAuditSummary: auditSummary,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
      durationMs: state.totalDurationMs,
    );
    await _repo.upsertExportJob(runningJob);

    final req = ExportRenderRequest(
      project: proj,
      assetsById: state.assetsById,
      videoClips: state.videoClips,
      musicClips: state.musicClips,
      sfxClips: state.sfxClips,
      audioPolicies: state.audioPolicies,
      outputPath: outPath,
      subtitleAssPath: assPath,
      lutFilesByAssetName: bundled.lutPaths,
      fontsDir: bundled.fontsDir,
      useHardwareAcceleration: useHardwareAcceleration,
      videoBitrate: videoBitrate,
      x264Preset: ramProfile.x264Preset,
      exportBranding: proj.exportBranding,
    );

    final result = await ref.read(ffmpegServiceProvider).runExport(
          request: req,
          expectedDurationMs: state.totalDurationMs,
          onProgress: onProgress,
          onLog: onLog,
        );

    final finalJob = ExportJobRecord(
      id: jobId,
      projectId: proj.id,
      outputPath: outPath,
      width: size.width.round(),
      height: size.height.round(),
      fps: proj.fps,
      status: result.wasCancelled
          ? 'cancelled'
          : (result.success ? 'succeeded' : 'failed'),
      progress: result.success ? 1.0 : 0.0,
      audioAuditSummary: auditSummary,
      createdAtMs: runningJob.createdAtMs,
      errorMessage: result.errorMessage,
      durationMs: state.totalDurationMs,
      fileSizeBytes: result.outputSizeBytes,
      hwAccelerated: result.usedHardwareEncoder,
    );
    await _repo.upsertExportJob(finalJob);

    if (ref.mounted) {
      state = state.copyWith(exportJobs: [finalJob, ...state.exportJobs]);
    }
    return finalJob;
  }

  /// Helper to preview current ColorGrade preset easily.
  ColorGradeSpec gradePreset(String id) => ColorGradePresets.byId(id).spec;

  // --- Claude-Editor-Inspired Brand Presets, Style Profiles & EDL Patches ---

  Future<void> applyBrandPreset(BrandPreset preset) async {
    final proj = state.project;
    if (proj == null) return;
    _pushUndoSnapshot();
    await updateProjectSettings(
      aspectRatio: preset.defaultAspectRatio,
      subtitleStyle: preset.toSubtitleStyle(),
    );
  }

  Future<void> applyStyleProfile(ReferenceStyleProfile profile) async {
    final proj = state.project;
    final videoTrack = state.trackByType(TrackType.video);
    if (proj == null || videoTrack == null) return;
    _pushUndoSnapshot();
    final grade = profile.toColorGrade();
    final nextClips = [
      for (final c in state.clips)
        if (c.trackId == videoTrack.id)
          c.copyWith(
            colorGrade: grade,
            transitionIn: TransitionSpec(type: profile.transitionStyle, durationMs: 320),
          )
        else
          c,
    ];
    state = state.copyWith(
      clips: nextClips,
      project: proj.copyWith(
        aspectRatio: VideoAspectRatio.fromId(profile.aspectRatioId),
        subtitleStyle: proj.subtitleStyle.copyWith(position: profile.captionPosition),
      ),
    );
    await _persistTimeline();
  }

  /// Proportionally trims video clips (never mutating source files) to fit target duration.
  Future<void> shortenTimelineToMs(int targetMs) async {
    final videoTrack = state.trackByType(TrackType.video);
    if (videoTrack == null || state.videoClips.isEmpty) return;
    final currentTotal = state.totalDurationMs;
    if (currentTotal <= targetMs || targetMs < 3000) return;

    _pushUndoSnapshot();
    final ratio = targetMs / currentTotal;
    final vClips = [...state.videoClips]
      ..sort((a, b) => a.timelineStartMs.compareTo(b.timelineStartMs));
    final rebuilt = <TimelineClip>[];
    var cursor = 0;

    for (final c in vClips) {
      final rawDur = (c.sourceEndMs - c.sourceStartMs).clamp(400, 3600000);
      final nextDur = math.max(500, (rawDur * ratio).round());
      final clampedEnd = (c.sourceStartMs + nextDur).clamp(c.sourceStartMs + 400, c.sourceEndMs);
      final updated = c.copyWith(
        timelineStartMs: cursor,
        sourceEndMs: clampedEnd,
      );
      rebuilt.add(updated);
      cursor = updated.timelineEndMs;
    }

    final others = state.clips.where((c) => c.trackId != videoTrack.id).toList();
    state = state.copyWith(clips: [...rebuilt, ...others]);
    await _persistTimeline();
  }

  /// Applies a validated, audio-safe [EdlPatchProposal] directly to the editable timeline.
  /// Returns a concise human-readable change summary.
  Future<String> applyEdlPatch(
    EdlPatchProposal patch, {
    ReferenceStyleProfile? activeStyleProfile,
  }) async {
    final videoTrack = state.trackByType(TrackType.video);
    switch (patch.action) {
      case EdlPatchAction.undoLastEdit:
        undo();
        return 'Reverted the previous edit.';
      case EdlPatchAction.preserveDialogue:
        _pushUndoSnapshot();
        final locked = [
          for (final c in state.clips)
            if (patch.targetClipId == null || c.id == patch.targetClipId)
              c.copyWith(isDialogueProtected: true)
            else
              c,
        ];
        state = state.copyWith(clips: locked);
        await _persistTimeline();
        return 'Dialogue protection locked on ${patch.affectedScope}.';
      case EdlPatchAction.removePauses:
        await removeSilencesAutomatically();
        return 'Removed silent gaps using Silero VAD (undoable).';
      case EdlPatchAction.setAspectRatio:
        if (patch.targetAspectRatio != null) {
          await updateProjectSettings(aspectRatio: patch.targetAspectRatio);
          return 'Switched canvas to ${patch.targetAspectRatio!.id}.';
        }
        return 'No aspect ratio specified.';
      case EdlPatchAction.speedUpPacing:
        final mult = patch.speedMultiplier ?? 1.15;
        _pushUndoSnapshot();
        final next = [
          for (final c in state.clips)
            if (videoTrack != null &&
                c.trackId == videoTrack.id &&
                (patch.targetClipId == null || c.id == patch.targetClipId))
              c.copyWith(speed: (c.speed * mult).clamp(0.5, 2.5))
            else
              c,
        ];
        state = state.copyWith(clips: next);
        await _persistTimeline();
        return 'Increased playback speed by ${(mult * 100 - 100).round()}% on ${patch.affectedScope}.';
      case EdlPatchAction.cinematicColorGrade:
        final grade = gradePreset(patch.lutPresetId ?? 'warm_cinema');
        if (patch.targetClipId != null) {
          final target = state.clips.where((c) => c.id == patch.targetClipId).firstOrNull;
          if (target != null) {
            await updateClip(target.copyWith(colorGrade: grade));
            return 'Applied ${grade.presetId} color grade to ${target.label}.';
          }
        }
        await applyGradeToAllVideoClips(grade);
        return 'Applied ${grade.presetId} color grade to all video clips.';
      case EdlPatchAction.zoomKeyMoment:
        if (videoTrack == null) return 'Import a video clip first.';
        _pushUndoSnapshot();
        final next = [
          for (final c in state.clips)
            if (c.trackId == videoTrack.id &&
                (patch.targetClipId == null || c.id == patch.targetClipId))
              c.copyWith(
                transitionIn: const TransitionSpec(
                  type: TransitionType.zoomIn,
                  durationMs: 360,
                ),
              )
            else
              c,
        ];
        state = state.copyWith(clips: next);
        await _persistTimeline();
        return 'Applied zoom-in emphasis on ${patch.affectedScope}.';
      case EdlPatchAction.applyReferencePacing:
        if (activeStyleProfile != null) {
          await applyStyleProfile(activeStyleProfile);
          return 'Applied style profile "${activeStyleProfile.name}".';
        }
        final fallback = gradePreset(patch.lutPresetId ?? 'warm_cinema');
        await applyGradeToAllVideoClips(fallback);
        return 'Applied balanced cinematic pacing grade (save a Reference Style Profile for exact match).';
      case EdlPatchAction.shortenToDuration:
        if (patch.targetDurationMs != null) {
          await shortenTimelineToMs(patch.targetDurationMs!);
          return 'Shortened timeline toward ${(patch.targetDurationMs! / 1000).round()}s while preserving order.';
        }
        return 'No duration target specified.';
      case EdlPatchAction.addOpeningHook:
        final plan = generateDirectorPlan(
          conceptPrompt: state.project?.conceptPrompt ?? 'Engaging opening hook',
        );
        await updateHook(plan.hook1);
        await updateHook(plan.hook2);
        return 'Placed Hook 1 & Hook 2 markers on the timeline.';
      case EdlPatchAction.generateWordCaptions:
        final model = await ref
            .read(modelAndAssetServiceProvider)
            .resolveBestWhisperModel(ref.read(ramProfileProvider));
        if (model == null) return 'On-device speech engine unavailable.';
        final res = await runOfflineTranscription(
          language: state.project?.preferredLanguage ?? 'auto',
          modelInfo: model,
        );
        return res.success
            ? 'Generated ${res.cues.length} word-timed caption cues.'
            : (res.errorMessage ?? 'Transcription failed.');
      case EdlPatchAction.addBackgroundMusicHint:
        return 'Use the Media Library → Import Audio to add music onto track A2 underneath dialogue.';
      case EdlPatchAction.clarificationRequired:
        return patch.clarificationPrompt ?? 'Clarification required before modifying original audio.';
      case EdlPatchAction.unsupported:
        return patch.rationale;
    }
  }
}
