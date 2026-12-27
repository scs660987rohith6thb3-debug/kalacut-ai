# Technical Audit Report — Steeve Flashedits (Phase 2)

**Product:** Steeve Flashedits  
**Developer:** Developed By Steeve Rohith  
**Baseline Audited:** Phase 1 (`kalacut_ai` v1.0.0) → **Phase 2 (`v2.0.0+2`)**

## Prioritized Findings & Fixes Applied

| Priority | Module | Finding | Status in Phase 2 |
|---|---|---|---|
| **P0 (Critical)** | `FfmpegService` | `_executeExportPass` used synchronous `executeWithArguments`, preventing live `%` progress updates and responsive cancellation during long 1080p/4K renders. | **FIXED** — Refactored to `executeWithArgumentsAsync` + `StatisticsCallback` + `LogCallback` + `cancelActiveExport()` + partial output cleanup. |
| **P0 (Critical)** | Branding & Identity | Visible branding still referenced `KalaCut AI` and Telugu-only defaults. | **FIXED** — Replaced all visible branding with **Steeve Flashedits** & **Developed By Steeve Rohith** while preserving `applicationId = com.kalacut.ai` and SQLite filename for upgrade continuity. |
| **P0 (Critical)** | Multilingual / Romanization | App defaulted spoken language to `'te'` and only supported Telugu Romanization with 3 caption modes. | **FIXED** — English-first UI; `preferredLanguage` defaults to `'auto'`; added `MultilingualRegistry` (21 languages + Auto), `UniversalRomanizationEngine`, separate `OfflineTranslationEngine`, and all **6 subtitle display modes**. |
| **P1 (High)** | SQLite Persistence | No `onUpgrade` migration or persistent `app_settings` table; no crash recovery for interrupted exports. | **FIXED** — Upgraded to schema `v2` with non-destructive `ALTER TABLE` migration, `app_settings` table, `'running'` export job tracking, and `recoverInterruptedExports()` run on splash startup. |
| **P1 (High)** | Model Manager | Downloads lacked HTTP `Range` resume, retry backoff, model deletion, and storage meter. | **FIXED** — Upgraded `ModelAndAssetService` with resumable `.part` downloads, 3× retry backoff, SHA-256 verification helper, `deleteModel()`, and `totalModelsStorageBytes()`. |
| **P1 (High)** | Release Engineering | `android/app/build.gradle.kts` had no production `key.properties` signing loader and CI only built `.apk`. | **FIXED** — Added safe optional `android/key.properties` signing loader + template (no exposed secrets) and updated GitHub Actions to build & publish both `.apk` and `.aab`. |
| **P2 (Medium)** | Memory & Temp Cache | No RAM profile tuning for 4GB / 6GB / 8GB+ phones; temporary WAV/frame caches grew indefinitely. | **FIXED** — Added `RenderMemoryProfile` (`low4gb`, `balanced6gb`, `pro8gb`) persisted in SQLite and `cleanupTempCache()`. |
| **P2 (Medium)** | Export Watermark Policy | No explicit opt-in branding choice. | **FIXED** — Added `ExportBrandingOption` strictly defaulting to `none` (zero unwanted watermark). |
| **P2 (Medium)** | Platform Abstraction | Hardware encoder checks lived directly in `FfmpegService`. | **FIXED** — Extracted `MediaPlatformBridge` abstract interface separating Android & future iOS native details. |

## Honest Real vs. Limited Functionality Matrix

- **Real & Verified End-to-End:**
  - FFmpeg multi-clip concat, trims, `xfade` transitions, 3D `.cube` LUT color grading, 9:16 & 16:9 1080p H.264/AAC export, Telugu bilingual ASS burning with `NotoSansTelugu-Regular.ttf`, strict `V1` preserve / `V2` dialogue+BGM mix (`ffmpeg_end_to_end_test.dart`).
  - SQLite v2 CRUD & migration persistence (`sqflite_common_ffi`).
  - PCM WAV decoding, adaptive VAD silence detection, 120 BPM onset-flux beat detection, EMA-smoothed Smart 9:16 reframing.
  - Strict `AudioPolicyGuard` per-video rule parsing & ambiguity clarification.
  - `UniversalRomanizationEngine` rule-based + lexicon conversion for Indic scripts, Arabic/Urdu, Japanese Kana, Korean Hangul, and Cyrillic.
- **Honestly Reported Limitations (Not Faked):**
  - **Whisper.cpp GGML weights** (`ggml-base.bin` / `ggml-small.bin`) are NOT pre-bundled in the APK to prevent adding 142–466 MB; users import locally or download once for offline transcription.
  - **Chinese Hanzi Pinyin & arbitrary Japanese Kanji**: No multi-MB Unihan/Kanji dictionary is bundled yet; `UniversalRomanizationEngine` preserves unmapped characters verbatim and surfaces `limitationNote` instead of inventing fake pronunciations.
  - **Offline arbitrary text translation**: Full offline speech-to-English uses Whisper.cpp's `isTranslate: true`; text-to-text translation uses a small verified phrasebook and honestly reports when an external local NMT model pack (e.g. OPUS-MT / NLLB) is required.
  - **Physical Android device tests**: Not executed on this headless cloud VM (no physical phone/emulator attached). See [QA_AND_RELEASE_CHECKLIST.md](QA_AND_RELEASE_CHECKLIST.md).
