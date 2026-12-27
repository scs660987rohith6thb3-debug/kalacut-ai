import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../core/constants/app_constants.dart';
import '../domain/models/analysis_and_director_models.dart';
import '../domain/models/editor_enums_and_specs.dart';
import '../domain/models/timeline_models.dart';
import '../domain/models/workflow_models.dart';
import '../domain/services/color_grade_presets.dart';
import 'editor_providers.dart';

/// End-to-end state for the Phase 2 New Project -> AI Director -> Plan Approval workflow.
class ProjectWorkflowState {
  const ProjectWorkflowState({
    this.projectTitle = AppConstants.defaultProjectName,
    this.aspectRatio = VideoAspectRatio.vertical9x16,
    this.spokenLanguage = AppConstants.defaultSpokenLanguage,
    this.clips = const [],
    this.editingInstructions = '',
    this.audioInstructions = '',
    this.referenceMedia = const [],
    this.analysisProgress = const AnalysisProgressState(),
    this.generatedPlan,
    this.planSummary,
    this.analyses = const {},
    this.assetsById = const {},
    this.audioPolicies = const {},
    this.clarificationQuestions = const [],
    this.removeSilences = true,
    this.syncToBeats = true,
    this.currentStep = 0, // 0: Media, 1: Instructions, 2: Reference, 3: Analysis, 4: Plan Preview
    this.lastError,
  });

  final String projectTitle;
  final VideoAspectRatio aspectRatio;
  final String spokenLanguage;
  final List<WorkflowClipItem> clips; // STRICTLY user-selected playback order 01 -> 02 -> 03...
  final String editingInstructions;
  final String audioInstructions;
  final List<ReferenceMediaItem> referenceMedia;
  final AnalysisProgressState analysisProgress;
  final AiDirectorPlan? generatedPlan;
  final StoredEditingPlanSummary? planSummary;
  final Map<String, MediaAnalysisReport> analyses;
  final Map<String, MediaAsset> assetsById;
  final Map<String, VideoAudioPolicy> audioPolicies;
  final List<AudioClarificationQuestion> clarificationQuestions;
  final bool removeSilences;
  final bool syncToBeats;
  final int currentStep;
  final String? lastError;

  int get totalClipsDurationMs =>
      clips.fold<int>(0, (sum, c) => sum + c.durationMs);

  ReferenceMediaItem? get referenceVideo {
    for (final r in referenceMedia) {
      if (r.type == ReferenceMediaType.video) return r;
    }
    return null;
  }

  ProjectWorkflowState copyWith({
    String? projectTitle,
    VideoAspectRatio? aspectRatio,
    String? spokenLanguage,
    List<WorkflowClipItem>? clips,
    String? editingInstructions,
    String? audioInstructions,
    List<ReferenceMediaItem>? referenceMedia,
    AnalysisProgressState? analysisProgress,
    AiDirectorPlan? generatedPlan,
    bool clearPlan = false,
    StoredEditingPlanSummary? planSummary,
    Map<String, MediaAnalysisReport>? analyses,
    Map<String, MediaAsset>? assetsById,
    Map<String, VideoAudioPolicy>? audioPolicies,
    List<AudioClarificationQuestion>? clarificationQuestions,
    bool? removeSilences,
    bool? syncToBeats,
    int? currentStep,
    String? lastError,
    bool clearError = false,
  }) =>
      ProjectWorkflowState(
        projectTitle: projectTitle ?? this.projectTitle,
        aspectRatio: aspectRatio ?? this.aspectRatio,
        spokenLanguage: spokenLanguage ?? this.spokenLanguage,
        clips: clips ?? this.clips,
        editingInstructions: editingInstructions ?? this.editingInstructions,
        audioInstructions: audioInstructions ?? this.audioInstructions,
        referenceMedia: referenceMedia ?? this.referenceMedia,
        analysisProgress: analysisProgress ?? this.analysisProgress,
        generatedPlan: clearPlan ? null : (generatedPlan ?? this.generatedPlan),
        planSummary: clearPlan ? null : (planSummary ?? this.planSummary),
        analyses: analyses ?? this.analyses,
        assetsById: assetsById ?? this.assetsById,
        audioPolicies: audioPolicies ?? this.audioPolicies,
        clarificationQuestions:
            clarificationQuestions ?? this.clarificationQuestions,
        removeSilences: removeSilences ?? this.removeSilences,
        syncToBeats: syncToBeats ?? this.syncToBeats,
        currentStep: currentStep ?? this.currentStep,
        lastError: clearError ? null : (lastError ?? this.lastError),
      );
}

