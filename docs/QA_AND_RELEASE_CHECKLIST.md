# QA & Release Engineering Checklist — Steeve Flashedits (v2.1.0)

**Developer:** Developed By Steeve Rohith  
**Tagline:** Create Without Limits. Edit Anywhere.  
**Android Application ID:** `com.kalacut.ai` (preserved for seamless upgrade continuity)

## 1. Automated Verification Status (Host Linux + CI)

- [x] `flutter analyze --no-fatal-infos` — **0 errors, 0 warnings** (31 info notices for Flutter 3.47+ `material_ui` migration / deprecations)
- [x] Unit tests: `AudioPolicyGuard` (per-video V1 preserve / V2 keep dialogue + replace BGM, ambiguity blocking, export audit)
- [x] Unit tests: `UniversalRomanizationEngine` (Telugu, Hindi, Tamil, Kannada, Malayalam, Bengali, Gujarati, Punjabi, Arabic, Japanese Kana, Korean Hangul, Cyrillic + honest Chinese Hanzi limitation)
- [x] Unit tests: `OfflineTranslationEngine` (separate from Romanization, timestamp preservation, honest NMT limitation)
- [x] Unit tests: `TeluguIntelligenceEngine` (backward compatibility, Andhra spellings, 6 subtitle modes, SRT/ASS styling & timing shift)
- [x] Unit tests: `VadSilenceEngine` & `BeatDetectionEngine` (real 16-bit PCM WAV silence split & 120 BPM detection)
- [x] Unit tests: `SmartReframeEngine`, `TwoHookEngine`, `AiDirectorEngine`
- [x] Unit tests: `ProjectWorkflowController` (manual reorder preserving order, remove, safe cancel, honest failure on unsupported/missing clips), `AnalysisProgressState` (no fake progress), `StoredEditingPlanSummary` JSON round-trip, export bitrate/size estimator
- [x] Unit tests: SQLite `v1 → v2` & `v2 → v3` non-destructive schema migrations & `app_settings` persistence (`sqflite_common_ffi`)
- [x] Real E2E FFmpeg test: 1080×1920 (9:16) & 1920×1080 (16:9) H.264/AAC export with `xfade`, 3D `.cube` LUT, Telugu ASS, `V1` preserved / `V2` dialogue+BGM mix
- [x] Widget tests: `ProjectHubScreen` (branding, tagline, empty state, search), `NewProjectScreen` (Steps 1–3), `AiAnalysisScreen` (8 honest stages), `EditingPlanScreen` (3 exact actions & approval gate), `CaptionEditorDialog`, `AudioClarificationDialog`, `MultiTrackTimelineView` (7 tracks including `Effects / LUT`)

## 2. Physical Android Device QA Matrix (PENDING — No Physical Device Attached Here)

Run these manually on real phones across RAM tiers before Play Store production rollout:

| Test Case | 4GB RAM | 6GB RAM | 8GB+ RAM | Notes |
|---|---|---|---|---|
| Fresh install & Onboarding | ⬜ | ⬜ | ⬜ | Confirm `Steeve Flashedits` launcher name & icon |
| Upgrade over Phase 1 / v2.0 APK | ⬜ | ⬜ | ⬜ | Confirm existing SQLite projects survive intact (`v1 → v2 → v3`) |
| Media import (multiple clips, scoped storage) | ⬜ | ⬜ | ⬜ | Test Android 13/14/15 `READ_MEDIA_VIDEO` / `READ_MEDIA_AUDIO` |
| Playback & timeline scrubbing | ⬜ | ⬜ | ⬜ | Check frame seek smoothness & audio sync |
| Audio preservation (V1 safe / V2 replace BGM) | ⬜ | ⬜ | ⬜ | Listen closely to exported audio |
| Whisper.cpp offline transcription (Telugu, Hindi, English, Japanese) | ⬜ | ⬜ | ⬜ | Confirm model download resume & Tiny/Base/Small speed |
| Romanization & 6 subtitle modes | ⬜ | ⬜ | ⬜ | Verify Telugu script glyph shaping & ASS position/box |
| ML Kit face tracking & Smart 9:16 reframe | ⬜ | ⬜ | ⬜ | Test moving speaker video |
| Live async export progress & Cancel button | ⬜ | ⬜ | ⬜ | Confirm partial file is deleted on cancel |
| 1080p MediaCodec HW export (and libx264 fallback) | ⬜ | ⬜ | ⬜ | Confirm output plays in Gallery / WhatsApp / Instagram |
| 4K export stability | N/A | ⬜ | ⬜ | Use `8GB+ RAM (Studio Max)` profile for 4K |
| Airplane mode (100% offline editing) | ⬜ | ⬜ | ⬜ | Zero network errors during editing/export |
| Kill app mid-export → relaunch crash recovery | ⬜ | ⬜ | ⬜ | Confirm job marked interrupted, no corrupt DB state |

## 3. Play Store Production Release Checklist

- [ ] Generate private release keystore (`keytool -genkey ...`) and configure `android/key.properties` locally (never commit!).
- [ ] Replace default Flutter launcher icon with custom Steeve Flashedits adaptive icon (`ic_launcher`).
- [ ] Verify 64-bit ABI compliance (`arm64-v8a` included; optionally build split APKs or universal `.aab`).
- [ ] Complete Google Play Data Safety form (declare local/offline processing, zero unauthorized uploads).
- [ ] Add Privacy Policy URL reflecting offline-first local storage.
- [ ] Upload signed `app-release.aab` to Play Console Internal Testing track first.

## 4. Security & Privacy Review
- [x] Zero hardcoded API keys, tokens, or signing passwords in source control.
- [x] `android/key.properties`, `*.jks`, and `*.keystore` git-ignored.
- [x] Zero automatic cloud uploads of user videos, audio, or transcripts.
- [x] `INTERNET` permission used **only** for optional user-triggered Whisper.cpp model downloads.
- [x] No unwanted watermark inserted into user exports by default.
