import '../models/editor_enums_and_specs.dart';

class ColorGradePreset {
  const ColorGradePreset({
    required this.id,
    required this.name,
    required this.description,
    required this.spec,
    this.swatchHex = 0xFF64748B,
  });

  final String id;
  final String name;
  final String description;
  final ColorGradeSpec spec;
  final int swatchHex;
}

class ColorGradePresets {
  ColorGradePresets._();

  static const List<ColorGradePreset> all = [
    ColorGradePreset(
      id: 'neutral',
      name: 'Original',
      description: 'Untouched camera colors',
      swatchHex: 0xFF64748B,
      spec: ColorGradeSpec(presetId: 'neutral'),
    ),
    ColorGradePreset(
      id: 'vibrant_andhra',
      name: 'Vibrant Andhra',
      description: 'Rich tropical greens & golden skin tones',
      swatchHex: 0xFFF59E0B,
      spec: ColorGradeSpec(
        presetId: 'vibrant_andhra',
        lutAssetName: 'vibrant_andhra.cube',
        contrast: 1.08,
        saturation: 1.15,
        temperature: 0.14,
        sharpen: 0.25,
      ),
    ),
    ColorGradePreset(
      id: 'teal_orange',
      name: 'Teal & Orange',
      description: 'Blockbuster contrast with cool shadows & warm skin',
      swatchHex: 0xFF0EA5E9,
      spec: ColorGradeSpec(
        presetId: 'teal_orange',
        lutAssetName: 'teal_orange.cube',
        contrast: 1.12,
        saturation: 1.06,
        vignette: 0.18,
      ),
    ),
    ColorGradePreset(
      id: 'warm_cinema',
      name: 'Warm Cinema',
      description: 'Golden filmic roll-off for stories & weddings',
      swatchHex: 0xFFD97706,
      spec: ColorGradeSpec(
        presetId: 'warm_cinema',
        lutAssetName: 'warm_cinema.cube',
        brightness: 0.02,
        contrast: 1.06,
        temperature: 0.22,
        vignette: 0.12,
      ),
    ),
    ColorGradePreset(
      id: 'moody_noir',
      name: 'Moody Noir',
      description: 'High-contrast silver monochrome drama',
      swatchHex: 0xFF94A3B8,
      spec: ColorGradeSpec(
        presetId: 'moody_noir',
        lutAssetName: 'moody_noir.cube',
        contrast: 1.22,
        saturation: 0.0,
        vignette: 0.30,
      ),
    ),
    ColorGradePreset(
      id: 'vintage_film',
      name: 'Vintage 35mm',
      description: 'Matte blacks & nostalgic analog warmth',
      swatchHex: 0xFFB45309,
      spec: ColorGradeSpec(
        presetId: 'vintage_film',
        lutAssetName: 'vintage_film.cube',
        contrast: 0.94,
        saturation: 0.88,
        temperature: 0.18,
        vignette: 0.24,
      ),
    ),
    ColorGradePreset(
      id: 'clean_daylight',
      name: 'Clean Daylight',
      description: 'Balanced broadcast Rec.709 clarity',
      swatchHex: 0xFF38BDF8,
      spec: ColorGradeSpec(
        presetId: 'clean_daylight',
        lutAssetName: 'clean_daylight.cube',
        brightness: 0.02,
        contrast: 1.05,
        saturation: 1.04,
        sharpen: 0.2,
      ),
    ),
  ];

  static ColorGradePreset byId(String id) {
    return all.firstWhere((p) => p.id == id, orElse: () => all.first);
  }
}
