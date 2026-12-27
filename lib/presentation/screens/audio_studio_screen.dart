import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../../core/theme/app_theme.dart';
import '../../domain/models/editor_enums_and_specs.dart';
import '../../domain/models/timeline_models.dart';
import '../../state/editor_providers.dart';

class AudioStudioScreen extends ConsumerWidget {
  const AudioStudioScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editor = ref.watch(activeEditorProvider);
    final ctrl = ref.read(activeEditorProvider.notifier);
    final videos = editor.assets.where((a) => a.kind == MediaKind.video).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.shield_rounded, color: AppColors.emerald, size: 20),
            SizedBox(width: 8),
            Text('Intelligent Audio Control'),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.emerald.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.emerald.withValues(alpha: 0.5)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_rounded, color: AppColors.emerald, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Strict Original Dialogue Protection Enabled',
                        style: TextStyle(
                          color: AppColors.emerald,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Original audio is NEVER replaced or muted automatically. Set per-video rules below (e.g., Video 1 preserve original audio, Video 2 keep dialogue and replace BGM).',
                        style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (videos.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Import one or more videos to manage per-video audio preservation.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            )
          else
            ...List.generate(videos.length, (i) {
              final video = videos[i];
              final policy = editor.audioPolicies[video.id] ??
                  VideoAudioPolicy(
                    mediaAssetId: video.id,
                    videoLabel: 'Video ${i + 1} (${video.displayName})',
                  );
              final report = editor.analyses[video.id];

              return Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: policy.preserveDialogueLocked
                        ? AppColors.emerald.withValues(alpha: 0.45)
                        : AppColors.amber.withValues(alpha: 0.55),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.blue.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Video ${i + 1}',
                            style: const TextStyle(
                              color: AppColors.blue,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            video.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                        ),
                        Icon(
                          policy.preserveDialogueLocked
                              ? Icons.lock_rounded
                              : Icons.lock_open_rounded,
                          size: 18,
                          color: policy.preserveDialogueLocked
                              ? AppColors.emerald
                              : AppColors.amber,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Detected stem badges
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _stemChip(
                          'Dialogue',
                          report?.hasDialogue ?? video.hasAudio,
                          AppColors.cyan,
                        ),
                        _stemChip(
                          'BGM Bed',
                          report?.hasBackgroundMusic ?? false,
                          AppColors.teal,
                        ),
                        _stemChip(
                          'SFX Peaks',
                          report?.hasSfx ?? false,
                          AppColors.pink,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Audio Action Mode:',
                      style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: AudioActionMode.values.map((mode) {
                        final selected = policy.mode == mode;
                        return ChoiceChip(
                          label: Text(mode.label, style: const TextStyle(fontSize: 11)),
                          selected: selected,
                          onSelected: (_) async {
                            await ctrl.updateAudioPolicy(
                              policy.copyWith(
                                mode: mode,
                                preserveDialogueLocked: mode.preservesDialogue,
                                explicitlyConfirmed: true,
                              ),
                            );
                          },
                        );
                      }).toList(),
                    ),

                    // Replacement BGM file selector
                    if (policy.mode == AudioActionMode.keepDialogueReplaceBgm ||
                        policy.mode == AudioActionMode.keepDialogueAddBgm ||
                        policy.mode == AudioActionMode.replaceAllAudio) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              policy.replacementMusicPath != null
                                  ? 'Music: ${p.basename(policy.replacementMusicPath!)}'
                                  : 'No replacement music selected yet',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.teal,
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.music_note_rounded, size: 15),
                            label: const Text('Pick Music'),
                            onPressed: () async {
                              final picked = await FilePicker.pickFile(type: FileType.audio);
                              final path = picked?.path;
                              if (path != null) {
                                await ctrl.updateAudioPolicy(
                                  policy.copyWith(
                                    replacementMusicPath: path,
                                    explicitlyConfirmed: true,
                                  ),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                      _audioSlider(
                        'BGM Level',
                        policy.bgmVolume,
                        0.0,
                        1.0,
                        '${(policy.bgmVolume * 100).round()}%',
                        (v) => ctrl.updateAudioPolicy(policy.copyWith(bgmVolume: v)),
                      ),
                    ],

                    const Divider(height: 18),
                    _audioSlider(
                      'Dialogue Vol',
                      policy.dialogueVolume,
                      0.0,
                      2.0,
                      '${(policy.dialogueVolume * 100).round()}%',
                      (v) => ctrl.updateAudioPolicy(policy.copyWith(dialogueVolume: v)),
                    ),
                    _audioSlider(
                      'Noise Red.',
                      policy.noiseReductionStrength,
                      0.0,
                      1.0,
                      '${(policy.noiseReductionStrength * 100).round()}%',
                      (v) => ctrl.updateAudioPolicy(
                        policy.copyWith(noiseReductionStrength: v),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _audioSlider(
                            'Fade In',
                            policy.fadeInMs.toDouble(),
                            0,
                            3000,
                            '${policy.fadeInMs}ms',
                            (v) => ctrl.updateAudioPolicy(
                              policy.copyWith(fadeInMs: v.round()),
                            ),
                          ),
                        ),
                      ],
                    ),
                    _audioSlider(
                      'Fade Out',
                      policy.fadeOutMs.toDouble(),
                      0,
                      3000,
                      '${policy.fadeOutMs}ms',
                      (v) => ctrl.updateAudioPolicy(
                        policy.copyWith(fadeOutMs: v.round()),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _stemChip(String label, bool active, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: active ? color.withValues(alpha: 0.16) : AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: active ? color.withValues(alpha: 0.55) : AppColors.border,
        ),
      ),
      child: Text(
        active ? '$label: Detected' : '$label: None',
        style: TextStyle(
          color: active ? color : AppColors.textMuted,
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _audioSlider(
    String label,
    double value,
    double min,
    double max,
    String text,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(label, style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 48,
          child: Text(
            text,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 11, color: AppColors.textPrimary),
          ),
        ),
      ],
    );
  }
}
