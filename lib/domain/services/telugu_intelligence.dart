import '../../core/utils/timecode.dart';
import '../models/timeline_models.dart';
import 'universal_romanization_engine.dart';

/// Multilingual & Telugu-specialized subtitle/dialogue intelligence engine for Steeve Flashedits.
///
/// Delegates general Romanization cleanly to `UniversalRomanizationEngine` while
/// preserving Andhra Telugu conversational spellings, dialogue emotion/hook scoring,
/// and styled SRT/ASS subtitle generation across all 6 global display modes.
class TeluguIntelligenceEngine {
  const TeluguIntelligenceEngine({
    UniversalRomanizationEngine? romanizer,
  }) : _romanizer = romanizer ?? const UniversalRomanizationEngine();

  final UniversalRomanizationEngine _romanizer;

  bool containsTeluguScript(String text) {
    return text.codeUnits.any((u) => u >= 0x0C00 && u <= 0x0C7F);
  }

  /// Natural Romanization (uses Andhra lexicon for Telugu, universal rules for other scripts).
  String toRomanTelugu(String input) {
    if (input.trim().isEmpty) return '';
    return _romanizer.romanize(input).text;
  }

  /// Detects emotion, intensity, and hookworthiness of a spoken line in English, Telugu, or other languages.
  TeluguDialogueInsight analyzeDialogueLine(String text) {
    final lower = text.toLowerCase();
    final romanRes = _romanizer.romanize(text);
    final combined = '$lower ${romanRes.text.toLowerCase()}';

    String emotion = 'neutral';
    double score = 0.42;
    bool isHook = false;

    if (RegExp(
      r'(నిజం|షాక్|నమ్మలే|అసలు|ఎప్పుడూ|రహస్యం|nijam|shock|nammale|asalu|rahasyam|secret|never|wait|stop|truth|unbelievable|reveal|aagandi|chudandi|చూడండి|వినండి|vinandi|mystery|twist|ట్విస్ట్|नमस्ते|सच|राज|ரகசியம்)',
    ).hasMatch(combined)) {
      emotion = 'curious';
      score = 0.88;
      isHook = true;
    } else if (RegExp(
      r'(అద్భుతం|సూపర్|భలే|మస్తు|కెవ్వు|సంతోషం|super|bhale|adbhutam|masthu|kevvu|happy|amazing|wow|incredible|love|prem|ప్రేమ|awesome|best)',
    ).hasMatch(combined)) {
      emotion = 'excited';
      score = 0.82;
      isHook = true;
    } else if (RegExp(
      r'(జాగ్రత్త|తప్పు|ప్రమాదం|కోపం|బాధ|నష్టం|jagratta|tappu|danger|warning|mistake|kopam|badha|never do|critical|problem|cheyyakandi|చేయకండి)',
    ).hasMatch(combined)) {
      emotion = 'dramatic';
      score = 0.85;
      isHook = true;
    } else if (combined.contains('?') ||
        RegExp(r'(ఏంటి|ఎలా|ఎందుకు|ఎప్పుడు|ఎవరు|enti|ela|enduku|eppudu|evaru|why|how|what|when|who)')
            .hasMatch(combined)) {
      emotion = 'question';
      score = 0.78;
      isHook = true;
    }

    if (text.contains('!')) {
      score = (score + 0.08).clamp(0.0, 1.0);
    }

    return TeluguDialogueInsight(
      emotion: emotion,
      importanceScore: score,
      isHookCandidate: isHook,
      romanTelugu: romanRes.text,
      detectedScript: romanRes.detectedScript,
      romanizationLimitation: romanRes.limitationNote,
    );
  }

  /// Generates standard UTF-8 `.srt` subtitle content honoring timing offset & mode.
  String buildSrt(
    List<CaptionCue> cues, {
    CaptionDisplayMode mode = CaptionDisplayMode.originalScript,
    int timingOffsetMs = 0,
  }) {
    final sorted = [...cues]..sort((a, b) => a.startMs.compareTo(b.startMs));
    final sb = StringBuffer();
    for (var i = 0; i < sorted.length; i++) {
      final cue = sorted[i];
      final start = (cue.startMs + timingOffsetMs).clamp(0, 86400000);
      final end = (cue.endMs + timingOffsetMs).clamp(start + 100, 86400000);
      sb.writeln('${i + 1}');
      sb.writeln('${Timecode.formatSrt(start)} --> ${Timecode.formatSrt(end)}');
      sb.writeln(cue.displayText(mode));
      sb.writeln();
    }
    return sb.toString();
  }

  /// Generates styled `.ass` subtitle file honoring `SubtitleStyleSpec`
  /// (font family, size, color, position, box, outline, timing offset) for FFmpeg `libass`.
  String buildAss(
    List<CaptionCue> cues, {
    required int playResX,
    required int playResY,
    CaptionDisplayMode mode = CaptionDisplayMode.originalScript,
    SubtitleStyleSpec style = const SubtitleStyleSpec(),
    String fontName = 'Noto Sans Telugu',
    int fontSize = 54,
    int marginV = 180,
  }) {
    final effectiveFont = style.fontFamily.isNotEmpty ? style.fontFamily : fontName;
    final effectiveSize = style.fontSize != 54 ? style.fontSize : fontSize;
    final effectiveMarginV = style.marginV != 180 ? style.marginV : marginV;
    final borderStyle = style.showBackgroundBox ? 3 : 1;
    final boldFlag = style.bold ? -1 : 0;

    final sorted = [...cues]..sort((a, b) => a.startMs.compareTo(b.startMs));
    final sb = StringBuffer()
      ..writeln('[Script Info]')
      ..writeln('Title: Steeve Flashedits Subtitles')
      ..writeln('ScriptType: v4.00+')
      ..writeln('PlayResX: $playResX')
      ..writeln('PlayResY: $playResY')
      ..writeln('WrapStyle: 0')
      ..writeln('ScaledBorderAndShadow: yes')
      ..writeln()
      ..writeln('[V4+ Styles]')
      ..writeln(
        'Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding',
      )
      ..writeln(
        'Style: Default,$effectiveFont,$effectiveSize,${style.assPrimaryColor},&H0023A6F5,&H00101010,&H99000000,$boldFlag,0,0,0,100,100,0,0,$borderStyle,${style.outlineWidth.toStringAsFixed(1)},1.5,${style.position.assAlignment},60,60,$effectiveMarginV,1',
      )
      ..writeln()
      ..writeln('[Events]')
      ..writeln(
        'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text',
      );

    for (final cue in sorted) {
      final start = (cue.startMs + style.timingOffsetMs).clamp(0, 86400000);
      final end = (cue.endMs + style.timingOffsetMs).clamp(start + 100, 86400000);
      final safeText = cue
          .displayText(mode)
          .replaceAll('\r\n', '\n')
          .replaceAll('\n', r'\N')
          .replaceAll('{', r'\{')
          .replaceAll('}', r'\}');
      sb.writeln(
        'Dialogue: 0,${Timecode.formatAss(start)},${Timecode.formatAss(end)},Default,${cue.speaker},0,0,0,,$safeText',
      );
    }
    return sb.toString();
  }
}

class TeluguDialogueInsight {
  const TeluguDialogueInsight({
    required this.emotion,
    required this.importanceScore,
    required this.isHookCandidate,
    required this.romanTelugu,
    this.detectedScript = 'Latin',
    this.romanizationLimitation,
  });

  final String emotion;
  final double importanceScore;
  final bool isHookCandidate;
  final String romanTelugu;
  final String detectedScript;
  final String? romanizationLimitation;
}
