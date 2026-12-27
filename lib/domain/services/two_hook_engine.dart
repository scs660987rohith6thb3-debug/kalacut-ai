import 'dart:math' as math;
import '../models/analysis_and_director_models.dart';
import '../models/editor_enums_and_specs.dart';
import '../models/timeline_models.dart';
import 'telugu_intelligence.dart';

/// Content-grounded Two-Hook Engine.
///
/// Never emits generic filler hooks like "Watch till the end!".
/// Instead, inspects REAL detected scenes, facial emotion peaks, audio energy,
/// and spoken Telugu/English dialogue lines to craft:
/// - Hook 1 (0s - 3s): Scroll-stopper / visual or dialogue pattern interrupt.
/// - Hook 2 (3s - 7s): Curiosity bridge making viewers keep watching.
class TwoHookEngine {
  const TwoHookEngine({
    TeluguIntelligenceEngine? telugu,
  }) : _telugu = telugu ?? const TeluguIntelligenceEngine();

  final TeluguIntelligenceEngine _telugu;

  ({HookSpec hook1, HookSpec hook2}) generateHooks({
    required List<MediaAsset> assets,
    required Map<String, MediaAnalysisReport> analyses,
    required List<CaptionCue> captions,
    String conceptPrompt = '',
  }) {
    final videos = assets.where((a) => a.kind == MediaKind.video).toList();
    final primaryAsset = videos.isNotEmpty ? videos.first : null;
    final primaryId = primaryAsset?.id ?? '';

    // 1. Score dialogue cues by actual hook salience (emotion, curiosity keywords, punctuation).
    final scoredCues = captions.map((cue) {
      final insight = _telugu.analyzeDialogueLine(cue.text);
      final score = (cue.importanceScore * 0.45 + insight.importanceScore * 0.55)
          .clamp(0.0, 1.0);
      return (cue: cue, insight: insight, score: score);
    }).toList()
      ..sort((a, b) => b.score.compareTo(a.score));

    // 2. Collect top visual/emotional scenes across all imported videos.
    final scoredScenes = <({String assetId, SceneSegment scene})>[];
    for (final v in videos) {
      final report = analyses[v.id];
      if (report == null) continue;
      for (final scene in report.scenes) {
        scoredScenes.add((assetId: v.id, scene: scene));
      }
    }
    scoredScenes.sort((a, b) => b.scene.salienceScore.compareTo(a.scene.salienceScore));

    // --- Hook 1: Scroll Stopper ---
    final topScene = scoredScenes.isNotEmpty ? scoredScenes.first : null;
    final topCue = scoredCues.isNotEmpty ? scoredCues.first : null;

    final String h1Text;
    final String h1Te;
    final String h1Roman;
    final String h1Reason;
    final String h1SourceId;
    final int h1SourceStart;
    final double h1Score;

    if (topCue != null && topCue.cue.text.trim().isNotEmpty) {
      final raw = topCue.cue.text.trim();
      final isTe = _telugu.containsTeluguScript(raw);
      h1Te = isTe ? raw : _extractConceptSnippet(conceptPrompt, raw);
      h1Roman = isTe
          ? (topCue.cue.romanTeluguText.isNotEmpty
              ? topCue.cue.romanTeluguText
              : _telugu.toRomanTelugu(raw))
          : raw;
      h1Text = h1Roman;
      h1Reason =
          'Selected from actual dialogue (${topCue.insight.emotion}, score ${(topCue.score * 100).round()}%) to open immediately on peak energy.';
      h1SourceId = topCue.cue.mediaAssetId.isNotEmpty
          ? topCue.cue.mediaAssetId
          : primaryId;
      h1SourceStart = topCue.cue.startMs;
      h1Score = topCue.score;
    } else if (topScene != null) {
      final label = _sceneHeadline(topScene.scene);
      h1Text = label.en;
      h1Te = label.te;
      h1Roman = label.roman;
      h1Reason =
          'Visual peak at ${(topScene.scene.startMs / 1000).toStringAsFixed(1)}s '
          '(emotion: ${topScene.scene.emotion}, motion ${(topScene.scene.motionEnergy * 100).round()}%).';
      h1SourceId = topScene.assetId;
      h1SourceStart = topScene.scene.startMs;
      h1Score = topScene.scene.salienceScore;
    } else {
      final fallbackTopic = _extractConceptTopic(conceptPrompt, primaryAsset?.displayName ?? 'story');
      h1Text = '$fallbackTopic — Key Moment';
      h1Te = '$fallbackTopic — Key Moment';
      h1Roman = '$fallbackTopic — Key Moment';
      h1Reason =
          'Anchored to the opening frame of ${primaryAsset?.displayName ?? "your video"}. Add captions or analyze audio to sharpen dialogue-driven hooks.';
      h1SourceId = primaryId;
      h1SourceStart = 0;
      h1Score = 0.62;
    }

    final hook1 = HookSpec(
      role: HookRole.hook1ScrollStop,
      startMs: 0,
      endMs: 2800,
      headline: h1Text,
      teluguHeadline: h1Te,
      romanTeluguHeadline: h1Roman,
      rationale: h1Reason,
      sourceClipId: h1SourceId,
      sourceStartMs: h1SourceStart,
      visualTreatment: topScene != null && topScene.scene.motionEnergy > 0.65
          ? 'whip_zoom_flash'
          : 'punch_in_112',
      score: h1Score,
    );

    // --- Hook 2: Curiosity Bridge ---
    final secondCue = scoredCues.length > 1
        ? scoredCues.firstWhere(
            (c) =>
                c.cue.id != topCue?.cue.id &&
                (c.cue.startMs - (topCue?.cue.startMs ?? 0)).abs() > 1500,
            orElse: () => scoredCues[1],
          )
        : null;
    final secondScene = scoredScenes.length > 1 ? scoredScenes[1] : topScene;

    final String h2Text;
    final String h2Te;
    final String h2Roman;
    final String h2Reason;
    final String h2SourceId;
    final int h2SourceStart;
    final double h2Score;

    if (secondCue != null && secondCue.cue.text.trim().isNotEmpty) {
      final raw = secondCue.cue.text.trim();
      final isTe = _telugu.containsTeluguScript(raw);
      h2Te = isTe ? raw : raw;
      h2Roman = isTe
          ? (secondCue.cue.romanTeluguText.isNotEmpty
              ? secondCue.cue.romanTeluguText
              : _telugu.toRomanTelugu(raw))
          : raw;
      h2Text = h2Roman;
      h2Reason =
          'Follow-up line from ${(secondCue.cue.startMs / 1000).toStringAsFixed(1)}s '
          '(${secondCue.insight.emotion}) creates narrative tension after Hook 1.';
      h2SourceId = secondCue.cue.mediaAssetId.isNotEmpty
          ? secondCue.cue.mediaAssetId
          : primaryId;
      h2SourceStart = secondCue.cue.startMs;
      h2Score = secondCue.score;
    } else if (secondScene != null) {
      final sceneSec = (secondScene.scene.startMs / 1000).toStringAsFixed(1);
      h2Text = 'Turning point at ${sceneSec}s (${secondScene.scene.emotion})';
      h2Te = 'Turning point at ${sceneSec}s (${secondScene.scene.emotion})';
      h2Roman = 'Turning point at ${sceneSec}s (${secondScene.scene.emotion})';
      h2Reason =
          'Second-highest visual salience (${(secondScene.scene.salienceScore * 100).round()}%) bridged right after the opening beat.';
      h2SourceId = secondScene.assetId;
      h2SourceStart = secondScene.scene.startMs;
      h2Score = math.max(0.55, secondScene.scene.salienceScore);
    } else {
      final topic = _extractConceptTopic(conceptPrompt, primaryAsset?.displayName ?? 'story');
      h2Text = 'Inside $topic — what happens next';
      h2Te = 'Inside $topic — what happens next';
      h2Roman = 'Inside $topic — what happens next';
      h2Reason = 'Sets up the core story transition between 2.8s and 6.2s.';
      h2SourceId = primaryId;
      h2SourceStart = math.min(2800, primaryAsset?.durationMs ?? 0);
      h2Score = 0.60;
    }

    final hook2 = HookSpec(
      role: HookRole.hook2Curiosity,
      startMs: 2800,
      endMs: 6200,
      headline: h2Text,
      teluguHeadline: h2Te,
      romanTeluguHeadline: h2Roman,
      rationale: h2Reason,
      sourceClipId: h2SourceId,
      sourceStartMs: h2SourceStart,
      visualTreatment: 'slow_push_subtitle_pop',
      score: h2Score,
    );

    return (hook1: hook1, hook2: hook2);
  }

