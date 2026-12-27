import 'package:flutter/material.dart';

/// Standard social & cinema aspect ratios supported by Steeve Flashedits.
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

/// Memory-aware device tuning profiles for 4GB, 6GB, and 8GB+ RAM handsets.
enum RenderMemoryProfile {
  low4gb(
    id: 'low4gb',
    label: '4GB RAM (Safe Memory)',
    description: '2 Whisper threads, fast x264 preset, recommends up to 1080p 30fps.',
    whisperThreads: 2,
    x264Preset: 'veryfast',
    recommendedMaxResolution: ExportResolution.fullHd1080p,
    frameSampleFps: 0.25,
    vadBufferCapSec: 45,
  ),
  balanced6gb(
    id: 'balanced6gb',
    label: '6GB RAM (Balanced)',
    description: '4 Whisper threads, balanced x264 quality, supports 1080p 60fps.',
    whisperThreads: 4,
    x264Preset: 'medium',
    recommendedMaxResolution: ExportResolution.fullHd1080p,
    frameSampleFps: 0.5,
    vadBufferCapSec: 90,
  ),
  pro8gb(
    id: 'pro8gb',
    label: '8GB+ RAM (Studio Max)',
    description: '6 Whisper threads, high-quality encode, supports 4K 60fps where chipset allows.',
    whisperThreads: 6,
    x264Preset: 'medium',
    recommendedMaxResolution: ExportResolution.uhd4k,
    frameSampleFps: 0.75,
    vadBufferCapSec: 180,
  );

  const RenderMemoryProfile({
    required this.id,
    required this.label,
    required this.description,
    required this.whisperThreads,
    required this.x264Preset,
    required this.recommendedMaxResolution,
    required this.frameSampleFps,
    required this.vadBufferCapSec,
  });

  final String id;
  final String label;
  final String description;
  final int whisperThreads;
  final String x264Preset;
  final ExportResolution recommendedMaxResolution;
  final double frameSampleFps;
  final int vadBufferCapSec;

  static RenderMemoryProfile fromId(String id) =>
      RenderMemoryProfile.values.firstWhere(
        (p) => p.id == id,
        orElse: () => RenderMemoryProfile.balanced6gb,
      );
}

/// Optional export branding — OFF by default so user exports never carry unwanted watermarks.
enum ExportBrandingOption {
  none('none', 'No Watermark (Default)'),
  subtleCorner('corner', 'Subtle "Edited with Steeve Flashedits" corner tag'),
  endCard('end_tag', 'Brief end attribution text');

  const ExportBrandingOption(this.id, this.label);
  final String id;
  final String label;
}

enum AppFeature {
  export1080p,
  export4k,
  multiTrackTimeline,
  aiDirector,
  multilingualTranscription,
  universalRomanization,
  translationStudio,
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
  String get tierLabel => '100% Free • Zero Subscription • Offline-First AI';
}

class AppConstants {
  AppConstants._();

  // Official Phase 2 Branding (NON-NEGOTIABLE)
  static const String appName = 'Steeve Flashedits';
  static const String developerAttribution = 'Developed By Steeve Rohith';
  static const String appTagline = 'Create Without Limits. Edit Anywhere.';
  static const String defaultProjectName = 'Untitled Project';
  static const String appVersion = '3.0.0';
  static const String defaultUiLanguage = 'en';
  static const String defaultSpokenLanguage = 'auto';

  // Preserved storage identifier so upgrades keep all existing user projects!
  static const String dbName = 'kalacut_ai.db';
  static const int dbVersion = 4;

  // Preserved Android applicationId for safe upgrade continuity
  static const String androidApplicationId = 'com.kalacut.ai';

  // Bundled offline asset paths (verified at build time by tool/verify_bundled_assets.dart)
  static const String sileroVadAssetPath = 'assets/models/silero_vad.onnx';
  static const String sileroVadSha256 =
      'f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31';
  static const String whisperTinyQ5AssetPath = 'assets/models/ggml-tiny-q5_1.bin';
  static const String whisperTinyQ5FileName = 'ggml-tiny-q5_1.bin';
  static const String whisperTinyQ5Sha256 =
      '818710568da3ca15689e31a743197b520007872ff9576237bda97bd1b469c3d7';
  static const String teluguFontAssetPath = 'assets/fonts/NotoSansTelugu-Regular.ttf';
  static const String teluguFontFamily = 'NotoSansTelugu';

  // Optional higher-tier quantized model filenames for install-time asset packs / device provisioning.
  // Core offline transcription never depends on external network downloads.
  static const String whisperBaseQ5FileName = 'ggml-base-q5_1.bin';
  static const String whisperSmallQ5FileName = 'ggml-small-q5_1.bin';

  static const int defaultSampleRate = 16000;
  static const int defaultVideoFps = 30;
  static const double defaultSilenceThresholdDb = -34.0;
  static const int defaultMinSilenceMs = 450;
  static const int defaultSpeechPadMs = 120;
}
