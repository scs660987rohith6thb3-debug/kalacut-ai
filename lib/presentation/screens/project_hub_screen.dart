import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../domain/models/timeline_models.dart';
import '../../state/editor_providers.dart';
import '../../state/project_workflow_provider.dart';
import '../components/studio_components.dart';
import 'about_settings_screen.dart';
import 'editor_screen.dart';
import 'models_settings_screen.dart';
import 'new_project_screen.dart';

enum _ProjectSort { lastModified, name, duration }

/// Professional Project Library home screen for Steeve Flashedits.
/// Adaptive list/grid layout, restrained charcoal palette, single clear New Project action,
/// tabular metadata, zero promotional dashboard cards.
class ProjectHubScreen extends ConsumerStatefulWidget {
  const ProjectHubScreen({super.key});

  @override
  ConsumerState<ProjectHubScreen> createState() => _ProjectHubScreenState();
}

class _ProjectHubScreenState extends ConsumerState<ProjectHubScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  _ProjectSort _sort = _ProjectSort.lastModified;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _startNewProject() {
    ref.read(projectWorkflowProvider.notifier).reset();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const NewProjectScreen()),
    );
  }

  Future<void> _resumeProject(EditorProject project) async {
    await ref.read(activeEditorProvider.notifier).loadProject(project.id);
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const EditorScreen()),
    );
  }

  Future<void> _showRenameDialog(EditorProject project) async {
    final ctrl = TextEditingController(text: project.title);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Project'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Project name',
            hintText: AppConstants.defaultProjectName,
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (updated == null || updated.isEmpty) return;
    await ref.read(projectsListProvider.notifier).renameProject(project.id, updated);
  }

  Future<void> _confirmDelete(EditorProject project) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Project?'),
        content: Text(
          'Remove "${project.title}" from your local library? Original video files on your device will not be deleted.',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.rose,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(projectsListProvider.notifier).deleteProject(project.id);
    }
  }

  List<EditorProject> _filterAndSort(List<EditorProject> raw) {
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? [...raw]
        : raw.where((p) => p.title.toLowerCase().contains(q)).toList();

    switch (_sort) {
      case _ProjectSort.lastModified:
        filtered.sort((a, b) => b.updatedAtMs.compareTo(a.updatedAtMs));
      case _ProjectSort.name:
        filtered.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      case _ProjectSort.duration:
        filtered.sort((a, b) => b.durationMs.compareTo(a.durationMs));
    }
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final projectsAsync = ref.watch(projectsListProvider);

    return Scaffold(
      appBar: AppTopBar(
        title: AppConstants.appName,
        actions: [
          IconButton(
            tooltip: 'AI Engine & Capabilities',
            icon: const Icon(Icons.memory_rounded, size: 19),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ModelsSettingsScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined, size: 19),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AboutSettingsScreen()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10, left: 2),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                minimumSize: Size.zero,
              ),
              onPressed: _startNewProject,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('New Project', style: TextStyle(fontSize: 12)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 680;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Recent Projects',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const Spacer(),
                        PopupMenuButton<_ProjectSort>(
                          tooltip: 'Sort projects',
                          initialValue: _sort,
                          color: AppColors.surfaceElevated,
                          onSelected: (v) => setState(() => _sort = v),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: _ProjectSort.lastModified,
                              child: Text('Last Modified'),
                            ),
                            PopupMenuItem(
                              value: _ProjectSort.name,
                              child: Text('Name (A–Z)'),
                            ),
                            PopupMenuItem(
                              value: _ProjectSort.duration,
                              child: Text('Duration'),
                            ),
                          ],
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            child: Row(
                              children: [
                                const Icon(Icons.sort_rounded, size: 15, color: AppColors.textSecondary),
                                const SizedBox(width: 4),
                                Text(
                                  switch (_sort) {
                                    _ProjectSort.lastModified => 'Recent',
                                    _ProjectSort.name => 'Name',
                                    _ProjectSort.duration => 'Duration',
                                  },
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    projectsAsync.maybeWhen(
                      data: (list) => list.isNotEmpty || _query.isNotEmpty
                          ? Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: TextField(
                                controller: _searchCtrl,
                                onChanged: (v) => setState(() => _query = v),
                                style: const TextStyle(fontSize: 12.5),
                                decoration: InputDecoration(
                                  hintText: 'Filter projects…',
                                  prefixIcon: const Icon(Icons.search_rounded, size: 17, color: AppColors.textMuted),
                                  suffixIcon: _query.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.close_rounded, size: 16),
                                          onPressed: () {
                                            _searchCtrl.clear();
                                            setState(() => _query = '');
                                          },
                                        )
                                      : null,
                                  isDense: true,
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                      orElse: () => const SizedBox.shrink(),
                    ),

                    projectsAsync.when(
                      loading: () => const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.amber,
                          ),
                        ),
                      ),
                      error: (err, _) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          'Unable to load project library: $err',
                          style: const TextStyle(color: AppColors.rose, fontSize: 12.5),
                        ),
                      ),
                      data: (projects) {
                        final visible = _filterAndSort(projects);
                        if (projects.isEmpty) {
                          return _EmptyLibraryState(onCreate: _startNewProject);
                        }
                        if (visible.isEmpty) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 32),
                            child: Center(
                              child: Text(
                                'No projects match "$_query".',
                                style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                              ),
                            ),
                          );
                        }
                        if (isWide) {
                          return GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                              childAspectRatio: 3.1,
                            ),
                            itemCount: visible.length,
                            itemBuilder: (_, i) {
                              final p = visible[i];
                              return _ProjectRow(
                                project: p,
                                onResume: () => _resumeProject(p),
                                onRename: () => _showRenameDialog(p),
                                onDelete: () => _confirmDelete(p),
                              );
                            },
                          );
                        }
                        return Column(
                          children: [
                            for (final p in visible) ...[
                              _ProjectRow(
                                project: p,
                                onResume: () => _resumeProject(p),
                                onRename: () => _showRenameDialog(p),
                                onDelete: () => _confirmDelete(p),
                              ),
                              const SizedBox(height: 6),
                            ],
                          ],
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ),

          // Quiet studio status footer (zero overflow at compact 360px widths)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: const Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 2,
              children: [
                Text(
                  AppConstants.developerAttribution,
                  style: TextStyle(fontSize: 10.5, color: AppColors.textMuted, fontWeight: FontWeight.w500),
                ),
                Text(
                  '${AppConstants.appTagline} • v${AppConstants.appVersion}',
                  style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyLibraryState extends StatelessWidget {
  const _EmptyLibraryState({required this.onCreate});
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          const Icon(Icons.movie_outlined, size: 32, color: AppColors.textMuted),
          const SizedBox(height: 10),
          const Text(
            'No projects yet',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 4),
          const Text(
            'Create a project to import clips, describe your edit, and work on the multitrack timeline.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('New Project'),
          ),
        ],
      ),
    );
  }
}

