import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../domain/models/workflow_models.dart';
import '../../domain/services/multilingual_registry.dart';
import '../../state/project_workflow_provider.dart';
import 'ai_analysis_screen.dart';
import 'editing_plan_screen.dart';
import 'editor_screen.dart';

/// Complete Phase 2 New Project Workflow:
/// Step 1: Create Your Next Video (multi-video select, thumbnails, manual reorder 01 -> 02 -> 03...)
/// Step 2: What would you like Steeve Flashedits to create? (open free-text concept field)
/// Step 3: Have a Reference Video or Image? (optional 1 video + multiple images, or Skip)
/// Step 4: AiAnalysisScreen (honest 8-stage real analysis)
/// Step 5: EditingPlanScreen (required approval gate before editing)
class NewProjectScreen extends ConsumerStatefulWidget {
  const NewProjectScreen({super.key});

  @override
  ConsumerState<NewProjectScreen> createState() => _NewProjectScreenState();
}

class _NewProjectScreenState extends ConsumerState<NewProjectScreen> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _conceptCtrl;
  late final TextEditingController _audioCtrl;

  static const _stepLabels = [
    'Media',
    'Concept',
    'Reference',
    'Analyze',
    'Plan',
  ];

  @override
  void initState() {
    super.initState();
    final wf = ref.read(projectWorkflowProvider);
    _titleCtrl = TextEditingController(text: wf.projectTitle);
    _conceptCtrl = TextEditingController(text: wf.editingInstructions);
    _audioCtrl = TextEditingController(text: wf.audioInstructions);
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _conceptCtrl.dispose();
    _audioCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickVideos() async {
    final files = await FilePicker.pickFiles(type: FileType.video);
    final paths = files.map((f) => f.path).whereType<String>().toList();
    if (paths.isNotEmpty) {
      await ref.read(projectWorkflowProvider.notifier).addVideoPaths(paths);
    }
  }

  Future<void> _pickReferenceVideo() async {
    final file = await FilePicker.pickFile(type: FileType.video);
    if (file?.path != null) {
      await ref.read(projectWorkflowProvider.notifier).addReferenceVideo(file!.path!);
    }
  }

  Future<void> _pickReferenceImages() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    final paths = files.map((f) => f.path).whereType<String>().toList();
    if (paths.isNotEmpty) {
      ref.read(projectWorkflowProvider.notifier).addReferenceImages(paths);
    }
  }

  void _startAnalysis() {
    final ctrl = ref.read(projectWorkflowProvider.notifier);
    ctrl.setProjectTitle(_titleCtrl.text);
    ctrl.setEditingInstructions(_conceptCtrl.text);
    ctrl.setAudioInstructions(_audioCtrl.text);
    ctrl.setStep(3);
    ctrl.runAnalysis();
  }

  @override
  Widget build(BuildContext context) {
    final wf = ref.watch(projectWorkflowProvider);
    final ctrl = ref.read(projectWorkflowProvider.notifier);
    final step = wf.currentStep;

    return Scaffold(
      appBar: AppBar(
        title: const Text('New Project'),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () {
            if (wf.analysisProgress.isRunning) {
              ctrl.cancelAnalysis();
            }
            Navigator.of(context).pop();
          },
        ),
      ),
      body: Column(
        children: [
          // Compact 5-step progress indicator
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                for (var i = 0; i < _stepLabels.length; i++) ...[
                  Expanded(
                    child: InkWell(
                      onTap: (i < step && !wf.analysisProgress.isRunning)
                          ? () => ctrl.setStep(i)
                          : null,
                      child: Column(
                        children: [
                          Container(
                            height: 3,
                            decoration: BoxDecoration(
                              color: i <= step ? AppColors.amber : AppColors.surfaceHigh,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            _stepLabels[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: i == step ? FontWeight.w700 : FontWeight.w500,
                              color: i <= step
                                  ? AppColors.textPrimary
                                  : AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (i < _stepLabels.length - 1) const SizedBox(width: 6),
                ],
              ],
            ),
          ),

          Expanded(
            child: switch (step) {
              0 => _buildMediaStep(wf, ctrl),
              1 => _buildConceptStep(wf, ctrl),
              2 => _buildReferenceStep(wf, ctrl),
              3 => AiAnalysisScreen(
                  onComplete: () => ctrl.setStep(4),
                  onEditInstructions: () => ctrl.setStep(1),
                ),
              _ => EditingPlanScreen(
                  onApproved: (_) {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => const EditorScreen()),
                    );
                  },
                  onEditInstructions: () => ctrl.setStep(1),
                  onReanalyze: _startAnalysis,
                ),
            },
          ),
        ],
      ),
    );
  }

  // --- STEP 1: Multi-video import & manual clip ordering (01 -> 02 -> 03...) ---
  Widget _buildMediaStep(ProjectWorkflowState wf, ProjectWorkflowController ctrl) {
    final supportedCount = wf.clips.where((c) => c.isSupported).length;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Create Your Next Video',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Select one or more clips in playback order. Drag or use arrows to reorder — Steeve Flashedits never rearranges your clips automatically.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 14),

              // Project title & format defaults
              TextField(
                controller: _titleCtrl,
                onChanged: ctrl.setProjectTitle,
                decoration: const InputDecoration(
                  labelText: 'Project Name',
                  hintText: AppConstants.defaultProjectName,
                ),
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<VideoAspectRatio>(
                      initialValue: wf.aspectRatio,
                      isExpanded: true,
                      dropdownColor: AppColors.surfaceElevated,
                      decoration: const InputDecoration(labelText: 'Aspect Ratio'),
                      items: VideoAspectRatio.values
                          .map(
                            (r) => DropdownMenuItem(
                              value: r,
                              child: Text(r.label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) ctrl.setAspectRatio(v);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: wf.spokenLanguage,
                      isExpanded: true,
                      dropdownColor: AppColors.surfaceElevated,
                      decoration: const InputDecoration(labelText: 'Spoken Audio'),
                      items: MultilingualRegistry.speechSelectionOptions
                          .map(
                            (l) => DropdownMenuItem(
                              value: l.code,
                              child: Text(l.englishName, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) ctrl.setSpokenLanguage(v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  ElevatedButton.icon(
                    onPressed: _pickVideos,
                    icon: const Icon(Icons.video_library_outlined, size: 17),
                    label: Text(wf.clips.isEmpty ? 'Select Videos' : 'Add More Clips'),
                  ),
                  const Spacer(),
                  if (wf.clips.isNotEmpty)
                    Text(
                      '$supportedCount ready • ${Timecode.formatShort(wf.totalClipsDurationMs)}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              if (wf.clips.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.video_call_outlined, size: 36, color: AppColors.textMuted),
                      SizedBox(height: 10),
                      Text(
                        'No video clips selected yet',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Clips appear numbered 01 → 02 → 03 in exact playback sequence.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                )
              else ...[
                // Sequence strip readout
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Playback Order: ${List.generate(wf.clips.length, (i) => (i + 1).toString().padLeft(2, '0')).join(' → ')}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.amber,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: wf.clips.length,
                  onReorder: ctrl.reorderClips,
                  itemBuilder: (ctx, i) {
                    final clip = wf.clips[i];
                    return _ClipOrderTile(
                      key: ValueKey(clip.id),
                      index: i,
                      clip: clip,
                      total: wf.clips.length,
                      onMoveUp: i > 0 ? () => ctrl.moveClipByOffset(clip.id, -1) : null,
                      onMoveDown: i < wf.clips.length - 1
                          ? () => ctrl.moveClipByOffset(clip.id, 1)
                          : null,
                      onRemove: () => ctrl.removeClip(clip.id),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
        _BottomNavBar(
          primaryLabel: 'Continue to Concept',
          onPrimary: supportedCount > 0 ? () => ctrl.setStep(1) : null,
        ),
      ],
    );
  }

  // --- STEP 2: Open Free-Text Editing Concept & Instructions ---
  Widget _buildConceptStep(ProjectWorkflowState wf, ProjectWorkflowController ctrl) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'What would you like Steeve Flashedits to create?',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Describe your vision in your own words — style, story, pacing, cuts, transitions, music, captions, color grade, or special instructions.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _conceptCtrl,
                maxLines: 7,
                minLines: 5,
                onChanged: ctrl.setEditingInstructions,
                decoration: const InputDecoration(
                  alignLabelWithHint: true,
                  hintText:
                      'Create a cinematic promotional video using my selected clips. Keep the original dialogue, remove unnecessary pauses, create engaging cuts, use smooth transitions, add suitable background music, and generate professional captions.',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _audioCtrl,
                maxLines: 2,
                onChanged: ctrl.setAudioInstructions,
                decoration: const InputDecoration(
                  labelText: 'Per-Video Audio Instructions (Optional)',
                  hintText:
                      'e.g. Video 1: preserve original audio. Video 2: keep dialogue, replace background music.',
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Detect & trim silent pauses', style: TextStyle(fontSize: 13.5)),
                subtitle: const Text(
                  'Uses bundled Silero VAD ONNX model offline.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                ),
                value: wf.removeSilences,
                onChanged: ctrl.setRemoveSilences,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Align cuts with music rhythm / beats', style: TextStyle(fontSize: 13.5)),
                subtitle: const Text(
                  'Uses on-device DSP beat detection.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                ),
                value: wf.syncToBeats,
                onChanged: ctrl.setSyncToBeats,
              ),
            ],
          ),
        ),
        _BottomNavBar(
          secondaryLabel: 'Back',
          onSecondary: () => ctrl.setStep(0),
          primaryLabel: 'Continue to Reference',
          onPrimary: () => ctrl.setStep(2),
        ),
      ],
    );
  }

  // --- STEP 3: Optional Reference Video / Images ---
  Widget _buildReferenceStep(ProjectWorkflowState wf, ProjectWorkflowController ctrl) {
    final refVideo = wf.referenceVideo;
    final refImages = wf.referenceMedia
        .where((r) => r.type == ReferenceMediaType.image)
        .toList();

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Have a Reference Video or Image?',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Optional creative guidance for pacing, rhythm, composition, and mood. Original dialogue in your clips is never replaced because of a reference.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 16),

              // Reference video slot (1 allowed)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.movie_filter_outlined, size: 18, color: AppColors.textSecondary),
                        const SizedBox(width: 8),
                        const Text(
                          'Reference Video (Optional, max 1)',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (refVideo == null)
                      OutlinedButton.icon(
                        onPressed: _pickReferenceVideo,
                        icon: const Icon(Icons.upload_file_rounded, size: 17),
                        label: const Text('Select Reference Video'),
                      )
                    else
                      Row(
                        children: [
                          const Icon(Icons.check_circle_rounded, color: AppColors.emerald, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${refVideo.displayName} (${Timecode.formatShort(refVideo.durationMs)})',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                            onPressed: () => ctrl.removeReference(refVideo.id),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Reference images slot (multiple allowed)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.collections_outlined, size: 18, color: AppColors.textSecondary),
                        SizedBox(width: 8),
                        Text(
                          'Reference Images (Optional)',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _pickReferenceImages,
                      icon: const Icon(Icons.add_photo_alternate_outlined, size: 17),
                      label: const Text('Add Reference Images'),
                    ),
                    if (refImages.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: refImages.map((img) {
                          return Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(7),
                                child: Image.file(
                                  File(img.filePath),
                                  width: 72,
                                  height: 72,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    width: 72,
                                    height: 72,
                                    color: AppColors.surfaceHigh,
                                    child: const Icon(Icons.image_outlined),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 2,
                                right: 2,
                                child: InkWell(
                                  onTap: () => ctrl.removeReference(img.id),
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      color: Colors.black87,
                                      shape: BoxShape.circle,
                                    ),
                                    padding: const EdgeInsets.all(2),
                                    child: const Icon(Icons.close, size: 13, color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        _BottomNavBar(
          secondaryLabel: wf.referenceMedia.isEmpty ? 'Skip & Analyze' : 'Back',
          onSecondary: wf.referenceMedia.isEmpty ? _startAnalysis : () => ctrl.setStep(1),
          primaryLabel: 'Analyze Clips',
          onPrimary: _startAnalysis,
        ),
      ],
    );
  }
}

class _ClipOrderTile extends StatelessWidget {
  const _ClipOrderTile({
    super.key,
    required this.index,
    required this.clip,
    required this.total,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onRemove,
  });

  final int index;
  final WorkflowClipItem clip;
  final int total;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final seq = (index + 1).toString().padLeft(2, '0');
    final hasThumb = clip.thumbnailPath != null &&
        clip.thumbnailPath!.isNotEmpty &&
        File(clip.thumbnailPath!).existsSync();

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: clip.isSupported ? AppColors.border : AppColors.rose.withValues(alpha: 0.7),
        ),
      ),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Column(
                children: [
                  Text(
                    seq,
                    style: const TextStyle(
                      color: AppColors.amber,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                  const Icon(Icons.drag_indicator_rounded, size: 17, color: AppColors.textMuted),
                ],
              ),
            ),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Container(
              width: 58,
              height: 44,
              color: AppColors.surfaceHigh,
              child: hasThumb
                  ? Image.file(
                      File(clip.thumbnailPath!),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(Icons.videocam_outlined, size: 18),
                    )
                  : const Icon(Icons.videocam_outlined, size: 18, color: AppColors.textMuted),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  clip.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  clip.isSupported
                      ? '${Timecode.formatShort(clip.durationMs)} • ${clip.width}×${clip.height} • ${Timecode.formatBytes(clip.fileSizeBytes)}'
                      : (clip.errorNote ?? 'Unsupported file'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: clip.isSupported ? AppColors.textMuted : AppColors.rose,
                  ),
                ),
              ],
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                onTap: onMoveUp,
                child: Icon(
                  Icons.keyboard_arrow_up_rounded,
                  size: 18,
                  color: onMoveUp != null ? AppColors.textSecondary : AppColors.borderStrong,
                ),
              ),
              InkWell(
                onTap: onMoveDown,
                child: Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: onMoveDown != null ? AppColors.textSecondary : AppColors.borderStrong,
                ),
              ),
            ],
          ),
          IconButton(
            tooltip: 'Remove clip',
            icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class _BottomNavBar extends StatelessWidget {
  const _BottomNavBar({
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  final String primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            if (secondaryLabel != null) ...[
              Expanded(
                child: OutlinedButton(
                  onPressed: onSecondary,
                  child: Text(secondaryLabel!),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: onPrimary,
                child: Text(primaryLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
