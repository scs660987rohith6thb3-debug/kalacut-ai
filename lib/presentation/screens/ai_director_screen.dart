import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/analysis_and_director_models.dart';
import '../../domain/models/editor_enums_and_specs.dart';
import '../../domain/models/timeline_models.dart';
import '../../state/editor_providers.dart';
import '../widgets/audio_clarification_dialog.dart';

class AiDirectorScreen extends ConsumerStatefulWidget {
  const AiDirectorScreen({super.key});

  @override
  ConsumerState<AiDirectorScreen> createState() => _AiDirectorScreenState();
}

class _AiDirectorScreenState extends ConsumerState<AiDirectorScreen> {
  final _conceptCtrl = TextEditingController();
  final _audioRuleCtrl = TextEditingController();
  bool _removeSilences = true;
  bool _syncToBeats = true;

  @override
  void initState() {
    super.initState();
    final proj = ref.read(activeEditorProvider).project;
    if (proj != null && proj.conceptPrompt.isNotEmpty) {
      _conceptCtrl.text = proj.conceptPrompt;
    }
  }

  @override
  void dispose() {
    _conceptCtrl.dispose();
    _audioRuleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editor = ref.watch(activeEditorProvider);
    final ctrl = ref.read(activeEditorProvider.notifier);
    final plan = editor.lastPlan;
    final videos = editor.assets.where((a) => a.kind == MediaKind.video).toList();
    final refVideo = editor.project?.referenceAssetId != null
        ? editor.assetsById[editor.project!.referenceAssetId]
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.auto_awesome_rounded, color: AppColors.violet, size: 20),
            SizedBox(width: 8),
            Text('AI Director & Two-Hook Engine'),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Concept input card
          _sectionCard(
            title: '1. Describe Your Story & Editing Concept',
            icon: Icons.psychology_rounded,
            color: AppColors.violet,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _conceptCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText:
                        'e.g., Fast viral travel reel with warm golden cinema colors, energetic beat cuts, and preserved original dialogue…',
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _quickPreset('Fast viral reel', () => _conceptCtrl.text = 'Fast viral reel with punchy beat cuts'),
                    _quickPreset('Warm story vlog', () => _conceptCtrl.text = 'Warm emotional family travel vlog story'),
                    _quickPreset('Cinematic thriller', () => _conceptCtrl.text = 'Cinematic dramatic thriller with moody noir tone'),
                    _quickPreset('Clean talk/review', () => _conceptCtrl.text = 'Clean documentary review preserving original dialogue'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Reference Video matcher
          _sectionCard(
            title: '2. Reference Video (Optional Style Match)',
            icon: Icons.style_rounded,
            color: AppColors.cyan,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    refVideo != null
                        ? 'Matched: ${refVideo.displayName}'
                        : 'Import a reference video to match its pacing, cut rhythm, BPM, and color LUT.',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.upload_file_rounded, size: 16),
                  label: Text(refVideo == null ? 'Add Ref' : 'Change'),
                  onPressed: () async {
                    final pick = await FilePicker.pickFile(type: FileType.video);
                    final path = pick?.path;
                    if (path != null) {
                      await ctrl.importMediaFile(path, kind: MediaKind.referenceVideo);
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Strict per-video audio instructions
          _sectionCard(
            title: '3. Intelligent Audio Instructions (Strict Guard)',
            icon: Icons.shield_rounded,
            color: AppColors.emerald,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _audioRuleCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText:
                        'Video 1: Preserve original audio. Video 2: Keep original dialogue but replace background music.',
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Original dialogue is NEVER removed, muted, or replaced unless you clearly confirm per video.',
                  style: TextStyle(fontSize: 11, color: AppColors.emerald),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Remove silences (Silero VAD)', style: TextStyle(fontSize: 13)),
                  value: _removeSilences,
                  onChanged: (v) => setState(() => _removeSilences = v),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sync cuts to detected music beats', style: TextStyle(fontSize: 13)),
                  value: _syncToBeats,
                  onChanged: (v) => setState(() => _syncToBeats = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          ElevatedButton.icon(
            icon: const Icon(Icons.auto_fix_high_rounded),
            label: const Text('Generate Editable AI Director Plan'),
            onPressed: videos.isEmpty
                ? null
                : () {
                    final generated = ctrl.generateDirectorPlan(
                      conceptPrompt: _conceptCtrl.text,
                      audioInstruction: _audioRuleCtrl.text,
                      removeSilences: _removeSilences,
                      syncToBeats: _syncToBeats,
                    );
                    if (generated.needsAudioClarification && mounted) {
                      _showNextClarification(generated.clarificationQuestions.first);
                    }
                  },
          ),

          if (plan != null) ...[
            const SizedBox(height: 18),
            // Two-Hook Engine Cards (editable!)
            _HookCard(
              badge: 'HOOK 1 • SCROLL STOPPER',
              accent: AppColors.amber,
              hook: plan.hook1,
              onEdit: (updated) => ctrl.updateHook(updated),
            ),
            const SizedBox(height: 10),
            _HookCard(
              badge: 'HOOK 2 • CURIOSITY BRIDGE',
              accent: AppColors.violet,
              hook: plan.hook2,
              onEdit: (updated) => ctrl.updateHook(updated),
            ),
            const SizedBox(height: 12),

            // Plan summary + Audio Policy Audit
            _sectionCard(
              title: 'Director Rationale & Audio Audit',
              icon: Icons.fact_check_rounded,
              color: AppColors.amber,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...plan.rationaleNotes.map(
                    (n) => Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('• ', style: TextStyle(color: AppColors.amber)),
                          Expanded(child: Text(n, style: const TextStyle(fontSize: 12))),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 18),
                  const Text(
                    'Audio Preservation Plan:',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.emerald,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...plan.audioPolicySummary.map(
                    (line) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.lock_rounded, size: 13, color: AppColors.emerald),
                          const SizedBox(width: 6),
                          Expanded(child: Text(line, style: const TextStyle(fontSize: 11.5))),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Planned editable cuts list
            _sectionCard(
              title: 'Editable Cuts (${plan.suggestedClips.length})',
              icon: Icons.view_timeline_rounded,
              color: AppColors.blue,
              child: Column(
                children: plan.suggestedClips.take(12).map((c) {
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: (c.hookTag == 'hook1'
                                ? AppColors.amber
                                : c.hookTag == 'hook2'
                                    ? AppColors.violet
                                    : AppColors.blue)
                            .withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        c.hookTag != null ? Icons.bolt_rounded : Icons.movie_rounded,
                        size: 16,
                        color: c.hookTag == 'hook1'
                            ? AppColors.amber
                            : c.hookTag == 'hook2'
                                ? AppColors.violet
                                : AppColors.blue,
                      ),
                    ),
                    title: Text(
                      c.label,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${(c.sourceStartMs / 1000).toStringAsFixed(1)}s–${(c.sourceEndMs / 1000).toStringAsFixed(1)}s • ${c.transitionIn.type.label} • ${c.reason}',
                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),

            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.emerald),
              icon: const Icon(Icons.check_circle_rounded),
              label: const Text('Apply Editable Plan to Timeline'),
              onPressed: () async {
                if (editor.pendingClarifications.isNotEmpty) {
                  _showNextClarification(editor.pendingClarifications.first);
                  return;
                }
                await ctrl.applyDirectorPlanToTimeline(plan);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'AI Director plan applied! Every clip, cut, caption & audio track remains editable.',
                      ),
                    ),
                  );
                  Navigator.of(context).pop();
                }
              },
            ),
          ],

          // Detected analysis cards for imported videos
          if (videos.isNotEmpty) ...[
            const SizedBox(height: 20),
            const Text(
              'Analyzed Footage Signals',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            ...videos.map((v) => _analysisTile(v, editor.analyses[v.id])),
          ],
        ],
      ),
    );
  }

  Widget _analysisTile(MediaAsset asset, MediaAnalysisReport? r) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(asset.displayName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 4),
          if (r == null)
            const Text('Pending analysis', style: TextStyle(fontSize: 11.5, color: AppColors.textMuted))
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _tag('${r.scenes.length} scenes', AppColors.blue),
                _tag('${r.estimatedBpm.round()} BPM', AppColors.teal),
                _tag('Emotion: ${r.dominantEmotion}', AppColors.violet),
                _tag(r.vadEngine, AppColors.emerald),
                if (r.hasDialogue) _tag('Dialogue Detected', AppColors.cyan),
                if (r.hasBackgroundMusic) _tag('BGM Bed', AppColors.amber),
              ],
            ),
        ],
      ),
    );
  }

  Widget _tag(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(text, style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w600)),
      );

  Widget _quickPreset(String label, VoidCallback onTap) => ActionChip(
        label: Text(label, style: const TextStyle(fontSize: 11)),
        onPressed: onTap,
      );

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required Color color,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  void _showNextClarification(AudioClarificationQuestion q) {
    showDialog(
      context: context,
      barrierDismissible: false,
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

class _HookCard extends StatelessWidget {
  const _HookCard({
    required this.badge,
    required this.accent,
    required this.hook,
    required this.onEdit,
  });

  final String badge;
  final Color accent;
  final HookSpec hook;
  final ValueChanged<HookSpec> onEdit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, color: accent, size: 16),
              const SizedBox(width: 5),
              Text(
                badge,
                style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              Text(
                '${(hook.startMs / 1000).toStringAsFixed(1)}s–${(hook.endMs / 1000).toStringAsFixed(1)}s',
                style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            hook.teluguHeadline,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              fontFamilyFallback: [AppConstants.teluguFontFamily],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            hook.romanTeluguHeadline,
            style: TextStyle(color: accent, fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            hook.rationale,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.edit_rounded, size: 15),
              label: const Text('Edit Hook'),
              onPressed: () async {
                final teCtrl = TextEditingController(text: hook.teluguHeadline);
                final roCtrl = TextEditingController(text: hook.romanTeluguHeadline);
                await showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: AppColors.surfaceElevated,
                    title: Text('Edit $badge', style: const TextStyle(fontSize: 14)),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextField(controller: teCtrl, decoration: const InputDecoration(labelText: 'Telugu / Display Headline')),
                        const SizedBox(height: 10),
                        TextField(controller: roCtrl, decoration: const InputDecoration(labelText: 'Roman Telugu Headline')),
                      ],
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
                      ElevatedButton(
                        onPressed: () {
                          onEdit(
                            hook.copyWith(
                              headline: roCtrl.text.trim(),
                              teluguHeadline: teCtrl.text.trim(),
                              romanTeluguHeadline: roCtrl.text.trim(),
                            ),
                          );
                          Navigator.of(ctx).pop();
                        },
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
