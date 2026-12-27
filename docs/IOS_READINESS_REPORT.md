# Cross-Platform iOS Readiness Report — Steeve Flashedits

**Developer:** Developed By Steeve Rohith  
**Strategy:** Android First • **iOS Postponed (NOT Cancelled)** • Single Shared Flutter/Dart Codebase

## Architecture Compatibility
- All domain logic, state management (`Riverpod 3`), SQLite schema (`sqflite`), `AudioPolicyGuard`, `UniversalRomanizationEngine`, `OfflineTranslationEngine`, `AiDirectorEngine`, `TwoHookEngine`, `SmartReframeEngine`, `VadSilenceEngine`, `BeatDetectionEngine`, `FfmpegCommandBuilder`, and all Flutter UI screens are **100% platform-independent Dart**.
- Platform-specific behavior is isolated behind [`lib/platform/media_platform_bridge.dart`](../lib/platform/media_platform_bridge.dart).

## iOS Integration Checklist (To Execute on macOS + Xcode)

| Component | Current Status | Action Required on macOS |
|---|---|---|
| `ios/Runner/Info.plist` | **READY** | Branded as `Steeve Flashedits`; includes `NSPhotoLibraryUsageDescription`, `NSPhotoLibraryAddUsageDescription`, `NSMicrophoneUsageDescription`. |
| CocoaPods / Xcode Project | Maintained | Run `cd ios && pod install` (note: keep **CocoaPods** enabled because `google_mlkit_face_detection` does not yet support Swift Package Manager universally). |
| FFmpeg (`ffmpeg_kit_flutter_new`) | Compatible | Bundles iOS xcframeworks with `PrivacyInfo.xcprivacy` manifests (FFmpeg 9.1 Full GPL). Verify simulator vs device slices on Xcode build. |
| Hardware Video Encoding | Abstracted | `DefaultMediaPlatformBridge` selects `h264_videotoolbox` on iOS with automatic fallback to `libx264`. |
| Silero VAD (`sherpa_onnx`) | Compatible | Uses `sherpa_onnx_ios` prebuilt framework + bundled `assets/models/silero_vad.onnx`. |
| Whisper.cpp (`whisper_ggml_plus`) | Needs Xcode check | Verify Metal / Accelerate flags on physical iPhone arm64 and iOS deployment target (recommended `iOS 14.0+` or `15.0+`). |
| Face Detection (`google_mlkit_face_detection`) | Needs Xcode check | Confirm `arm64` simulator exclusion only if needed on Intel Macs; test on physical iPhone/iPad. |
| Gallery Save (`gal`) & Share (`share_plus`) | Compatible | Test Photos permission prompt and MP4 share sheet on physical iPhone. |
| Background Processing | To validate | Wrap long exports in `UIApplication.beginBackgroundTask` or document foreground-keep guidance for long 4K renders. |
| Signing & App Store | Pending | Configure Apple Developer Team, Provisioning Profile, Bundle ID, and App Privacy Nutrition Labels (zero data collection / offline-only!). |

*Note: Android native `.so` libraries are never assumed to run on iOS; all listed packages ship separate iOS frameworks/CocoaPods.*
