import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../domain/models/editor_enums_and_specs.dart';
import '../../state/project_workflow_provider.dart';
import '../widgets/audio_clarification_dialog.dart';

/// Required Approval Gate: `Your Editing Plan Is Ready`.
/// Major editing operations do NOT start until the user taps `Approve & Start Editing`.
class EditingPlanScreen extends ConsumerStatefulWidget {
  const EditingPlanScreen({
    super.key,
    required this.onApproved,
    required this.onEditInstructions,
    required this.onReanalyze,
  });

  final ValueChanged<String> onApproved;
  final VoidCallback onEditInstructions;
  final VoidCallback onReanalyze;

  @override
  ConsumerState<EditingPlanScreen> createState() => _EditingPlanScreenState();
}

class _EditingPlanScreenState extends ConsumerState<EditingPlanScreen> {
  bool _saving = false;

  Future<void> _handleApprove() async {
    final wf = ref.read(projectWorkflowProvider);
    if (wf.clarificationQuestions.isNotEmpty) {
      await _promptClarification(wf.clarificationQuestions.first);
      return;
    }

    setState(() => _saving = true);
    try {
      final projectId = await ref
          .read(projectWorkflowProvider.notifier)
          .approvePlanAndCreateProject();
      if (!mounted) return;
      if (projectId != null) {
        widget.onApproved(projectId);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not create project timeline. Please try reanalyzing.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _promptClarification(AudioClarificationQuestion q) async {
    await showDialog<void>(
      context: context,
      builder: (_) => AudioClarificationDialog(
        question: q,
        onChoose: (mode) {
          ref.read(projectWorkflowProvider.notifier).resolveClarification(
                q.mediaAssetId,
                mode,
              );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wf = ref.watch(projectWorkflowProvider);
    final summary = wf.planSummary;

    if (summary == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No editing plan generated yet.',
                style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: widget.onReanalyze,
              child: const Text('Run Analysis'),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Your Editing Plan Is Ready',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Review the proposed edit before Steeve Flashedits builds your editable 7-track timeline.',
                style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),

              // Ambiguous audio clarification banner
              if (wf.clarificationQuestions.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.amberSoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.amber),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.shield_outlined, color: AppColors.amber, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${wf.clarificationQuestions.length} audio clarification needed before editing',
                              style: const TextStyle(
                                color: AppColors.amber,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ElevatedButton(
                        onPressed: () => _promptClarification(wf.clarificationQuestions.first),
                        child: const Text('Review Audio Choice'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Quick metrics row
              Row(
                children: [
                  _MetricTile(
                    label: 'Est. Duration',
                    value: Timecode.formatShort(summary.estimatedDurationMs),
                  ),
                  const SizedBox(width: 8),
                  _MetricTile(
                    label: 'Aspect Ratio',
                    value: summary.aspectRatioId,
                  ),
                  const SizedBox(width: 8),
                  _MetricTile(
                    label: 'Scenes / Cuts',
                    value: '${summary.sceneCount} / ${summary.proposedCutCount}',
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Selected clips in preserved playback order
              _PlanSection(
                title: 'Selected Clips & Playback Order',
                icon: Icons.format_list_numbered_rounded,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final label in summary.clipLabelsInOrder)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          label,
                          style: const TextStyle(fontSize: 12.5, color: AppColors.textPrimary),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Core plan details
              _PlanSection(
                title: 'Editing Strategy',
                icon: Icons.movie_edit,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _KeyValueRow('Concept', summary.conceptSummary),
                    _KeyValueRow('Pacing', summary.pacingStyle.replaceAll('_', ' ')),
                    _KeyValueRow('Transitions', summary.transitionSummary),
                    _KeyValueRow('Color Grade', summary.colorGradeSummary),
                    _KeyValueRow('Captions', summary.captionSummary),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Audio preservation & treatment
              _PlanSection(
                title: 'Dialogue Preservation & Audio',
                icon: Icons.shield_rounded,
                accent: AppColors.emerald,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _KeyValueRow('Dialogue Policy', summary.audioTreatmentSummary),
                    _KeyValueRow('Music & SFX', summary.musicAndSfxSummary),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Two-Hook Engine summary
              if (summary.hook1Title.isNotEmpty || summary.hook2Title.isNotEmpty)
                _PlanSection(
                  title: 'Two-Hook Engine Suggestions',
                  icon: Icons.bolt_rounded,
                  accent: AppColors.amber,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (summary.hook1Title.isNotEmpty)
                        _KeyValueRow('Hook 1 (Scroll Stopper)', summary.hook1Title),
                      if (summary.hook2Title.isNotEmpty)
                        _KeyValueRow('Hook 2 (Curiosity Bridge)', summary.hook2Title),
                    ],
                  ),
                ),

              if (summary.rationaleNotes.isNotEmpty) ...[
                const SizedBox(height: 10),
                _PlanSection(
                  title: 'AI Director Notes',
                  icon: Icons.notes_rounded,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final n in summary.rationaleNotes)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '• $n',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                              height: 1.35,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        // Exact 3 required actions
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _saving ? null : _handleApprove,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF140D02),
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 19),
                    label: Text(_saving ? 'Building Timeline…' : 'Approve & Start Editing'),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving ? null : widget.onEditInstructions,
                        child: const Text('Edit Instructions'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving ? null : widget.onReanalyze,
                        child: const Text('Reanalyze'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
            const SizedBox(height: 3),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanSection extends StatelessWidget {
  const _PlanSection({
    required this.title,
    required this.icon,
    required this.child,
    this.accent = AppColors.textSecondary,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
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
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 7),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _KeyValueRow extends StatelessWidget {
  const _KeyValueRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: const TextStyle(fontSize: 12, color: AppColors.textPrimary, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}
