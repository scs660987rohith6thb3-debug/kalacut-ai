# KalaCut AI — Offline-First AI Video Editor (Android & iOS)

**100% Free at launch • Zero Subscriptions • Offline-First • Telugu AI Intelligence • Strict Audio Preservation**

Built with **Flutter 3.50 / Dart 3.14**, **Riverpod 3**, **SQLite (`sqflite`)**, **FFmpeg 9.1 Full GPL (`ffmpeg_kit_flutter_new`)**, **Silero VAD ONNX (`sherpa_onnx`)**, **Whisper.cpp (`whisper_ggml_plus`)**, and **on-device ML Kit Face & Expression Tracking**.

## Key Capabilities

1. **Offline-First Architecture (Zero Mandatory Cloud)**
   - Bundled assets shipped inside the app:
     - `assets/models/silero_vad.onnx` (2.2 MB, SHA-256 verified)
     - `assets/fonts/NotoSansTelugu-Regular.ttf` (offline Telugu script UI & burned-in FFmpeg `libass` captions)
     - 6 × 17³ cinematic 3D `.cube` LUTs (`vibrant_andhra`, `teal_orange`, `warm_cinema`, `moody_noir`, `vintage_film`, `clean_daylight`)
   - Local SQLite persistence for projects, media assets, multi-track timelines, clips, captions, audio policies, AI analysis reports, hooks, and export history.
   - Modular `FeatureAccessPolicy` interface (`LaunchFreeAccessPolicy`) unlocks every feature at launch with zero subscriptions while staying clean for future optional monetization.

2. **Intelligent Audio Editing & Strict Preservation (`AudioPolicyGuard`)**
   - Original dialogue is **never** automatically removed, muted, replaced, or modified.
   - Parses per-video rules cleanly, e.g.:
     - *"Video 1: Preserve original audio."*
     - *"Video 2: Keep original dialogue but replace background music."*
   - Raises a mandatory `AudioClarificationDialog` whenever audio intent is ambiguous or destructive before editing or exporting.
   - Separate track volume, fade-in, fade-out, `afftdn` noise reduction, and per-video BGM replacement/mixing.

3. **Telugu AI Intelligence (`TeluguIntelligenceEngine`)**
   - Offline Whisper.cpp (`whisper_ggml_plus`) transcription with Telugu (`te`), Auto-Detect, and English (`en`) modes — supports importing local `ggml-*.bin` models or optional one-time download (Tiny / Base / Small / Medium).
   - Andhra Telugu conversational Romanization (`నమస్కారం అందరికీ!` → `Namaskaram andariki!`, `ఏంటి ఎలా ఉన్నారు?` → `enti ela unnaru?`).
   - Toggle captions between **Original Telugu Script**, **Roman Telugu (English letters)**, and **Bilingual**.
   - Export UTF-8 `.srt` subtitles or burn styled `.ass` subtitles into 1080p MP4s using bundled Noto Sans Telugu.

4. **AI Director & Content-Grounded Two-Hook Engine**
   - Analyses imported footage: Silero VAD speech/silence segments, DSP onset-flux BPM & beat markers, FFmpeg `scdet` scene changes, and ML Kit face/smile/emotion tracking.
   - Optional reference video pacing, BPM, and LUT style matching.
   - Generates **Hook 1 (Scroll Stopper)** and **Hook 2 (Curiosity Bridge)** grounded directly in real detected dialogue & scene peaks — never generic templates.
   - Every generated edit (cuts, transitions, captions, color grade, audio tracks, hooks) stays fully editable with full undo/redo.

5. **Professional Editing Skills & 1080p Export**
   - Automatic silence removal, smart cuts, scene detection, beat synchronization, cinematic FFmpeg `xfade` transitions, Smart 9:16 reframing with EMA-smoothed face tracking, audio enhancement & noise reduction, 3D LUT + parametric color grading.
   - Supports **9:16**, **16:9**, **1:1**, **4:5**, and **21:9** aspect ratios at **720p**, **1080p Full HD**, and **4K UHD** (24 / 30 / 60 fps) with Android `h264_mediacodec` / iOS `h264_videotoolbox` hardware acceleration and automatic `libx264` fallback.

## Project Layout

```text
lib/
├── core/               # Aspect ratios, launch-free policy, studio dark theme, timecode utils
├── domain/
│   ├── models/         # Audio policies, timeline/track/clip/caption/hook/analysis models
│   └── services/       # Pure engines: AudioPolicyGuard, TeluguIntelligence, VadSilence, BeatDetection, SmartReframe, TwoHook, AiDirector, FfmpegCommandBuilder, ColorGradePresets
├── data/
│   ├── database/       # SQLite schema & CRUD repository (sqflite + sqflite_common_ffi tests)
│   └── services/       # Platform integrations: FFmpeg, Silero VAD ONNX, Whisper.cpp, ML Kit Vision, Model/Asset manager
├── state/              # Riverpod 3 Notifier/AsyncNotifier controllers with undo/redo & DB persistence
└── presentation/
    ├── screens/        # Home, Editor, AI Director, Telugu Captions, Audio Studio, Export Studio, AI Models
    └── widgets/        # Live PreviewPlayer, MultiTrackTimelineView, AudioClarificationDialog, Color/Transition/Clip sheets
```

## Verification

Run analyzer and automated tests (includes **real end-to-end FFmpeg 1080×1920 & 1920×1080 MP4 export** with `xfade`, 3D LUT, Telugu ASS burning, and strict audio preservation):

```bash
flutter analyze --no-fatal-infos
flutter test -r expanded
```

## Build for Android

```bash
flutter build apk --release --target-platform android-arm64
```

Output APK: `build/app/outputs/flutter-apk/app-release.apk`

## Preparing iOS Build Later (on macOS + Xcode)

`ios/Runner/Info.plist` already contains the required photo library, export, and optional microphone usage descriptions. On macOS:

```bash
cd ios && pod install
cd .. && flutter build ios --release
```
