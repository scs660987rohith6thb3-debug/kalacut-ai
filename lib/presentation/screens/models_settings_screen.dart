import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../data/services/model_and_asset_service.dart';
import '../../domain/services/multilingual_registry.dart';
import '../../state/editor_providers.dart';

/// Consumer-facing AI Engine & Capabilities status screen.
/// Shows honest Ready / Unavailable readiness with ZERO download buttons,
/// ZERO Hugging Face URLs, ZERO raw model filenames, and ZERO networking errors.
class ModelsSettingsScreen extends ConsumerWidget {
  const ModelsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final capsAsync = ref.watch(engineCapabilitiesProvider);
    final ramProfile = ref.watch(ramProfileProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Engine & Capabilities'),
      ),
      body: capsAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.amber),
        ),
        error: (_, _) => const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Unable to inspect on-device AI engine status. Restart the app and try again.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          ),
        ),
        data: (caps) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Concise Engine Readiness Summary
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Icon(
                    caps.aiEngineReady
                        ? Icons.check_circle_outline_rounded
                        : Icons.error_outline_rounded,
                    color: caps.aiEngineReady ? AppColors.emerald : AppColors.rose,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          caps.aiEngineReady
                              ? 'On-device AI engine is ready'
                              : 'Core engine assets unavailable',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Offline-first • Zero external downloads required',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            const _SectionLabel('CORE CAPABILITIES'),
            const SizedBox(height: 6),
            _StatusTable(
              rows: [
                ('AI Engine', caps.aiEngineReady),
                ('Offline Transcription', caps.offlineTranscriptionReady),
                ('Video Analysis', caps.videoAnalysisReady),
                ('Speech Recognition', caps.speechRecognitionReady),
                ('Scene Detection', caps.sceneDetectionReady),
                ('Smart Reframing', caps.smartReframingReady),
              ],
            ),
            const SizedBox(height: 20),

            const _SectionLabel('PROCESSING PROFILE'),
            const SizedBox(height: 6),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  _MetaRow('Active Tier', caps.activeTierLabel),
                  const Divider(height: 1),
                  _MetaRow('Device Profile', ramProfile.label),
                  const Divider(height: 1),
                  _MetaRow('Offline Asset Storage', Timecode.formatBytes(caps.storageUsedBytes)),
                  const Divider(height: 1),
                  _MetaRow(
                    'Supported Languages',
                    '${caps.supportedLanguageCount} listed + auto-detect',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            const _SectionLabel('AVAILABLE LANGUAGES'),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                MultilingualRegistry.languages
                    .map((l) => l.englishName)
                    .join('  •  '),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Subtle Developer Diagnostics entry (technical filenames & hashes stay isolated here)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.terminal_rounded, size: 15, color: AppColors.textMuted),
                label: const Text(
                  'Developer Diagnostics',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => DeveloperDiagnosticsScreen(snapshot: caps),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// Separate developer-only diagnostics view isolating model filenames, hashes, and RAM tuning.
class DeveloperDiagnosticsScreen extends StatelessWidget {
  const DeveloperDiagnosticsScreen({super.key, required this.snapshot});

  final EngineCapabilitySnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Developer Diagnostics')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0A0C0F),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Provisioned Runtime Assets',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                for (final line in snapshot.diagnostics)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      line,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'App Version: ${AppConstants.appVersion} • Schema v${AppConstants.dbVersion}',
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.7,
        color: AppColors.textMuted,
      ),
    );
  }
}

class _StatusTable extends StatelessWidget {
  const _StatusTable({required this.rows});
  final List<(String, bool)> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      rows[i].$1,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: rows[i].$2 ? AppColors.emerald : AppColors.rose,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    rows[i].$2 ? 'Ready' : 'Unavailable',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: rows[i].$2 ? AppColors.emerald : AppColors.rose,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
