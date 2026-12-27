import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../domain/models/analysis_and_director_models.dart';
import '../../state/editor_providers.dart';

class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key});

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  bool _hwAccel = true;
  bool _exporting = false;
  double _progress = 0.0;
  String _status = 'Ready to export';
  final List<String> _logs = [];
  ExportJobRecord? _completedJob;

  @override
  Widget build(BuildContext context) {
    final editor = ref.watch(activeEditorProvider);
    final ctrl = ref.read(activeEditorProvider.notifier);
    final ramProfile = ref.watch(ramProfileProvider);
    final project = editor.project;

    if (project == null) {
      return Scaffold(appBar: AppBar(title: const Text('Export')));
    }

    final size = project.aspectRatio.dimensionsForTier(project.resolution);
    final auditText = ref
        .read(audioPolicyGuardProvider)
        .summarizeExportAudioAudit(
          assets: editor.assets,
          policies: editor.audioPolicies,
        );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Export Studio • Steeve Flashedits'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Output Spec Summary
          Container(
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
                    const Text(
                      'Output Format',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.cyan.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        ramProfile.label.split(' ').take(2).join(' '),
                        style: const TextStyle(color: AppColors.cyan, fontSize: 10, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ExportResolution.values.map((res) {
                    return ChoiceChip(
                      label: Text(res.label),
                      selected: project.resolution == res,
                      onSelected: _exporting
                          ? null
                          : (_) => ctrl.updateProjectSettings(resolution: res),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: VideoAspectRatio.values.map((ratio) {
                    return ChoiceChip(
                      label: Text(ratio.id),
                      selected: project.aspectRatio == ratio,
                      onSelected: _exporting
                          ? null
                          : (_) => ctrl.updateProjectSettings(aspectRatio: ratio),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: [24, 30, 60].map((fps) {
                    return ChoiceChip(
                      label: Text('$fps fps'),
                      selected: project.fps == fps,
                      onSelected: _exporting
                          ? null
                          : (_) => ctrl.updateProjectSettings(fps: fps),
                    );
                  }).toList(),
                ),
                const Divider(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${size.width.round()} × ${size.height.round()} • H.264 / AAC',
                      style: const TextStyle(color: AppColors.amber, fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      Timecode.formatMs(editor.totalDurationMs),
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Hardware Acceleration (MediaCodec / VideoToolbox)', style: TextStyle(fontSize: 12.5)),
                  subtitle: Text(
                    'Falls back automatically to libx264 (${ramProfile.x264Preset}) if unsupported.',
                    style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  ),
                  value: _hwAccel,
                  onChanged: _exporting ? null : (v) => setState(() => _hwAccel = v),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Export Branding (No Watermark by Default)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<ExportBrandingOption>(
                  initialValue: project.exportBranding,
                  isExpanded: true,
                  dropdownColor: AppColors.surfaceElevated,
                  items: ExportBrandingOption.values
                      .map(
                        (opt) => DropdownMenuItem(
                          value: opt,
                          child: Text(opt.label, style: const TextStyle(fontSize: 12.5)),
                        ),
                      )
                      .toList(),
                  onChanged: _exporting
                      ? null
                      : (v) {
                          if (v != null) ctrl.updateProjectSettings(exportBranding: v);
                        },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Audio Preservation Audit Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.emerald.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.emerald.withValues(alpha: 0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.verified_user_rounded, color: AppColors.emerald, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'Audio Preservation Audit',
                      style: TextStyle(
                        color: AppColors.emerald,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  auditText,
                  style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Live Async Export Progress Bar & Cancel Control
          if (_exporting || _progress > 0) ...[
            LinearProgressIndicator(
              value: _exporting ? (_progress > 0 ? _progress : null) : _progress,
              backgroundColor: AppColors.surfaceHigh,
              color: AppColors.amber,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$_status (${(_progress * 100).round()}%)',
                    style: const TextStyle(color: AppColors.amber, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                if (_exporting)
                  TextButton.icon(
                    icon: const Icon(Icons.cancel_rounded, color: AppColors.rose, size: 16),
                    label: const Text('Cancel', style: TextStyle(color: AppColors.rose)),
                    onPressed: () async {
                      await ctrl.cancelActiveExport();
                      if (mounted) setState(() => _status = 'Cancelling…');
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],

          ElevatedButton.icon(
            icon: Icon(_exporting ? Icons.hourglass_top_rounded : Icons.movie_creation_rounded),
            label: Text(_exporting ? 'Rendering with FFmpeg…' : 'Export ${project.resolution.label} MP4'),
            onPressed: (_exporting || editor.videoClips.isEmpty) ? null : _startExport,
          ),

          if (_completedJob != null && _completedJob!.status == 'succeeded') ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.emerald),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Export Ready (${Timecode.formatBytes(_completedJob!.fileSizeBytes)})',
                    style: const TextStyle(
                      color: AppColors.emerald,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _completedJob!.outputPath,
                    style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.save_alt_rounded, size: 16),
                          label: const Text('Save to Gallery'),
                          onPressed: () async {
                            await Gal.putVideo(_completedJob!.outputPath);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Saved MP4 to device gallery!')),
                              );
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.share_rounded, size: 16),
                          label: const Text('Share'),
                          onPressed: () => SharePlus.instance.share(
                            ShareParams(files: [XFile(_completedJob!.outputPath)]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          if (_logs.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text('FFmpeg Engine Log', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Container(
              height: 140,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF07090D),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: ListView(
                children: _logs
                    .reversed
                    .take(40)
                    .map(
                      (l) => Text(
                        l,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
          const SizedBox(height: 18),
          const Center(
            child: Text(
              '${AppConstants.appName} • ${AppConstants.developerAttribution}',
              style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _startExport() async {
    setState(() {
      _exporting = true;
      _progress = 0.0;
      _status = 'Preparing FFmpeg filtergraph…';
      _logs.clear();
      _completedJob = null;
    });

    final job = await ref.read(activeEditorProvider.notifier).exportVideo(
          useHardwareAcceleration: _hwAccel,
          onProgress: (p, status) {
            if (!mounted) return;
            setState(() {
              _progress = p;
              _status = status;
            });
          },
          onLog: (line) {
            if (!mounted) return;
            setState(() => _logs.add(line));
          },
        );

    if (!mounted) return;
    setState(() {
      _exporting = false;
      _completedJob = job;
      if (job == null) {
        _status = 'Paused for audio preservation confirmation';
      } else if (job.status == 'succeeded') {
        _progress = 1.0;
        _status = 'Export complete';
      } else if (job.status == 'cancelled') {
        _progress = 0.0;
        _status = 'Export cancelled';
      } else {
        _status = job.errorMessage ?? 'Export failed';
      }
    });
  }
}
