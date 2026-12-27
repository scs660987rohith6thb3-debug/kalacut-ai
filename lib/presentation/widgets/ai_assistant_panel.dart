import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/studio_models.dart';
import '../../state/editor_providers.dart';
import '../components/studio_components.dart';

/// Compact contextual AI Editing Assistant inspired by Claude Editor.
/// Translates natural-language instructions into validated, audio-safe, undoable EDL patches.
/// Never auto-mutates original dialogue or displays chatbot fluff.
class AiAssistantPanel extends ConsumerStatefulWidget {
  const AiAssistantPanel({super.key});

  @override
  ConsumerState<AiAssistantPanel> createState() => _AiAssistantPanelState();
}

class _AiAssistantPanelState extends ConsumerState<AiAssistantPanel> {
  final _cmdCtrl = TextEditingController();
  EdlPatchProposal? _pendingProposal;
  String? _lastAppliedSummary;
  bool _analyzingStyle = false;

  @override
  void dispose() {
    _cmdCtrl.dispose();
    super.dispose();
  }

  void _propose([String? overrideText]) {
    final text = (overrideText ?? _cmdCtrl.text).trim();
    if (text.isEmpty) return;
    final editor = ref.read(activeEditorProvider);
    final profiles = ref.read(styleProfilesProvider).asData?.value ?? const [];
    final activeProfile = profiles.isNotEmpty ? profiles.first : null;

    final proposal = ref.read(edlPatchEngineProvider).interpret(
          rawCommand: text,
          videoClips: editor.videoClips,
          selectedClip: editor.selectedClip,
          totalDurationMs: editor.totalDurationMs,
          activeStyleProfile: activeProfile,
        );
    setState(() {
      _pendingProposal = proposal;
      _lastAppliedSummary = null;
    });
  }

  Future<void> _applyProposal() async {
    final p = _pendingProposal;
    if (p == null) return;
    final profiles = ref.read(styleProfilesProvider).asData?.value ?? const [];
    final activeProfile = profiles.isNotEmpty ? profiles.first : null;

    final summary = await ref.read(activeEditorProvider.notifier).applyEdlPatch(
          p,
          activeStyleProfile: activeProfile,
        );
    if (!mounted) return;
    setState(() {
      _pendingProposal = null;
      _lastAppliedSummary = summary;
      _cmdCtrl.clear();
    });
  }

  Future<void> _learnReferenceStyle() async {
    final pick = await FilePicker.pickFile(type: FileType.video);
    final path = pick?.path;
    if (path == null) return;
    setState(() => _analyzingStyle = true);
    try {
      final profile = await ref
          .read(styleAnalyzerServiceProvider)
          .analyzeReferenceVideo(filePath: path);
      await ref.read(styleProfilesProvider.notifier).save(profile);
      await ref.read(activeEditorProvider.notifier).applyStyleProfile(profile);
      if (!mounted) return;
      setState(() {
        _lastAppliedSummary =
            'Learned & applied "${profile.name}" (${profile.cutsPerMinute} cuts/min, ${profile.pacingLabel}).';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _lastAppliedSummary = 'Reference analysis failed: $e');
    } finally {
      if (mounted) setState(() => _analyzingStyle = false);
    }
  }

  Future<void> _saveBrandPreset() async {
    final project = ref.read(activeEditorProvider).project;
    if (project == null) return;
    final preset = BrandPreset(
      id: const Uuid().v4(),
      name: '${project.title} Brand',
      fontFamily: project.subtitleStyle.fontFamily,
      captionFontSize: project.subtitleStyle.fontSize,
      captionPosition: project.subtitleStyle.position,
      textColorHex: project.subtitleStyle.primaryColorHex,
      showBackgroundBox: project.subtitleStyle.showBackgroundBox,
      defaultAspectRatio: project.aspectRatio,
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    await ref.read(brandPresetsProvider.notifier).save(preset);
    if (!mounted) return;
    setState(() {
      _lastAppliedSummary = 'Saved reusable Brand Preset "${preset.name}".';
    });
  }

  @override
  Widget build(BuildContext context) {
    final editor = ref.watch(activeEditorProvider);
    final ctrl = ref.read(activeEditorProvider.notifier);

    return InspectorPanel(
      title: 'AI Assistant',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: Size.zero,
            ),
            onPressed: _analyzingStyle ? null : _learnReferenceStyle,
            child: Text(
              _analyzingStyle ? 'Analyzing…' : 'Learn Style',
              style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: Size.zero,
            ),
            onPressed: _saveBrandPreset,
            child: const Text(
              'Save Brand',
              style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
      child: ListView(
        padding: const EdgeInsets.all(10),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _cmdCtrl,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _propose(),
                  style: const TextStyle(fontSize: 12),
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'e.g. Remove pauses, Switch to 9:16, Cinematic color…',
                  ),
                ),
              ),
              const SizedBox(width: 6),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  minimumSize: Size.zero,
                ),
                onPressed: _propose,
                child: const Text('Plan', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Concise action suggestions grounded in real EDL patches
          if (_pendingProposal == null)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final cmd in const [
                  'Remove pauses',
                  'Keep original dialogue',
                  'Make the edit faster',
                  'Cinematic color',
                  'Create opening hook',
                  'Shorten to 30 seconds',
                ])
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(cmd, style: const TextStyle(fontSize: 10.5)),
                    onPressed: () {
                      _cmdCtrl.text = cmd;
                      _propose(cmd);
                    },
                  ),
              ],
            ),

          if (_pendingProposal != null) ...[
            ContextualAISuggestion(
              proposal: _pendingProposal!,
              onApply: _applyProposal,
              onReject: () => setState(() => _pendingProposal = null),
              onUndo: editor.undoStack.isEmpty ? null : ctrl.undo,
            ),
          ],

          if (_lastAppliedSummary != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.check_circle_outline_rounded, size: 14, color: AppColors.emerald),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _lastAppliedSummary!,
                    style: const TextStyle(fontSize: 11, color: AppColors.emerald),
                  ),
                ),
                if (editor.undoStack.isNotEmpty)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: Size.zero,
                    ),
                    onPressed: ctrl.undo,
                    child: const Text('Undo', style: TextStyle(fontSize: 11)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
