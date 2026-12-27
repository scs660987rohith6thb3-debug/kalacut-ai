import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/editor_enums_and_specs.dart';

/// Mandatory confirmation modal shown whenever AudioPolicyGuard detects an
/// ambiguous or potentially destructive audio instruction before modifying any dialogue.
class AudioClarificationDialog extends StatelessWidget {
  const AudioClarificationDialog({
    super.key,
    required this.question,
    required this.onChoose,
  });

  final AudioClarificationQuestion question;
  final ValueChanged<AudioActionMode> onChoose;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.amber, width: 1.2),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.amber.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.shield_rounded, color: AppColors.amber, size: 22),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Audio Preservation Check',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  question.videoLabel,
                  style: const TextStyle(
                    color: AppColors.cyan,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  question.reason,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            question.question,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          ...question.suggestedOptions.map(
            (mode) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    side: BorderSide(
                      color: mode.preservesDialogue
                          ? AppColors.emerald.withValues(alpha: 0.7)
                          : AppColors.rose.withValues(alpha: 0.7),
                    ),
                    backgroundColor: mode.preservesDialogue
                        ? AppColors.emerald.withValues(alpha: 0.08)
                        : AppColors.rose.withValues(alpha: 0.08),
                  ),
                  icon: Icon(
                    mode.preservesDialogue
                        ? Icons.lock_rounded
                        : Icons.warning_amber_rounded,
                    size: 16,
                    color: mode.preservesDialogue
                        ? AppColors.emerald
                        : AppColors.rose,
                  ),
                  label: Text(
                    mode.label,
                    style: TextStyle(
                      color: mode.preservesDialogue
                          ? AppColors.textPrimary
                          : AppColors.rose,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                  ),
                  onPressed: () {
                    Navigator.of(context).pop();
                    onChoose(mode);
                  },
                ),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
            onChoose(AudioActionMode.preserveOriginal);
          },
          child: const Text(
            'Keep Original Safe',
            style: TextStyle(color: AppColors.emerald, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
