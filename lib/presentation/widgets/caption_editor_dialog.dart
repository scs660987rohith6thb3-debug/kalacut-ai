import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/timeline_models.dart';
import '../../domain/services/multilingual_registry.dart';
import '../../state/editor_providers.dart';

/// Complete Phase 2 Caption Editor Dialog:
/// - Original script editing (independent of English UI)
/// - Separate Romanization / transliteration (with honest capability note)
/// - Separate English translation
/// - Start & end timestamp editing
/// - Subtitle position, font family, size & background box styling
/// - Live preview box
class CaptionEditorDialog extends ConsumerStatefulWidget {
  const CaptionEditorDialog({
    super.key,
    required this.projectId,
    required this.defaultMediaAssetId,
    required this.initialStyle,
    required this.displayMode,
    this.existing,
    this.initialLanguage = 'auto',
    this.initialStartMs = 0,
  });

  final String projectId;
  final String defaultMediaAssetId;
  final SubtitleStyleSpec initialStyle;
  final CaptionDisplayMode displayMode;
  final CaptionCue? existing;
  final String initialLanguage;
  final int initialStartMs;

  @override
  ConsumerState<CaptionEditorDialog> createState() => _CaptionEditorDialogState();
}

class _CaptionEditorDialogState extends ConsumerState<CaptionEditorDialog> {
  late final TextEditingController _origCtrl;
  late final TextEditingController _romanCtrl;
  late final TextEditingController _engCtrl;
  late final TextEditingController _startCtrl;
  late final TextEditingController _endCtrl;

