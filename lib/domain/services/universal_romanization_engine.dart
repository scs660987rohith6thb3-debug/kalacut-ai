/// Result returned by UniversalRomanizationEngine.
/// Explicitly separates successful transliteration from honest limitations
/// (e.g., Chinese Hanzi or unseen Japanese Kanji without an external dictionary).
class RomanizationResult {
  const RomanizationResult({
    required this.text,
    required this.detectedScript,
    required this.isComplete,
    this.limitationNote,
  });

  final String text;
  final String detectedScript;
  final bool isComplete;
  final String? limitationNote;
}

/// Modular Universal Romanization (Transliteration) Engine for Steeve Flashedits.
///
/// NOTE: Romanization is STRICTLY transliteration (pronunciation in Latin letters),
/// NOT translation. Translation lives separately in `TranslationEngine`.
///
/// Supported rule-based + lexicon scripts:
/// - Telugu (`నమస్కారం` -> `Namaskaram`)
/// - Hindi / Marathi Devanagari (`नमस्ते` -> `Namaste`)
/// - Tamil (`வணக்கம்` -> `Vanakkam`)
/// - Kannada (`ನಮಸ್ಕಾರ` -> `Namaskara`)
/// - Malayalam (`നമസ്കാരം` -> `Namaskaram`)
/// - Bengali (`নমস্কার` -> `Namaskar`)
/// - Gujarati (`નમસ્તે` -> `Namaste`)
/// - Punjabi Gurmukhi (`ਸਤ ਸ੍ਰੀ ਅਕਾਲ` -> `Sat sri akal`)
/// - Urdu / Arabic (`مرحبا` -> `Marhaban`)
/// - Japanese Hiragana / Katakana + common phrases (`こんにちは` -> `Konnichiwa`)
/// - Korean Hangul algorithmic Revised Romanization (`안녕하세요` -> `Annyeonghaseyo`)
/// - Russian Cyrillic (`Привет` -> `Privet`)
///
/// Honestly reports limitations for Chinese Hanzi or unseen Japanese Kanji
/// rather than fabricating fake pronunciation.
class UniversalRomanizationEngine {
  const UniversalRomanizationEngine();

  /// Detects dominant non-Latin script in [text].
  String detectScript(String text) {
    for (final cp in text.runes) {
      if (cp >= 0x0C00 && cp <= 0x0C7F) return 'Telugu';
      if (cp >= 0x0900 && cp <= 0x097F) return 'Devanagari';
      if (cp >= 0x0B80 && cp <= 0x0BFF) return 'Tamil';
      if (cp >= 0x0C80 && cp <= 0x0CFF) return 'Kannada';
      if (cp >= 0x0D00 && cp <= 0x0D7F) return 'Malayalam';
      if (cp >= 0x0980 && cp <= 0x09FF) return 'Bengali';
      if (cp >= 0x0A80 && cp <= 0x0AFF) return 'Gujarati';
      if (cp >= 0x0A00 && cp <= 0x0A7F) return 'Gurmukhi';
      if (cp >= 0x0600 && cp <= 0x06FF) return 'Arabic';
      if ((cp >= 0x3040 && cp <= 0x309F) || (cp >= 0x30A0 && cp <= 0x30FF)) {
        return 'Japanese';
      }
      if (cp >= 0xAC00 && cp <= 0xD7AF) return 'Korean';
      if (cp >= 0x0400 && cp <= 0x04FF) return 'Cyrillic';
      if (cp >= 0x4E00 && cp <= 0x9FFF) return 'Chinese/Kanji';
    }
    return 'Latin';
  }

  /// Transliterates mixed-language text token-by-token preserving punctuation,
  /// whitespace, Latin words, and Unicode characters that cannot be safely Romanized.
  RomanizationResult romanize(String input, {String? languageHint}) {
    if (input.trim().isEmpty) {
      return const RomanizationResult(
        text: '',
        detectedScript: 'Latin',
        isComplete: true,
      );
    }

    final script = detectScript(input);
    if (script == 'Latin') {
      return RomanizationResult(
        text: input,
        detectedScript: 'Latin',
        isComplete: true,
      );
    }

    bool hasUnmappedHanzi = false;
    final out = input.splitMapJoin(
      RegExp(r'\S+'),
      onMatch: (m) {
        final token = m.group(0) ?? '';
        // Strip leading/trailing common punctuation to match clean word lexicons.
        final pMatch =
            RegExp(r'^([(\[{"“‘\x27¿¡]*)(.+?)([)\]}"”’\x27,.!?;:।؟،。！？]*)$')
                .firstMatch(token);
        final prefix = pMatch?.group(1) ?? '';
        final core = pMatch?.group(2) ?? token;
        final suffix = pMatch?.group(3) ?? '';

        // 1. Exact phrase/word lexicon hit for natural native spellings.
        final hit = _commonWordLexicon[core];
        if (hit != null) return '$prefix$hit$suffix';

        // 2. Per-character / per-script conversion supporting mixed code-switching.
        final converted = _transliterateMixedToken(
          core,
          languageHint: languageHint,
          onUnmappedHanzi: () => hasUnmappedHanzi = true,
        );
        return '$prefix$converted$suffix';
      },
      onNonMatch: (ws) => ws,
    );

    final polished = _polish(out);
    if (hasUnmappedHanzi) {
      final isJapanese = script == 'Japanese' || languageHint == 'ja';
      return RomanizationResult(
        text: polished,
        detectedScript: isJapanese ? 'Japanese' : 'Chinese/Kanji',
        isComplete: false,
        limitationNote: isJapanese
            ? 'Hiragana/Katakana converted via Hepburn rules; unseen Kanji preserved verbatim (no bundled Kanji dictionary).'
            : 'Chinese Hanzi preserved verbatim — offline Pinyin requires an external Unihan/Pinyin dictionary pack.',
      );
    }

    return RomanizationResult(
      text: polished,
      detectedScript: script,
      isComplete: true,
    );
  }