final projectWorkflowProvider =
    NotifierProvider<ProjectWorkflowController, ProjectWorkflowState>(
  ProjectWorkflowController.new,
);

/// Orchestrates the entire New Project -> AI Director Analysis -> Editing Plan Approval -> Editable EDL flow.
/// Reuses existing FFmpeg, Silero VAD, Beat DSP, ML Kit, AudioPolicyGuard, and SQLite repository.
class ProjectWorkflowController extends Notifier<ProjectWorkflowState> {
  bool _cancelRequested = false;

  @override
  ProjectWorkflowState build() => const ProjectWorkflowState();

  void reset() {
    _cancelRequested = false;
    state = const ProjectWorkflowState();
  }

  void setStep(int step) {
    state = state.copyWith(currentStep: step.clamp(0, 4), clearError: true);
  }

  void setProjectTitle(String title) {
    state = state.copyWith(
      projectTitle:
          title.trim().isEmpty ? AppConstants.defaultProjectName : title.trim(),
    );
  }

  void setAspectRatio(VideoAspectRatio ratio) {
    state = state.copyWith(aspectRatio: ratio);
  }

  void setSpokenLanguage(String code) {
    state = state.copyWith(spokenLanguage: code);
  }

  void setEditingInstructions(String text) {
    state = state.copyWith(editingInstructions: text);
  }

  void setAudioInstructions(String text) {
    state = state.copyWith(audioInstructions: text);
  }

  void setRemoveSilences(bool value) {
    state = state.copyWith(removeSilences: value);
  }

  void setSyncToBeats(bool value) {
    state = state.copyWith(syncToBeats: value);
  }

  /// Imports selected video files, probes metadata via FFprobe, extracts real thumbnails,
  /// and appends them strictly preserving the user's selected order (`01 -> 02 -> 03...`).
  Future<void> addVideoPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    final ffmpeg = ref.read(ffmpegServiceProvider);
    final next = [...state.clips];

    for (final path in paths) {
      if (next.any((c) => c.filePath == path)) continue;
      final id = const Uuid().v4();
      final exists = await File(path).exists();
      if (!exists) {
        next.add(
          WorkflowClipItem(
            id: id,
            filePath: path,
            displayName: p.basename(path),
            isSupported: false,
            errorNote: 'File not accessible on device.',
          ),
        );
        continue;
      }

      try {
        final probed = await ffmpeg.probeMedia(path);
        String? thumb;
        try {
          thumb = await ffmpeg.extractThumbnail(
            inputPath: path,
            assetId: 'wf_$id',
          );
        } catch (_) {}
        next.add(
          WorkflowClipItem(
            id: id,
            filePath: path,
            displayName: p.basename(path),
            durationMs: probed.durationMs,
            width: probed.width,
            height: probed.height,
            fps: probed.fps,
            hasAudio: probed.hasAudio,
            fileSizeBytes: probed.fileSizeBytes,
            thumbnailPath: thumb,
            codecName: probed.codecName,
            isSupported: probed.durationMs > 0,
            errorNote: probed.durationMs <= 0
                ? 'Unsupported or empty video container.'
                : null,
          ),
        );
      } catch (e) {
        next.add(
          WorkflowClipItem(
            id: id,
            filePath: path,
            displayName: p.basename(path),
            isSupported: false,
            errorNote: 'Could not read video metadata: $e',
          ),
        );
      }
    }

