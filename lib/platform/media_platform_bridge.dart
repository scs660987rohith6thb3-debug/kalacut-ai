import 'dart:io';

/// Cross-platform capability contract separating Android & future iOS native details
/// from the shared Flutter/Dart editing and AI engines.
abstract class MediaPlatformBridge {
  String get platformName;
  String? get preferredHardwareH264Encoder;
  String? get preferredHardwareHevcEncoder;
  bool get supportsMlKitFaceDetection;
  bool get supportsLocalGallerySave;
  bool get supportsWhisperNative;
  bool get supportsSileroOnnxNative;
  String get iosMigrationNotes;
}

class DefaultMediaPlatformBridge implements MediaPlatformBridge {
  const DefaultMediaPlatformBridge();

  @override
  String get platformName {
    if (Platform.isAndroid) return 'Android';
    if (Platform.isIOS) return 'iOS';
    if (Platform.isMacOS) return 'macOS';
    if (Platform.isLinux) return 'Linux';
    if (Platform.isWindows) return 'Windows';
    return 'Unknown';
  }

  @override
  String? get preferredHardwareH264Encoder {
    if (Platform.isAndroid) return 'h264_mediacodec';
    if (Platform.isIOS || Platform.isMacOS) return 'h264_videotoolbox';
    return null;
  }

  @override
  String? get preferredHardwareHevcEncoder {
    if (Platform.isAndroid) return 'hevc_mediacodec';
    if (Platform.isIOS || Platform.isMacOS) return 'hevc_videotoolbox';
    return null;
  }

  @override
  bool get supportsMlKitFaceDetection => Platform.isAndroid || Platform.isIOS;

  @override
  bool get supportsLocalGallerySave =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS;

  @override
  bool get supportsWhisperNative => Platform.isAndroid || Platform.isIOS;

  @override
  bool get supportsSileroOnnxNative =>
      Platform.isAndroid || Platform.isIOS || Platform.isLinux || Platform.isMacOS;

  @override
  String get iosMigrationNotes =>
      'Shared Dart/Flutter codebase is iOS-ready. Compile on macOS + Xcode (pod install), '
      'verify CocoaPods frameworks for ffmpeg_kit_flutter_new, sherpa_onnx_ios, whisper_ggml_plus, '
      'and google_mlkit_face_detection (use CocoaPods, not SPM).';
}

/// Summary object displayed in Settings & Diagnostics for platform transparency.
class PlatformCapabilitySnapshot {
  const PlatformCapabilitySnapshot({
    required this.platformName,
    required this.hwEncoder,
    required this.faceTrackingSupported,
    required this.whisperSupported,
    required this.sileroSupported,
    required this.gallerySaveSupported,
  });

  final String platformName;
  final String hwEncoder;
  final bool faceTrackingSupported;
  final bool whisperSupported;
  final bool sileroSupported;
  final bool gallerySaveSupported;

  factory PlatformCapabilitySnapshot.fromBridge(MediaPlatformBridge bridge) =>
      PlatformCapabilitySnapshot(
        platformName: bridge.platformName,
        hwEncoder: bridge.preferredHardwareH264Encoder ?? 'libx264 (software)',
        faceTrackingSupported: bridge.supportsMlKitFaceDetection,
        whisperSupported: bridge.supportsWhisperNative,
        sileroSupported: bridge.supportsSileroOnnxNative,
        gallerySaveSupported: bridge.supportsLocalGallerySave,
      );
}
