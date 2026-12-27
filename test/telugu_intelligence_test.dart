import 'package:flutter_test/flutter_test.dart';
import 'package:kalacut_ai/domain/models/timeline_models.dart';
import 'package:kalacut_ai/domain/services/telugu_intelligence.dart';

void main() {
  const engine = TeluguIntelligenceEngine();

  group('TeluguIntelligenceEngine', () {
    test('detects Telugu Unicode script accurately', () {
      expect(engine.containsTeluguScript('నమస్కారం అందరికీ'), isTrue);
      expect(engine.containsTeluguScript('Hello world'), isFalse);
      expect(engine.containsTeluguScript('Vizag లో సూపర్ ఫుడ్!'), isTrue);
    });

    test('transliterates Andhra Telugu naturally into Roman Telugu', () {
      expect(
        engine.toRomanTelugu('నమస్కారం అందరికీ!'),
        equals('Namaskaram andariki!'),
      );
      expect(
        engine.toRomanTelugu('ఏంటి ఎలా ఉన్నారు?'),
        equals('enti ela unnaru?'),
      );
      expect(
        engine.toRomanTelugu('ఈరోజు చాలా బాగుంది'),
        equals('ee roju chala bagundi'),
      );
    });

    test('identifies curiosity & emotional hook lines in Telugu and Roman Telugu', () {
      final curious = engine.analyzeDialogueLine('అసలు నిజం మీకు తెలుసా?');
      expect(curious.isHookCandidate, isTrue);
      expect(curious.importanceScore, greaterThan(0.75));

      final excited = engine.analyzeDialogueLine('Vizag లో భలే సూపర్ ఫుడ్!');
      expect(excited.emotion, equals('excited'));
      expect(excited.isHookCandidate, isTrue);
    });

    test('builds valid SRT and ASS subtitles with Telugu & Roman Telugu modes', () {
      final cues = [
        const CaptionCue(
          id: '1',
          projectId: 'p1',
          mediaAssetId: 'm1',
          startMs: 500,
          endMs: 3200,
          text: 'నమస్కారం అందరికీ',
          romanTeluguText: 'Namaskaram andariki',
        ),
      ];

      final srtRoman = engine.buildSrt(cues, mode: CaptionDisplayMode.romanScript);
      expect(srtRoman, contains('00:00:00,500 --> 00:00:03,200'));
      expect(srtRoman, contains('Namaskaram andariki'));

      final assBilingual = engine.buildAss(
        cues,
        playResX: 1080,
        playResY: 1920,
        mode: CaptionDisplayMode.originalAndRoman,
      );
      expect(assBilingual, contains('Noto Sans Telugu'));
      expect(assBilingual, contains('PlayResX: 1080'));
      expect(assBilingual, contains('PlayResY: 1920'));
      expect(assBilingual, contains(r'నమస్కారం అందరికీ\NNamaskaram andariki'));
    });
  });
}
