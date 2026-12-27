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
import 'about_settings_screen.dart';
import 'editor_screen.dart';
import 'models_settings_screen.dart';
import 'new_project_screen.dart';

enum _ProjectSort { lastModified, name, duration }

/// Phase 2 Project Hub — restrained, minimal dark studio home screen for Steeve Flashedits.
/// English-first interface with search, sorting, thumbnails, Resume Editing, rename & delete.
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
          'Remove "${project.title}" from your local project library? Your original source video files on device will NOT be deleted.',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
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
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: AppColors.amber,
                borderRadius: BorderRadius.circular(7),
              ),
              child: const Icon(Icons.flash_on_rounded, color: Color(0xFF140D02), size: 19),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                AppConstants.appName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'AI Models',
            icon: const Icon(Icons.memory_rounded, size: 21),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ModelsSettingsScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Settings & About',
            icon: const Icon(Icons.settings_outlined, size: 21),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AboutSettingsScreen()),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
              children: [
                // Minimal studio header + primary Create New Project action
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        AppConstants.appTagline,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Multi-track video editing, offline AI Director, dialogue protection, and multilingual captions in one workspace.',
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          ElevatedButton.icon(
                            onPressed: _startNewProject,
                            icon: const Icon(Icons.add_rounded, size: 19),
                            label: const Text('New Project'),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const ModelsSettingsScreen(),
                              ),
                            ),
                            icon: const Icon(Icons.offline_bolt_outlined, size: 17),
                            label: const Text('Offline Models'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                // Recent Projects header + sort control
                Row(
                  children: [
                    const Text(
                      'Recent Projects',
                      style: TextStyle(
                        fontSize: 15,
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
                            const Icon(Icons.sort_rounded, size: 16, color: AppColors.textSecondary),
                            const SizedBox(width: 4),
                            Text(
                              switch (_sort) {
                                _ProjectSort.lastModified => 'Recent',
                                _ProjectSort.name => 'Name',
                                _ProjectSort.duration => 'Duration',
                              },
                              style: const TextStyle(
                                fontSize: 12,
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
                const SizedBox(height: 10),

                // Search bar (shown when projects exist or query active)
                projectsAsync.maybeWhen(
                  data: (list) => list.isNotEmpty || _query.isNotEmpty
                      ? Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (v) => setState(() => _query = v),
                            decoration: InputDecoration(
                              hintText: 'Search projects…',
                              prefixIcon: const Icon(Icons.search_rounded, size: 18, color: AppColors.textMuted),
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
                    child: Center(child: CircularProgressIndicator(color: AppColors.amber)),
                  ),
                  error: (err, _) => Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.rose.withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      'Could not load projects: $err',
                      style: const TextStyle(color: AppColors.rose, fontSize: 12.5),
                    ),
                  ),
                  data: (projects) {
                    final visible = _filterAndSort(projects);
                    if (projects.isEmpty) {
                      return _EmptyProjectsView(onCreate: _startNewProject);
                    }
                    if (visible.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 36),
                        child: Center(
                          child: Text(
                            'No projects match "$_query".',
                            style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                          ),
                        ),
                      );
                    }
                    return Column(
                      children: [
                        for (final p in visible) ...[
                          _ProjectCard(
                            project: p,
                            onResume: () => _resumeProject(p),
                            onRename: () => _showRenameDialog(p),
                            onDelete: () => _confirmDelete(p),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    );
                  },
                ),
              ],
            ),
          ),

          // Quiet studio footer with exact required attribution
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: const Row(
              children: [
                Text(
                  AppConstants.developerAttribution,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Spacer(),
                Text(
                  'v${AppConstants.appVersion} • Offline-First',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyProjectsView extends StatelessWidget {
  const _EmptyProjectsView({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          const Icon(Icons.movie_outlined, size: 42, color: AppColors.textMuted),
          const SizedBox(height: 14),
          const Text(
            'No projects yet',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Import your clips in order, describe your editing concept, review the AI Director plan, and edit every track.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('Create Your First Project'),
          ),
        ],
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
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
      borderRadius: BorderRadius.circular(10),
      onTap: onResume,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            // Thumbnail
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Container(
                width: 82,
                height: 58,
                color: AppColors.surfaceHigh,
                child: hasThumb
                    ? Image.file(
                        File(project.thumbnailPath!),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.videocam_outlined,
                          color: AppColors.textMuted,
                        ),
                      )
                    : const Icon(
                        Icons.videocam_outlined,
                        color: AppColors.textMuted,
                        size: 24,
                      ),
              ),
            ),
            const SizedBox(width: 12),
            // Metadata
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    project.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${project.aspectRatio.id}  •  ${Timecode.formatShort(project.durationMs)}  •  ${project.resolution.shortSide}p',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.amber,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    modified,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            // Actions
            TextButton(
              onPressed: onResume,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: const Text('Resume'),
            ),
            PopupMenuButton<String>(
              color: AppColors.surfaceElevated,
              icon: const Icon(Icons.more_vert_rounded, size: 19, color: AppColors.textSecondary),
              onSelected: (v) {
                if (v == 'rename') onRename();
                if (v == 'delete') onDelete();
              },
              itemBuilder: (_) => const [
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
