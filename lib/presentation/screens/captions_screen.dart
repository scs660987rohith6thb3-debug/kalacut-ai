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
import '../../domain/services/multilingual_registry.dart';
import '../../state/editor_providers.dart';
import 'models_settings_screen.dart';

class CaptionsScreen extends ConsumerStatefulWidget {
  const CaptionsScreen({super.key});

  @override
  ConsumerState<CaptionsScreen> createState() => _CaptionsScreenState();
}

class _CaptionsScreenState extends ConsumerState<CaptionsScreen> {
  String _selectedLang = 'auto';
  bool _translateSpeechToEnglish = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    final proj = ref.read(activeEditorProvider).project;
    if (proj != null) _selectedLang = proj.preferredLanguage;
  }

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
    final style = project?.subtitleStyle ?? const SubtitleStyleSpec();
    final selectedSpec = MultilingualRegistry.byCode(_selectedLang);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Multilingual Subtitle Studio'),
        actions: [
          IconButton(
            tooltip: 'Export SRT',
            icon: const Icon(Icons.subtitles_outlined),
            onPressed: editor.captions.isEmpty ? null : () => _exportFile(context, asAss: false),
          ),
          IconButton(
            tooltip: 'Export Styled ASS',
            icon: const Icon(Icons.style_outlined),
            onPressed: editor.captions.isEmpty ? null : () => _exportFile(context, asAss: true),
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
          // Offline Whisper.cpp Global Transcription & Translation Card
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
                    Icon(Icons.public_rounded, color: AppColors.cyan, size: 19),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Offline Whisper.cpp Speech Recognition',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Spoken language stays independent of the English app interface. Supports code-switching and auto-detection when multilingual Whisper weights are installed.',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _selectedLang,
                  isExpanded: true,
                  dropdownColor: AppColors.surfaceElevated,
                  decoration: const InputDecoration(labelText: 'Spoken Audio Language'),
                  items: MultilingualRegistry.speechSelectionOptions
                      .map(
                        (l) => DropdownMenuItem<String>(
                          value: l.code,
                          child: Text(
                            '${l.englishName} (${l.nativeName})',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _selectedLang = v);
                      ctrl.updateProjectSettings(preferredLanguage: v);
                    }
                  },
                ),
                const SizedBox(height: 6),
                Text(
                  'Romanization: ${selectedSpec.romanizationSupport.label}'
                  '${selectedSpec.notes.isNotEmpty ? " • ${selectedSpec.notes}" : ""}',
                  style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Translate speech directly to English (Whisper)',
                    style: TextStyle(fontSize: 12.5),
                  ),
                  subtitle: const Text(
                    'Keeps translation separate from Romanization.',
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  ),
                  value: _translateSpeechToEnglish,
                  onChanged: (v) => setState(() => _translateSpeechToEnglish = v),
                ),
                const SizedBox(height: 8),
                if (installedWhisper.isEmpty)
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.memory_rounded, size: 16, color: AppColors.amber),
                      label: const Text('Install / Import Whisper.cpp Model (Offline)'),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const ModelsSettingsScreen()),
                        );
                      },
                    ),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.subtitles_rounded, size: 18),
                      label: Text(
                        _translateSpeechToEnglish
                            ? 'Translate Speech to English'
                            : 'Transcribe (${selectedSpec.englishName})',
                      ),
                      onPressed: editor.isBusy
                          ? null
                          : () async {
                              final res = await ctrl.runOfflineTranscription(
                                language: _selectedLang,
                                modelInfo: installedWhisper.first,
                                translateToEnglish: _translateSpeechToEnglish,
                              );
                              setState(() {
                                if (res.success) {
                                  _statusMessage =
                                      'Generated ${res.cues.length} cues via ${res.engineLabel}.'
                                      '${res.limitationNote != null ? "\nNote: ${res.limitationNote}" : ""}';
                                } else {
                                  _statusMessage = res.errorMessage;
                                }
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

          // All 6 Subtitle Display Modes
          if (project != null) ...[
            const Text(
              'Subtitle Display Mode (6 Modes)',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: CaptionDisplayMode.values.map((m) {
                return ChoiceChip(
                  label: Text(m.label, style: const TextStyle(fontSize: 11.5)),
                  selected: project.captionMode == m,
                  onSelected: (_) => ctrl.updateProjectSettings(captionMode: m),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.translate_rounded, size: 15),
                    label: const Text('Run Offline Phrase Translate (→ EN)', style: TextStyle(fontSize: 11.5)),
                    onPressed: editor.captions.isEmpty
                        ? null
                        : () async {
                            final res = await ctrl.translateAllCaptions('en');
                            setState(() {
                              _statusMessage =
                                  'Translated ${res.translated} cue(s) via verified offline phrasebook. '
                                  '${res.unavailable > 0 ? "${res.unavailable} cue(s) need an offline NMT model or manual edit." : ""}';
                            });
                          },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Styling & Positioning Accordion
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Subtitle Styling & Timing Offset', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
              subtitle: Text(
                '${style.fontSize}px • ${style.position.label} • Offset ${style.timingOffsetMs}ms',
                style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
              children: [
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Burn subtitles into exported video', style: TextStyle(fontSize: 12.5)),
                  subtitle: const Text(
                    'Uses bundled Noto Sans Telugu font fallback via FFmpeg libass.',
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  ),
                  value: project.burnCaptions,
                  onChanged: (v) => ctrl.updateProjectSettings(burnCaptions: v),
                ),
                Row(
                  children: [
                    const SizedBox(width: 72, child: Text('Position', style: TextStyle(fontSize: 12))),
                    ...SubtitlePosition.values.map(
                      (pos) => Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(pos.label, style: const TextStyle(fontSize: 11)),
                          selected: style.position == pos,
                          onSelected: (_) => ctrl.updateProjectSettings(
                            subtitleStyle: style.copyWith(position: pos),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const SizedBox(width: 72, child: Text('Size', style: TextStyle(fontSize: 12))),
                    Expanded(
                      child: Slider(
                        min: 32,
                        max: 84,
                        value: style.fontSize.toDouble().clamp(32, 84),
                        onChanged: (v) => ctrl.updateProjectSettings(
                          subtitleStyle: style.copyWith(fontSize: v.round()),
                        ),
                      ),
                    ),
                    Text('${style.fontSize}px', style: const TextStyle(fontSize: 11)),
                  ],
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Background caption box', style: TextStyle(fontSize: 12.5)),
                  value: style.showBackgroundBox,
                  onChanged: (v) => ctrl.updateProjectSettings(
                    subtitleStyle: style.copyWith(showBackgroundBox: v),
                  ),
                ),
                Row(
                  children: [
                    const Text('Timing Shift:', style: TextStyle(fontSize: 12)),
                    const Spacer(),
                    TextButton(
                      onPressed: () => ctrl.shiftCaptionTiming(-250),
                      child: const Text('-250ms'),
                    ),
                    TextButton(
                      onPressed: () => ctrl.shiftCaptionTiming(250),
                      child: const Text('+250ms'),
                    ),
                  ],
                ),
              ],
            ),
          ],
          const Divider(height: 18),

          Row(
            children: [
              Text(
                'Editable Subtitle Cues (${editor.captions.length})',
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
                'No captions yet. Run offline Whisper.cpp above or tap "Add Cue" to enter any script (Telugu, Hindi, Tamil, Japanese, Arabic, Korean, English, etc.).',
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
                      const SizedBox(height: 2),
                      Text(
                        'Roman: ${cue.romanTeluguText}',
                        style: const TextStyle(fontSize: 11.5, color: AppColors.amber),
                      ),
                    ],
                    if (cue.englishTranslation.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'EN: ${cue.englishTranslation}',
                        style: const TextStyle(fontSize: 11.5, color: AppColors.emerald),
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
    final origCtrl = TextEditingController(text: existing?.text ?? '');
    final roCtrl = TextEditingController(text: existing?.romanTeluguText ?? '');
    final enCtrl = TextEditingController(text: existing?.englishTranslation ?? '');
    final startCtrl = TextEditingController(text: '${existing?.startMs ?? editor.playheadMs}');
    final endCtrl = TextEditingController(
      text: '${existing?.endMs ?? (editor.playheadMs + 2800)}',
    );
    final romanizer = ref.read(universalRomanizerProvider);
    final teluguEngine = ref.read(teluguEngineProvider);
    String? limitNote;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: AppColors.surfaceElevated,
          title: Text(existing == null ? 'Add Subtitle Cue' : 'Edit Subtitle Cue'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: origCtrl,
                  maxLines: 2,
                  style: const TextStyle(fontFamilyFallback: [AppConstants.teluguFontFamily]),
                  decoration: const InputDecoration(
                    labelText: 'Original Script Text',
                    hintText: 'Any language: తెలుగు, हिन्दी, தமிழ், 日本語, العربية, English…',
                  ),
                  onChanged: (val) {
                    final r = romanizer.romanize(val);
                    roCtrl.text = r.text;
                    setModalState(() => limitNote = r.limitationNote);
                  },
                ),
                if (limitNote != null) ...[
                  const SizedBox(height: 4),
                  Text(limitNote!, style: const TextStyle(fontSize: 10, color: AppColors.amber)),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: roCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Roman Script (Transliteration)',
                    hintText: 'Auto-transliterated pronunciation in Latin letters',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: enCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'English Translation (Separate)',
                    hintText: 'Optional English meaning',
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
                final text = origCtrl.text.trim();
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
                  englishTranslation: enCtrl.text.trim(),
                  languageCode: _selectedLang,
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
      ),
    );
  }

  Future<void> _exportFile(BuildContext context, {required bool asAss}) async {
    final editor = ref.read(activeEditorProvider);
    final proj = editor.project;
    if (proj == null) return;
    final engine = ref.read(teluguEngineProvider);
    final size = proj.aspectRatio.dimensionsForTier(proj.resolution);
    final content = asAss
        ? engine.buildAss(
            editor.captions,
            playResX: size.width.round(),
            playResY: size.height.round(),
            mode: proj.captionMode,
            style: proj.subtitleStyle,
          )
        : engine.buildSrt(
            editor.captions,
            mode: proj.captionMode,
            timingOffsetMs: proj.subtitleStyle.timingOffsetMs,
          );
    final ext = asAss ? 'ass' : 'srt';
    final tmp = await getTemporaryDirectory();
    final path = p.join(tmp.path, '${proj.title.replaceAll(" ", "_")}.$ext');
    await File(path).writeAsString(content, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path)],
        text: '${proj.title} subtitles (${proj.captionMode.label}) — ${AppConstants.appName}',
      ),
    );
  }
}
