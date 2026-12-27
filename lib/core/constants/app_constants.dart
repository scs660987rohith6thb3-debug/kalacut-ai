import 'package:flutter/material.dart';

/// Standard social & cinema aspect ratios supported by KalaCut AI.
enum VideoAspectRatio {
  vertical9x16(
    id: '9:16',
    label: '9:16 Reels / Shorts',
    width: 1080,
    height: 1920,
    ratio: 9 / 16,
  ),
  landscape16x9(
    id: '16:9',
    label: '16:9 YouTube / Cinema',
    width: 1920,
    height: 1080,
    ratio: 16 / 9,
  ),
  square1x1(
    id: '1:1',
    label: '1:1 Square',
    width: 1080,
    height: 1080,
    ratio: 1.0,
  ),
  portrait4x5(
    id: '4:5',
    label: '4:5 Feed Portrait',
    width: 1080,
    height: 1350,
    ratio: 4 / 5,
  ),
  cinematic21x9(
    id: '21:9',
    label: '21:9 Ultrawide',
    width: 2520,
    height: 1080,
    ratio: 21 / 9,
  );

  const VideoAspectRatio({
    required this.id,
    required this.label,
    required this.width,
    required this.height,
    required this.ratio,
  });

  final String id;
  final String label;
  final int width;
  final int height;
  final double ratio;

  static VideoAspectRatio fromId(String id) {
    return VideoAspectRatio.values.firstWhere(
      (r) => r.id == id,
      orElse: () => VideoAspectRatio.vertical9x16,
    );
  }

  /// Computes exact export dimensions for a target height tier (720, 1080, 2160)
  /// ensuring even integers required by H.264/yuv420p encoders.
  Size dimensionsForTier(ExportResolution resolution) {
    int makeEven(int v) => v.isOdd ? v + 1 : v;
    final scale = switch (resolution) {
      ExportResolution.hd720p => 720 / 1080,
      ExportResolution.fullHd1080p => 1.0,
      ExportResolution.uhd4k => 2.0,
    };
    return Size(
      makeEven((width * scale).round()).toDouble(),
      makeEven((height * scale).round()).toDouble(),
    );
  }
}

enum ExportResolution {
  hd720p('720p HD', 720, '6M'),
  fullHd1080p('1080p Full HD', 1080, '14M'),
  uhd4k('4K UHD', 2160, '35M');

  const ExportResolution(this.label, this.shortSide, this.defaultBitrate);
  final String label;
  final int shortSide;
  final String defaultBitrate;
}

enum AppFeature {
  export1080p,
  export4k,
  multiTrackTimeline,
  aiDirector,
  teluguTranscription,
  romanTeluguSubtitles,
  twoHookEngine,
  smartReframe9x16,
  cinematicLuts,
  audioNoiseReduction,
  beatSync,
  silenceRemoval,
}

/// Modular entitlement architecture prepared for optional future monetization
/// while guaranteeing 100% free access with zero subscriptions at launch.
abstract class FeatureAccessPolicy {
  bool isUnlocked(AppFeature feature);
  bool get hasActiveSubscription;
  String get tierLabel;
}

class LaunchFreeAccessPolicy implements FeatureAccessPolicy {
  const LaunchFreeAccessPolicy();

  @override
  bool isUnlocked(AppFeature feature) => true;

  @override
  bool get hasActiveSubscription => false;

  @override
  String get tierLabel => '100% Free • Zero Subscription • Offline AI';
}

class AppConstants {
  AppConstants._();

  static const String appName = 'KalaCut AI';
  static const String appTagline = 'Offline-First AI Video Editor • Telugu Intelligence';
  static const String appVersion = '1.0.0';
  static const String dbName = 'kalacut_ai.db';
  static const int dbVersion = 1;

  // Bundled offline asset paths
  static const String sileroVadAssetPath = 'assets/models/silero_vad.onnx';
  static const String sileroVadSha256 =
      'f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31';
  static const String teluguFontAssetPath = 'assets/fonts/NotoSansTelugu-Regular.ttf';
  static const String teluguFontFamily = 'NotoSansTelugu';

  // Supported offline Whisper.cpp GGML models (optional one-time user download or local import)
  static const String whisperTinyUrl =
      'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-tiny.bin';
  static const String whisperBaseUrl =
      'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.bin';
  static const String whisperSmallUrl =
      'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.bin';
  static const String whisperMediumUrl =
      'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-medium.bin';

  static const int defaultSampleRate = 16000;
  static const int defaultVideoFps = 30;
  static const double defaultSilenceThresholdDb = -34.0;
  static const int defaultMinSilenceMs = 450;
  static const int defaultSpeechPadMs = 120;
}
