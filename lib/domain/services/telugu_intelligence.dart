import '../../core/utils/timecode.dart';
import '../models/timeline_models.dart';

/// Offline Telugu & Andhra-dialect AI Intelligence Engine.
///
/// Provides:
/// - High-accuracy Unicode Telugu -> Natural Roman Telugu transliteration
///   (tuned for natural Andhra conversational spelling, not robotic ISO-15919)
/// - Telugu script detection
/// - Context, emotion, curiosity & hook candidate scoring for Telugu & Roman Telugu dialogue
/// - SRT and ASS subtitle file generation (Original Telugu, Roman Telugu, or Bilingual)
class TeluguIntelligenceEngine {
  const TeluguIntelligenceEngine();

  /// Returns true if the string contains Telugu Unicode block characters (U+0C00..U+0C7F).
  bool containsTeluguScript(String text) {
    return text.codeUnits.any((u) => u >= 0x0C00 && u <= 0x0C7F);
  }

  /// Normalizes common Andhra Telugu conversational terms & converts Unicode Telugu
  /// into readable English letters (Roman Telugu).
  String toRomanTelugu(String input) {
    if (input.trim().isEmpty) return '';
    if (!containsTeluguScript(input)) return input.trim();

    // Preserve exact whitespace separators while applying Andhra lexicon + transliteration.
    final result = input.splitMapJoin(
      RegExp(r'\S+'),
      onMatch: (m) {
        final token = m.group(0) ?? '';
        final match = RegExp(r'^([^\u0C00-\u0C7F]*)([\u0C00-\u0C7F]+)(.*)$')
            .firstMatch(token);
        if (match == null) return token;

        final prefix = match.group(1) ?? '';
        final teluguWord = match.group(2) ?? '';
        final suffix = match.group(3) ?? '';

        final lexiconHit = _andhraLexicon[teluguWord];
        final roman = lexiconHit ?? _transliterateTeluguWord(teluguWord);
        return '$prefix$roman$suffix';
      },
      onNonMatch: (ws) => ws,
    );

    return _polishRomanSpacing(result);
  }

  String _transliterateTeluguWord(String word) {
    final runes = word.runes.toList();
    final out = StringBuffer();

    for (var i = 0; i < runes.length; i++) {
      final cp = runes[i];
      final next = i + 1 < runes.length ? runes[i + 1] : null;

      // Independent vowels
      if (_vowels.containsKey(cp)) {
        out.write(_vowels[cp]);
        continue;
      }

      // Consonants
      if (_consonants.containsKey(cp)) {
        out.write(_consonants[cp]);
        if (next != null && next == _virama) {
          // Halant suppresses inherent 'a'.
          i++;
        } else if (next != null && _matras.containsKey(next)) {
          out.write(_matras[next]);
          i++;
        } else if (next != null && next == _anusvara) {
          // Inherent 'a' before anusvara.
          out.write('a');
        } else if (i == runes.length - 1) {
          // At word end, Andhra Telugu keeps short vowel slightly softened except for
          // classic endings where dropping inherent 'a' sounds unnatural.
          out.write('a');
        } else {
          out.write('a');
        }
        continue;
      }

      // Anusvara (ం) — assimilate to 'm' before labials (p, ph, b, bh, m) or word end.
      if (cp == _anusvara) {
        final isLabialNext = next != null && _labialConsonants.contains(next);
        out.write(isLabialNext || next == null ? 'm' : 'n');
        continue;
      }

      // Visarga (ః)
      if (cp == _visarga) {
        out.write('ha');
        continue;
      }

      // Standalone matra (rare malformed input)
      if (_matras.containsKey(cp)) {
        out.write(_matras[cp]);
        continue;
      }

      // Telugu numerals
      if (cp >= 0x0C66 && cp <= 0x0C6F) {
        out.write((cp - 0x0C66).toString());
        continue;
      }

      if (cp != _virama) {
        out.writeCharCode(cp);
      }
    }

    return out.toString();
  }

  String _polishRomanSpacing(String text) {
    return text
        .replaceAll(RegExp(r'aa+'), 'aa')
        .replaceAll(RegExp(r'ee+'), 'ee')
        .replaceAll(RegExp(r'oo+'), 'oo')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
  }

