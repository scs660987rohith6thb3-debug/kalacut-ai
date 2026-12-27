import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../domain/models/analysis_and_director_models.dart';
import '../../domain/services/color_grade_presets.dart';
import '../../state/editor_providers.dart';

class ModelsSettingsScreen extends ConsumerStatefulWidget {
  const ModelsSettingsScreen({super.key});

  @override
  ConsumerState<ModelsSettingsScreen> createState() => _ModelsSettingsScreenState();
}

class _ModelsSettingsScreenState extends ConsumerState<ModelsSettingsScreen> {
  final Map<String, double> _downloadProgress = {};
  int? _storageBytes;

  @override
  void initState() {
    super.initState();
    _refreshStorage();
  }

  Future<void> _refreshStorage() async {
    final bytes =
        await ref.read(modelAndAssetServiceProvider).totalModelsStorageBytes();
    if (mounted) setState(() => _storageBytes = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final modelsAsync = ref.watch(offlineModelsProvider);
    final access = ref.watch(featureAccessProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline AI Models & Skills'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.emerald.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.emerald.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${AppConstants.appName} • ${access.tierLabel}',
                  style: const TextStyle(
                    color: AppColors.emerald,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Silero VAD, scene detection, beat sync, Universal Romanization, 3D LUTs, and 720p/1080p/4K FFmpeg export work completely offline. Downloads support HTTP Range resume and automatic retry.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 6),
                Text(
                  'Model Storage Used: ${_storageBytes == null ? "Calculating…" : Timecode.formatBytes(_storageBytes!)}',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.cyan),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'On-Device AI Models',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          modelsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Text('Error: $e'),
            data: (models) => Column(
              children: models.map(_buildModelCard).toList(),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Bundled Cinematic 3D LUTs (.cube)',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ColorGradePresets.all
                .where((p) => p.spec.lutAssetName != null)
                .map(
                  (p) => Chip(
                    avatar: CircleAvatar(backgroundColor: Color(p.swatchHex), radius: 7),
                    label: Text('${p.name} (${p.spec.lutAssetName})'),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 18),
          const Center(
            child: Text(
              AppConstants.developerAttribution,
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModelCard(OfflineModelInfo model) {
    final dlProgress = _downloadProgress[model.id];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: model.isInstalled
              ? AppColors.emerald.withValues(alpha: 0.45)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                model.isBundled ? Icons.verified_rounded : Icons.memory_rounded,
                color: model.isInstalled ? AppColors.emerald : AppColors.cyan,
                size: 19,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  model.name,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: (model.isInstalled ? AppColors.emerald : AppColors.amber)
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  model.isBundled
                      ? 'BUNDLED'
                      : (model.isInstalled ? 'INSTALLED' : model.sizeLabel),
                  style: TextStyle(
                    color: model.isInstalled ? AppColors.emerald : AppColors.amber,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            model.description,
            style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 6),
          Text(
            'Multilingual Quality: ${model.teluguQuality} • File: ${model.fileName}',
            style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
          ),
          if (!model.isBundled) ...[
            const SizedBox(height: 10),
            if (dlProgress != null) ...[
              LinearProgressIndicator(value: dlProgress, color: AppColors.amber),
              const SizedBox(height: 6),
              Text(
                'Downloading (resumable)… ${(dlProgress * 100).round()}%',
                style: const TextStyle(fontSize: 11, color: AppColors.amber),
              ),
            ] else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.folder_open_rounded, size: 15),
                    label: const Text('Import .bin'),
                    onPressed: () async {
                      final pick = await FilePicker.pickFile();
                      final path = pick?.path;
                      if (path != null) {
                        await ref
                            .read(offlineModelsProvider.notifier)
                            .importLocalModel(model, path);
                        await _refreshStorage();
                      }
                    },
                  ),
                  if (model.isInstalled)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.delete_outline_rounded, size: 15, color: AppColors.rose),
                      label: const Text('Delete', style: TextStyle(color: AppColors.rose)),
                      onPressed: () async {
                        await ref
                            .read(offlineModelsProvider.notifier)
                            .deleteModel(model);
                        await _refreshStorage();
                      },
                    )
                  else if (model.downloadUrl.isNotEmpty)
                    ElevatedButton.icon(
                      icon: const Icon(Icons.download_rounded, size: 15),
                      label: Text('Download (${model.sizeLabel})'),
                      onPressed: () async {
                        setState(() => _downloadProgress[model.id] = 0.01);
                        try {
                          await ref
                              .read(offlineModelsProvider.notifier)
                              .downloadModel(
                                model,
                                (p) {
                                  if (mounted) {
                                    setState(() => _downloadProgress[model.id] = p);
                                  }
                                },
                              );
                          await _refreshStorage();
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Download paused/failed (can resume): $e')),
                            );
                          }
                        } finally {
                          if (mounted) {
                            setState(() => _downloadProgress.remove(model.id));
                          }
                        }
                      },
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
