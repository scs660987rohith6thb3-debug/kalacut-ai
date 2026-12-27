import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/editor_enums_and_specs.dart';
import '../../domain/models/timeline_models.dart';
import '../../state/editor_providers.dart';
import '../widgets/audio_clarification_dialog.dart';
import '../widgets/editing_sheets.dart';
import '../widgets/preview_player.dart';
import '../widgets/timeline_view.dart';
import 'ai_director_screen.dart';
import 'audio_studio_screen.dart';
import 'captions_screen.dart';
import 'export_screen.dart';

class EditorScreen extends ConsumerWidget {
  const EditorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editor = ref.watch(activeEditorProvider);
    final ctrl = ref.read(activeEditorProvider.notifier);
    final project = editor.project;

    if (project == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Editor')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    // Find active clip, asset, caption, and hook at current playhead.
    TimelineClip? activeClip;
    for (final c in editor.videoClips) {
      if (editor.playheadMs >= c.timelineStartMs && editor.playheadMs <= c.timelineEndMs) {
        activeClip = c;
        break;
      }
    }
    activeClip ??= editor.selectedClip ?? (editor.videoClips.isNotEmpty ? editor.videoClips.first : null);
    final activeAsset = activeClip != null ? editor.assetsById[activeClip.mediaAssetId] : null;

    CaptionCue? activeCaption;
    for (final cue in editor.captions) {
      if (editor.playheadMs >= cue.startMs && editor.playheadMs <= cue.endMs) {
        activeCaption = cue;
        break;
      }
    }

    HookSpec? activeHook;
    for (final h in editor.hooks) {
      if (h.isEnabled && editor.playheadMs >= h.startMs && editor.playheadMs <= h.endMs) {
        activeHook = h;
        break;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(project.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              '${project.aspectRatio.id} • ${project.resolution.label} • ${project.fps}fps',
              style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Undo',
            icon: const Icon(Icons.undo_rounded, size: 20),
            onPressed: editor.undoStack.isEmpty ? null : ctrl.undo,
          ),
          IconButton(
            tooltip: 'Redo',
            icon: const Icon(Icons.redo_rounded, size: 20),
            onPressed: editor.redoStack.isEmpty ? null : ctrl.redo,
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: Size.zero,
              ),
              icon: const Icon(Icons.file_upload_outlined, size: 16),
              label: const Text('Export', style: TextStyle(fontSize: 12)),
              onPressed: () {
                if (editor.pendingClarifications.isNotEmpty) {
                  _showClarification(context, ref, editor.pendingClarifications.first);
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ExportScreen()),
                );
              },
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              // Upper studio preview monitor
              Expanded(
                flex: 52,
                child: PreviewPlayer(
                  aspectRatio: project.aspectRatio,
                  activeClip: activeClip,
                  activeAsset: activeAsset,
                  activeCaption: activeCaption,
                  captionMode: project.captionMode,
                  activeHook: activeHook,
                  playheadMs: editor.playheadMs,
                  totalDurationMs: editor.totalDurationMs,
                  onPositionChanged: ctrl.setPlayhead,
                ),
              ),

              // Quick studio feature ribbon (AI Director, Telugu Captions, Audio Guard, Import)
              Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                color: AppColors.surfaceElevated,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _ribbonButton(
                      icon: Icons.add_box_outlined,
                      label: 'Import Video',
                      color: AppColors.blue,
                      onTap: () => _pickAndImport(context, ref, MediaKind.video),
                    ),
                    _ribbonButton(
                      icon: Icons.auto_awesome_rounded,
                      label: 'AI Director',
                      color: AppColors.violet,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AiDirectorScreen()),
                      ),
                    ),
                    _ribbonButton(
                      icon: Icons.subtitles_rounded,
                      label: 'తెలుగు Captions',
                      color: AppColors.cyan,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const CaptionsScreen()),
                      ),
                    ),
                    _ribbonButton(
                      icon: Icons.shield_rounded,
                      label: 'Audio Guard',
                      color: AppColors.emerald,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AudioStudioScreen()),
                      ),
                    ),
                    _ribbonButton(
                      icon: Icons.music_note_rounded,
                      label: 'Add Music',
                      color: AppColors.teal,
                      onTap: () => _pickAndImport(context, ref, MediaKind.audio),
                    ),
                    _ribbonButton(
                      icon: Icons.aspect_ratio_rounded,
                      label: project.aspectRatio.id,
                      color: AppColors.amber,
                      onTap: () => _pickAspectRatio(context, ref, project.aspectRatio),
                    ),
                  ],
                ),
              ),

              // Multi-track interactive timeline
              Expanded(
                flex: 38,
                child: MultiTrackTimelineView(
                  tracks: editor.tracks,
                  clips: editor.clips,
                  captions: editor.captions,
                  hooks: editor.hooks,
                  beatMarkers: editor.allBeats,
                  selectedClipId: editor.selectedClipId,
                  playheadMs: editor.playheadMs,
                  totalDurationMs: editor.totalDurationMs,
                  zoom: editor.timelineZoom,
                  captionMode: project.captionMode,
                  onSelectClip: ctrl.selectClip,
                  onScrub: ctrl.setPlayhead,
                  onToggleTrackMute: ctrl.toggleTrackMute,
                  onToggleTrackLock: ctrl.toggleTrackLock,
                  onZoomChanged: ctrl.setTimelineZoom,
                ),
              ),

              // Bottom precision clip editing toolbar
              SafeArea(
                top: false,
                child: Container(
                  height: 62,
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(top: BorderSide(color: AppColors.border)),
                  ),
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    children: [
                      _toolItem(
                        icon: Icons.content_cut_rounded,
                        label: 'Split',
                        onTap: editor.selectedClip == null
                            ? null
                            : ctrl.splitSelectedClipAtPlayhead,
                      ),
                      _toolItem(
                        icon: Icons.tune_rounded,
                        label: 'Trim/Speed',
                        onTap: editor.selectedClip == null
                            ? null
                            : () {
                                final clip = editor.selectedClip!;
                                final maxDur = editor.assetsById[clip.mediaAssetId]?.durationMs ??
                                    clip.sourceEndMs;
                                showModalBottomSheet(
                                  context: context,
                                  isScrollControlled: true,
                                  builder: (_) => ClipControlsSheet(
                                    clip: clip,
                                    maxSourceDurationMs: maxDur,
                                    onSave: ctrl.updateClip,
                                  ),
                                );
                              },
                      ),
                      _toolItem(
                        icon: Icons.graphic_eq_rounded,
                        label: 'Cut Silence',
                        onTap: editor.assets.isEmpty
                            ? null
                            : () async {
                                await ctrl.removeSilencesAutomatically();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Removed silent gaps using Silero VAD segments.'),
                                    ),
                                  );
                                }
                              },
                      ),
                      _toolItem(
                        icon: Icons.compare_arrows_rounded,
                        label: 'Transition',
                        onTap: editor.selectedClip == null
                            ? null
                            : () {
                                final clip = editor.selectedClip!;
                                showModalBottomSheet(
                                  context: context,
                                  builder: (_) => TransitionPickerSheet(
                                    initial: clip.transitionIn,
                                    onSave: (spec) => ctrl.updateClip(
                                      clip.copyWith(transitionIn: spec),
                                    ),
                                  ),
                                );
                              },
                      ),
                      _toolItem(
                        icon: Icons.color_lens_rounded,
                        label: 'Color/LUT',
                        onTap: editor.selectedClip == null
                            ? null
                            : () {
                                final clip = editor.selectedClip!;
                                showModalBottomSheet(
                                  context: context,
                                  isScrollControlled: true,
                                  builder: (_) => ColorGradingSheet(
                                    initialGrade: clip.colorGrade,
                                    onChanged: (grade) => ctrl.updateClip(
                                      clip.copyWith(colorGrade: grade),
                                    ),
                                    onApplyAll: ctrl.applyGradeToAllVideoClips,
                                  ),
                                );
                              },
                      ),
                      _toolItem(
                        icon: Icons.delete_outline_rounded,
                        label: 'Delete',
                        color: AppColors.rose,
                        onTap: editor.selectedClip == null
                            ? null
                            : ctrl.deleteSelectedClip,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Error banner
          if (editor.lastError != null)
            Positioned(
              top: 8,
              left: 12,
              right: 12,
              child: Material(
                color: AppColors.rose.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.white, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          editor.lastError!,
                          style: const TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Busy analysis progress overlay
          if (editor.isBusy)
            Container(
              color: Colors.black.withValues(alpha: 0.65),
              alignment: Alignment.center,
              child: Container(
                padding: const EdgeInsets.all(20),
                margin: const EdgeInsets.symmetric(horizontal: 32),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.borderStrong),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: AppColors.amber),
                    const SizedBox(height: 14),
                    Text(
                      editor.busyLabel.isEmpty ? 'Processing offline…' : editor.busyLabel,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _ribbonButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  fontFamilyFallback: const [AppConstants.teluguFontFamily],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toolItem({
    required IconData icon,
    required String label,
    Color? color,
    VoidCallback? onTap,
  }) {
    final disabled = onTap == null;
    final fg = disabled ? AppColors.textMuted : (color ?? AppColors.textPrimary);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 72,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 21, color: fg),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(color: fg, fontSize: 10.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndImport(
    BuildContext context,
    WidgetRef ref,
    MediaKind kind,
  ) async {
    final files = await FilePicker.pickFiles(
      type: kind == MediaKind.audio ? FileType.audio : FileType.video,
    );
    for (final file in files) {
      if (file.path != null) {
        await ref.read(activeEditorProvider.notifier).importMediaFile(
              file.path!,
              kind: kind,
            );
      }
    }
  }

  void _pickAspectRatio(
    BuildContext context,
    WidgetRef ref,
    VideoAspectRatio current,
  ) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Canvas Aspect Ratio',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              ...VideoAspectRatio.values.map(
                (r) => ListTile(
                  leading: Icon(
                    r == current ? Icons.check_circle_rounded : Icons.crop_rounded,
                    color: r == current ? AppColors.amber : AppColors.textMuted,
                  ),
                  title: Text(r.label),
                  subtitle: Text('${r.width} × ${r.height} (1080p tier)'),
                  onTap: () {
                    ref
                        .read(activeEditorProvider.notifier)
                        .updateProjectSettings(aspectRatio: r);
                    Navigator.of(ctx).pop();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showClarification(
    BuildContext context,
    WidgetRef ref,
    AudioClarificationQuestion q,
  ) {
    showDialog(
      context: context,
      builder: (_) => AudioClarificationDialog(
        question: q,
        onChoose: (mode) {
          final existing = ref.read(activeEditorProvider).audioPolicies[q.mediaAssetId] ??
              VideoAudioPolicy(
                mediaAssetId: q.mediaAssetId,
                videoLabel: q.videoLabel,
              );
          ref.read(activeEditorProvider.notifier).updateAudioPolicy(
                existing.copyWith(
                  mode: mode,
                  preserveDialogueLocked: mode.preservesDialogue,
                  explicitlyConfirmed: true,
                ),
              );
        },
      ),
    );
  }
}
