import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/editor_enums_and_specs.dart';
import '../../domain/models/timeline_models.dart';
import '../../state/editor_providers.dart';
import '../components/studio_components.dart';
import '../widgets/ai_assistant_panel.dart';
import '../widgets/audio_clarification_dialog.dart';
import '../widgets/caption_editor_dialog.dart';
import '../widgets/contextual_inspector.dart';
import '../widgets/editing_sheets.dart';
import '../widgets/media_library_panel.dart';
import '../widgets/preview_player.dart';
import '../widgets/timeline_view.dart';
import 'audio_studio_screen.dart';
import 'captions_screen.dart';
import 'export_screen.dart';

enum _DockTab { inspector, media, assistant }

/// Professional 5-area NLE editing workspace inspired by DaVinci Resolve,
/// Premiere Pro, LumaFusion, and Claude Editor:
/// 1. Video Preview (with frame stepping, scrub, captions, fullscreen)
/// 2. Editing Toolbar (Select, Split, Trim, Crop, Speed, Audio, Text, Transition, Color, Delete)
/// 3. Editable 7-track Timeline (V2, V1, A1 [LOCKED], A2, SFX, T1, FX)
/// 4. Contextual Inspector (adapts to selected clip / caption / project)
/// 5. Media Library & AI Assistant dock (swappable on phones, side-by-side on tablets)
class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({super.key});

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  _DockTab _dockTab = _DockTab.inspector;
  bool _fullscreenPreview = false;

  @override
  Widget build(BuildContext context) {
    final editor = ref.watch(activeEditorProvider);
    final ctrl = ref.read(activeEditorProvider.notifier);
    final project = editor.project;

    if (project == null) {
      return Scaffold(
        appBar: AppTopBar(title: 'Editor'),
        body: const Center(child: CircularProgressIndicator(color: AppColors.amber)),
      );
    }

    TimelineClip? activeClip;
    for (final c in editor.videoClips) {
      if (editor.playheadMs >= c.timelineStartMs && editor.playheadMs <= c.timelineEndMs) {
        activeClip = c;
        break;
      }
    }
    activeClip ??= editor.selectedClip ?? (editor.videoClips.isNotEmpty ? editor.videoClips.first : null);
    final activeAsset = activeClip != null ? editor.assetsById[activeClip.mediaAssetId] : null;

    final offsetMs = project.subtitleStyle.timingOffsetMs;
    CaptionCue? activeCaption;
    for (final cue in editor.captions) {
      if (editor.playheadMs >= cue.startMs + offsetMs &&
          editor.playheadMs <= cue.endMs + offsetMs) {
        activeCaption = cue;
        break;
      }
    }

    HookSpec? activeHook;
    for (final h in editor.hooks) {
      if (h.isEnabled && editor.playheadMs >= h.startMs && editor.playheadMs <= h.endMs) {
        activeHook = h;
        break;
      }
    }

    final previewWidget = PreviewPlayer(
      aspectRatio: project.aspectRatio,
      activeClip: activeClip,
      activeAsset: activeAsset,
      activeCaption: activeCaption,
      captionMode: project.captionMode,
      subtitleStyle: project.subtitleStyle,
      activeHook: activeHook,
      playheadMs: editor.playheadMs,
      totalDurationMs: editor.totalDurationMs,
      fps: project.fps,
      onPositionChanged: ctrl.setPlayhead,
      onToggleFullscreen: () => setState(() => _fullscreenPreview = !_fullscreenPreview),
    );

    if (_fullscreenPreview) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(child: previewWidget),
      );
    }

    final selected = editor.selectedClip;
    final hasSelected = selected != null;

    final toolbar = EditorToolbar(
      items: [
        ToolButton(
          icon: Icons.near_me_outlined,
          label: 'Select',
          isActive: _dockTab == _DockTab.inspector,
          onTap: () => setState(() => _dockTab = _DockTab.inspector),
        ),
        ToolButton(
          icon: Icons.content_cut_rounded,
          label: 'Split',
          onTap: hasSelected ? ctrl.splitSelectedClipAtPlayhead : null,
        ),
        ToolButton(
          icon: Icons.tune_rounded,
          label: 'Trim',
          onTap: !hasSelected
              ? null
              : () {
                  final maxDur = editor.assetsById[selected.mediaAssetId]?.durationMs ??
                      selected.sourceEndMs;
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => ClipControlsSheet(
                      clip: selected,
                      maxSourceDurationMs: maxDur,
                      onSave: ctrl.updateClip,
                    ),
                  );
                },
        ),
        ToolButton(
          icon: Icons.crop_rounded,
          label: 'Crop',
          onTap: () => _pickAspectRatio(context, project.aspectRatio),
        ),
        ToolButton(
          icon: Icons.speed_rounded,
          label: 'Speed',
          onTap: hasSelected ? () => setState(() => _dockTab = _DockTab.inspector) : null,
        ),
        ToolButton(
          icon: Icons.graphic_eq_rounded,
          label: 'Audio',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AudioStudioScreen()),
          ),
        ),
        ToolButton(
          icon: Icons.subtitles_outlined,
          label: 'Text',
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => CaptionEditorDialog(
              projectId: project.id,
              defaultMediaAssetId: activeAsset?.id ??
                  (editor.assets.isNotEmpty ? editor.assets.first.id : ''),
              initialStyle: project.subtitleStyle,
              displayMode: project.captionMode,
              existing: activeCaption,
              initialLanguage: project.preferredLanguage,
              initialStartMs: editor.playheadMs,
            ),
          ),
        ),
        ToolButton(
          icon: Icons.compare_arrows_rounded,
          label: 'Transition',
          onTap: !hasSelected
              ? null
              : () => showModalBottomSheet(
                    context: context,
                    builder: (_) => TransitionPickerSheet(
                      initial: selected.transitionIn,
                      onSave: (spec) => ctrl.updateClip(
                        selected.copyWith(transitionIn: spec),
                      ),
                    ),
                  ),
        ),
        ToolButton(
          icon: Icons.color_lens_outlined,
          label: 'Color',
          onTap: !hasSelected
              ? null
              : () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => ColorGradingSheet(
                      initialGrade: selected.colorGrade,
                      onChanged: (g) => ctrl.updateClip(selected.copyWith(colorGrade: g)),
                      onApplyAll: ctrl.applyGradeToAllVideoClips,
                    ),
                  ),
        ),
        ToolButton(
          icon: Icons.delete_outline_rounded,
          label: 'Delete',
          destructive: true,
          onTap: hasSelected ? ctrl.deleteSelectedClip : null,
        ),
      ],
    );

    final timeline = MultiTrackTimelineView(
      tracks: editor.tracks,
      clips: editor.clips,
      captions: editor.captions,
      hooks: editor.hooks,
      beatMarkers: editor.allBeats,
      selectedClipId: editor.selectedClipId,
      playheadMs: editor.playheadMs,
      totalDurationMs: editor.totalDurationMs,
      zoom: editor.timelineZoom,
      captionMode: project.captionMode,
      onSelectClip: (id) {
        ctrl.selectClip(id);
        setState(() => _dockTab = _DockTab.inspector);
      },
      onScrub: ctrl.setPlayhead,
      onToggleTrackMute: ctrl.toggleTrackMute,
      onToggleTrackLock: ctrl.toggleTrackLock,
      onZoomChanged: ctrl.setTimelineZoom,
    );

    final dockHeader = Container(
      height: 32,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          top: BorderSide(color: AppColors.border),
          bottom: BorderSide(color: AppColors.border),
        ),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _dockTabButton(_DockTab.inspector, 'Inspector'),
          _dockTabButton(_DockTab.media, 'Media'),
          _dockTabButton(_DockTab.assistant, 'AI Director'),
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: Size.zero,
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CaptionsScreen()),
            ),
            child: const Text(
              'Captions',
              style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );

    final activeDockBody = switch (_dockTab) {
      _DockTab.inspector => const ContextualInspector(),
      _DockTab.media => const MediaLibraryPanel(),
      _DockTab.assistant => const AiAssistantPanel(),
    };

    return Scaffold(
      appBar: AppTopBar(
        title: project.title,
        subtitle: '${project.aspectRatio.id} • ${project.resolution.shortSide}p • ${project.fps}fps • Saved',
        actions: [
          IconButton(
            tooltip: 'Undo',
            icon: const Icon(Icons.undo_rounded, size: 19),
            onPressed: editor.undoStack.isEmpty ? null : ctrl.undo,
          ),
          IconButton(
            tooltip: 'Redo',
            icon: const Icon(Icons.redo_rounded, size: 19),
            onPressed: editor.redoStack.isEmpty ? null : ctrl.redo,
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                minimumSize: Size.zero,
              ),
              onPressed: () {
                if (editor.pendingClarifications.isNotEmpty) {
                  _showClarification(context, editor.pendingClarifications.first);
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ExportScreen()),
                );
              },
              child: const Text('Export', style: TextStyle(fontSize: 12)),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isTabletWide = constraints.maxWidth >= 760;

            return Stack(
              children: [
                if (isTabletWide)
                  Column(
                    children: [
                      Expanded(
                        flex: 56,
                        child: Row(
                          children: [
                            Expanded(flex: 62, child: previewWidget),
                            Container(width: 1, color: AppColors.border),
                            Expanded(
                              flex: 38,
                              child: Column(
                                children: [
                                  dockHeader,
                                  Expanded(child: activeDockBody),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      toolbar,
                      Expanded(flex: 44, child: timeline),
                    ],
                  )
                else
                  Column(
                    children: [
                      Expanded(flex: 36, child: previewWidget),
                      toolbar,
                      Expanded(flex: 32, child: timeline),
                      dockHeader,
                      Expanded(flex: 32, child: activeDockBody),
                    ],
                  ),
                if (editor.lastError != null)
                  Positioned(
                    top: 6,
                    left: 10,
                    right: 10,
                    child: Material(
                      color: AppColors.rose.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        child: Text(
                          editor.lastError!,
                          style: const TextStyle(color: Colors.white, fontSize: 11.5),
                        ),
                      ),
                    ),
                  ),
                if (editor.isBusy)
                  Container(
                    color: Colors.black.withValues(alpha: 0.6),
                    alignment: Alignment.center,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(color: AppColors.borderStrong),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.amber,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            editor.busyLabel.isEmpty ? 'Processing locally…' : editor.busyLabel,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _dockTabButton(_DockTab tab, String label) {
    final active = _dockTab == tab;
    return InkWell(
      onTap: () => setState(() => _dockTab = tab),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: active ? AppColors.amber : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? AppColors.textPrimary : AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  void _pickAspectRatio(BuildContext context, VideoAspectRatio current) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Canvas Aspect Ratio', style: AppTypography.panelTitle),
              const SizedBox(height: 10),
              ...VideoAspectRatio.values.map(
                (r) => ListTile(
                  dense: true,
                  leading: Icon(
                    r == current ? Icons.check_circle_rounded : Icons.crop_rounded,
                    color: r == current ? AppColors.amber : AppColors.textMuted,
                    size: 18,
                  ),
                  title: Text(r.label, style: const TextStyle(fontSize: 13)),
                  subtitle: Text('${r.width} × ${r.height}', style: const TextStyle(fontSize: 11)),
                  onTap: () {
                    ref
                        .read(activeEditorProvider.notifier)
                        .updateProjectSettings(aspectRatio: r);
                    Navigator.of(ctx).pop();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showClarification(BuildContext context, AudioClarificationQuestion q) {
    showDialog<void>(
      context: context,
      builder: (_) => AudioClarificationDialog(
        question: q,
        onChoose: (mode) {
          final existing = ref.read(activeEditorProvider).audioPolicies[q.mediaAssetId] ??
              VideoAudioPolicy(
                mediaAssetId: q.mediaAssetId,
                videoLabel: q.videoLabel,
              );
          ref.read(activeEditorProvider.notifier).updateAudioPolicy(
                existing.copyWith(
                  mode: mode,
                  preserveDialogueLocked: mode.preservesDialogue,
                  explicitlyConfirmed: true,
                ),
              );
        },
      ),
    );
  }
}