  String _transliterateMixedToken(
    String token, {
    String? languageHint,
    required void Function() onUnmappedHanzi,
  }) {
    final runes = token.runes.toList();
    final sb = StringBuffer();

    var i = 0;
    while (i < runes.length) {
      final cp = runes[i];

      // Telugu block
      if (cp >= 0x0C00 && cp <= 0x0C7F) {
        final end = _consumeRange(runes, i, 0x0C00, 0x0C7F);
        sb.write(_indicRun(runes.sublist(i, end), _teluguVowels, _teluguMatras,
            _teluguCons, 0x0C4D, 0x0C02, 0x0C03, 0x0C66,
            labials: const {0x0C2A, 0x0C2B, 0x0C2C, 0x0C2D, 0x0C2E}));
        i = end;
        continue;
      }
      // Devanagari (Hindi / Marathi)
      if (cp >= 0x0900 && cp <= 0x097F) {
        final end = _consumeRange(runes, i, 0x0900, 0x097F);
        sb.write(_indicRun(runes.sublist(i, end), _devaVowels, _devaMatras,
            _devaCons, 0x094D, 0x0902, 0x0903, 0x0966,
            dropFinalSchwa: true,
            labials: const {0x092A, 0x092B, 0x092C, 0x092D, 0x092E}));
        i = end;
        continue;
      }
      // Tamil
      if (cp >= 0x0B80 && cp <= 0x0BFF) {
        final end = _consumeRange(runes, i, 0x0B80, 0x0BFF);
        sb.write(_indicRun(runes.sublist(i, end), _tamilVowels, _tamilMatras,
            _tamilCons, 0x0BCD, 0x0B82, 0x0B83, 0x0BE6,
            labials: const {0x0BAA, 0x0BAE}));
        i = end;
        continue;
      }
      // Kannada
      if (cp >= 0x0C80 && cp <= 0x0CFF) {
        final end = _consumeRange(runes, i, 0x0C80, 0x0CFF);
        sb.write(_indicRun(runes.sublist(i, end), _knVowels, _knMatras,
            _knCons, 0x0CCD, 0x0C82, 0x0C83, 0x0CE6,
            labials: const {0x0CAA, 0x0CAB, 0x0CAC, 0x0CAD, 0x0CAE}));
        i = end;
        continue;
      }
      // Malayalam
      if (cp >= 0x0D00 && cp <= 0x0D7F) {
        final end = _consumeRange(runes, i, 0x0D00, 0x0D7F);
        sb.write(_indicRun(runes.sublist(i, end), _mlVowels, _mlMatras,
            _mlCons, 0x0D4D, 0x0D02, 0x0D03, 0x0D66,
            labials: const {0x0D2A, 0x0D2B, 0x0D2C, 0x0D2D, 0x0D2E}));
        i = end;
        continue;
      }
      // Bengali
      if (cp >= 0x0980 && cp <= 0x09FF) {
        final end = _consumeRange(runes, i, 0x0980, 0x09FF);
        sb.write(_indicRun(runes.sublist(i, end), _bnVowels, _bnMatras,
            _bnCons, 0x09CD, 0x0982, 0x0983, 0x09E6,
            dropFinalSchwa: true,
            labials: const {0x09AA, 0x09AB, 0x09AC, 0x09AD, 0x09AE}));
        i = end;
        continue;
      }
      // Gujarati
      if (cp >= 0x0A80 && cp <= 0x0AFF) {
        final end = _consumeRange(runes, i, 0x0A80, 0x0AFF);
        sb.write(_indicRun(runes.sublist(i, end), _guVowels, _guMatras,
            _guCons, 0x0ACD, 0x0A82, 0x0A83, 0x0AE6,
            dropFinalSchwa: true,
            labials: const {0x0AAA, 0x0AAB, 0x0AAC, 0x0AAD, 0x0AAE}));
        i = end;
        continue;
      }
      // Gurmukhi (Punjabi)
      if (cp >= 0x0A00 && cp <= 0x0A7F) {
        final end = _consumeRange(runes, i, 0x0A00, 0x0A7F);
        sb.write(_indicRun(runes.sublist(i, end), _paVowels, _paMatras,
            _paCons, 0x0A4D, 0x0A02, 0x0A03, 0x0A66,
            dropFinalSchwa: true,
            labials: const {0x0A2A, 0x0A2B, 0x0A2C, 0x0A2D, 0x0A2E}));
        i = end;
        continue;
      }
      // Arabic / Urdu
      if (cp >= 0x0600 && cp <= 0x06FF) {
        final mapped = _arabicMap[cp];
        sb.write(mapped ?? '');
        i++;
        continue;
      }
      // Japanese Hiragana / Katakana
      if ((cp >= 0x3040 && cp <= 0x309F) || (cp >= 0x30A0 && cp <= 0x30FF)) {
        // Check 2-character palatal digraphs (e.g., きゃ -> kya)
        if (i + 1 < runes.length) {
          final pair = String.fromCharCodes([cp, runes[i + 1]]);
          if (_jpDigraphs.containsKey(pair)) {
            sb.write(_jpDigraphs[pair]);
            i += 2;
            continue;
          }
        }
        final ch = String.fromCharCode(cp);
        // Handle small tsu gemination
        if ((ch == 'っ' || ch == 'ッ') && i + 1 < runes.length) {
          final nextRom = _jpKana[String.fromCharCode(runes[i + 1])] ?? '';
          if (nextRom.isNotEmpty) sb.write(nextRom[0]);
          i++;
          continue;
        }
        sb.write(_jpKana[ch] ?? ch);
        i++;
        continue;
      }
      // Korean Hangul syllable decomposition (U+AC00..U+D7A3)
      if (cp >= 0xAC00 && cp <= 0xD7A3) {
        final sIndex = cp - 0xAC00;
        final lead = sIndex ~/ 588;
        final vowel = (sIndex % 588) ~/ 28;
        final trail = sIndex % 28;
        sb.write(_koLeads[lead]);
        sb.write(_koVowels[vowel]);
        sb.write(_koTrails[trail]);
        i++;
        continue;
      }
      // Cyrillic (Russian)
      if (cp >= 0x0400 && cp <= 0x04FF) {
        sb.write(_cyrillicMap[cp] ?? String.fromCharCode(cp));
        i++;
        continue;
      }
      // Chinese Hanzi / Japanese Kanji (preserve honestly — no fake output!)
      if (cp >= 0x4E00 && cp <= 0x9FFF) {
        onUnmappedHanzi();
        sb.writeCharCode(cp);
        i++;
        continue;
      }

      sb.writeCharCode(cp);
      i++;
    }

    return sb.toString();
  }