  /// Detects emotion, Andhra slang/intensity, and hookworthiness of a spoken line.
  TeluguDialogueInsight analyzeDialogueLine(String text) {
    final lower = text.toLowerCase();
    final roman = containsTeluguScript(text) ? toRomanTelugu(text).toLowerCase() : lower;
    final combined = '$lower $roman';

    String emotion = 'neutral';
    double score = 0.42;
    bool isHook = false;

    if (RegExp(
      r'(నిజం|షాక్|నమ్మలే|అసలు|ఎప్పుడూ|రహస్యం|nijam|shock|nammale|asalu|rahasyam|secret|never|wait|stop|aagandi|chudandi|చూడండి|వినండి|vinandi|mystery|twist|ట్విస్ట్)',
    ).hasMatch(combined)) {
      emotion = 'curious';
      score = 0.88;
      isHook = true;
    } else if (RegExp(
      r'(అద్భుతం|సూపర్|భలే|మస్తు|కెవ్వు|సంతోషం|అదరగొ|super|bhale|adbhutam|masthu|kevvu|happy|amazing|wow|love|prem|ప్రేమ)',
    ).hasMatch(combined)) {
      emotion = 'excited';
      score = 0.82;
      isHook = true;
    } else if (RegExp(
      r'(జాగ్రత్త|తప్పు|ప్రమాదం|కోపం|బాధ|నష్టం|jagratta|tappu|danger|warning|mistake|kopam|badha|never do|cheyyakandi|చేయకండి)',
    ).hasMatch(combined)) {
      emotion = 'dramatic';
      score = 0.85;
      isHook = true;
    } else if (combined.contains('?') ||
        RegExp(r'(ఏంటి|ఎలా|ఎందుకు|ఎప్పుడు|ఎవరు|enti|ela|enduku|eppudu|evaru|why|how|what)')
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
      romanTelugu: containsTeluguScript(text) ? toRomanTelugu(text) : text,
    );
  }

  /// Generates standard UTF-8 `.srt` subtitle content.
  String buildSrt(
    List<CaptionCue> cues, {
    CaptionDisplayMode mode = CaptionDisplayMode.originalScript,
  }) {
    final sorted = [...cues]..sort((a, b) => a.startMs.compareTo(b.startMs));
    final sb = StringBuffer();
    for (var i = 0; i < sorted.length; i++) {
      final cue = sorted[i];
      sb.writeln('${i + 1}');
      sb.writeln(
        '${Timecode.formatSrt(cue.startMs)} --> ${Timecode.formatSrt(cue.endMs)}',
      );
      sb.writeln(cue.displayText(mode));
      sb.writeln();
    }
    return sb.toString();
  }

  /// Generates styled `.ass` subtitle file configured with Noto Sans Telugu font
  /// so FFmpeg `libass` burns crisp Telugu & Roman Telugu captions cleanly offline.
  String buildAss(
    List<CaptionCue> cues, {
    required int playResX,
    required int playResY,
    CaptionDisplayMode mode = CaptionDisplayMode.originalScript,
    String fontName = 'Noto Sans Telugu',
    int fontSize = 54,
    int marginV = 180,
  }) {
    final sorted = [...cues]..sort((a, b) => a.startMs.compareTo(b.startMs));
    final sb = StringBuffer()
      ..writeln('[Script Info]')
      ..writeln('Title: KalaCut AI Subtitles')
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
        'Style: Default,$fontName,$fontSize,&H00FFFFFF,&H0023A6F5,&H00101010,&H80000000,-1,0,0,0,100,100,0,0,1,3.5,1.5,2,60,60,$marginV,1',
      )
      ..writeln()
      ..writeln('[Events]')
      ..writeln(
        'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text',
      );

