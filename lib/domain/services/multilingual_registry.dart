/// Global multilingual registry for Steeve Flashedits.
///
/// Design principle:
/// - UI language defaults to English (`en`) and stays completely independent
///   of spoken audio language, subtitle script, and translation target language.
/// - Only marks Whisper support & Romanization support honestly based on
///   what the bundled code and multilingual Whisper GGML models actually provide.
enum RomanizationSupport {
  fullRuleBased('Rule-based + lexicon'),
  partialRuleBased('Partial (kana/common words; unseen kanji noted)'),
  latinNative('Already Latin script'),
  limitedDictionaryRequired('Requires external dictionary (honestly reported)');

  const RomanizationSupport(this.label);
  final String label;
}

class LanguageSpec {
  const LanguageSpec({
    required this.code,
    required this.englishName,
    required this.nativeName,
    required this.scriptName,
    required this.romanizationSupport,
    this.isRtl = false,
    this.whisperRecommendedTier = 'Base/Small',
    this.notes = '',
  });

  final String code;
  final String englishName;
  final String nativeName;
  final String scriptName;
  final RomanizationSupport romanizationSupport;
  final bool isRtl;
  final String whisperRecommendedTier;
  final String notes;
}

class MultilingualRegistry {
  MultilingualRegistry._();

  static const LanguageSpec autoDetect = LanguageSpec(
    code: 'auto',
    englishName: 'Auto-Detect',
    nativeName: 'Mixed / Auto',
    scriptName: 'Auto',
    romanizationSupport: RomanizationSupport.fullRuleBased,
    whisperRecommendedTier: 'Small+',
    notes: 'Automatically identifies spoken language and code-switching when using a multilingual Whisper model.',
  );

