import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../state/editor_providers.dart';
import '../screens/ai_director_screen.dart';
import '../screens/audio_studio_screen.dart';
import '../screens/captions_screen.dart';
import 'editing_sheets.dart';

/// Connected AI Tools panel — every item invokes a real local engine or studio screen.
/// Zero placeholder buttons.
class AiToolsPanel extends ConsumerWidget {
  const AiToolsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editor = ref.watch(activeEditorProvider);
    final ctrl = ref.read(activeEditorProvider.notifier);
    final project = editor.project;

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (ctx, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.borderStrong,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'AI Tools & Enhancements',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 3),
            const Text(
              'Offline-first tools wired directly to your editable timeline and audio policies.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),

            _ToolTile(
              icon: Icons.auto_awesome_rounded,
              accent: AppColors.violet,
              title: 'AI Director & Two-Hook Engine',
              subtitle: 'Regenerate an editable cut plan, Hook 1 & Hook 2, and pacing suggestions.',
              onTap: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AiDirectorScreen()),
                );
              },
            ),
            _ToolTile(
              icon: Icons.graphic_eq_rounded,
              accent: AppColors.amber,
              title: 'Silence Detection (Silero VAD)',
              subtitle: editor.assets.isEmpty
                  ? 'Import a video clip first.'
                  : 'Remove silent pauses using real on-device speech segments while keeping dialogue.',
              enabled: editor.assets.isNotEmpty,
              onTap: () async {
                Navigator.of(ctx).pop();
                await ctrl.removeSilencesAutomatically();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Updated timeline using Silero VAD speech segments.'),
                    ),
                  );
                }
              },
            ),
            _ToolTile(
              icon: Icons.subtitles_rounded,
              accent: AppColors.cyan,
              title: 'Auto Captions & Speech Recognition',
              subtitle: 'Whisper.cpp multilingual transcription, translation, Romanization & styling.',
              onTap: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CaptionsScreen()),
                );
              },
            ),
            _ToolTile(
              icon: Icons.content_cut_rounded,
              accent: AppColors.blue,
              title: 'Scene Detection',
              subtitle: editor.assets.isEmpty
                  ? 'Import a video clip first.'
                  : 'Scan the active clip with FFmpeg scene-change detection and report timestamps.',
              enabled: editor.assets.isNotEmpty,
              onTap: () async {
                final asset = editor.selectedClip != null
                    ? editor.assetsById[editor.selectedClip!.mediaAssetId]
                    : editor.assets.firstOrNull;
                if (asset == null) return;
                final cuts = await ref
                    .read(ffmpegServiceProvider)
                    .detectScenes(asset.filePath, threshold: 10.0);
                if (!context.mounted) return;
                Navigator.of(ctx).pop();
                showDialog<void>(
                  context: context,
                  builder: (dCtx) => AlertDialog(
                    title: const Text('Detected Scene Changes'),
                    content: cuts.isEmpty
                        ? const Text(
                            'No abrupt scene cuts crossed the threshold in this clip.',
                            style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                          )
                        : SizedBox(
                            width: 320,
                            child: ListView(
                              shrinkWrap: true,
                              children: cuts
                                  .take(30)
                                  .map(
                                    (c) => ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: const Icon(Icons.movie_filter_outlined,
                                          size: 16, color: AppColors.amber),
                                      title: Text(Timecode.formatMs(c.timeMs)),
                                      trailing: Text(
                                        'score ${c.score.toStringAsFixed(1)}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                      onTap: () {
                                        ctrl.setPlayhead(c.timeMs);
                                        Navigator.of(dCtx).pop();
                                      },
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(dCtx).pop(),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                );
              },
            ),
            _ToolTile(
              icon: Icons.crop_portrait_rounded,
              accent: AppColors.orange,
              title: 'Smart 9:16 Reframing',
              subtitle: 'Switch canvas to 9:16 portrait or inspect tracked face/subject keyframes.',
              enabled: project != null,
              onTap: () async {
                await ctrl.updateProjectSettings(
                  aspectRatio: project!.aspectRatio == VideoAspectRatio.vertical9x16
                      ? VideoAspectRatio.landscape16x9
                      : VideoAspectRatio.vertical9x16,
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Canvas aspect ratio updated for smart reframing.'),
                    ),
                  );
                }
              },
            ),
            _ToolTile(
              icon: Icons.shield_rounded,
              accent: AppColors.emerald,
              title: 'Audio Analysis & Dialogue Guard',
              subtitle: 'Per-video audio policies, noise reduction, fades, volume & BGM replacement.',
              onTap: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AudioStudioScreen()),
                );
              },
            ),
            _ToolTile(
              icon: Icons.color_lens_outlined,
              accent: AppColors.pink,
              title: 'Color Grading & 3D LUTs',
              subtitle: editor.selectedClip == null
                  ? 'Select a clip on the timeline first.'
                  : 'Apply cinematic .cube LUTs and parametric exposure, contrast & saturation.',
              enabled: editor.selectedClip != null,
              onTap: () {
                final clip = editor.selectedClip!;
                Navigator.of(ctx).pop();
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
          ],
        ),
      ),
    );
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: ListTile(
        enabled: enabled,
        onTap: enabled ? onTap : null,
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: (enabled ? accent : AppColors.textMuted).withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 19, color: enabled ? accent : AppColors.textMuted),
        ),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: enabled ? AppColors.textPrimary : AppColors.textMuted,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary, height: 1.3),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: enabled ? AppColors.textMuted : AppColors.borderStrong,
        ),
      ),
    );
  }
}