  ({String en, String te, String roman}) _sceneHeadline(SceneSegment s) {
    return switch (s.emotion) {
      'excited' || 'happy' => (
          en: 'Peak energy moment',
          te: 'ఇదే అద్భుతమైన క్షణం',
          roman: 'Ide adbhutamaina kshanam',
        ),
      'dramatic' => (
          en: 'High-tension reveal',
          te: 'అసలు ట్విస్ట్ ఇక్కడే',
          roman: 'Asalu twist ikkade',
        ),
      'curious' => (
          en: 'Wait — look closer here',
          te: 'ఒక్క నిమిషం — ఇది చూడండి',
          roman: 'Okka nimisham — idi chudandi',
        ),
      _ => (
          en: 'Opening visual anchor',
          te: 'ఈ క్షణం నుంచే కథ మొదలు',
          roman: 'Ee kshanam nunche katha modalu',
        ),
    };
  }

  String _extractConceptTopic(String concept, String fallback) {
    final cleaned = concept.trim();
    if (cleaned.isEmpty) {
      return fallback.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
    }
    final words = cleaned.split(RegExp(r'\s+')).take(5).join(' ');
    return words;
  }

  String _extractConceptSnippet(String concept, String raw) {
    if (raw.trim().isNotEmpty) return raw.trim();
    return _extractConceptTopic(concept, 'Highlight');
  }
}