  int _consumeRange(List<int> runes, int start, int lo, int hi) {
    var i = start;
    while (i < runes.length && runes[i] >= lo && runes[i] <= hi) {
      i++;
    }
    return i;
  }

  String _indicRun(
    List<int> runes,
    Map<int, String> vowels,
    Map<int, String> matras,
    Map<int, String> cons,
    int virama,
    int anusvara,
    int visarga,
    int zeroDigit, {
    bool dropFinalSchwa = false,
    Set<int> labials = const {},
  }) {
    final sb = StringBuffer();
    for (var i = 0; i < runes.length; i++) {
      final cp = runes[i];
      final next = i + 1 < runes.length ? runes[i + 1] : null;
      if (vowels.containsKey(cp)) {
        sb.write(vowels[cp]);
      } else if (cons.containsKey(cp)) {
        sb.write(cons[cp]);
        if (next == virama) {
          i++;
        } else if (next != null && matras.containsKey(next)) {
          sb.write(matras[next]);
          i++;
        } else if (dropFinalSchwa && i == runes.length - 1 && runes.length > 1) {
          // Drop trailing inherent schwa in Hindi/Marathi/Bengali/Gujarati/Punjabi.
        } else {
          sb.write('a');
        }
      } else if (cp == anusvara) {
        sb.write((next == null || labials.contains(next)) ? 'm' : 'n');
      } else if (cp == visarga) {
        sb.write('h');
      } else if (matras.containsKey(cp)) {
        sb.write(matras[cp]);
      } else if (cp >= zeroDigit && cp <= zeroDigit + 9) {
        sb.write((cp - zeroDigit).toString());
      } else if (cp != virama) {
        sb.writeCharCode(cp);
      }
    }
    return sb.toString();
  }

