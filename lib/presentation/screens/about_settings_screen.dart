import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../platform/media_platform_bridge.dart';
import '../../state/editor_providers.dart';
import '../components/studio_components.dart';
import 'models_settings_screen.dart';

/// Restrained, technical Settings & About screen for Steeve Flashedits.
/// Zero gradient banners, zero model download links, links cleanly to AI Engine & Capabilities.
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
    final bridge = ref.watch(mediaPlatformBridgeProvider);
    final caps = PlatformCapabilitySnapshot.fromBridge(bridge);

    return Scaffold(
      appBar: const AppTopBar(title: 'Settings & About'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Clean wordmark & attribution header (zero gradients or glows)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  AppConstants.appName,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                const Text(
                  AppConstants.developerAttribution,
                  style: TextStyle(fontSize: 12.5, color: AppColors.amber, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(
                  'Version ${AppConstants.appVersion} • Offline-first • English UI default • No forced watermarks',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // AI Engine link (replaces consumer download screen)
          const Text('AI ENGINE', style: AppTypography.sectionHeader),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: AppColors.border),
            ),
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.memory_rounded, size: 19, color: AppColors.emerald),
              title: const Text(
                'AI Engine & Capabilities',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Readiness, supported languages, and offline status',
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              ),
              trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ModelsSettingsScreen()),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Memory profile (using RadioGroup to avoid deprecation notices!)
          const Text('DEVICE MEMORY & RENDER PROFILE', style: AppTypography.sectionHeader),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: AppColors.border),
            ),
            child: RadioGroup<RenderMemoryProfile>(
              groupValue: ramProfile,
              onChanged: (v) {
                if (v != null) ref.read(ramProfileProvider.notifier).setProfile(v);
              },
              child: Column(
                children: RenderMemoryProfile.values
                    .map(
                      (profile) => RadioListTile<RenderMemoryProfile>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: profile,
                        activeColor: AppColors.amber,
                        title: Text(
                          profile.label,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          profile.description,
                          style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Storage & cleanup
          const Text('STORAGE & PRIVACY', style: AppTypography.sectionHeader),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StudioStatusRow(
                  label: 'Offline Asset Storage',
                  value: _modelsBytes == null ? '—' : Timecode.formatBytes(_modelsBytes!),
                ),
                const Divider(height: 1),
                StudioStatusRow(
                  label: 'Cloud Uploads',
                  value: 'Disabled (Local Only)',
                  statusColor: AppColors.emerald,
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.cleaning_services_outlined, size: 15),
                        label: const Text('Clean Temp Cache'),
                        onPressed: () async {
                          final freed = await ref
                              .read(ffmpegServiceProvider)
                              .cleanupTempCache(olderThan: Duration.zero);
                          if (mounted) {
                            setState(() => _cacheMessage = 'Reclaimed ${Timecode.formatBytes(freed)}.');
                          }
                        },
                      ),
                      if (_cacheMessage != null) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _cacheMessage!,
                            style: const TextStyle(fontSize: 11.5, color: AppColors.emerald),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Platform compatibility
          const Text('PLATFORM ARCHITECTURE', style: AppTypography.sectionHeader),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StudioStatusRow(label: 'Operating System', value: caps.platformName),
                const Divider(height: 1),
                StudioStatusRow(label: 'Video Encoder', value: caps.hwEncoder),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    bridge.iosMigrationNotes,
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