  late String _languageCode;
  late SubtitleStyleSpec _style;
  String? _romanLimitNote;
  String? _translationNote;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _origCtrl = TextEditingController(text: e?.text ?? '');
    _romanCtrl = TextEditingController(text: e?.romanTeluguText ?? '');
    _engCtrl = TextEditingController(text: e?.englishTranslation ?? '');
    final start = e?.startMs ?? widget.initialStartMs;
    final end = e?.endMs ?? (start + 2500);
    _startCtrl = TextEditingController(text: '$start');
    _endCtrl = TextEditingController(text: '$end');
    _languageCode = e?.languageCode ?? widget.initialLanguage;
    _style = widget.initialStyle;
  }

  @override
  void dispose() {
    _origCtrl.dispose();
    _romanCtrl.dispose();
    _engCtrl.dispose();
    _startCtrl.dispose();
    _endCtrl.dispose();
    super.dispose();
  }

  void _autoRomanize(String text) {
    final res = ref.read(universalRomanizerProvider).romanize(
          text,
          languageHint: _languageCode,
        );
    setState(() {
      _romanCtrl.text = res.text;
      _romanLimitNote = res.limitationNote;
    });
  }

  Future<void> _runLocalTranslate() async {
    final text = _origCtrl.text.trim();
    if (text.isEmpty) return;
    final res = await ref.read(translationEngineProvider).translate(
          text: text,
          sourceLang: _languageCode,
          targetLang: 'en',
        );
    if (!mounted) return;
    setState(() {
      if (res.translatedText.isNotEmpty) {
        _engCtrl.text = res.translatedText;
        _translationNote = null;
      } else {
        _translationNote = res.limitationNote ??
            'Offline phrasebook does not cover this sentence — edit manually or use Whisper English translate mode.';
      }
    });
  }

  String _previewText() {
    final fakeCue = CaptionCue(
      id: 'preview',
      projectId: widget.projectId,
      mediaAssetId: widget.defaultMediaAssetId,
      startMs: 0,
      endMs: 1000,
      text: _origCtrl.text.trim().isEmpty ? 'Sample caption preview' : _origCtrl.text.trim(),
      romanTeluguText: _romanCtrl.text.trim(),
      englishTranslation: _engCtrl.text.trim(),
    );
    return fakeCue.displayText(widget.displayMode);
  }

  Future<void> _save() async {
    final text = _origCtrl.text.trim();
    if (text.isEmpty) return;

    final startMs = (int.tryParse(_startCtrl.text) ?? 0).clamp(0, 86400000);
    final rawEnd = int.tryParse(_endCtrl.text) ?? (startMs + 2500);
    final endMs = rawEnd > startMs ? rawEnd : startMs + 1000;

    final insight = ref.read(teluguEngineProvider).analyzeDialogueLine(text);
    final romanRes = ref.read(universalRomanizerProvider).romanize(
          text,
          languageHint: _languageCode,
        );

    final cue = CaptionCue(
      id: widget.existing?.id ?? const Uuid().v4(),
      projectId: widget.projectId,
      mediaAssetId: widget.existing?.mediaAssetId ?? widget.defaultMediaAssetId,
      startMs: startMs,
      endMs: endMs,
      text: text,
      romanTeluguText: _romanCtrl.text.trim().isNotEmpty
          ? _romanCtrl.text.trim()
          : romanRes.text,
      englishTranslation: _engCtrl.text.trim(),
      languageCode: _languageCode,
      emotion: insight.emotion,
      importanceScore: insight.importanceScore,
      isHookCandidate: insight.isHookCandidate,
    );

    final ctrl = ref.read(activeEditorProvider.notifier);
    await ctrl.addOrUpdateCaption(cue);
    if (_style != widget.initialStyle) {
      await ctrl.updateProjectSettings(subtitleStyle: _style);
    }
    if (mounted) Navigator.of(context).pop(cue);
  }

  @override
  Widget build(BuildContext context) {
    final previewAlign = switch (_style.position) {
      SubtitlePosition.top => Alignment.topCenter,
      SubtitlePosition.middle => Alignment.center,
      SubtitlePosition.bottom => Alignment.bottomCenter,
    };

    return AlertDialog(
      title: Text(widget.existing == null ? 'Add Caption Cue' : 'Edit Caption Cue'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Live Caption Preview Box
              Container(
                height: 92,
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF07090D),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border),
                ),
                alignment: previewAlign,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: _style.showBackgroundBox
                      ? BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(5),
                        )
                      : null,
                  child: Text(
                    _previewText(),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Color(_style.primaryColorHex),
                      fontSize: (_style.fontSize / 4.2).clamp(11.0, 18.0),
                      fontWeight: _style.bold ? FontWeight.w700 : FontWeight.w400,
                      fontFamilyFallback: const [AppConstants.teluguFontFamily],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Language selector
              DropdownButtonFormField<String>(
                initialValue: _languageCode,
                isExpanded: true,
                dropdownColor: AppColors.surfaceElevated,
                decoration: const InputDecoration(labelText: 'Cue Language'),
                items: MultilingualRegistry.speechSelectionOptions
                    .map(
                      (l) => DropdownMenuItem(
                        value: l.code,
                        child: Text(
                          '${l.englishName} (${l.nativeName})',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  setState(() => _languageCode = v);
                  _autoRomanize(_origCtrl.text);
                },
              ),
              const SizedBox(height: 10),

              // Original Script
              TextField(
                controller: _origCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Original Script Text',
                  hintText: 'Type or paste dialogue in any script…',
                ),
                onChanged: (v) => _autoRomanize(v),
              ),
              const SizedBox(height: 10),

              // Romanization (separate from translation)
              TextField(
                controller: _romanCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Roman Script (Transliteration)',
                  hintText: 'Pronunciation in Latin letters',
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (_romanLimitNote != null) ...[
                const SizedBox(height: 4),
                Text(
                  _romanLimitNote!,
                  style: const TextStyle(fontSize: 10.5, color: AppColors.amber),
                ),
              ],
              const SizedBox(height: 10),

              // English Translation (separate operation)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _engCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'English Translation (Separate)',
                        hintText: 'Meaning in English',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                      ),
                      onPressed: _runLocalTranslate,
                      child: const Text('Local', style: TextStyle(fontSize: 11.5)),
                    ),
                  ),
                ],
              ),
              if (_translationNote != null) ...[
                const SizedBox(height: 4),
                Text(
                  _translationNote!,
                  style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                ),
              ],
              const SizedBox(height: 10),

              // Start & End Timestamps
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _startCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Start (ms)'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _endCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'End (ms)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Position & Style controls
              const Text(
                'Subtitle Style & Position',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 6),
              Row(
                children: SubtitlePosition.values.map((pos) {
                  final sel = _style.position == pos;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(pos.label, style: const TextStyle(fontSize: 11)),
                      selected: sel,
                      onSelected: (_) =>
                          setState(() => _style = _style.copyWith(position: pos)),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Text('Size', style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
                  Expanded(
                    child: Slider(
                      value: _style.fontSize.toDouble().clamp(32.0, 84.0),
                      min: 32,
                      max: 84,
                      onChanged: (v) => setState(
                        () => _style = _style.copyWith(fontSize: v.round()),
                      ),
                    ),
                  ),
                  Text('${_style.fontSize}px', style: const TextStyle(fontSize: 11)),
                ],
              ),
              DropdownButtonFormField<String>(
                initialValue: _style.fontFamily,
                isExpanded: true,
                dropdownColor: AppColors.surfaceElevated,
                decoration: const InputDecoration(labelText: 'Font Family', isDense: true),
                items: const [
                  DropdownMenuItem(value: 'Noto Sans Telugu', child: Text('Noto Sans Telugu')),
                  DropdownMenuItem(value: 'Roboto', child: Text('Roboto / System')),
                  DropdownMenuItem(value: 'Sans-serif', child: Text('Clean Sans')),
                ],
                onChanged: (v) {
                  if (v != null) {
                    setState(() => _style = _style.copyWith(fontFamily: v));
                  }
                },
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Dark background box', style: TextStyle(fontSize: 12)),
                value: _style.showBackgroundBox,
                onChanged: (v) =>
                    setState(() => _style = _style.copyWith(showBackgroundBox: v)),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _save,
          child: const Text('Save Cue'),
        ),
      ],
    );
  }
}