  String _polish(String text) {
    return text
        .replaceAll(RegExp(r'aaa+'), 'aa')
        .replaceAll(RegExp(r'eee+'), 'ee')
        .replaceAll(RegExp(r'ooo+'), 'oo')
        .replaceAll(RegExp(r' {2,}'), ' ')
        .trim();
  }

  // --- Natural conversational word lexicons (common greetings & phrases across scripts) ---
  static const Map<String, String> _commonWordLexicon = {
    // Telugu
    'నమస్కారం': 'Namaskaram',
    'అందరికీ': 'andariki',
    'ఏంటి': 'enti',
    'ఎలా': 'ela',
    'ఉన్నారు': 'unnaru',
    'ఉంది': 'undi',
    'చాలా': 'chala',
    'బాగుంది': 'bagundi',
    'ఈరోజు': 'ee roju',
    'ధన్యవాదాలు': 'dhanyavadalu',
    'నిజం': 'nijam',
    'అసలు': 'asalu',
    'తెలుగు': 'Telugu',
    'సూపర్': 'super',
    'భలే': 'bhale',
    'చూడండి': 'chudandi',
    'వినండి': 'vinandi',
    'చెప్పండి': 'cheppandi',
    'అవును': 'avunu',
    'కాదు': 'kaadu',
    'లేదు': 'ledu',
    // Hindi / Marathi
    'नमस्ते': 'Namaste',
    'धन्यवाद': 'Dhanyavaad',
    'कैसे': 'kaise',
    'बहुत': 'bahut',
    'अच्छा': 'achha',
    // Tamil
    'வணக்கம்': 'Vanakkam',
    'நன்றி': 'Nandri',
    'எப்படி': 'eppadi',
    'நல்லா': 'nalla',
    // Kannada
    'ನಮಸ್ಕಾರ': 'Namaskara',
    'ಧನ್ಯವಾದಗಳು': 'Dhanyavadagalu',
    // Malayalam
    'നമസ്കാരം': 'Namaskaram',
    'നന്ദി': 'Nandi',
    // Bengali
    'নমস্কার': 'Namaskar',
    'ধন্যবাদ': 'Dhanyabad',
    // Gujarati
    'નમસ્તે': 'Namaste',
    // Punjabi
    'ਸਤ': 'Sat',
    'ਸ੍ਰੀ': 'sri',
    'ਅਕਾਲ': 'akal',
    // Arabic / Urdu
    'مرحبا': 'Marhaban',
    'شكرا': 'Shukran',
    'سلام': 'Salaam',
    'السلام': 'As-salam',
    'عليكم': 'alaykum',
    // Japanese common greetings
    'こんにちは': 'Konnichiwa',
    'ありがとう': 'Arigatou',
    'おはようございます': 'Ohayou gozaimasu',
    'こんばんは': 'Konbanwa',
    'さようなら': 'Sayounara',
    // Korean common greetings
    '안녕하세요': 'Annyeonghaseyo',
    '감사합니다': 'Gamsahamnida',
  };

  // --- Telugu tables ---
  static const Map<int, String> _teluguVowels = {
    0x0C05: 'a', 0x0C06: 'aa', 0x0C07: 'i', 0x0C08: 'ee', 0x0C09: 'u',
    0x0C0A: 'oo', 0x0C0B: 'ru', 0x0C0E: 'e', 0x0C0F: 'ee', 0x0C10: 'ai',
    0x0C12: 'o', 0x0C13: 'oo', 0x0C14: 'au',
  };
  static const Map<int, String> _teluguMatras = {
    0x0C3E: 'aa', 0x0C3F: 'i', 0x0C40: 'ee', 0x0C41: 'u', 0x0C42: 'oo',
    0x0C43: 'ru', 0x0C46: 'e', 0x0C47: 'ee', 0x0C48: 'ai', 0x0C4A: 'o',
    0x0C4B: 'oo', 0x0C4C: 'au',
  };
  static const Map<int, String> _teluguCons = {
    0x0C15: 'k', 0x0C16: 'kh', 0x0C17: 'g', 0x0C18: 'gh', 0x0C19: 'ng',
    0x0C1A: 'ch', 0x0C1B: 'chh', 0x0C1C: 'j', 0x0C1D: 'jh', 0x0C1E: 'ny',
    0x0C1F: 't', 0x0C20: 'th', 0x0C21: 'd', 0x0C22: 'dh', 0x0C23: 'n',
    0x0C24: 't', 0x0C25: 'th', 0x0C26: 'd', 0x0C27: 'dh', 0x0C28: 'n',
    0x0C2A: 'p', 0x0C2B: 'ph', 0x0C2C: 'b', 0x0C2D: 'bh', 0x0C2E: 'm',
    0x0C2F: 'y', 0x0C30: 'r', 0x0C31: 'r', 0x0C32: 'l', 0x0C33: 'l',
    0x0C35: 'v', 0x0C36: 'sh', 0x0C37: 'sh', 0x0C38: 's', 0x0C39: 'h',
  };