    for (final cue in sorted) {
      final safeText = cue
          .displayText(mode)
          .replaceAll('\r\n', '\n')
          .replaceAll('\n', r'\N')
          .replaceAll('{', r'\{')
          .replaceAll('}', r'\}');
      sb.writeln(
        'Dialogue: 0,${Timecode.formatAss(cue.startMs)},${Timecode.formatAss(cue.endMs)},Default,${cue.speaker},0,0,0,,$safeText',
      );
    }
    return sb.toString();
  }

  static const int _virama = 0x0C4D;
  static const int _anusvara = 0x0C02;
  static const int _visarga = 0x0C03;

  static const Set<int> _labialConsonants = {
    0x0C2A, // ప
    0x0C2B, // ఫ
    0x0C2C, // బ
    0x0C2D, // భ
    0x0C2E, // మ
  };

  static const Map<int, String> _vowels = {
    0x0C05: 'a',
    0x0C06: 'aa',
    0x0C07: 'i',
    0x0C08: 'ee',
    0x0C09: 'u',
    0x0C0A: 'oo',
    0x0C0B: 'ru',
    0x0C0E: 'e',
    0x0C0F: 'ee',
    0x0C10: 'ai',
    0x0C12: 'o',
    0x0C13: 'oo',
    0x0C14: 'au',
  };

  static const Map<int, String> _matras = {
    0x0C3E: 'aa',
    0x0C3F: 'i',
    0x0C40: 'ee',
    0x0C41: 'u',
    0x0C42: 'oo',
    0x0C43: 'ru',
    0x0C44: 'roo',
    0x0C46: 'e',
    0x0C47: 'ee',
    0x0C48: 'ai',
    0x0C4A: 'o',
    0x0C4B: 'oo',
    0x0C4C: 'au',
  };

  static const Map<int, String> _consonants = {
    0x0C15: 'k',
    0x0C16: 'kh',
    0x0C17: 'g',
    0x0C18: 'gh',
    0x0C19: 'ng',
    0x0C1A: 'ch',
    0x0C1B: 'chh',
    0x0C1C: 'j',
    0x0C1D: 'jh',
    0x0C1E: 'ny',
    0x0C1F: 't',
    0x0C20: 'th',
    0x0C21: 'd',
    0x0C22: 'dh',
    0x0C23: 'n',
    0x0C24: 't',
    0x0C25: 'th',
    0x0C26: 'd',
    0x0C27: 'dh',
    0x0C28: 'n',
    0x0C2A: 'p',
    0x0C2B: 'ph',
    0x0C2C: 'b',
    0x0C2D: 'bh',
    0x0C2E: 'm',
    0x0C2F: 'y',
    0x0C30: 'r',
    0x0C31: 'r',
    0x0C32: 'l',
    0x0C33: 'l',
    0x0C35: 'v',
    0x0C36: 'sh',
    0x0C37: 'sh',
    0x0C38: 's',
    0x0C39: 'h',
    0x0C58: 'ts',
    0x0C59: 'dz',
  };

  /// Natural conversational Andhra Telugu spellings for high-frequency words.
  static const Map<String, String> _andhraLexicon = {
    'నమస్కారం': 'Namaskaram',
    'అందరికీ': 'andariki',
    'హలో': 'hello',
    'ఏంటి': 'enti',
    'ఏమిటి': 'emiti',
    'ఎలా': 'ela',
    'ఎందుకు': 'enduku',
    'ఎప్పుడు': 'eppudu',
    'ఎక్కడ': 'ekkada',
    'ఎవరు': 'evaru',
    'ఉన్నారు': 'unnaru',
    'ఉన్నాను': 'unnanu',
    'ఉంది': 'undi',
    'లేదు': 'ledu',
    'అవును': 'avunu',
    'కాదు': 'kaadu',
    'చాలా': 'chala',
    'బాగుంది': 'bagundi',
    'మంచిది': 'manchidi',
    'చెప్పండి': 'cheppandi',
    'చూడండి': 'chudandi',
    'వినండి': 'vinandi',
    'ఆగండి': 'aagandi',
    'చేయండి': 'cheyandi',
    'చేయకండి': 'cheyyakandi',
    'తెలుసా': 'telusa',
    'తెలియదు': 'teliyadu',
    'తెలుగు': 'Telugu',
    'ఆంధ్ర': 'Andhra',
    'విషయం': 'vishayam',
    'నిజం': 'nijam',
    'అసలు': 'asalu',
    'ఈరోజు': 'ee roju',
    'ఇప్పుడు': 'ippudu',
    'తర్వాత': 'tarvata',
    'మొదలు': 'modalu',
    'పూర్తి': 'poorthi',
    'భలే': 'bhale',
    'అద్భుతం': 'adbhutam',
    'సూపర్': 'super',
    'మస్తు': 'masthu',
    'ధన్యవాదాలు': 'dhanyavadalu',
    'మీరు': 'meeru',
    'నేను': 'nenu',
    'మనం': 'manam',
    'వాళ్ళు': 'vallu',
    'ఇది': 'idi',
    'అది': 'adi',
    'కథ': 'katha',
    'వీడియో': 'video',
    'ఫోటో': 'photo',
    'మ్యూజిక్': 'music',
    'సంగీతం': 'sangeetam',
    'ప్రేమ': 'prema',
    'ఆనందం': 'aanandam',
    'సంతోషం': 'santosham',
    'రహస్యం': 'rahasyam',
    'జాగ్రత్త': 'jagratta',
    'తప్పు': 'tappu',
    'కానీ': 'kaani',
    'అంటే': 'ante',
    'కొంచెం': 'konchem',
    'మొత్తం': 'mottam',
    'అంతే': 'anthe',
    'మళ్ళీ': 'malli',
    'రండి': 'randi',
    'వెళ్ళండి': 'vellandi',
    'ఇక్కడే': 'ikkade',
    'అక్కడే': 'akkade',
    'అబ్బాయి': 'abbayi',
    'అమ్మాయి': 'ammayi',
    'అమ్మ': 'amma',
    'నాన్న': 'nanna',
    'అన్న': 'anna',
    'అక్క': 'akka',
    'తమ్ముడు': 'tammudu',
    'స్నేహితులు': 'snehitulu',
    'రోజు': 'roju',
    'సమయం': 'samayam',
    'ప్రపంచం': 'prapancham',
    'భారతదేశం': 'Bharatadesam',
    'విశాఖపట్నం': 'Visakhapatnam',
    'విజయవాడ': 'Vijayawada',
    'తిరుపతి': 'Tirupati',
    'గుంటూరు': 'Guntur',
    'హైదరాబాద్': 'Hyderabad',
    'రాజమండ్రి': 'Rajahmundry',
    'కాకినాడ': 'Kakinada',
    'నెల్లూరు': 'Nellore',
  };
}

class TeluguDialogueInsight {
  const TeluguDialogueInsight({
    required this.emotion,
    required this.importanceScore,
    required this.isHookCandidate,
    required this.romanTelugu,
  });

  final String emotion;
  final double importanceScore;
  final bool isHookCandidate;
  final String romanTelugu;
}
