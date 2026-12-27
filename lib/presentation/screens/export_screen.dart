import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../domain/models/analysis_and_director_models.dart';
import '../../state/editor_providers.dart';

/// Quality presets used for bitrate calculation and honest output size estimation.
enum ExportBitratePreset {
  standard('Standard', 0.75),
  high('High', 1.0),
  master('Master', 1.5);

  const ExportBitratePreset(this.label, this.multiplier);
  final String label;
  final double multiplier;
}

/// Pure helper computing estimated MP4 output size in bytes from bitrate + audio (192 kbps).
int estimateExportBytes({
  required double videoBitrateMbps,
  required int durationMs,
  double audioBitrateMbps = 0.192,
}) {
  if (durationMs <= 0) return 0;
  final seconds = durationMs / 1000.0;
  final totalMegabits = (videoBitrateMbps + audioBitrateMbps) * seconds;
  return (totalMegabits * 1000000 / 8).round();
}

/// Parses default resolution bitrate strings like `'14M'` -> `14.0`.
double parseBitrateMbps(String raw) {
  final cleaned = raw.trim().toUpperCase().replaceAll('M', '');
  return double.tryParse(cleaned) ?? 12.0;
}

class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key});

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  bool _hwAccel = true;
  bool _exporting = false;
  double _progress = 0.0;
  double? _customBitrateMbps;
  ExportBitratePreset _preset = ExportBitratePreset.high;
  String _status = 'Ready to export';
  final List<String> _logs = [];
  ExportJobRecord? _completedJob;

  double _effectiveBitrateMbps(ExportResolution resolution) {
    if (_customBitrateMbps != null) return _customBitrateMbps!;
    final base = parseBitrateMbps(resolution.defaultBitrate);
    return (base * _preset.multiplier).clamp(2.0, 60.0);
  }

  @override
  Widget build(BuildContext context) {
    final editor = ref.watch(activeEditorProvider);
    final ctrl = ref.read(activeEditorProvider.notifier);
    final ramProfile = ref.watch(ramProfileProvider);
    final bridge = ref.watch(mediaPlatformBridgeProvider);
    final project = editor.project;

    if (project == null) {
      return Scaffold(appBar: AppBar(title: const Text('Export')));
    }

    final size = project.aspectRatio.dimensionsForTier(project.resolution);
    final bitrateMbps = _effectiveBitrateMbps(project.resolution);
    final estBytes = estimateExportBytes(
      videoBitrateMbps: bitrateMbps,
      durationMs: editor.totalDurationMs,
    );
    final auditText = ref
        .read(audioPolicyGuardProvider)
        .summarizeExportAudioAudit(
          assets: editor.assets,
          policies: editor.audioPolicies,
        );
    final prefers4kWarning = project.resolution == ExportResolution.uhd4k &&
        ramProfile.recommendedMaxResolution != ExportResolution.uhd4k;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Export • Steeve Flashedits'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Output Spec Summary
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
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
                    Text(
                      ramProfile.label.split(' ').take(2).join(' '),
                      style: const TextStyle(
                        color: AppColors.cyan,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('Resolution', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ExportResolution.values.map((res) {
                    return ChoiceChip(
                      label: Text(res.label),
                      selected: project.resolution == res,
                      onSelected: _exporting
                          ? null
                          : (_) {
                              setState(() => _customBitrateMbps = null);
                              ctrl.updateProjectSettings(resolution: res);
                            },
                    );
                  }).toList(),
                ),
                if (prefers4kWarning) ...[
                  const SizedBox(height: 6),
                  const Text(
                    'Note: 4K export depends on device encoder memory & chipset support. 1080p is recommended for this RAM profile.',
                    style: TextStyle(fontSize: 11, color: AppColors.amber),
                  ),
                ],
                const SizedBox(height: 10),
                const Text('Aspect Ratio', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                const SizedBox(height: 6),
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
                const Text('Frame Rate', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                const SizedBox(height: 6),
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
                const Divider(height: 22),

                // Bitrate presets + slider
                Row(
                  children: [
                    const Text(
                      'Video Bitrate',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    Text(
                      '${bitrateMbps.toStringAsFixed(1)} Mbps',
                      style: const TextStyle(
                        color: AppColors.amber,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: ExportBitratePreset.values.map((preset) {
                    final selected = _customBitrateMbps == null && _preset == preset;
                    return ChoiceChip(
                      label: Text(preset.label),
                      selected: selected,
                      onSelected: _exporting
                          ? null
                          : (_) => setState(() {
                                _preset = preset;
                                _customBitrateMbps = null;
                              }),
                    );
                  }).toList(),
                ),
                Slider(
                  value: bitrateMbps.clamp(2.0, 60.0),
                  min: 2.0,
                  max: 60.0,
                  divisions: 58,
                  onChanged: _exporting
                      ? null
                      : (v) => setState(() => _customBitrateMbps = v),
                ),

                // Summary readout including estimated file size
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${size.width.round()} × ${size.height.round()} • H.264 / AAC • ${project.fps}fps',
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Duration: ${Timecode.formatMs(editor.totalDurationMs)}',
                              style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text(
                            'Est. Size',
                            style: TextStyle(color: AppColors.textMuted, fontSize: 10.5),
                          ),
                          Text(
                            estBytes > 0 ? '~${Timecode.formatBytes(estBytes)}' : '—',
                            style: const TextStyle(
                              color: AppColors.amber,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Hardware Acceleration (${bridge.preferredHardwareH264Encoder ?? "Unavailable on host"})',
                    style: const TextStyle(fontSize: 12),
                  ),
                  subtitle: Text(
                    'Automatically falls back to software libx264 (${ramProfile.x264Preset}) if unsupported.',
                    style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  ),
                  value: _hwAccel,
                  onChanged: _exporting ? null : (v) => setState(() => _hwAccel = v),
                ),
                const SizedBox(height: 6),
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
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.emerald.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.verified_user_rounded, color: AppColors.emerald, size: 17),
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
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: _exporting ? (_progress > 0 ? _progress : null) : _progress,
                backgroundColor: AppColors.surfaceHigh,
                color: AppColors.amber,
                minHeight: 7,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$_status (${(_progress * 100).round()}%)',
                    style: const TextStyle(
                      color: AppColors.amber,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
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
            icon: Icon(_exporting ? Icons.hourglass_top_rounded : Icons.movie_creation_outlined),
            label: Text(
              _exporting
                  ? 'Rendering with FFmpeg…'
                  : 'Export ${project.resolution.label} MP4',
            ),
            onPressed: (_exporting || editor.videoClips.isEmpty) ? null : _startExport,
          ),

          if (_completedJob != null && _completedJob!.status == 'succeeded') ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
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
                                const SnackBar(content: Text('Saved MP4 to device gallery.')),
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
              height: 130,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF07090D),
                borderRadius: BorderRadius.circular(9),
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
    final project = ref.read(activeEditorProvider).project;
    if (project == null) return;
    final bitrateStr = '${_effectiveBitrateMbps(project.resolution).round()}M';

    setState(() {
      _exporting = true;
      _progress = 0.0;
      _status = 'Preparing FFmpeg filtergraph…';
      _logs.clear();
      _completedJob = null;
    });

    final job = await ref.read(activeEditorProvider.notifier).exportVideo(
          useHardwareAcceleration: _hwAccel,
          videoBitrate: bitrateStr,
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
