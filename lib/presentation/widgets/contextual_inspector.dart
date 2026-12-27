import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../domain/models/timeline_models.dart';
import '../../domain/services/color_grade_presets.dart';
import '../../state/editor_providers.dart';
import '../components/studio_components.dart';
import 'caption_editor_dialog.dart';
import 'editing_sheets.dart';

/// Contextual Inspector adapting cleanly to the current selection:
/// - Selected clip (Video or Audio): duration, speed, volume, fades, denoise, color/LUT, transition
/// - Active caption cue when no clip is selected: position, size, quick edit
/// - Empty selection: project canvas aspect ratio, resolution, FPS & saved brand presets
class ContextualInspector extends ConsumerWidget {
  const ContextualInspector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editor = ref.watch(activeEditorProvider);
    final ctrl = ref.read(activeEditorProvider.notifier);
    final project = editor.project;
    if (project == null) return const SizedBox.shrink();

    final clip = editor.selectedClip;
    final presetsAsync = ref.watch(brandPresetsProvider);

    CaptionCue? activeCue;
    for (final c in editor.captions) {
      if (editor.playheadMs >= c.startMs && editor.playheadMs <= c.endMs) {
        activeCue = c;
        break;
      }
    }

    if (clip != null) {
      return InspectorPanel(
        title: 'Inspector • ${clip.label}',
        trailing: clip.isDialogueProtected
            ? const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_rounded, size: 12, color: AppColors.emerald),
                  SizedBox(width: 3),
                  Text(
                    'Dialogue Locked',
                    style: TextStyle(fontSize: 10, color: AppColors.emerald, fontWeight: FontWeight.w600),
                  ),
                ],
              )
            : null,
        child: ListView(
          padding: const EdgeInsets.all(10),
          children: [
            // Compact metadata row
            Wrap(
              spacing: 10,
              runSpacing: 2,
              children: [
                Text(
                  'In ${Timecode.formatMs(clip.sourceStartMs)}',
                  style: AppTypography.tabularTimecode.copyWith(fontSize: 10.5, color: AppColors.textSecondary),
                ),
                Text(
                  'Out ${Timecode.formatMs(clip.sourceEndMs)}',
                  style: AppTypography.tabularTimecode.copyWith(fontSize: 10.5, color: AppColors.textSecondary),
                ),
                Text(
                  'Dur ${Timecode.formatMs(clip.timelineDurationMs)}',
                  style: AppTypography.tabularTimecode.copyWith(fontSize: 10.5, color: AppColors.amber),
                ),
              ],
            ),
            const SizedBox(height: 10),

            PropertyControl(
              label: 'Speed',
              valueText: '${clip.speed.toStringAsFixed(2)}×',
              child: Slider(
                value: clip.speed.clamp(0.5, 2.5),
                min: 0.5,
                max: 2.5,
                divisions: 20,
                onChanged: (v) => ctrl.updateClip(clip.copyWith(speed: v)),
              ),
            ),
            PropertyControl(
              label: 'Volume',
              valueText: '${(clip.volume * 100).round()}%',
              child: Slider(
                value: clip.volume.clamp(0.0, 2.0),
                min: 0.0,
                max: 2.0,
                onChanged: (v) => ctrl.updateClip(clip.copyWith(volume: v)),
              ),
            ),
            PropertyControl(
              label: 'Noise Reduction',
              valueText: '${(clip.noiseReduction * 100).round()}%',
              child: Slider(
                value: clip.noiseReduction.clamp(0.0, 1.0),
                min: 0.0,
                max: 1.0,
                onChanged: (v) => ctrl.updateClip(clip.copyWith(noiseReduction: v)),
              ),
            ),

            // Quick inspector actions (color, transition, trim/fades)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                  ),
                  icon: const Icon(Icons.color_lens_outlined, size: 14),
                  label: Text(
                    ColorGradePresets.byId(clip.colorGrade.presetId).name,
                    style: const TextStyle(fontSize: 11),
                  ),
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => ColorGradingSheet(
                      initialGrade: clip.colorGrade,
                      onChanged: (g) => ctrl.updateClip(clip.copyWith(colorGrade: g)),
                      onApplyAll: ctrl.applyGradeToAllVideoClips,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                  ),
                  icon: const Icon(Icons.compare_arrows_rounded, size: 14),
                  label: Text(
                    clip.transitionIn.type.label,
                    style: const TextStyle(fontSize: 11),
                  ),
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    builder: (_) => TransitionPickerSheet(
                      initial: clip.transitionIn,
                      onSave: (spec) => ctrl.updateClip(clip.copyWith(transitionIn: spec)),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                  ),
                  icon: const Icon(Icons.tune_rounded, size: 14),
                  label: const Text('Trim / Fades', style: TextStyle(fontSize: 11)),
                  onPressed: () {
                    final maxDur = editor.assetsById[clip.mediaAssetId]?.durationMs ?? clip.sourceEndMs;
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
              ],
            ),
          ],
        ),
      );
    }

    if (activeCue != null) {
      return InspectorPanel(
        title: 'Inspector • Caption Cue',
        trailing: TextButton(
          style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: Size.zero),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => CaptionEditorDialog(
              projectId: project.id,
              defaultMediaAssetId: activeCue!.mediaAssetId,
              initialStyle: project.subtitleStyle,
              displayMode: project.captionMode,
              existing: activeCue,
              initialLanguage: project.preferredLanguage,
            ),
          ),
          child: const Text('Edit Text', style: TextStyle(fontSize: 11, color: AppColors.amber)),
        ),
        child: ListView(
          padding: const EdgeInsets.all(10),
          children: [
            Text(
              activeCue.displayText(project.captionMode),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: SubtitlePosition.values.map((pos) {
                return ChoiceChip(
                  label: Text(pos.label, style: const TextStyle(fontSize: 11)),
                  selected: project.subtitleStyle.position == pos,
                  onSelected: (_) => ctrl.updateProjectSettings(
                    subtitleStyle: project.subtitleStyle.copyWith(position: pos),
                  ),
                );
              }).toList(),
            ),
            PropertyControl(
              label: 'Caption Size',
              valueText: '${project.subtitleStyle.fontSize}px',
              child: Slider(
                value: project.subtitleStyle.fontSize.toDouble().clamp(32, 84),
                min: 32,
                max: 84,
                onChanged: (v) => ctrl.updateProjectSettings(
                  subtitleStyle: project.subtitleStyle.copyWith(fontSize: v.round()),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Nothing selected — show compact project & brand preset inspector
    return InspectorPanel(
      title: 'Inspector • Project',
      child: ListView(
        padding: const EdgeInsets.all(10),
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: VideoAspectRatio.values.map((r) {
              return ChoiceChip(
                label: Text(r.id, style: const TextStyle(fontSize: 11)),
                selected: project.aspectRatio == r,
                onSelected: (_) => ctrl.updateProjectSettings(aspectRatio: r),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [24, 30, 60].map((fps) {
              return ChoiceChip(
                label: Text('$fps fps', style: const TextStyle(fontSize: 11)),
                selected: project.fps == fps,
                onSelected: (_) => ctrl.updateProjectSettings(fps: fps),
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          presetsAsync.maybeWhen(
            data: (presets) => presets.isEmpty
                ? const Text(
                    'Select a clip on the timeline to inspect trim, speed, audio, color, and transitions.',
                    style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                  )
                : Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: presets
                        .map(
                          (p) => ActionChip(
                            label: Text('Brand: ${p.name}', style: const TextStyle(fontSize: 11)),
                            onPressed: () => ctrl.applyBrandPreset(p),
                          ),
                        )
                        .toList(),
                  ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