  // --- Devanagari (Hindi/Marathi) ---
  static const Map<int, String> _devaVowels = {
    0x0905: 'a', 0x0906: 'aa', 0x0907: 'i', 0x0908: 'ee', 0x0909: 'u',
    0x090A: 'oo', 0x090B: 'ri', 0x090F: 'e', 0x0910: 'ai', 0x0913: 'o',
    0x0914: 'au',
  };
  static const Map<int, String> _devaMatras = {
    0x093E: 'aa', 0x093F: 'i', 0x0940: 'ee', 0x0941: 'u', 0x0942: 'oo',
    0x0943: 'ri', 0x0947: 'e', 0x0948: 'ai', 0x094B: 'o', 0x094C: 'au',
  };
  static const Map<int, String> _devaCons = {
    0x0915: 'k', 0x0916: 'kh', 0x0917: 'g', 0x0918: 'gh', 0x0919: 'ng',
    0x091A: 'ch', 0x091B: 'chh', 0x091C: 'j', 0x091D: 'jh', 0x091E: 'ny',
    0x091F: 't', 0x0920: 'th', 0x0921: 'd', 0x0922: 'dh', 0x0923: 'n',
    0x0924: 't', 0x0925: 'th', 0x0926: 'd', 0x0927: 'dh', 0x0928: 'n',
    0x092A: 'p', 0x092B: 'ph', 0x092C: 'b', 0x092D: 'bh', 0x092E: 'm',
    0x092F: 'y', 0x0930: 'r', 0x0932: 'l', 0x0933: 'l', 0x0935: 'v',
    0x0936: 'sh', 0x0937: 'sh', 0x0938: 's', 0x0939: 'h',
  };

  // --- Tamil ---
  static const Map<int, String> _tamilVowels = {
    0x0B85: 'a', 0x0B86: 'aa', 0x0B87: 'i', 0x0B88: 'ee', 0x0B89: 'u',
    0x0B8A: 'oo', 0x0B8E: 'e', 0x0B8F: 'ee', 0x0B90: 'ai', 0x0B92: 'o',
    0x0B93: 'oo', 0x0B94: 'au',
  };
  static const Map<int, String> _tamilMatras = {
    0x0BBE: 'aa', 0x0BBF: 'i', 0x0BC0: 'ee', 0x0BC1: 'u', 0x0BC2: 'oo',
    0x0BC6: 'e', 0x0BC7: 'ee', 0x0BC8: 'ai', 0x0BCA: 'o', 0x0BCB: 'oo',
    0x0BCC: 'au',
  };
  static const Map<int, String> _tamilCons = {
    0x0B95: 'k', 0x0B99: 'ng', 0x0B9A: 'ch', 0x0B9C: 'j', 0x0B9E: 'ny',
    0x0B9F: 't', 0x0BA3: 'n', 0x0BA4: 't', 0x0BA8: 'n', 0x0BA9: 'n',
    0x0BAA: 'p', 0x0BAE: 'm', 0x0BAF: 'y', 0x0BB0: 'r', 0x0BB1: 'r',
    0x0BB2: 'l', 0x0BB3: 'l', 0x0BB4: 'zh', 0x0BB5: 'v', 0x0BB7: 'sh',
    0x0BB8: 's', 0x0BB9: 'h',
  };

  // --- Kannada ---
  static const Map<int, String> _knVowels = {
    0x0C85: 'a', 0x0C86: 'aa', 0x0C87: 'i', 0x0C88: 'ee', 0x0C89: 'u',
    0x0C8A: 'oo', 0x0C8E: 'e', 0x0C8F: 'ee', 0x0C90: 'ai', 0x0C92: 'o',
    0x0C93: 'oo', 0x0C94: 'au',
  };
  static const Map<int, String> _knMatras = {
    0x0CBE: 'aa', 0x0CBF: 'i', 0x0CC0: 'ee', 0x0CC1: 'u', 0x0CC2: 'oo',
    0x0CC6: 'e', 0x0CC7: 'ee', 0x0CC8: 'ai', 0x0CCA: 'o', 0x0CCB: 'oo',
    0x0CCC: 'au',
  };
  static const Map<int, String> _knCons = {
    0x0C95: 'k', 0x0C96: 'kh', 0x0C97: 'g', 0x0C98: 'gh', 0x0C9A: 'ch',
    0x0C9C: 'j', 0x0C9F: 't', 0x0CA1: 'd', 0x0CA3: 'n', 0x0CA4: 't',
    0x0CA5: 'th', 0x0CA6: 'd', 0x0CA7: 'dh', 0x0CA8: 'n', 0x0CAA: 'p',
    0x0CAB: 'ph', 0x0CAC: 'b', 0x0CAD: 'bh', 0x0CAE: 'm', 0x0CAF: 'y',
    0x0CB0: 'r', 0x0CB2: 'l', 0x0CB3: 'l', 0x0CB5: 'v', 0x0CB6: 'sh',
    0x0CB7: 'sh', 0x0CB8: 's', 0x0CB9: 'h',
  };

