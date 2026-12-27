# Steeve Flashedits — Global Offline-First AI Video Editor

**Official Product Name:** Steeve Flashedits  
**Developer:** Developed By Steeve Rohith  
**Tagline:** *Create Without Limits. Edit Anywhere.*  
**Version:** `3.0.0+4` • Android First • iOS Ready • **100% Free at Launch (Zero Subscriptions)**

Built with **Flutter 3.50 / Dart 3.14**, **Riverpod 3**, **SQLite (`sqflite` v4 non-destructive schema)**, **FFmpeg 9.1 Full GPL (`ffmpeg_kit_flutter_new`)**, **bundled Silero VAD ONNX (`sherpa_onnx`)**, **bundled quantized Whisper.cpp (`ggml-tiny-q5_1.bin`, `whisper_ggml_plus`)**, and **on-device ML Kit Face & Expression Tracking**.

## Key Features

1. **Global Multilingual Intelligence (English-First UI)**
   - English is the default interface language, independent of spoken dialogue, Romanization, and subtitle translation languages.
   - Supports **Auto-Detect** and **21 listed languages** (English, Telugu, Hindi, Tamil, Kannada, Malayalam, Bengali, Marathi, Gujarati, Punjabi, Urdu, Japanese, Chinese, Korean, Arabic, French, Spanish, German, Portuguese, Italian, Russian) plus any other language supported by installed multilingual Whisper.cpp models.
   - Supports code-switching and mixed-language audio with honest per-script capability notes.

2. **Universal Romanization Engine (Transliteration ≠ Translation)**
   - Modular engine ([`universal_romanization_engine.dart`](lib/domain/services/universal_romanization_engine.dart)):
     - Telugu: `నమస్కారం` → `Namaskaram`
     - Hindi / Marathi: `नमस्ते` → `Namaste`
     - Tamil: `வணக்கம்` → `Vanakkam`
     - Kannada: `ನಮಸ್ಕಾರ` → `Namaskara`
     - Malayalam: `നമസ്കാരം` → `Namaskaram`
     - Bengali: `নমস্কার` → `Namaskar`
     - Gujarati: `નમસ્તે` → `Namaste`
     - Punjabi: `ਸਤ ਸ੍ਰੀ ਅਕਾਲ` → `Sat sri akal`
     - Arabic: `مرحبا` → `Marhaban`
     - Japanese Hiragana/Katakana: `こんにちは` → `Konnichiwa` (unseen Kanji preserved & noted honestly)
     - Korean Hangul algorithmic decomposition: `안녕하세요` → `Annyeonghaseyo`
     - Chinese Hanzi: honestly reported as requiring an external Unihan/Pinyin dictionary (never fabricated).

3. **Separate Multilingual Translation & Subtitle Studio**
   - Strictly separate [`OfflineTranslationEngine`](lib/domain/services/translation_engine.dart) + Whisper.cpp speech-to-English translation (`isTranslate: true`).
   - All **6 subtitle display modes**:
     1. Original Script
     2. Roman Script
     3. English Translation
     4. Original + Roman
     5. Original + English
     6. Roman + English
   - SRT & styled ASS export, custom font support (preserving bundled `NotoSansTelugu-Regular.ttf`), position (Top/Middle/Bottom), size, background box, outline, global timing offset (±250ms), and burned-in FFmpeg `libass` export.

4. **Strict Audio Preservation (`AudioPolicyGuard`)**
   - Original dialogue is **never** automatically deleted, muted, or replaced.
   - Enforces per-video rules (e.g., *"Video 1: Preserve original audio. Video 2: Keep original dialogue but replace background music."*) and blocks ambiguous/destructive edits with a mandatory clarification modal.
   - Separate audio tracks, volume, fade-in/fade-out, `afftdn` noise reduction, and BGM mixing.

5. **Phase 2 Studio Workflow & Multi-Track Editor**
   - **Project Hub** ([`project_hub_screen.dart`](lib/presentation/screens/project_hub_screen.dart)): Search, sort, thumbnails, duration, Resume Editing, rename & delete, default name `Untitled Project`.
   - **New Project Workflow** ([`new_project_screen.dart`](lib/presentation/screens/new_project_screen.dart)): Multi-video import preserving exact manual order (`01 → 02 → 03...`), free-text concept instructions, optional reference video/images.
   - **Honest 8-Stage AI Director Analysis** ([`ai_analysis_screen.dart`](lib/presentation/screens/ai_analysis_screen.dart)): Real measurable progress only, active clip reporting, safe cancel & retry.
   - **Required Editing Plan Approval Gate** ([`editing_plan_screen.dart`](lib/presentation/screens/editing_plan_screen.dart)): `Approve & Start Editing`, `Edit Instructions`, and `Reanalyze` before building the timeline.
   - **Editable 7-Track Timeline** ([`timeline_panel.dart`](lib/presentation/widgets/timeline_panel.dart)): Main Video, Overlay/B-Roll, Original Audio (locked), Music/BGM, SFX, Captions, and Effects/LUT — with split, trim, move, reorder, transitions, color grading, undo/redo, and save.
   - **Export Controls** ([`export_screen.dart`](lib/presentation/screens/export_screen.dart)): Aspects **9:16**, **16:9**, **1:1**, **4:5**, **21:9**; **720p**, **1080p**, **4K** at **24 / 30 / 60 fps**; bitrate presets & slider with **estimated output size**, honest hardware-encoder fallback, live `%` progress, cancellation, crash recovery, **no watermark by default**, and RAM profiles (`4GB`, `6GB`, `8GB+`).

6. **Bundled Offline-First AI Engine (Zero User Downloads)**
   - **Pre-bundled & SHA-256 verified** at build time via `dart run tool/verify_bundled_assets.dart`: `silero_vad.onnx` (2.2 MB), **`ggml-tiny-q5_1.bin` (30.7 MB quantized multilingual Whisper)**, `NotoSansTelugu-Regular.ttf`, and 6 cinematic 3D `.cube` LUTs.
   - Automatic RAM-tier model selection (`ModelSelectionPolicy`: 4GB → Tiny Q5, 6GB → Base Q5 if provisioned else Tiny Q5, 8GB+ → Small/Base Q5 if provisioned else Tiny Q5).
   - **AI Engine & Capabilities** screen shows clean `Ready` / `Unavailable` status with **zero download buttons, zero Hugging Face URLs, and zero raw model filenames** (technical hashes live inside Developer Diagnostics).

## Documentation
- [Technical Audit Report (Phase 2)](docs/TECHNICAL_AUDIT_PHASE2.md)
- [Cross-Platform iOS Readiness Report](docs/IOS_READINESS_REPORT.md)
- [QA & Release Checklist](docs/QA_AND_RELEASE_CHECKLIST.md)

## Upgrade Safety
- Existing Android `applicationId` (`com.kalacut.ai`) and SQLite filename (`kalacut_ai.db`) are **preserved** with non-destructive schema migration (`v1 → v2 → v3 → v4`) adding `style_profiles`, `brand_presets`, and word-level `captions.words_json`.

## Build & Verify

```bash
flutter analyze --no-fatal-infos
flutter test -r compact

# Android Release APK (arm64-v8a)
flutter build apk --release --target-platform android-arm64

# Android App Bundle (.aab) for Play Store
flutter build appbundle --release --target-platform android-arm64
```

For production signing, copy `android/key.properties.example` to `android/key.properties` locally (never commit keystores or passwords).

---
*Developed By Steeve Rohith • Steeve Flashedits*
