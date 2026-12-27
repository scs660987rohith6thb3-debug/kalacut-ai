import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../platform/media_platform_bridge.dart';
import '../../state/editor_providers.dart';
import 'models_settings_screen.dart';

class AboutSettingsScreen extends ConsumerStatefulWidget {
  const AboutSettingsScreen({super.key});

  @override
  ConsumerState<AboutSettingsScreen> createState() => _AboutSettingsScreenState();
}

class _AboutSettingsScreenState extends ConsumerState<AboutSettingsScreen> {
  String? _cacheMessage;
  int? _modelsBytes;

  @override
  void initState() {
    super.initState();
    _loadStorage();
  }

  Future<void> _loadStorage() async {
    final bytes = await ref.read(modelAndAssetServiceProvider).totalModelsStorageBytes();
    if (mounted) setState(() => _modelsBytes = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final ramProfile = ref.watch(ramProfileProvider);
    final access = ref.watch(featureAccessProvider);
    final bridge = ref.watch(mediaPlatformBridgeProvider);
    final caps = PlatformCapabilitySnapshot.fromBridge(bridge);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings & About'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Official Brand & Developer Attribution Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF212438), Color(0xFF131722)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.amber.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppColors.amber, Color(0xFFFF6B00)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.flash_on_rounded, color: Colors.black, size: 26),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            AppConstants.appName,
                            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            AppConstants.developerAttribution,
                            style: TextStyle(
                              color: AppColors.amber,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Version ${AppConstants.appVersion} • ${access.tierLabel}',
                            style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Global offline-first AI Video Editor. Default UI is English, independent of spoken dialogue, Romanization, and subtitle translation languages. Exports carry NO watermark unless you explicitly opt in.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Memory Profile Selector (4GB / 6GB / 8GB+)
          _card(
            title: 'Device Memory & Render Profile',
            icon: Icons.speed_rounded,
            color: AppColors.amber,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Tune FFmpeg encoding preset & Whisper.cpp threads to match your phone RAM.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 8),
                ...RenderMemoryProfile.values.map(
                  (profile) => RadioListTile<RenderMemoryProfile>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: profile,
                    groupValue: ramProfile,
                    activeColor: AppColors.amber,
                    title: Text(profile.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(profile.description, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                    onChanged: (v) {
                      if (v != null) ref.read(ramProfileProvider.notifier).setProfile(v);
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Storage & Offline Privacy
          _card(
            title: 'Storage, Cleanup & Privacy',
            icon: Icons.storage_rounded,
            color: AppColors.emerald,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Installed AI models disk usage: ${_modelsBytes == null ? "Calculating…" : Timecode.formatBytes(_modelsBytes!)}',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                const Text(
                  '100% private local processing. Zero unauthorized cloud uploads, zero exposed API keys, and zero mandatory login.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.memory_rounded, size: 16),
                        label: const Text('Manage AI Models'),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const ModelsSettingsScreen()),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.cleaning_services_rounded, size: 16),
                        label: const Text('Clean Cache'),
                        onPressed: () async {
                          final freed = await ref
                              .read(ffmpegServiceProvider)
                              .cleanupTempCache(olderThan: Duration.zero);
                          if (mounted) {
                            setState(() => _cacheMessage = 'Reclaimed ${Timecode.formatBytes(freed)} of temp files.');
                          }
                        },
                      ),
                    ),
                  ],
                ),
                if (_cacheMessage != null) ...[
                  const SizedBox(height: 6),
                  Text(_cacheMessage!, style: const TextStyle(color: AppColors.emerald, fontSize: 11.5)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Cross-Platform Diagnostics & Future iOS Readiness
          _card(
            title: 'Platform Capabilities & iOS Architecture',
            icon: Icons.devices_rounded,
            color: AppColors.cyan,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Current OS: ${caps.platformName} • HW Encoder: ${caps.hwEncoder}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _capChip('Face Tracking', caps.faceTrackingSupported),
                    _capChip('Whisper.cpp', caps.whisperSupported),
                    _capChip('Silero VAD ONNX', caps.sileroSupported),
                    _capChip('Gallery Export', caps.gallerySaveSupported),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  bridge.iosMigrationNotes,
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Center(
            child: Text(
              '${AppConstants.appName} • ${AppConstants.developerAttribution}',
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _card({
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
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700))),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _capChip(String label, bool ok) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: (ok ? AppColors.emerald : AppColors.textMuted).withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          '$label: ${ok ? "Ready" : "Platform N/A"}',
          style: TextStyle(
            fontSize: 10,
            color: ok ? AppColors.emerald : AppColors.textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}