  // --- Malayalam ---
  static const Map<int, String> _mlVowels = {
    0x0D05: 'a', 0x0D06: 'aa', 0x0D07: 'i', 0x0D08: 'ee', 0x0D09: 'u',
    0x0D0A: 'oo', 0x0D0E: 'e', 0x0D0F: 'ee', 0x0D10: 'ai', 0x0D12: 'o',
    0x0D13: 'oo', 0x0D14: 'au',
  };
  static const Map<int, String> _mlMatras = {
    0x0D3E: 'aa', 0x0D3F: 'i', 0x0D40: 'ee', 0x0D41: 'u', 0x0D42: 'oo',
    0x0D46: 'e', 0x0D47: 'ee', 0x0D48: 'ai', 0x0D4A: 'o', 0x0D4B: 'oo',
    0x0D4C: 'au',
  };
  static const Map<int, String> _mlCons = {
    0x0D15: 'k', 0x0D16: 'kh', 0x0D17: 'g', 0x0D1A: 'ch', 0x0D1C: 'j',
    0x0D1F: 't', 0x0D21: 'd', 0x0D23: 'n', 0x0D24: 't', 0x0D25: 'th',
    0x0D26: 'd', 0x0D27: 'dh', 0x0D28: 'n', 0x0D2A: 'p', 0x0D2B: 'ph',
    0x0D2C: 'b', 0x0D2D: 'bh', 0x0D2E: 'm', 0x0D2F: 'y', 0x0D30: 'r',
    0x0D31: 'r', 0x0D32: 'l', 0x0D33: 'l', 0x0D35: 'v', 0x0D36: 'sh',
    0x0D37: 'sh', 0x0D38: 's', 0x0D39: 'h',
  };

  // --- Bengali ---
  static const Map<int, String> _bnVowels = {
    0x0985: 'a', 0x0986: 'aa', 0x0987: 'i', 0x0988: 'ee', 0x0989: 'u',
    0x098A: 'oo', 0x098F: 'e', 0x0990: 'ai', 0x0993: 'o', 0x0994: 'au',
  };
  static const Map<int, String> _bnMatras = {
    0x09BE: 'aa', 0x09BF: 'i', 0x09C0: 'ee', 0x09C1: 'u', 0x09C2: 'oo',
    0x09C7: 'e', 0x09C8: 'ai', 0x09CB: 'o', 0x09CC: 'au',
  };
  static const Map<int, String> _bnCons = {
    0x0995: 'k', 0x0996: 'kh', 0x0997: 'g', 0x0998: 'gh', 0x099A: 'ch',
    0x099C: 'j', 0x099F: 't', 0x09A1: 'd', 0x09A3: 'n', 0x09A4: 't',
    0x09A5: 'th', 0x09A6: 'd', 0x09A7: 'dh', 0x09A8: 'n', 0x09AA: 'p',
    0x09AB: 'ph', 0x09AC: 'b', 0x09AD: 'bh', 0x09AE: 'm', 0x09AF: 'y',
    0x09B0: 'r', 0x09B2: 'l', 0x09B6: 'sh', 0x09B7: 'sh', 0x09B8: 's',
    0x09B9: 'h',
  };

  // --- Gujarati ---
  static const Map<int, String> _guVowels = {
    0x0A85: 'a', 0x0A86: 'aa', 0x0A87: 'i', 0x0A88: 'ee', 0x0A89: 'u',
    0x0A8A: 'oo', 0x0A8F: 'e', 0x0A90: 'ai', 0x0A93: 'o', 0x0A94: 'au',
  };
  static const Map<int, String> _guMatras = {
    0x0ABE: 'aa', 0x0ABF: 'i', 0x0AC0: 'ee', 0x0AC1: 'u', 0x0AC2: 'oo',
    0x0AC7: 'e', 0x0AC8: 'ai', 0x0ACB: 'o', 0x0ACC: 'au',
  };
  static const Map<int, String> _guCons = {
    0x0A95: 'k', 0x0A96: 'kh', 0x0A97: 'g', 0x0A98: 'gh', 0x0A9A: 'ch',
    0x0A9C: 'j', 0x0A9F: 't', 0x0AA1: 'd', 0x0AA3: 'n', 0x0AA4: 't',
    0x0AA5: 'th', 0x0AA6: 'd', 0x0AA7: 'dh', 0x0AA8: 'n', 0x0AAA: 'p',
    0x0AAB: 'ph', 0x0AAC: 'b', 0x0AAD: 'bh', 0x0AAE: 'm', 0x0AAF: 'y',
    0x0AB0: 'r', 0x0AB2: 'l', 0x0AB5: 'v', 0x0AB6: 'sh', 0x0AB7: 'sh',
    0x0AB8: 's', 0x0AB9: 'h',
  };

