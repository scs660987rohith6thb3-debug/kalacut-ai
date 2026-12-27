import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/workflow_models.dart';
import '../../state/project_workflow_provider.dart';

/// Honest 8-stage AI Director analysis progress view.
/// Shows real measurable progress only (no fake percentages or fabricated timers).
class AiAnalysisScreen extends ConsumerWidget {
  const AiAnalysisScreen({
    super.key,
    required this.onComplete,
    required this.onEditInstructions,
  });

  final VoidCallback onComplete;
  final VoidCallback onEditInstructions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wf = ref.watch(projectWorkflowProvider);
    final ctrl = ref.read(projectWorkflowProvider.notifier);
    final progress = wf.analysisProgress;
    final measurable = progress.measurableProgress;

    // Automatically surface the approval gate as soon as real analysis finishes.
    if (progress.isComplete && wf.planSummary != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => onComplete());
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Analyzing Your Media',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            progress.isRunning
                ? (progress.activeClipLabel.isNotEmpty
                    ? 'Processing clip: ${progress.activeClipLabel}'
                    : (progress.currentStage?.label ?? 'Running offline analysis…'))
                : (progress.isCancelled
                    ? 'Analysis stopped safely.'
                    : (progress.errorMessage != null
                        ? 'Analysis paused due to an error.'
                        : (progress.isComplete
                            ? 'Analysis complete. Preparing your editing plan…'
                            : 'Ready to analyze ${wf.clips.length} selected clip(s).'))),
            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),

          // Honest progress bar: indeterminate when not measurable, never fabricated
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress.isRunning
                  ? measurable
                  : (progress.isComplete ? 1.0 : 0.0),
              backgroundColor: AppColors.surfaceHigh,
              color: progress.errorMessage != null && !progress.isCancelled
                  ? AppColors.rose
                  : AppColors.amber,
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                '${progress.completedStages.length} of ${AnalysisStage.values.length} stages completed',
                style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
              const Spacer(),
              if (progress.totalClips > 0)
                Text(
                  '${progress.completedClips}/${progress.totalClips} clip(s)',
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
            ],
          ),

          if (progress.errorMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: (progress.isCancelled ? AppColors.amber : AppColors.rose)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: (progress.isCancelled ? AppColors.amber : AppColors.rose)
                      .withValues(alpha: 0.55),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    progress.errorMessage!,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: progress.isCancelled ? AppColors.amber : AppColors.rose,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      ElevatedButton.icon(
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Retry Analysis'),
                        onPressed: () => ctrl.runAnalysis(),
                      ),
                      OutlinedButton(
                        onPressed: onEditInstructions,
                        child: const Text('Edit Instructions'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Exact 8-stage honest processing checklist
          Expanded(
            child: ListView(
              children: [
                for (final stage in AnalysisStage.values)
                  _StageRow(
                    stage: stage,
                    isCompleted: progress.completedStages.contains(stage),
                    isActive: progress.isRunning && progress.currentStage == stage,
                  ),
                if (progress.stageNotes.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Analysis Log',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final note in progress.stageNotes)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• $note',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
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

          const SizedBox(height: 12),
          if (progress.isRunning)
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.close_rounded, size: 17, color: AppColors.rose),
                label: const Text('Cancel Analysis', style: TextStyle(color: AppColors.rose)),
                onPressed: ctrl.cancelAnalysis,
              ),
            )
          else if (!progress.isComplete && progress.errorMessage == null)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.play_arrow_rounded, size: 19),
                label: const Text('Start Analysis'),
                onPressed: () => ctrl.runAnalysis(),
              ),
            ),
        ],
      ),
    );
  }
}

class _StageRow extends StatelessWidget {
  const _StageRow({
    required this.stage,
    required this.isCompleted,
    required this.isActive,
  });

  final AnalysisStage stage;
  final bool isCompleted;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final color = isCompleted
        ? AppColors.emerald
        : (isActive ? AppColors.amber : AppColors.textMuted);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isActive ? AppColors.amberSoft : AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: isActive
              ? AppColors.amber.withValues(alpha: 0.7)
              : (isCompleted ? AppColors.emerald.withValues(alpha: 0.45) : AppColors.border),
        ),
      ),
      child: Row(
        children: [
          if (isActive)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.amber,
              ),
            )
          else
            Icon(
              isCompleted ? Icons.check_circle_rounded : Icons.circle_outlined,
              size: 18,
              color: color,
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '${stage.stepIndex + 1}. ${stage.label}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: isActive || isCompleted ? FontWeight.w600 : FontWeight.w500,
                color: isActive || isCompleted
                    ? AppColors.textPrimary
                    : AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
