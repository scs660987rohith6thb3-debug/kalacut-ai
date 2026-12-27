import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/editor_enums_and_specs.dart';
import '../../domain/models/timeline_models.dart';
import '../../domain/services/color_grade_presets.dart';

/// Interactive professional Color Grading & 3D LUT bottom sheet.
class ColorGradingSheet extends StatefulWidget {
  const ColorGradingSheet({
    super.key,
    required this.initialGrade,
    required this.onChanged,
    required this.onApplyAll,
  });

  final ColorGradeSpec initialGrade;
  final ValueChanged<ColorGradeSpec> onChanged;
  final ValueChanged<ColorGradeSpec> onApplyAll;

  @override
  State<ColorGradingSheet> createState() => _ColorGradingSheetState();
}

class _ColorGradingSheetState extends State<ColorGradingSheet> {
  late ColorGradeSpec _grade;

  @override
  void initState() {
    super.initState();
    _grade = widget.initialGrade;
  }

  void _update(ColorGradeSpec next) {
    setState(() => _grade = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.color_lens_rounded, color: AppColors.amber, size: 20),
                const SizedBox(width: 8),
                const Text(
                  'Color Grading & 3D LUTs',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => _update(const ColorGradeSpec()),
                  child: const Text('Reset'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 68,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: ColorGradePresets.all.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (ctx, i) {
                  final preset = ColorGradePresets.all[i];
                  final selected = _grade.presetId == preset.id;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _update(preset.spec),
                    child: Container(
                      width: 112,
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.amber.withValues(alpha: 0.16)
                            : AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected ? AppColors.amber : AppColors.border,
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: Color(preset.swatchHex),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              if (preset.spec.lutAssetName != null)
                                const Text(
                                  'LUT',
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            preset.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            _slider('Exposure', _grade.brightness, -0.35, 0.35,
                (v) => _update(_grade.copyWith(brightness: v))),
            _slider('Contrast', _grade.contrast, 0.6, 1.6,
                (v) => _update(_grade.copyWith(contrast: v))),
            _slider('Saturation', _grade.saturation, 0.0, 1.9,
                (v) => _update(_grade.copyWith(saturation: v))),
            _slider('Temperature', _grade.temperature, -0.8, 0.8,
                (v) => _update(_grade.copyWith(temperature: v))),
            _slider('Tint', _grade.tint, -0.8, 0.8,
                (v) => _update(_grade.copyWith(tint: v))),
            _slider('Vignette', _grade.vignette, 0.0, 0.9,
                (v) => _update(_grade.copyWith(vignette: v))),
            _slider('Sharpen', _grade.sharpen, 0.0, 1.0,
                (v) => _update(_grade.copyWith(sharpen: v))),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      widget.onApplyAll(_grade);
                      Navigator.of(context).pop();
                    },
                    child: const Text('Apply to All Clips'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 84,
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
        ),
        Expanded(
          child: Slider(value: value.clamp(min, max), min: min, max: max, onChanged: onChanged),
        ),
        SizedBox(
          width: 44,
          child: Text(
            value.toStringAsFixed(2),
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
        ),
      ],
    );
  }
}

/// Cinematic FFmpeg `xfade` transition picker sheet.
class TransitionPickerSheet extends StatefulWidget {
  const TransitionPickerSheet({
    super.key,
    required this.initial,
    required this.onSave,
  });

  final TransitionSpec initial;
  final ValueChanged<TransitionSpec> onSave;

  @override
  State<TransitionPickerSheet> createState() => _TransitionPickerSheetState();
}

class _TransitionPickerSheetState extends State<TransitionPickerSheet> {
  late TransitionSpec _spec;

  @override
  void initState() {
    super.initState();
    _spec = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.compare_arrows_rounded, color: AppColors.amber, size: 20),
                SizedBox(width: 8),
                Text(
                  'Cinematic Transition (FFmpeg xfade)',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: TransitionType.values.map((type) {
                final selected = _spec.type == type;
                return ChoiceChip(
                  label: Text(type.label),
                  selected: selected,
                  onSelected: (_) => setState(() => _spec = _spec.copyWith(type: type)),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Text('Duration', style: TextStyle(fontSize: 12.5)),
                Expanded(
                  child: Slider(
                    min: 150,
                    max: 1200,
                    value: _spec.durationMs.toDouble().clamp(150, 1200),
                    onChanged: (v) =>
                        setState(() => _spec = _spec.copyWith(durationMs: v.round())),
                  ),
                ),
                Text(
                  '${_spec.durationMs} ms',
                  style: const TextStyle(color: AppColors.amber, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  widget.onSave(_spec);
                  Navigator.of(context).pop();
                },
                child: const Text('Apply Transition'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Speed, Trim & Volume fine control sheet for the currently selected clip.
class ClipControlsSheet extends StatefulWidget {
  const ClipControlsSheet({
    super.key,
    required this.clip,
    required this.maxSourceDurationMs,
    required this.onSave,
  });

  final TimelineClip clip;
  final int maxSourceDurationMs;
  final ValueChanged<TimelineClip> onSave;

  @override
  State<ClipControlsSheet> createState() => _ClipControlsSheetState();
}

class _ClipControlsSheetState extends State<ClipControlsSheet> {
  late TimelineClip _clip;

  @override
  void initState() {
    super.initState();
    _clip = widget.clip;
  }

  @override
  Widget build(BuildContext context) {
    final maxMs = widget.maxSourceDurationMs > 500
        ? widget.maxSourceDurationMs.toDouble()
        : (_clip.sourceEndMs + 1000).toDouble();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Edit Clip • ${_clip.label}',
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Text(
              'Trim Range: ${(_clip.sourceStartMs / 1000).toStringAsFixed(2)}s → ${(_clip.sourceEndMs / 1000).toStringAsFixed(2)}s',
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
            ),
            RangeSlider(
              min: 0,
              max: maxMs,
              values: RangeValues(
                _clip.sourceStartMs.toDouble().clamp(0, maxMs - 200),
                _clip.sourceEndMs.toDouble().clamp(200, maxMs),
              ),
              onChanged: (r) {
                if (r.end - r.start < 250) return;
                setState(() {
                  _clip = _clip.copyWith(
                    sourceStartMs: r.start.round(),
                    sourceEndMs: r.end.round(),
                  );
                });
              },
            ),
            _rowSlider(
              'Speed',
              _clip.speed,
              0.5,
              2.5,
              '${_clip.speed.toStringAsFixed(2)}x',
              (v) => setState(() => _clip = _clip.copyWith(speed: v)),
            ),
            _rowSlider(
              'Volume',
              _clip.volume,
              0.0,
              2.0,
              '${(_clip.volume * 100).round()}%',
              (v) => setState(() => _clip = _clip.copyWith(volume: v)),
            ),
            _rowSlider(
              'Denoise',
              _clip.noiseReduction,
              0.0,
              1.0,
              '${(_clip.noiseReduction * 100).round()}%',
              (v) => setState(() => _clip = _clip.copyWith(noiseReduction: v)),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  widget.onSave(_clip);
                  Navigator.of(context).pop();
                },
                child: const Text('Save Clip Changes'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rowSlider(
    String label,
    double value,
    double min,
    double max,
    String display,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 68,
          child: Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ),
        Expanded(
          child: Slider(value: value.clamp(min, max), min: min, max: max, onChanged: onChanged),
        ),
        SizedBox(
          width: 48,
          child: Text(display, textAlign: TextAlign.right, style: const TextStyle(fontSize: 11.5)),
        ),
      ],
    );
  }
}