class _ProjectRow extends StatelessWidget {
  const _ProjectRow({
    required this.project,
    required this.onResume,
    required this.onRename,
    required this.onDelete,
  });

  final EditorProject project;
  final VoidCallback onResume;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final modified = DateFormat('MMM d, y • h:mm a')
        .format(DateTime.fromMillisecondsSinceEpoch(project.updatedAtMs));
    final hasThumb = project.thumbnailPath != null &&
        project.thumbnailPath!.isNotEmpty &&
        File(project.thumbnailPath!).existsSync();

    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      onTap: onResume,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Container(
                width: 72,
                height: 48,
                color: AppColors.surfaceHigh,
                child: hasThumb
                    ? Image.file(
                        File(project.thumbnailPath!),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.videocam_outlined,
                          size: 18,
                          color: AppColors.textMuted,
                        ),
                      )
                    : const Icon(
                        Icons.videocam_outlined,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    project.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${project.aspectRatio.id}  •  ${project.resolution.shortSide}p ${project.fps}fps  •  ${Timecode.formatShort(project.durationMs)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    modified,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              color: AppColors.surfaceElevated,
              icon: const Icon(Icons.more_vert_rounded, size: 18, color: AppColors.textSecondary),
              onSelected: (v) {
                if (v == 'open') onResume();
                if (v == 'rename') onRename();
                if (v == 'delete') onDelete();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'open', child: Text('Open')),
                PopupMenuItem(value: 'rename', child: Text('Rename')),
                PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete', style: TextStyle(color: AppColors.rose)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