  // --- Gurmukhi (Punjabi) ---
  static const Map<int, String> _paVowels = {
    0x0A05: 'a', 0x0A06: 'aa', 0x0A07: 'i', 0x0A08: 'ee', 0x0A09: 'u',
    0x0A0A: 'oo', 0x0A0F: 'e', 0x0A10: 'ai', 0x0A13: 'o', 0x0A14: 'au',
  };
  static const Map<int, String> _paMatras = {
    0x0A3E: 'aa', 0x0A3F: 'i', 0x0A40: 'ee', 0x0A41: 'u', 0x0A42: 'oo',
    0x0A47: 'e', 0x0A48: 'ai', 0x0A4B: 'o', 0x0A4C: 'au',
  };
  static const Map<int, String> _paCons = {
    0x0A15: 'k', 0x0A16: 'kh', 0x0A17: 'g', 0x0A18: 'gh', 0x0A1A: 'ch',
    0x0A1C: 'j', 0x0A1F: 't', 0x0A21: 'd', 0x0A23: 'n', 0x0A24: 't',
    0x0A25: 'th', 0x0A26: 'd', 0x0A27: 'dh', 0x0A28: 'n', 0x0A2A: 'p',
    0x0A2B: 'ph', 0x0A2C: 'b', 0x0A2D: 'bh', 0x0A2E: 'm', 0x0A2F: 'y',
    0x0A30: 'r', 0x0A32: 'l', 0x0A35: 'v', 0x0A36: 'sh', 0x0A38: 's',
    0x0A39: 'h',
  };

  // --- Arabic / Urdu ---
  static const Map<int, String> _arabicMap = {
    0x0627: 'a', 0x0628: 'b', 0x062A: 't', 0x062B: 'th', 0x062C: 'j',
    0x062D: 'h', 0x062E: 'kh', 0x062F: 'd', 0x0630: 'dh', 0x0631: 'r',
    0x0632: 'z', 0x0633: 's', 0x0634: 'sh', 0x0635: 's', 0x0636: 'd',
    0x0637: 't', 0x0638: 'z', 0x0639: 'a', 0x063A: 'gh', 0x0641: 'f',
    0x0642: 'q', 0x0643: 'k', 0x0644: 'l', 0x0645: 'm', 0x0646: 'n',
    0x0647: 'h', 0x0648: 'w', 0x064A: 'y', 0x064E: 'a', 0x064F: 'u',
    0x0650: 'i', 0x067E: 'p', 0x0686: 'ch', 0x06AF: 'g', 0x06CC: 'y',
    0x06C1: 'h',
  };