    if (!ref.mounted) return;
    state = state.copyWith(clips: next, clearError: true);
  }

  void removeClip(String clipId) {
    state = state.copyWith(
      clips: state.clips.where((c) => c.id != clipId).toList(),
    );
  }

  /// Manual drag/reorder preserves explicit user playback sequence (`01 -> 02 -> 03...`).
  void reorderClips(int oldIndex, int newIndex) {
    final list = [...state.clips];
    if (oldIndex < 0 || oldIndex >= list.length) return;
    if (newIndex > oldIndex) newIndex -= 1;
    final clampedNew = newIndex.clamp(0, list.length - 1);
    final moved = list.removeAt(oldIndex);
    list.insert(clampedNew, moved);
    state = state.copyWith(clips: list);
  }

  void moveClipByOffset(String clipId, int delta) {
    final idx = state.clips.indexWhere((c) => c.id == clipId);
    if (idx < 0) return;
    final target = (idx + delta).clamp(0, state.clips.length - 1);
    if (target == idx) return;
    final list = [...state.clips];
    final item = list.removeAt(idx);
    list.insert(target, item);
    state = state.copyWith(clips: list);
  }

  Future<void> addReferenceVideo(String filePath) async {
    final ffmpeg = ref.read(ffmpegServiceProvider);
    final id = const Uuid().v4();
    int durMs = 0;
    String? thumb;
    try {
      final info = await ffmpeg.probeMedia(filePath);
      durMs = info.durationMs;
      thumb = await ffmpeg.extractThumbnail(inputPath: filePath, assetId: 'ref_$id');
    } catch (_) {}

    final filtered = state.referenceMedia
        .where((r) => r.type != ReferenceMediaType.video)
        .toList();
    filtered.insert(
      0,
      ReferenceMediaItem(
        id: id,
        filePath: filePath,
        displayName: p.basename(filePath),
        type: ReferenceMediaType.video,
        durationMs: durMs,
        thumbnailPath: thumb,
      ),
    );
    if (!ref.mounted) return;
    state = state.copyWith(referenceMedia: filtered);
  }

  void addReferenceImages(List<String> paths) {
    final next = [...state.referenceMedia];
    for (final path in paths) {
      if (next.any((r) => r.filePath == path)) continue;
      next.add(
        ReferenceMediaItem(
          id: const Uuid().v4(),
          filePath: path,
          displayName: p.basename(path),
          type: ReferenceMediaType.image,
          thumbnailPath: path,
        ),
      );
    }
    state = state.copyWith(referenceMedia: next);
  }

  void removeReference(String id) {
    state = state.copyWith(
      referenceMedia: state.referenceMedia.where((r) => r.id != id).toList(),
    );
  }

  void cancelAnalysis() {
    _cancelRequested = true;
    state = state.copyWith(
      analysisProgress: state.analysisProgress.copyWith(
        isRunning: false,
        isCancelled: true,
        errorMessage: 'Analysis cancelled safely. Your clip order and instructions are preserved.',
      ),
    );
  }

  /// Resolves a pending audio clarification choice before plan approval.
  void resolveClarification(String mediaAssetId, AudioActionMode mode) {
    final nextPolicies = Map<String, VideoAudioPolicy>.from(state.audioPolicies);
    final existing = nextPolicies[mediaAssetId] ??
        VideoAudioPolicy(mediaAssetId: mediaAssetId, videoLabel: 'Video');
    nextPolicies[mediaAssetId] = existing.copyWith(
      mode: mode,
      preserveDialogueLocked: mode.preservesDialogue,
      explicitlyConfirmed: true,
    );
    state = state.copyWith(
      audioPolicies: nextPolicies,
      clarificationQuestions: state.clarificationQuestions
          .where((q) => q.mediaAssetId != mediaAssetId)
          .toList(),
    );
  }

  /// Runs real 8-stage offline AI Director analysis across EVERY clip in the exact
  /// user-selected playback order (`01 -> 02 -> 03...`).
  /// Zero fake timers or invented results!
  Future<bool> runAnalysis() async {
    final supportedClips = state.clips.where((c) => c.isSupported).toList();
    if (supportedClips.isEmpty) {
      state = state.copyWith(
        lastError: 'Add at least one supported video clip before starting analysis.',
      );
      return false;
    }

    _cancelRequested = false;
    final completed = <AnalysisStage>{};
    final notes = <String>[];

    void setStage(
      AnalysisStage stage, {
      String activeClip = '',
      int doneClips = 0,
      String? note,
    }) {
      if (note != null) notes.add(note);
      state = state.copyWith(
        currentStep: 3,
        clearError: true,
        analysisProgress: AnalysisProgressState(
          isRunning: true,
          currentStage: stage,
          completedStages: {...completed},
          activeClipLabel: activeClip,
          completedClips: doneClips,
          totalClips: supportedClips.length,
          stageNotes: [...notes],
        ),
      );
    }

    try {
      final ffmpeg = ref.read(ffmpegServiceProvider);
      final silero = ref.read(sileroVadServiceProvider);
      final dsp = ref.read(vadSilenceEngineProvider);
      final beatEngine = ref.read(beatDetectionEngineProvider);
      final reframeEngine = ref.read(smartReframeEngineProvider);
      final vision = ref.read(visionTrackingServiceProvider);
      final ramProfile = ref.read(ramProfileProvider);
      final bundled = await ref.read(bundledAssetsProvider.future);
      final tempProjectId = 'draft_${const Uuid().v4()}';

      // Stage 1: Importing media
      setStage(AnalysisStage.importingMedia,
          note: 'Validating ${supportedClips.length} selected clip(s) in user order.');
      final assetsById = <String, MediaAsset>{};
      final orderedAssets = <MediaAsset>[];
      final policies = <String, VideoAudioPolicy>{};

      for (var i = 0; i < supportedClips.length; i++) {
        if (_cancelRequested) return false;
        final item = supportedClips[i];
        final asset = MediaAsset(
          id: item.id,
          projectId: tempProjectId,
          filePath: item.filePath,
          displayName: item.displayName,
          kind: MediaKind.video,
          durationMs: item.durationMs,
          width: item.width,
          height: item.height,
          fps: item.fps,
          hasAudio: item.hasAudio,
          fileSizeBytes: item.fileSizeBytes,
          thumbnailPath: item.thumbnailPath,
          codecName: item.codecName,
          importedAtMs: DateTime.now().millisecondsSinceEpoch + i,
        );
        assetsById[asset.id] = asset;
        orderedAssets.add(asset);
        policies[asset.id] = state.audioPolicies[asset.id] ??
            VideoAudioPolicy(
              mediaAssetId: asset.id,
              videoLabel:
                  '${(i + 1).toString().padLeft(2, '0')} • ${item.displayName}',
              mode: AudioActionMode.preserveOriginal,
              preserveDialogueLocked: true,
              hasDetectedDialogue: item.hasAudio,
            );
      }
      completed.add(AnalysisStage.importingMedia);

      // Stage 2: Inspecting individual clips
      setStage(AnalysisStage.inspectingClips, doneClips: 0);
      for (var i = 0; i < orderedAssets.length; i++) {
        if (_cancelRequested) return false;
        final a = orderedAssets[i];
        setStage(AnalysisStage.inspectingClips,
            activeClip: '${(i + 1).toString().padLeft(2, '0')} • ${a.displayName}',
            doneClips: i);
        if (a.hasAudio) {
          final wav = await ffmpeg.extractAnalysisWav(
            inputPath: a.filePath,
            assetId: a.id,
          );
          if (wav != null) {
            final updated = a.copyWith(extractedWavPath: wav);
            orderedAssets[i] = updated;
            assetsById[a.id] = updated;
          }
        }
      }
      completed.add(AnalysisStage.inspectingClips);

      // Stage 3: Analyzing scenes & important moments
      final scenesByAsset = <String, List<SceneSegment>>{};
      final keyframesByAsset = <String, List<ReframeKeyframe>>{};
      final emotionByAsset = <String, String>{};
      setStage(AnalysisStage.analyzingScenes, doneClips: 0);
      for (var i = 0; i < orderedAssets.length; i++) {
        if (_cancelRequested) return false;
        final a = orderedAssets[i];
        setStage(AnalysisStage.analyzingScenes,
            activeClip: '${(i + 1).toString().padLeft(2, '0')} • ${a.displayName}',
            doneClips: i);

        final cuts = await ffmpeg.detectScenes(a.filePath, threshold: 10.0);
        final frames = await ffmpeg.sampleFrames(
          inputPath: a.filePath,
          assetId: a.id,
          fps: ramProfile.frameSampleFps,
        );
        final visionRes = await vision.analyzeSampledFrames(
          frames: frames,
          sampleFrameWidth: 480,
          sampleFrameHeight: (480 / a.aspectRatio).round().clamp(180, 900),
        );
        keyframesByAsset[a.id] = reframeEngine.buildSmoothTrajectory(
          samples: visionRes.samples,
          durationMs: a.durationMs,
        );
        emotionByAsset[a.id] = visionRes.dominantEmotion;

        final boundaries = <int>[0];
        for (final c in cuts) {
          if (c.timeMs > boundaries.last + 700 &&
              c.timeMs < a.durationMs - 500) {
            boundaries.add(c.timeMs);
          }
        }
        boundaries.add(math.max(1000, a.durationMs));
        final sc = <SceneSegment>[];
        for (var si = 0; si < boundaries.length - 1; si++) {
          sc.add(
            SceneSegment(
              index: si,
              startMs: boundaries[si],
              endMs: boundaries[si + 1],
              changeScore: si < cuts.length ? cuts[si].score : 0.4,
              emotion: visionRes.dominantEmotion,
              emotionScore: (0.45 + visionRes.avgSmileProbability * 0.45)
                  .clamp(0.0, 1.0),
              hasFace: visionRes.facePresenceRatio > 0.1,
              smileProbability: visionRes.avgSmileProbability,
            ),
          );
        }
        scenesByAsset[a.id] = sc;
      }
      completed.add(AnalysisStage.analyzingScenes);

      // Stage 4: Analyzing dialogue and audio (Silero VAD + Beat DSP)
      final analyses = <String, MediaAnalysisReport>{};
      setStage(AnalysisStage.analyzingAudio, doneClips: 0);
      for (var i = 0; i < orderedAssets.length; i++) {
        if (_cancelRequested) return false;
        final a = orderedAssets[i];
        setStage(AnalysisStage.analyzingAudio,
            activeClip: '${(i + 1).toString().padLeft(2, '0')} • ${a.displayName}',
            doneClips: i);

        List<SpeechSegment> speechSegs = const [];
        List<double> peaks = const [];
        List<BeatMarker> beats = const [];
        double bpm = 115.0;
        String vadEngine = 'silero-vad-onnx';
        bool hasDlg = a.hasAudio;
        bool hasBgm = false;
        bool hasSfx = false;

        if (a.extractedWavPath != null &&
            await File(a.extractedWavPath!).exists()) {
          final vadOutcome = await silero.detectFromWav(
            wavPath: a.extractedWavPath!,
            sileroModelPath: bundled.sileroVadPath,
          );
          vadEngine = vadOutcome.engineUsed;
          speechSegs = vadOutcome.segments;
          peaks = vadOutcome.waveformPeaks;
          hasDlg = vadOutcome.stemProfile.hasDialogue;
          hasBgm = vadOutcome.stemProfile.hasBackgroundMusic;
          hasSfx = vadOutcome.stemProfile.hasSfx;

          final decoded =
              dsp.decodeWav(await File(a.extractedWavPath!).readAsBytes());
          final beatRes = beatEngine.analyzeBeats(decoded);
          bpm = beatRes.bpm;
          beats = beatRes.markers;
        }

        final scenes = scenesByAsset[a.id] ?? const [];
        final avgCutMs = scenes.isEmpty
            ? 2400
            : (a.durationMs / scenes.length).round().clamp(1200, 5000);

        analyses[a.id] = MediaAnalysisReport(
          mediaAssetId: a.id,
          analyzedAtMs: DateTime.now().millisecondsSinceEpoch,
          vadEngine: vadEngine,
          speechSegments: speechSegs,
          scenes: scenes,
          beatMarkers: beats,
          estimatedBpm: bpm,
          waveformPeaks: peaks,
          dominantEmotion: emotionByAsset[a.id] ?? 'neutral',
          hasDialogue: hasDlg,
          hasBackgroundMusic: hasBgm,
          hasSfx: hasSfx,
          detectedLanguage: state.spokenLanguage,
          reframeKeyframes: keyframesByAsset[a.id] ?? const [],
          avgCutDurationMs: avgCutMs,
          suggestedLut: bpm >= 124 ? 'teal_orange.cube' : 'warm_cinema.cube',
        );
        policies[a.id] = policies[a.id]!.copyWith(
          hasDetectedDialogue: hasDlg,
          hasDetectedBgm: hasBgm,
          hasDetectedSfx: hasSfx,
        );
      }
      completed.add(AnalysisStage.analyzingAudio);

      // Stage 5: Detecting spoken languages (honest model status check)
      setStage(AnalysisStage.detectingLanguages,
          note: 'Spoken language mode: ${state.spokenLanguage.toUpperCase()} (independent of English UI).');
      final bestWhisper = await ref
          .read(modelAndAssetServiceProvider)
          .resolveBestWhisperModel(ramProfile);
      final hasWhisper = bestWhisper != null && bestWhisper.isInstalled;
      if (hasWhisper) {
        notes.add(
          'On-device speech engine ready (${bestWhisper.teluguQuality}) — no download required.',
        );
      } else {
        notes.add(
          'On-device speech assets unavailable — audio energy & silence mapped locally.',
        );
      }
      completed.add(AnalysisStage.detectingLanguages);

      // Stage 6: Analyzing reference media (if provided)
      MediaAsset? refVideoAsset;
      final refVideo = state.referenceVideo;
      if (refVideo != null && await File(refVideo.filePath).exists()) {
        setStage(AnalysisStage.analyzingReference,
            activeClip: refVideo.displayName,
            note: 'Extracting pacing, cut cadence, and beat rhythm from reference video.');
        final refCuts =
            await ffmpeg.detectScenes(refVideo.filePath, threshold: 10.0);
        final avgCut = refCuts.isEmpty
            ? 2200
            : (math.max(1000, refVideo.durationMs) / (refCuts.length + 1))
                .round()
                .clamp(1100, 4500);
        double refBpm = 120.0;
        List<BeatMarker> refBeats = const [];
        final refWav = await ffmpeg.extractAnalysisWav(
          inputPath: refVideo.filePath,
          assetId: refVideo.id,
        );
        if (refWav != null) {
          final decoded = dsp.decodeWav(await File(refWav).readAsBytes());
          final beatRes = beatEngine.analyzeBeats(decoded);
          refBpm = beatRes.bpm;
          refBeats = beatRes.markers;
        }
        refVideoAsset = MediaAsset(
          id: refVideo.id,
          projectId: tempProjectId,
          filePath: refVideo.filePath,
          displayName: refVideo.displayName,
          kind: MediaKind.referenceVideo,
          durationMs: refVideo.durationMs,
          importedAtMs: DateTime.now().millisecondsSinceEpoch,
        );
        assetsById[refVideo.id] = refVideoAsset;
        analyses[refVideo.id] = MediaAnalysisReport(
          mediaAssetId: refVideo.id,
          analyzedAtMs: DateTime.now().millisecondsSinceEpoch,
          vadEngine: 'reference-pacing',
          speechSegments: const [],
          scenes: const [],
          beatMarkers: refBeats,
          estimatedBpm: refBpm,
          waveformPeaks: const [],
          avgCutDurationMs: avgCut,
          suggestedLut: refBpm >= 122 ? 'teal_orange.cube' : 'warm_cinema.cube',
        );
      } else {
        setStage(AnalysisStage.analyzingReference,
            note: state.referenceMedia.isEmpty
                ? 'Skipped — no reference media provided.'
                : '${state.referenceMedia.length} reference image(s) noted for creative mood guidance.');
      }
      completed.add(AnalysisStage.analyzingReference);

      if (_cancelRequested) return false;

      // Stage 7: Building editing strategy (STRICTLY preserves user clip order!)
      setStage(AnalysisStage.buildingStrategy);
      final draftProject = EditorProject(
        id: tempProjectId,
        title: state.projectTitle,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
        aspectRatio: state.aspectRatio,
        preferredLanguage: state.spokenLanguage,
        conceptPrompt: state.editingInstructions,
        referenceAssetId: refVideoAsset?.id,
      );
      final plan = ref.read(aiDirectorEngineProvider).buildEditablePlan(
            project: draftProject,
            assets: orderedAssets,
            analyses: analyses,
            captions: const [],
            currentAudioPolicies: policies,
            userConceptPrompt: state.editingInstructions,
            audioInstructionPrompt: state.audioInstructions,
            referenceVideo: refVideoAsset,
            removeSilences: state.removeSilences,
            syncToBeats: state.syncToBeats,
          );
      completed.add(AnalysisStage.buildingStrategy);

      // Stage 8: Preparing approval preview summary
      setStage(AnalysisStage.preparingPlan);
      final totalScenes = analyses.values
          .where((r) => r.vadEngine != 'reference-pacing')
          .fold<int>(0, (s, r) => s + r.scenes.length);
      final estimatedDur = plan.suggestedClips.fold<int>(
        0,
        (sum, c) => sum + math.max(0, c.sourceEndMs - c.sourceStartMs),
      );
      final gradeName =
          ColorGradePresets.byId(plan.recommendedGrade.presetId).name;
      final summary = StoredEditingPlanSummary(
        planId: plan.id,
        conceptSummary: plan.conceptSummary,
        pacingStyle: plan.pacingStyle,
        estimatedDurationMs: estimatedDur,
        proposedCutCount: plan.suggestedClips.length,
        sceneCount: totalScenes,
        transitionSummary: plan.pacingStyle == 'fast_viral'
            ? 'Smooth whip & zoom accents'
            : (plan.pacingStyle == 'cinematic'
                ? 'Crossfades & dip to black'
                : 'Balanced dissolves & clean cuts'),
        audioTreatmentSummary: plan.audioPolicySummary.join(' • '),
        musicAndSfxSummary: state.audioInstructions.trim().isNotEmpty
            ? 'Follows your explicit per-video audio rule'
            : 'Ready for optional background music & SFX tracks',
        captionSummary: hasWhisper
            ? 'Language: ${state.spokenLanguage.toUpperCase()} • Bundled offline engine'
            : 'Manual caption editing ready • Check AI Engine status',
        colorGradeSummary: gradeName,
        aspectRatioId: state.aspectRatio.id,
        clipLabelsInOrder: [
          for (var i = 0; i < supportedClips.length; i++)
            '${(i + 1).toString().padLeft(2, '0')} • ${supportedClips[i].displayName}',
        ],
        hook1Title: plan.hook1.headline,
        hook2Title: plan.hook2.headline,
        isApproved: false,
        rationaleNotes: plan.rationaleNotes,
      );
      completed.add(AnalysisStage.preparingPlan);

      if (!ref.mounted || _cancelRequested) return false;
      state = state.copyWith(
        analyses: analyses,
        assetsById: assetsById,
        audioPolicies: policies,
        generatedPlan: plan,
        planSummary: summary,
        clarificationQuestions: plan.clarificationQuestions,
        currentStep: 4, // Editing Plan Approval Gate!
        analysisProgress: AnalysisProgressState(
          isRunning: false,
          isComplete: true,
          currentStage: AnalysisStage.preparingPlan,
          completedStages: completed,
          completedClips: supportedClips.length,
          totalClips: supportedClips.length,
          stageNotes: notes,
        ),
      );
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      state = state.copyWith(
        analysisProgress: state.analysisProgress.copyWith(
          isRunning: false,
          errorMessage: 'Analysis failed: $e',
        ),
      );
      return false;
    }
  }

  /// Required Approval Gate: saves the full project, ordered media assets, 7 editable tracks,
  /// approved EDL clips, hooks, analyses, audio policies, and plan summary into SQLite,
  /// then loads it into `ActiveEditorController`.
  Future<String?> approvePlanAndCreateProject() async {
    final plan = state.generatedPlan;
    final summary = state.planSummary;
    if (plan == null || summary == null) return null;

    final repo = ref.read(projectRepositoryProvider);
    final now = DateTime.now().millisecondsSinceEpoch;
    final projectId = const Uuid().v4();

    final supportedClips = state.clips.where((c) => c.isSupported).toList();
    final firstThumb =
        supportedClips.isNotEmpty ? supportedClips.first.thumbnailPath : null;
    final approvedSummary = StoredEditingPlanSummary(
      planId: summary.planId,
      conceptSummary: summary.conceptSummary,
      pacingStyle: summary.pacingStyle,
      estimatedDurationMs: summary.estimatedDurationMs,
      proposedCutCount: summary.proposedCutCount,
      sceneCount: summary.sceneCount,
      transitionSummary: summary.transitionSummary,
      audioTreatmentSummary: summary.audioTreatmentSummary,
      musicAndSfxSummary: summary.musicAndSfxSummary,
      captionSummary: summary.captionSummary,
      colorGradeSummary: summary.colorGradeSummary,
      aspectRatioId: summary.aspectRatioId,
      clipLabelsInOrder: summary.clipLabelsInOrder,
      hook1Title: summary.hook1Title,
      hook2Title: summary.hook2Title,
      isApproved: true,
      rationaleNotes: summary.rationaleNotes,
    );

    final project = EditorProject(
      id: projectId,
      title: state.projectTitle,
      createdAtMs: now,
      updatedAtMs: now,
      aspectRatio: state.aspectRatio,
      preferredLanguage: state.spokenLanguage,
      conceptPrompt: state.editingInstructions,
      referenceAssetId: state.referenceVideo?.id,
      thumbnailPath: firstThumb,
      durationMs: summary.estimatedDurationMs,
      clipOrderJson: jsonEncode(supportedClips.map((c) => c.toMap()).toList()),
      referenceMediaJson:
          jsonEncode(state.referenceMedia.map((r) => r.toMap()).toList()),
      editingPlanJson: approvedSummary.toJson(),
      planApproved: true,
    );
    await repo.upsertProject(project);

    // Save all 7 editable NLE tracks (Main Video, Overlay, Original Audio [LOCKED], Music, SFX, Captions, Effects).
    final tracks = [
      for (var i = 0; i < TrackDefaults.standardEditorTracks.length; i++)
        TimelineTrack(
          id: const Uuid().v4(),
          projectId: projectId,
          type: TrackDefaults.standardEditorTracks[i],
          label: TrackDefaults.standardEditorTracks[i].label,
          orderIndex: i,
          isLocked:
              TrackDefaults.standardEditorTracks[i] == TrackType.originalAudio,
          volume: TrackDefaults.standardEditorTracks[i] == TrackType.music
              ? 0.30
              : (TrackDefaults.standardEditorTracks[i] == TrackType.sfx
                  ? 0.70
                  : 1.0),
        ),
    ];
    await repo.replaceTracks(projectId, tracks);

    // Save MediaAssets under real projectId.
    for (final entry in state.assetsById.values) {
      final bound = MediaAsset(
        id: entry.id,
        projectId: projectId,
        filePath: entry.filePath,
        displayName: entry.displayName,
        kind: entry.kind,
        durationMs: entry.durationMs,
        width: entry.width,
        height: entry.height,
        fps: entry.fps,
        hasAudio: entry.hasAudio,
        audioSampleRate: entry.audioSampleRate,
        audioChannels: entry.audioChannels,
        fileSizeBytes: entry.fileSizeBytes,
        thumbnailPath: entry.thumbnailPath,
        extractedWavPath: entry.extractedWavPath,
        codecName: entry.codecName,
        importedAtMs: entry.importedAtMs,
      );
      await repo.upsertMediaAsset(bound);
    }

    for (final rep in state.analyses.values) {
      await repo.upsertAnalysis(rep);
    }
    for (final policy in state.audioPolicies.values) {
      await repo.upsertAudioPolicy(policy);
    }

    // Materialize approved plan into editable EDL clips on Main Video track.
    final videoTrackId =
        tracks.firstWhere((t) => t.type == TrackType.video).id;
    final clips = ref.read(aiDirectorEngineProvider).materializeClips(
          plan: plan,
          projectId: projectId,
          videoTrackId: videoTrackId,
          policies: state.audioPolicies,
          analyses: state.analyses,
        );
    await repo.replaceClips(projectId, clips);
    await repo.replaceHooks(projectId, [plan.hook1, plan.hook2]);

    // Refresh Project Hub list & open in ActiveEditorController.
    ref.invalidate(projectsListProvider);
    await ref.read(activeEditorProvider.notifier).loadProject(projectId);
    return projectId;
  }
}
