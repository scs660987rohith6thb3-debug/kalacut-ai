import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../domain/models/timeline_models.dart';
import '../../state/editor_providers.dart';
import 'models_settings_screen.dart';

class CaptionsScreen extends ConsumerStatefulWidget {
  const CaptionsScreen({super.key});

  @override
  ConsumerState<CaptionsScreen> createState() => _CaptionsScreenState();
}

class _CaptionsScreenState extends ConsumerState<CaptionsScreen> {
  String _selectedLang = 'te';
  String? _statusMessage;

  @override
  Widget build(BuildContext context) {
    final editor = ref.watch(activeEditorProvider);
    final ctrl = ref.read(activeEditorProvider.notifier);
    final project = editor.project;
    final modelsAsync = ref.watch(offlineModelsProvider);
    final whisperModels = modelsAsync.maybeWhen(
      data: (list) => list.where((m) => m.engine == 'whisper_ggml').toList(),
      orElse: () => const [],
    );
    final installedWhisper = whisperModels.where((m) => m.isInstalled).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('తెలుగు & Roman Telugu Captions'),
        actions: [
          IconButton(
            tooltip: 'Export SRT File',
            icon: const Icon(Icons.download_rounded),
            onPressed: editor.captions.isEmpty ? null : () => _exportSrt(context),
          ),
          IconButton(
            tooltip: 'Add Manual Cue',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: () => _showCueEditorDialog(context, null),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Offline Whisper.cpp transcription box
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.cyan.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.record_voice_over_rounded, color: AppColors.cyan, size: 19),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Offline Whisper.cpp Auto-Captions',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Recognizes spoken Telugu (including Andhra pronunciation), preserves original dialogue, and converts Telugu script into Roman Telugu on request.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('తెలుగు (te)'),
                      selected: _selectedLang == 'te',
                      onSelected: (_) => setState(() => _selectedLang = 'te'),
                    ),
                    ChoiceChip(
                      label: const Text('Auto Detect'),
                      selected: _selectedLang == 'auto',
                      onSelected: (_) => setState(() => _selectedLang = 'auto'),
                    ),
                    ChoiceChip(
                      label: const Text('English (en)'),
                      selected: _selectedLang == 'en',
                      onSelected: (_) => setState(() => _selectedLang = 'en'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (installedWhisper.isEmpty)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.memory_rounded, size: 16, color: AppColors.amber),
                    label: const Text('Install / Import Whisper.cpp Model (Offline)'),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ModelsSettingsScreen()),
                      );
                    },
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.subtitles_rounded, size: 18),
                      label: Text(
                        'Transcribe with ${installedWhisper.first.name.split(" ").take(2).join(" ")}',
                      ),
                      onPressed: editor.isBusy
                          ? null
                          : () async {
                              final res = await ctrl.runOfflineTranscription(
                                language: _selectedLang,
                                modelInfo: installedWhisper.first,
                              );
                              setState(() {
                                _statusMessage = res.success
                                    ? 'Generated ${res.cues.length} cues offline via ${res.engineLabel}.'
                                    : res.errorMessage;
                              });
                            },
                    ),
                  ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _statusMessage!,
                    style: const TextStyle(fontSize: 11.5, color: AppColors.amber),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Display mode switcher (Original Telugu / Roman Telugu / Bilingual)
          if (project != null) ...[
            const Text(
              'Subtitle Script Mode',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: CaptionDisplayMode.values.map((m) {
                return ChoiceChip(
                  label: Text(m.label),
                  selected: project.captionMode == m,
                  onSelected: (_) => ctrl.updateProjectSettings(captionMode: m),
                );
              }).toList(),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Burn subtitles into exported 1080p video', style: TextStyle(fontSize: 13)),
              subtitle: const Text(
                'Uses bundled Noto Sans Telugu font via FFmpeg libass.',
                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
              value: project.burnCaptions,
              onChanged: (v) => ctrl.updateProjectSettings(burnCaptions: v),
            ),
          ],
          const Divider(height: 22),

          Row(
            children: [
              Text(
                'Editable Caption Cues (${editor.captions.length})',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              TextButton.icon(
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Add Cue'),
                onPressed: () => _showCueEditorDialog(context, null),
              ),
            ],
          ),
          const SizedBox(height: 6),

          if (editor.captions.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: const Text(
                'No captions yet. Run offline Whisper.cpp transcription above or tap "Add Cue" to enter Telugu / Roman Telugu dialogue manually.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
              ),
            )
          else
            ...editor.captions.map((cue) {
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: cue.isHookCandidate
                        ? AppColors.amber.withValues(alpha: 0.65)
                        : AppColors.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '${Timecode.formatMs(cue.startMs)} → ${Timecode.formatMs(cue.endMs)}',
                          style: const TextStyle(
                            color: AppColors.cyan,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (cue.isHookCandidate)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: AppColors.amber.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'HOOK (${cue.emotion})',
                              style: const TextStyle(
                                color: AppColors.amber,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        const Spacer(),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.edit_outlined, size: 17),
                          onPressed: () => _showCueEditorDialog(context, cue),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.delete_outline, size: 17, color: AppColors.rose),
                          onPressed: () => ctrl.deleteCaption(cue.id),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      cue.text,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        fontFamilyFallback: [AppConstants.teluguFontFamily],
                      ),
                    ),
                    if (cue.romanTeluguText.isNotEmpty &&
                        cue.romanTeluguText != cue.text) ...[
                      const SizedBox(height: 3),
                      Text(
                        cue.romanTeluguText,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.amber,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Future<void> _showCueEditorDialog(BuildContext context, CaptionCue? existing) async {
    final editor = ref.read(activeEditorProvider);
    final teCtrl = TextEditingController(text: existing?.text ?? '');
    final roCtrl = TextEditingController(text: existing?.romanTeluguText ?? '');
    final startCtrl = TextEditingController(text: '${existing?.startMs ?? editor.playheadMs}');
    final endCtrl = TextEditingController(
      text: '${existing?.endMs ?? (editor.playheadMs + 2800)}',
    );
    final teluguEngine = ref.read(teluguEngineProvider);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        title: Text(existing == null ? 'Add Telugu Caption' : 'Edit Caption'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: teCtrl,
                maxLines: 2,
                style: const TextStyle(fontFamilyFallback: [AppConstants.teluguFontFamily]),
                decoration: const InputDecoration(
                  labelText: 'Telugu / Original Text',
                  hintText: 'నమస్కారం అందరికీ, ఈరోజు ఒక అద్భుతమైన విషయం!',
                ),
                onChanged: (val) {
                  if (teluguEngine.containsTeluguScript(val)) {
                    roCtrl.text = teluguEngine.toRomanTelugu(val);
                  }
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: roCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Roman Telugu (English letters)',
                  hintText: 'Auto-generated for Telugu text',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: startCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Start (ms)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: endCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'End (ms)'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final text = teCtrl.text.trim();
              if (text.isEmpty) return;
              final insight = teluguEngine.analyzeDialogueLine(text);
              final sMs = int.tryParse(startCtrl.text) ?? 0;
              final eMs = int.tryParse(endCtrl.text) ?? (sMs + 2500);
              final cue = CaptionCue(
                id: existing?.id ?? const Uuid().v4(),
                projectId: editor.project!.id,
                mediaAssetId: existing?.mediaAssetId ??
                    (editor.assets.isNotEmpty ? editor.assets.first.id : ''),
                startMs: sMs,
                endMs: eMs > sMs ? eMs : sMs + 1000,
                text: text,
                romanTeluguText: roCtrl.text.trim().isNotEmpty
                    ? roCtrl.text.trim()
                    : insight.romanTelugu,
                languageCode: teluguEngine.containsTeluguScript(text) ? 'te' : 'en',
                emotion: insight.emotion,
                importanceScore: insight.importanceScore,
                isHookCandidate: insight.isHookCandidate,
              );
              await ref.read(activeEditorProvider.notifier).addOrUpdateCaption(cue);
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Save Cue'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportSrt(BuildContext context) async {
    final editor = ref.read(activeEditorProvider);
    final proj = editor.project;
    if (proj == null) return;
    final srt = ref
        .read(teluguEngineProvider)
        .buildSrt(editor.captions, mode: proj.captionMode);
    final tmp = await getTemporaryDirectory();
    final path = p.join(tmp.path, '${proj.title.replaceAll(" ", "_")}.srt');
    await File(path).writeAsString(srt, flush: true);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(path)], text: '${proj.title} subtitles (${proj.captionMode.label})'),
    );
  }
}
