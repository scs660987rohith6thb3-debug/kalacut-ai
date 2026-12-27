import '../models/timeline_models.dart';

/// Result of a translation attempt on a single cue or line.
/// Strictly separate from Romanization (transliteration).
class TranslationOutcome {
  const TranslationOutcome({
    required this.translatedText,
    required this.sourceLanguage,
    required this.targetLanguage,
    required this.engineName,
    required this.isAvailable,
    this.limitationNote,
  });

  final String translatedText;
  final String sourceLanguage;
  final String targetLanguage;
  final String engineName;
  final bool isAvailable;
  final String? limitationNote;
}

/// Abstract backend so validated offline NMT models (e.g. OPUS-MT / NLLB / Whisper translate-to-English)
/// or optional future cloud translators can be plugged in cleanly without modifying UI or timeline logic.
abstract class TranslationBackend {
  String get name;
  bool get isOfflineModelInstalled;

  Future<TranslationOutcome> translate({
    required String text,
    required String sourceLang,
    required String targetLang,
  });
}

/// Built-in offline phrase-verified translation engine.
///
/// Honesty policy:
/// - For full offline sentence translation to English, Whisper.cpp's built-in `isTranslate: true`
///   mode translates directly from speech audio when a multilingual Whisper model is installed.
/// - When translating arbitrary text strings without a dedicated local NMT model pack installed,
///   this engine matches only verified common phrases and otherwise reports the limitation honestly
///   instead of fabricating fake translations.
class OfflineTranslationEngine implements TranslationBackend {
  const OfflineTranslationEngine();

  @override
  String get name => 'Offline Verified Phrasebook / Whisper Translate Bridge';

  @override
  bool get isOfflineModelInstalled => false;

  @override
  Future<TranslationOutcome> translate({
    required String text,
    required String sourceLang,
    required String targetLang,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return TranslationOutcome(
        translatedText: '',
        sourceLanguage: sourceLang,
        targetLanguage: targetLang,
        engineName: name,
        isAvailable: true,
      );
    }

    if (sourceLang == targetLang) {
      return TranslationOutcome(
        translatedText: trimmed,
        sourceLanguage: sourceLang,
        targetLanguage: targetLang,
        engineName: name,
        isAvailable: true,
      );
    }

    final cleanKey = trimmed.replaceAll(RegExp(r'[.!?।؟。！？]+$'), '').trim();
    if (targetLang == 'en') {
      final hit = _verifiedToEnglish[cleanKey] ?? _verifiedToEnglish[trimmed];
      if (hit != null) {
        return TranslationOutcome(
          translatedText: hit,
          sourceLanguage: sourceLang,
          targetLanguage: targetLang,
          engineName: 'Offline Verified Phrasebook',
          isAvailable: true,
        );
      }
    }

    return TranslationOutcome(
      translatedText: '',
      sourceLanguage: sourceLang,
      targetLanguage: targetLang,
      engineName: name,
      isAvailable: false,
      limitationNote: targetLang == 'en'
          ? 'No offline NMT text model is installed. Use "Translate speech to English" with Whisper.cpp multilingual weights or edit the English translation manually.'
          : 'Offline text translation to "$targetLang" requires an optional local NMT model pack. Edit the translation manually or keep original/Roman script.',
    );
  }

  /// Applies translation across a list of caption cues while strictly preserving timestamps.
  Future<({List<CaptionCue> cues, int translatedCount, int unavailableCount})>
      translateCues({
    required List<CaptionCue> cues,
    required String targetLang,
  }) async {
    final out = <CaptionCue>[];
    int translatedCount = 0;
    int unavailableCount = 0;

    for (final cue in cues) {
      final res = await translate(
        text: cue.text,
        sourceLang: cue.languageCode,
        targetLang: targetLang,
      );
      if (res.isAvailable && res.translatedText.isNotEmpty) {
        translatedCount++;
        out.add(
          targetLang == 'en'
              ? cue.copyWith(englishTranslation: res.translatedText)
              : cue.copyWith(translatedText: res.translatedText),
        );
      } else {
        unavailableCount++;
        out.add(cue);
      }
    }
    return (
      cues: out,
      translatedCount: translatedCount,
      unavailableCount: unavailableCount,
    );
  }

  static const Map<String, String> _verifiedToEnglish = {
    'నమస్కారం': 'Hello',
    'నమస్కారం అందరికీ': 'Hello everyone',
    'ధన్యవాదాలు': 'Thank you',
    'చాలా బాగుంది': 'Very good',
    'అవును': 'Yes',
    'కాదు': 'No',
    'नमस्ते': 'Hello',
    'धन्यवाद': 'Thank you',
    'வணக்கம்': 'Hello',
    'நன்றி': 'Thank you',
    'ನಮಸ್ಕಾರ': 'Hello',
    'നമസ്കാരം': 'Hello',
    'নমস্কার': 'Hello',
    'નમસ્તે': 'Hello',
    'مرحبا': 'Hello',
    'شكرا': 'Thank you',
    'こんにちは': 'Hello',
    'ありがとう': 'Thank you',
    '안녕하세요': 'Hello',
    '감사합니다': 'Thank you',
  };
}
