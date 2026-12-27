import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/editor_enums_and_specs.dart';
import '../../domain/models/timeline_models.dart';
import '../../state/editor_providers.dart';
import '../widgets/ai_tools_panel.dart';
import '../widgets/audio_clarification_dialog.dart';
import '../widgets/caption_editor_dialog.dart';
import '../widgets/preview_player.dart';
import '../widgets/timeline_panel.dart';
import 'audio_studio_screen.dart';
import 'captions_screen.dart';
import 'export_screen.dart';

/// Cohesive Phase 2 Editor Screen connecting live preview, save status, undo/redo,
/// AI Tools panel, Caption Editor, Audio Guard, editable 7-track TimelinePanel, and Export.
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
        body: const Center(child: CircularProgressIndicator(color: AppColors.amber)),
      );
    }

    // Active clip, asset, caption (respecting timingOffsetMs), and hook at playhead.
    TimelineClip? activeClip;
    for (final c in editor.videoClips) {
      if (editor.playheadMs >= c.timelineStartMs && editor.playheadMs <= c.timelineEndMs) {
        activeClip = c;
        break;
      }
    }
    activeClip ??= editor.selectedClip ?? (editor.videoClips.isNotEmpty ? editor.videoClips.first : null);
    final activeAsset = activeClip != null ? editor.assetsById[activeClip.mediaAssetId] : null;

    final offsetMs = project.subtitleStyle.timingOffsetMs;
    CaptionCue? activeCaption;
    for (final cue in editor.captions) {
      final adjustedStart = cue.startMs + offsetMs;
      final adjustedEnd = cue.endMs + offsetMs;
      if (editor.playheadMs >= adjustedStart && editor.playheadMs <= adjustedEnd) {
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
            Row(
              children: [
                Text(
                  '${project.aspectRatio.id} • ${project.resolution.shortSide}p • ${project.fps}fps',
                  style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () async {
                    await ctrl.saveNow();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Project saved locally.')),
                      );
                    }
                  },
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.cloud_done_outlined, size: 11, color: AppColors.emerald),
                      SizedBox(width: 3),
                      Text(
                        'Saved',
                        style: TextStyle(fontSize: 10, color: AppColors.emerald, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ],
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
              icon: const Icon(Icons.file_upload_outlined, size: 15),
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
                flex: 48,
                child: PreviewPlayer(
                  aspectRatio: project.aspectRatio,
                  activeClip: activeClip,
                  activeAsset: activeAsset,
                  activeCaption: activeCaption,
                  captionMode: project.captionMode,
                  subtitleStyle: project.subtitleStyle,
                  activeHook: activeHook,
                  playheadMs: editor.playheadMs,
                  totalDurationMs: editor.totalDurationMs,
                  onPositionChanged: ctrl.setPlayhead,
                ),
              ),

              // Restrained studio quick-action ribbon
              Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: const BoxDecoration(
                  color: AppColors.surfaceElevated,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _ribbonButton(
                      icon: Icons.auto_awesome_outlined,
                      label: 'AI Tools',
                      accent: AppColors.amber,
                      onTap: () => showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        builder: (_) => const AiToolsPanel(),
                      ),
                    ),
                    _ribbonButton(
                      icon: Icons.subtitles_outlined,
                      label: 'Captions',
                      accent: AppColors.cyan,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const CaptionsScreen()),
                      ),
                    ),
                    _ribbonButton(
                      icon: Icons.edit_note_rounded,
                      label: 'Edit Cue',
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (_) => CaptionEditorDialog(
                          projectId: project.id,
                          defaultMediaAssetId: activeAsset?.id ??
                              (editor.assets.isNotEmpty ? editor.assets.first.id : ''),
                          initialStyle: project.subtitleStyle,
                          displayMode: project.captionMode,
                          existing: activeCaption,
                          initialLanguage: project.preferredLanguage,
                          initialStartMs: editor.playheadMs,
                        ),
                      ),
                    ),
                    _ribbonButton(
                      icon: Icons.shield_outlined,
                      label: 'Audio Guard',
                      accent: AppColors.emerald,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const AudioStudioScreen()),
                      ),
                    ),
                    _ribbonButton(
                      icon: Icons.music_note_outlined,
                      label: 'Music',
                      onTap: () => _pickAndImport(context, ref, MediaKind.audio),
                    ),
                    _ribbonButton(
                      icon: Icons.aspect_ratio_rounded,
                      label: project.aspectRatio.id,
                      onTap: () => _pickAspectRatio(context, ref, project.aspectRatio),
                    ),
                  ],
                ),
              ),

              // Upgraded editable 7-track multitrack timeline panel
              const Expanded(
                flex: 48,
                child: TimelinePanel(),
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
                color: AppColors.rose.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(9),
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

          // Honest busy analysis overlay
          if (editor.isBusy)
            Container(
              color: Colors.black.withValues(alpha: 0.65),
              alignment: Alignment.center,
              child: Container(
                padding: const EdgeInsets.all(20),
                margin: const EdgeInsets.symmetric(horizontal: 32),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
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
    Color? accent,
    required VoidCallback onTap,
  }) {
    final fg = accent ?? AppColors.textPrimary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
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
    showDialog<void>(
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
