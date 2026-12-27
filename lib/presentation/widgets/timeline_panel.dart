import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/timeline_models.dart';
import '../../state/editor_providers.dart';
import '../screens/captions_screen.dart';
import 'editing_sheets.dart';
import 'timeline_view.dart';

/// Upgraded editable 7-track multitrack timeline panel.
/// Combines the zoomable scrubbable lane view with direct clip/track controls:
/// split, trim/speed, reorder left/right, nudge timing, add media, transitions,
/// audio levels, captions, effects/LUTs, delete, undo/redo, and save.
class TimelinePanel extends ConsumerWidget {
  const TimelinePanel({super.key});

  Future<void> _importMedia(BuildContext context, WidgetRef ref, MediaKind kind) async {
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

  void _showAddMediaMenu(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Add to Timeline',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined, color: AppColors.blue),
              title: const Text('Add Video Clip'),
              subtitle: const Text('Appended to Main Video track'),
              onTap: () {
                Navigator.of(ctx).pop();
                _importMedia(context, ref, MediaKind.video);
              },
            ),
            ListTile(
              leading: const Icon(Icons.music_note_rounded, color: AppColors.teal),
              title: const Text('Add Background Music / Audio'),
              subtitle: const Text('Placed on Music track without replacing dialogue'),
              onTap: () {
                Navigator.of(ctx).pop();
                _importMedia(context, ref, MediaKind.audio);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editor = ref.watch(activeEditorProvider);
    final ctrl = ref.read(activeEditorProvider.notifier);
    final project = editor.project;
    if (project == null) return const SizedBox.shrink();

    final selected = editor.selectedClip;
    final hasSelected = selected != null;

    return Column(
      children: [
        // Compact track-editing action strip
        Container(
          height: 36,
          decoration: const BoxDecoration(
            color: AppColors.surfaceElevated,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            children: [
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => _showAddMediaMenu(context, ref),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.borderStrong),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.add_rounded, size: 14, color: AppColors.amber),
                      SizedBox(width: 3),
                      Text(
                        'Add',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (hasSelected) ...[
                Expanded(
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _chipAction(
                        icon: Icons.keyboard_arrow_left_rounded,
                        label: 'Move ←',
                        onTap: () => ctrl.moveSelectedClipOrder(-1),
                      ),
                      _chipAction(
                        icon: Icons.keyboard_arrow_right_rounded,
                        label: 'Move →',
                        onTap: () => ctrl.moveSelectedClipOrder(1),
                      ),
                      _chipAction(
                        icon: Icons.remove_rounded,
                        label: '-0.25s',
                        onTap: () => ctrl.nudgeSelectedClipMs(-250),
                      ),
                      _chipAction(
                        icon: Icons.add_rounded,
                        label: '+0.25s',
                        onTap: () => ctrl.nudgeSelectedClipMs(250),
                      ),
                    ],
                  ),
                ),
              ] else
                const Expanded(
                  child: Text(
                    'Tap any clip on the timeline to edit, split, move, or reorder',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  ),
                ),
            ],
          ),
        ),

        // 7-Track interactive NLE lane view
        Expanded(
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

        // Precision bottom toolbar wired to real EDL operations
        SafeArea(
          top: false,
          child: Container(
            height: 60,
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              children: [
                _toolItem(
                  icon: Icons.content_cut_rounded,
                  label: 'Split',
                  onTap: hasSelected ? ctrl.splitSelectedClipAtPlayhead : null,
                ),
                _toolItem(
                  icon: Icons.tune_rounded,
                  label: 'Trim / Audio',
                  onTap: !hasSelected
                      ? null
                      : () {
                          final clip = selected;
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
                  icon: Icons.compare_arrows_rounded,
                  label: 'Transition',
                  onTap: !hasSelected
                      ? null
                      : () {
                          final clip = selected;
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
                  icon: Icons.color_lens_outlined,
                  label: 'Color / LUT',
                  onTap: !hasSelected
                      ? null
                      : () {
                          final clip = selected;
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
                  icon: Icons.subtitles_outlined,
                  label: 'Captions',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const CaptionsScreen()),
                  ),
                ),
                _toolItem(
                  icon: Icons.undo_rounded,
                  label: 'Undo',
                  onTap: editor.undoStack.isEmpty ? null : ctrl.undo,
                ),
                _toolItem(
                  icon: Icons.redo_rounded,
                  label: 'Redo',
                  onTap: editor.redoStack.isEmpty ? null : ctrl.redo,
                ),
                _toolItem(
                  icon: Icons.save_outlined,
                  label: 'Save',
                  onTap: () async {
                    await ctrl.saveNow();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Project saved locally.')),
                      );
                    }
                  },
                ),
                _toolItem(
                  icon: Icons.delete_outline_rounded,
                  label: 'Delete',
                  color: AppColors.rose,
                  onTap: hasSelected ? ctrl.deleteSelectedClip : null,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _chipAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Icon(icon, size: 13, color: AppColors.textSecondary),
              const SizedBox(width: 2),
              Text(
                label,
                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600),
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
            Icon(icon, size: 19, color: fg),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