  static const List<LanguageSpec> languages = [
    LanguageSpec(
      code: 'en',
      englishName: 'English',
      nativeName: 'English',
      scriptName: 'Latin',
      romanizationSupport: RomanizationSupport.latinNative,
      whisperRecommendedTier: 'Tiny/Base',
    ),
    LanguageSpec(
      code: 'te',
      englishName: 'Telugu',
      nativeName: 'తెలుగు',
      scriptName: 'Telugu',
      romanizationSupport: RomanizationSupport.fullRuleBased,
      whisperRecommendedTier: 'Small+',
      notes: 'Bundled Noto Sans Telugu font + Andhra conversational lexicon.',
    ),
    LanguageSpec(
      code: 'hi',
      englishName: 'Hindi',
      nativeName: 'हिन्दी',
      scriptName: 'Devanagari',
      romanizationSupport: RomanizationSupport.fullRuleBased,
      whisperRecommendedTier: 'Small+',
    ),
    LanguageSpec(
      code: 'ta',
      englishName: 'Tamil',
      nativeName: 'தமிழ்',
      scriptName: 'Tamil',
      romanizationSupport: RomanizationSupport.fullRuleBased,
      whisperRecommendedTier: 'Small+',
    ),
    LanguageSpec(
      code: 'kn',
      englishName: 'Kannada',
      nativeName: 'ಕನ್ನಡ',
      scriptName: 'Kannada',
      romanizationSupport: RomanizationSupport.fullRuleBased,
      whisperRecommendedTier: 'Small+',
    ),
    LanguageSpec(
      code: 'ml',
      englishName: 'Malayalam',
      nativeName: 'മലയാളം',
      scriptName: 'Malayalam',
      romanizationSupport: RomanizationSupport.fullRuleBased,
      whisperRecommendedTier: 'Small+',
    ),
    LanguageSpec(
      code: 'bn',
      englishName: 'Bengali',
      nativeName: 'বাংলা',
      scriptName: 'Bengali',
      romanizationSupport: RomanizationSupport.fullRuleBased,
      whisperRecommendedTier: 'Small+',
    ),
    LanguageSpec(
      code: 'mr',
      englishName: 'Marathi',
      nativeName: 'मराठी',
      scriptName: 'Devanagari',
      romanizationSupport: RomanizationSupport.fullRuleBased,
      whisperRecommendedTier: 'Small+',
    ),
    LanguageSpec(
      code: 'gu',
      englishName: 'Gujarati',
      nativeName: 'ગુજરાતી',
      scriptName: 'Gujarati',
      romanizationSupport: RomanizationSupport.fullRuleBased,
      whisperRecommendedTier: 'Small+',
    ),
    LanguageSpec(
      code: 'pa',
      englishName: 'Punjabi',
      nativeName: 'ਪੰਜਾਬੀ',
      scriptName: 'Gurmukhi',
      romanizationSupport: RomanizationSupport.fullRuleBased,
      whisperRecommendedTier: 'Small+',
    ),
    LanguageSpec(
      code: 'ur',
      englishName: 'Urdu',
      nativeName: 'اردو',
      scriptName: 'Arabic/Nastaliq',
      romanizationSupport: RomanizationSupport.fullRuleBased,
      isRtl: true,
      whisperRecommendedTier: 'Small+',
      notes: 'Rule-based phonetic Romanization; vowel diacritics improve precision.',
    ),
    LanguageSpec(
      code: 'ja',
      englishName: 'Japanese',
      nativeName: '日本語',
      scriptName: 'Hiragana/Katakana/Kanji',
      romanizationSupport: RomanizationSupport.partialRuleBased,
      whisperRecommendedTier: 'Base/Small',
      notes: 'Hepburn Romanization for Hiragana/Katakana + common phrases; unseen Kanji reported honestly.',
    ),
    LanguageSpec(
      code: 'zh',
      englishName: 'Chinese',
      nativeName: '中文',
      scriptName: 'Hanzi',
      romanizationSupport: RomanizationSupport.limitedDictionaryRequired,
      whisperRecommendedTier: 'Base/Small',
      notes: 'Whisper transcription supported; full Pinyin requires an external Unihan/Pinyin dictionary.',
    ),
    LanguageSpec(
      code: 'ko',
      englishName: 'Korean',
      nativeName: '한국어',
      scriptName: 'Hangul',
      romanizationSupport: RomanizationSupport.fullRuleBased,
      whisperRecommendedTier: 'Base/Small',
      notes: 'Revised Romanization via algorithmic Hangul Jamo decomposition.',
    ),
    LanguageSpec(
      code: 'ar',
      englishName: 'Arabic',
      nativeName: 'العربية',
      scriptName: 'Arabic',
      romanizationSupport: RomanizationSupport.fullRuleBased,
      isRtl: true,
      whisperRecommendedTier: 'Small+',
    ),
    LanguageSpec(
      code: 'fr',
      englishName: 'French',
      nativeName: 'Français',
      scriptName: 'Latin',
      romanizationSupport: RomanizationSupport.latinNative,
      whisperRecommendedTier: 'Base',
    ),
    LanguageSpec(
      code: 'es',
      englishName: 'Spanish',
      nativeName: 'Español',
      scriptName: 'Latin',
      romanizationSupport: RomanizationSupport.latinNative,
      whisperRecommendedTier: 'Base',
    ),
    LanguageSpec(
      code: 'de',
      englishName: 'German',
      nativeName: 'Deutsch',
      scriptName: 'Latin',
      romanizationSupport: RomanizationSupport.latinNative,
      whisperRecommendedTier: 'Base',
    ),
    LanguageSpec(
      code: 'pt',
      englishName: 'Portuguese',
      nativeName: 'Português',
      scriptName: 'Latin',
      romanizationSupport: RomanizationSupport.latinNative,
      whisperRecommendedTier: 'Base',
    ),
    LanguageSpec(
      code: 'it',
      englishName: 'Italian',
      nativeName: 'Italiano',
      scriptName: 'Latin',
      romanizationSupport: RomanizationSupport.latinNative,
      whisperRecommendedTier: 'Base',
    ),
    LanguageSpec(
      code: 'ru',
      englishName: 'Russian',
      nativeName: 'Русский',
      scriptName: 'Cyrillic',
      romanizationSupport: RomanizationSupport.fullRuleBased,
      whisperRecommendedTier: 'Base/Small',
    ),
  ];

  static List<LanguageSpec> get speechSelectionOptions => [autoDetect, ...languages];

  static LanguageSpec byCode(String code) {
    if (code == 'auto') return autoDetect;
    return languages.firstWhere(
      (l) => l.code == code,
      orElse: () => languages.first,
    );
  }
}