  // --- Japanese Hepburn Kana ---
  static const Map<String, String> _jpDigraphs = {
    'きゃ': 'kya', 'きゅ': 'kyu', 'きょ': 'kyo',
    'しゃ': 'sha', 'しゅ': 'shu', 'しょ': 'sho',
    'ちゃ': 'cha', 'ちゅ': 'chu', 'ちょ': 'cho',
    'にゃ': 'nya', 'にゅ': 'nyu', 'にょ': 'nyo',
    'りゃ': 'rya', 'りゅ': 'ryu', 'りょ': 'ryo',
    'キャ': 'kya', 'キュ': 'kyu', 'キョ': 'kyo',
    'シャ': 'sha', 'シュ': 'shu', 'ショ': 'sho',
    'チャ': 'cha', 'チュ': 'chu', 'チョ': 'cho',
  };
  static const Map<String, String> _jpKana = {
    'あ': 'a', 'い': 'i', 'う': 'u', 'え': 'e', 'お': 'o',
    'か': 'ka', 'き': 'ki', 'く': 'ku', 'け': 'ke', 'こ': 'ko',
    'さ': 'sa', 'し': 'shi', 'す': 'su', 'せ': 'se', 'そ': 'so',
    'た': 'ta', 'ち': 'chi', 'つ': 'tsu', 'て': 'te', 'と': 'to',
    'な': 'na', 'に': 'ni', 'ぬ': 'nu', 'ね': 'ne', 'の': 'no',
    'は': 'ha', 'ひ': 'hi', 'ふ': 'fu', 'へ': 'he', 'ほ': 'ho',
    'ま': 'ma', 'み': 'mi', 'む': 'mu', 'め': 'me', 'も': 'mo',
    'や': 'ya', 'ゆ': 'yu', 'よ': 'yo',
    'ら': 'ra', 'り': 'ri', 'る': 'ru', 'れ': 're', 'ろ': 'ro',
    'わ': 'wa', 'を': 'o', 'ん': 'n',
    'が': 'ga', 'ぎ': 'gi', 'ぐ': 'gu', 'げ': 'ge', 'ご': 'go',
    'ざ': 'za', 'じ': 'ji', 'ず': 'zu', 'ぜ': 'ze', 'ぞ': 'zo',
    'だ': 'da', 'ぢ': 'ji', 'づ': 'zu', 'で': 'de', 'ど': 'do',
    'ば': 'ba', 'び': 'bi', 'ぶ': 'bu', 'べ': 'be', 'ぼ': 'bo',
    'ぱ': 'pa', 'ぴ': 'pi', 'ぷ': 'pu', 'ぺ': 'pe', 'ぽ': 'po',
    'ア': 'a', 'イ': 'i', 'ウ': 'u', 'エ': 'e', 'オ': 'o',
    'カ': 'ka', 'キ': 'ki', 'ク': 'ku', 'ケ': 'ke', 'コ': 'ko',
    'サ': 'sa', 'シ': 'shi', 'ス': 'su', 'セ': 'se', 'ソ': 'so',
    'タ': 'ta', 'チ': 'chi', 'ツ': 'tsu', 'テ': 'te', 'ト': 'to',
    'ナ': 'na', 'ニ': 'ni', 'ヌ': 'nu', 'ネ': 'ne', 'ノ': 'no',
    'ハ': 'ha', 'ヒ': 'hi', 'フ': 'fu', 'ヘ': 'he', 'ホ': 'ho',
    'マ': 'ma', 'ミ': 'mi', 'ム': 'mu', 'メ': 'me', 'モ': 'mo',
    'ヤ': 'ya', 'ユ': 'yu', 'ヨ': 'yo',
    'ラ': 'ra', 'リ': 'ri', 'ル': 'ru', 'レ': 're', 'ロ': 'ro',
    'ワ': 'wa', 'ヲ': 'o', 'ン': 'n', 'ー': '',
  };

  // --- Korean Hangul Jamo tables (Revised Romanization) ---
  static const List<String> _koLeads = [
    'g', 'kk', 'n', 'd', 'tt', 'r', 'm', 'b', 'pp', 's',
    'ss', '', 'j', 'jj', 'ch', 'k', 't', 'p', 'h',
  ];
  static const List<String> _koVowels = [
    'a', 'ae', 'ya', 'yae', 'eo', 'e', 'yeo', 'ye', 'o', 'wa',
    'wae', 'oe', 'yo', 'u', 'wo', 'we', 'wi', 'yu', 'eu', 'ui', 'i',
  ];
  static const List<String> _koTrails = [
    '', 'k', 'k', 'k', 'n', 'n', 'n', 't', 'l', 'k', 'm', 'p',
    'l', 't', 'p', 'l', 'm', 'p', 'p', 't', 't', 'ng', 't', 't',
    'k', 't', 'p', 't',
  ];

  // --- Russian Cyrillic ---
  static const Map<int, String> _cyrillicMap = {
    0x0410: 'A', 0x0411: 'B', 0x0412: 'V', 0x0413: 'G', 0x0414: 'D',
    0x0415: 'E', 0x0416: 'Zh', 0x0417: 'Z', 0x0418: 'I', 0x0419: 'Y',
    0x041A: 'K', 0x041B: 'L', 0x041C: 'M', 0x041D: 'N', 0x041E: 'O',
    0x041F: 'P', 0x0420: 'R', 0x0421: 'S', 0x0422: 'T', 0x0423: 'U',
    0x0424: 'F', 0x0425: 'Kh', 0x0426: 'Ts', 0x0427: 'Ch', 0x0428: 'Sh',
    0x0429: 'Shch', 0x042B: 'Y', 0x042D: 'E', 0x042E: 'Yu', 0x042F: 'Ya',
    0x0430: 'a', 0x0431: 'b', 0x0432: 'v', 0x0433: 'g', 0x0434: 'd',
    0x0435: 'e', 0x0436: 'zh', 0x0437: 'z', 0x0438: 'i', 0x0439: 'y',
    0x043A: 'k', 0x043B: 'l', 0x043C: 'm', 0x043D: 'n', 0x043E: 'o',
    0x043F: 'p', 0x0440: 'r', 0x0441: 's', 0x0442: 't', 0x0443: 'u',
    0x0444: 'f', 0x0445: 'kh', 0x0446: 'ts', 0x0447: 'ch', 0x0448: 'sh',
    0x0449: 'shch', 0x044B: 'y', 0x044D: 'e', 0x044E: 'yu', 0x044F: 'ya',
  };
}
