import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../domain/models/timeline_models.dart';
import '../../domain/services/multilingual_registry.dart';
import '../../state/editor_providers.dart';
import 'about_settings_screen.dart';
import 'editor_screen.dart';
import 'models_settings_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projectsAsync = ref.watch(projectsListProvider);
    final access = ref.watch(featureAccessProvider);
    final bundledAsync = ref.watch(bundledAssetsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.amber, Color(0xFFFF6B00)],
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.flash_on_rounded, color: Colors.black, size: 18),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppConstants.appName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                  ),
                  Text(
                    AppConstants.developerAttribution,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: AppColors.amber,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Offline AI Models',
            icon: const Icon(Icons.memory_rounded, color: AppColors.cyan),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ModelsSettingsScreen()),
              );
            },
          ),
          IconButton(
            tooltip: 'Settings & About',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AboutSettingsScreen()),
              );
            },
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Launch-free & offline readiness hero card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF1F2336), Color(0xFF131722)],
                      ),
                      border: Border.all(color: AppColors.borderStrong),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _badge(access.tierLabel, AppColors.emerald, Icons.verified_rounded),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Global Offline AI Video Studio',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'AI Director • Two-Hook Engine • Silero VAD • Multilingual Whisper.cpp • Universal Romanization • Translation Studio • FFmpeg 1080p/4K • Strict Audio Protection',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('New Project'),
                                onPressed: () => _showCreateProjectDialog(context, ref),
                              ),
                            ),
                            const SizedBox(width: 10),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.download_done_rounded, size: 16),
                              label: Text(
                                bundledAsync.hasValue ? 'AI Ready' : 'Init AI…',
                              ),
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const ModelsSettingsScreen(),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Prebuilt Editing Skills',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _skillChip('Auto Silence Removal', Icons.content_cut_rounded),
                      _skillChip('21+ Global Languages', Icons.public_rounded),
                      _skillChip('Universal Romanization', Icons.translate_rounded),
                      _skillChip('Two-Hook Engine', Icons.bolt_rounded),
                      _skillChip('Audio Preservation Guard', Icons.lock_rounded),
                      _skillChip('Smart 9:16 Reframe', Icons.crop_portrait_rounded),
                      _skillChip('Beat Sync Cuts', Icons.graphic_eq_rounded),
                      _skillChip('3D LUT Color Grade', Icons.color_lens_rounded),
                      _skillChip('1080p/4K Export', Icons.hd_rounded),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Text(
                        'Recent Projects',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      projectsAsync.maybeWhen(
                        data: (list) => Text(
                          '${list.length} saved locally',
                          style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                        ),
                        orElse: () => const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          projectsAsync.when(
            loading: () => const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text('Error loading projects: $e')),
            ),
            data: (projects) {
              if (projects.isEmpty) {
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          const Icon(Icons.video_call_outlined, size: 42, color: AppColors.textMuted),
                          const SizedBox(height: 10),
                          const Text(
                            'No projects yet',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Create a project to import videos, generate multilingual captions, and edit offline.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                          ),
                          const SizedBox(height: 14),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Create First Project'),
                            onPressed: () => _showCreateProjectDialog(context, ref),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }
              return SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                sliver: SliverList.separated(
                  itemCount: projects.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (ctx, i) => _ProjectCard(
                    project: projects[i],
                    onOpen: () async {
                      await ref
                          .read(activeEditorProvider.notifier)
                          .loadProject(projects[i].id);
                      if (ctx.mounted) {
                        Navigator.of(ctx).push(
                          MaterialPageRoute(builder: (_) => const EditorScreen()),
                        );
                      }
                    },
                    onDelete: () => ref
                        .read(projectsListProvider.notifier)
                        .deleteProject(projects[i].id),
                  ),
                ),
              );
            },
          ),
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 22),
              child: Center(
                child: Text(
                  '${AppConstants.appName} v${AppConstants.appVersion} • ${AppConstants.developerAttribution}',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(String text, Color color, IconData icon) {
    return Flexible(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                text,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _skillChip(String label, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppColors.amber),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.textPrimary)),
        ],
      ),
    );
  }

  Future<void> _showCreateProjectDialog(BuildContext context, WidgetRef ref) async {
    final titleCtrl = TextEditingController();
    VideoAspectRatio selectedRatio = VideoAspectRatio.vertical9x16;
    String selectedLang = AppConstants.defaultSpokenLanguage;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          title: const Text('New Video Project', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Project Name',
                    hintText: 'e.g., Travel Reel Edit',
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Aspect Ratio', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: VideoAspectRatio.values.map((r) {
                    return ChoiceChip(
                      label: Text(r.id),
                      selected: selectedRatio == r,
                      onSelected: (_) => setModalState(() => selectedRatio = r),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Spoken Audio Language (independent of English UI)',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: selectedLang,
                  dropdownColor: AppColors.surfaceElevated,
                  isExpanded: true,
                  items: MultilingualRegistry.speechSelectionOptions
                      .map(
                        (lang) => DropdownMenuItem<String>(
                          value: lang.code,
                          child: Text(
                            '${lang.englishName} (${lang.nativeName})',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setModalState(() => selectedLang = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final created = await ref.read(projectsListProvider.notifier).createProject(
                      title: titleCtrl.text,
                      aspectRatio: selectedRatio,
                      preferredLanguage: selectedLang,
                    );
                await ref.read(activeEditorProvider.notifier).loadProject(created.id);
                if (ctx.mounted) {
                  Navigator.of(ctx).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const EditorScreen()),
                  );
                }
              },
              child: const Text('Create & Open'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.project,
    required this.onOpen,
    required this.onDelete,
  });

  final EditorProject project;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final hasThumb = project.thumbnailPath != null &&
        File(project.thumbnailPath!).existsSync();

    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                width: 68,
                height: 68,
                child: hasThumb
                    ? Image.file(File(project.thumbnailPath!), fit: BoxFit.cover)
                    : Container(
                        color: AppColors.surfaceHigh,
                        alignment: Alignment.center,
                        child: const Icon(Icons.movie_outlined, color: AppColors.textMuted),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    project.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      _miniTag(project.aspectRatio.id, AppColors.cyan),
                      const SizedBox(width: 6),
                      _miniTag(project.resolution.shortSide == 1080 ? '1080p' : '${project.resolution.shortSide}p', AppColors.amber),
                      const SizedBox(width: 6),
                      _miniTag(project.preferredLanguage.toUpperCase(), AppColors.violet),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Updated ${Timecode.formatShort(DateTime.now().millisecondsSinceEpoch - project.updatedAtMs)} ago',
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, color: AppColors.textMuted, size: 20),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniTag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w700),
      ),
    );
  }
}
