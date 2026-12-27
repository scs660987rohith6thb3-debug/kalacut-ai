import 'dart:math' as math;
import '../../core/constants/app_constants.dart';
import '../../core/utils/timecode.dart';
import '../models/editor_enums_and_specs.dart';
import '../models/timeline_models.dart';
import 'smart_reframe_engine.dart';

class ExportRenderRequest {
  const ExportRenderRequest({
    required this.project,
    required this.assetsById,
    required this.videoClips,
    required this.musicClips,
    required this.sfxClips,
    required this.audioPolicies,
    required this.outputPath,
    this.subtitleAssPath,
    this.lutFilesByAssetName = const {},
    this.fontsDir,
    this.useHardwareAcceleration = false,
    this.videoBitrate,
    this.audioBitrate = '192k',
    this.crf = 19,
    this.x264Preset = 'medium',
    this.exportBranding = ExportBrandingOption.none,
  });

  final EditorProject project;
  final Map<String, MediaAsset> assetsById;
  final List<TimelineClip> videoClips;
  final List<TimelineClip> musicClips;
  final List<TimelineClip> sfxClips;
  final Map<String, VideoAudioPolicy> audioPolicies;
  final String outputPath;
  final String? subtitleAssPath;
  final Map<String, String> lutFilesByAssetName; // assetName -> filesystem path
  final String? fontsDir;
  final bool useHardwareAcceleration;
  final String? videoBitrate;
  final String audioBitrate;
  final int crf;
  final String x264Preset;
  final ExportBrandingOption exportBranding;
}

/// Pure, deterministic FFmpeg argument builder tested directly against real FFmpeg execution.
///
/// Supports:
/// - Exact 1080p / 720p / 4K export in 9:16, 16:9, 1:1, 4:5, 21:9
/// - Smart 9:16 crop & pan trajectory
/// - Cinematic `xfade` transitions
/// - 3D `.cube` LUT (`lut3d`) + parametric `eq`, `colorbalance`, `vignette`, `unsharp`
/// - Separate audio mixing: STRICT original dialogue preservation, per-video BGM replacement,
///   volume, fade-in, fade-out, `afftdn` noise reduction, `loudnorm`
/// - Optional burned-in `.ass` subtitles with Noto Sans Telugu font directory
/// - Android `h264_mediacodec` / iOS `h264_videotoolbox` or software `libx264`
class FfmpegCommandBuilder {
  const FfmpegCommandBuilder({
    SmartReframeEngine? reframeEngine,
  }) : _reframe = reframeEngine ?? const SmartReframeEngine();

  final SmartReframeEngine _reframe;

  List<String> buildExportArgs(
    ExportRenderRequest request, {
    String? hwEncoderOverride,
  }) {
    final clips = [...request.videoClips]
      ..sort((a, b) => a.timelineStartMs.compareTo(b.timelineStartMs));
    if (clips.isEmpty) {
      throw ArgumentError('Cannot build export command with zero video clips');
    }

    final size = request.project.aspectRatio.dimensionsForTier(request.project.resolution);
    final outW = size.width.round();
    final outH = size.height.round();
    final fps = request.project.fps;

    final args = <String>['-y'];

    // Map unique file inputs (video clips + BGM + SFX)
    final inputIndexByKey = <String, int>{};
    int nextInput = 0;

    int registerInput(String key, String path, {bool loop = false}) {
      if (inputIndexByKey.containsKey(key)) return inputIndexByKey[key]!;
      if (loop) {
        args.addAll(['-stream_loop', '-1']);
      }
      args.addAll(['-i', path]);
      inputIndexByKey[key] = nextInput;
      return nextInput++;
    }

    for (final clip in clips) {
      final asset = request.assetsById[clip.mediaAssetId];
      if (asset == null) {
        throw StateError('Missing MediaAsset for clip ${clip.id}');
      }
      registerInput('clip:${clip.id}', asset.filePath);
    }

    // Also inspect per-video replacementMusicPath from AudioPolicyGuard!
    for (final clip in clips) {
      final policy = request.audioPolicies[clip.mediaAssetId];
      if (policy != null &&
          (policy.mode == AudioActionMode.keepDialogueReplaceBgm ||
              policy.mode == AudioActionMode.keepDialogueAddBgm ||
              policy.mode == AudioActionMode.replaceAllAudio) &&
          policy.replacementMusicPath != null &&
          policy.replacementMusicPath!.isNotEmpty) {
        registerInput(
          'policy_bgm:${clip.id}',
          policy.replacementMusicPath!,
          loop: true,
        );
      }
    }

    for (final m in request.musicClips) {
      final asset = request.assetsById[m.mediaAssetId];
      if (asset != null) registerInput('music:${m.id}', asset.filePath, loop: true);
    }
    for (final s in request.sfxClips) {
      final asset = request.assetsById[s.mediaAssetId];
      if (asset != null) registerInput('sfx:${s.id}', asset.filePath);
    }

    final filters = <String>[];
    final vLabels = <String>[];
    final aLabels = <String>[];
    final clipDurationsSec = <double>[];

    double totalTimelineSec = 0.0;

    for (var i = 0; i < clips.length; i++) {
      final clip = clips[i];
      final asset = request.assetsById[clip.mediaAssetId]!;
      final policy = request.audioPolicies[clip.mediaAssetId];
      final inIdx = inputIndexByKey['clip:${clip.id}']!;

      final startSec = Timecode.formatFfmpegSec(clip.sourceStartMs);
      final endSec = Timecode.formatFfmpegSec(clip.sourceEndMs);
      final speed = clip.speed.clamp(0.25, 4.0);
      final segDurationSec = math.max(0.1, (clip.sourceDurationMs / 1000.0) / speed);
      clipDurationsSec.add(segDurationSec);
      totalTimelineSec += segDurationSec;

      // --- Video chain for clip i ---
      final vChain = <String>[
        'trim=start=$startSec:end=$endSec',
        'setpts=(PTS-STARTPTS)/${speed.toStringAsFixed(3)}',
        _reframe.buildFfmpegScaleAndCrop(
          sourceWidth: asset.width,
          sourceHeight: asset.height,
          targetRatio: request.project.aspectRatio,
          resolution: request.project.resolution,
          keyframes: clip.reframeKeyframes,
        ),
        'fps=$fps',
        'format=yuv420p',
        'setsar=1',
      ];

      final gradeFilters = _buildColorGradeFilters(
        clip.colorGrade,
        request.lutFilesByAssetName,
      );
      vChain.addAll(gradeFilters);

      final vOut = 'v$i';
      filters.add('[$inIdx:v]${vChain.join(',')}[$vOut]');
      vLabels.add(vOut);

      // --- Audio chain for clip i (STRICT policy enforcement!) ---
      final aOut = 'a$i';
      final isExplicitMute =
          (policy?.mode == AudioActionMode.muteAll && policy!.explicitlyConfirmed) ||
          (clip.isMuted && !clip.isDialogueProtected);
      final isExplicitReplaceAll =
          policy?.mode == AudioActionMode.replaceAllAudio &&
          policy!.explicitlyConfirmed;
      final policyBgmKey = 'policy_bgm:${clip.id}';
      final hasPolicyBgm = inputIndexByKey.containsKey(policyBgmKey);

      if (isExplicitMute || !asset.hasAudio) {
        // Generate exact-duration silence only if muted with explicit consent OR asset has no audio.
        filters.add(
          'anullsrc=r=48000:cl=stereo:d=${segDurationSec.toStringAsFixed(3)}[$aOut]',
        );
      } else if (isExplicitReplaceAll && hasPolicyBgm) {
        final bgmIdx = inputIndexByKey[policyBgmKey]!;
        final vol = (policy.bgmVolume).clamp(0.0, 2.0).toStringAsFixed(3);
        filters.add(
          '[$bgmIdx:a]atrim=start=0:end=${segDurationSec.toStringAsFixed(3)},'
          'asetpts=PTS-STARTPTS,volume=$vol,aformat=sample_rates=48000:channel_layouts=stereo[$aOut]',
        );
      } else {
        // Preserve ORIGINAL dialogue!
        final aChain = <String>[
          'atrim=start=$startSec:end=$endSec',
          'asetpts=PTS-STARTPTS',
        ];
        if ((speed - 1.0).abs() > 0.01) {
          aChain.add(_buildAtempoChain(speed));
        }

        // Apply gentle noise reduction & dialogue clarity if requested.
        final nr = math.max(clip.noiseReduction, policy?.noiseReductionStrength ?? 0.0);
        if (nr > 0.05) {
          // If replacing BGM on a mixed track, apply stronger bandpass/FFT denoise to isolate voice.
          final nfDb = (-20.0 - nr * 18.0).clamp(-42.0, -20.0).toStringAsFixed(1);
          aChain.add('highpass=f=85');
          aChain.add('afftdn=nf=$nfDb');
        }

        final dlgVol = (policy?.dialogueVolume ?? clip.volume)
            .clamp(0.0, 2.5)
            .toStringAsFixed(3);
        aChain.add('volume=$dlgVol');

        final fadeInMs = math.max(clip.fadeInMs, policy?.fadeInMs ?? 0);
        if (fadeInMs > 0) {
          aChain.add('afade=t=in:st=0:d=${Timecode.formatFfmpegSec(fadeInMs)}');
        }
        final fadeOutMs = math.max(clip.fadeOutMs, policy?.fadeOutMs ?? 0);
        if (fadeOutMs > 0 && fadeOutMs < segDurationSec * 1000) {
          final st = (segDurationSec - fadeOutMs / 1000.0).toStringAsFixed(3);
          aChain.add('afade=t=out:st=$st:d=${Timecode.formatFfmpegSec(fadeOutMs)}');
        }
        aChain.add('aformat=sample_rates=48000:channel_layouts=stereo');

        if (hasPolicyBgm &&
            (policy!.mode == AudioActionMode.keepDialogueReplaceBgm ||
                policy.mode == AudioActionMode.keepDialogueAddBgm)) {
          final dlgLabel = 'dlg$i';
          final bgmLabel = 'bgm$i';
          final bgmIdx = inputIndexByKey[policyBgmKey]!;
          final bgmVol = policy.bgmVolume.clamp(0.05, 1.0).toStringAsFixed(3);
          filters.add('[$inIdx:a]${aChain.join(',')}[$dlgLabel]');
          filters.add(
            '[$bgmIdx:a]atrim=start=0:end=${segDurationSec.toStringAsFixed(3)},'
            'asetpts=PTS-STARTPTS,volume=$bgmVol,'
            'afade=t=in:st=0:d=0.4,'
            'aformat=sample_rates=48000:channel_layouts=stereo[$bgmLabel]',
          );
          filters.add(
            '[$dlgLabel][$bgmLabel]amix=inputs=2:duration=first:dropout_transition=2:normalize=0[$aOut]',
          );
        } else {
          filters.add('[$inIdx:a]${aChain.join(',')}[$aOut]');
        }
      }
      aLabels.add(aOut);
    }

    // --- Video concatenation with optional cinematic xfade transitions ---
    String currentV = vLabels.first;
    String currentA = aLabels.first;
    if (clips.length > 1) {
      final hasAnyXfade = clips.skip(1).any(
            (c) =>
                c.transitionIn.type != TransitionType.none &&
                c.transitionIn.type.ffmpegName.isNotEmpty,
          );
      if (hasAnyXfade) {
        double offsetSec = clipDurationsSec.first;
        for (var i = 1; i < clips.length; i++) {
          final tr = clips[i].transitionIn;
          final rawDur = tr.type == TransitionType.none
              ? 0.0
              : (tr.durationMs / 1000.0);
          final safeDur = math.min(
            rawDur,
            math.min(clipDurationsSec[i - 1], clipDurationsSec[i]) * 0.4,
          );
          final nextV = 'vx$i';
          final nextA = 'ax$i';
          if (safeDur >= 0.08 && tr.type.ffmpegName.isNotEmpty) {
            final xfadeOffset = math.max(0.0, offsetSec - safeDur);
            filters.add(
              '[$currentV][${vLabels[i]}]xfade=transition=${tr.type.ffmpegName}:'
              'duration=${safeDur.toStringAsFixed(3)}:offset=${xfadeOffset.toStringAsFixed(3)}[$nextV]',
            );
            filters.add(
              '[$currentA][${aLabels[i]}]acrossfade=d=${safeDur.toStringAsFixed(3)}[$nextA]',
            );
            offsetSec = xfadeOffset + clipDurationsSec[i];
          } else {
            filters.add('[$currentV][${vLabels[i]}]concat=n=2:v=1:a=0[$nextV]');
            filters.add('[$currentA][${aLabels[i]}]concat=n=2:v=0:a=1[$nextA]');
            offsetSec += clipDurationsSec[i];
          }
          currentV = nextV;
          currentA = nextA;
        }
        totalTimelineSec = offsetSec;
      } else {
        final concatInputs = List.generate(
          clips.length,
          (i) => '[${vLabels[i]}][${aLabels[i]}]',
        ).join();
        filters.add('${concatInputs}concat=n=${clips.length}:v=1:a=1[vcat][acat]');
        currentV = 'vcat';
        currentA = 'acat';
      }
    }

    // --- Burned-in ASS subtitles (Telugu / Roman Telugu / Bilingual) ---
    if (request.subtitleAssPath != null && request.subtitleAssPath!.isNotEmpty) {
      final escapedSub = _escapeFilterPath(request.subtitleAssPath!);
      final fontsPart = (request.fontsDir != null && request.fontsDir!.isNotEmpty)
          ? ':fontsdir=${_escapeFilterPath(request.fontsDir!)}'
          : '';
      filters.add('[$currentV]subtitles=$escapedSub$fontsPart[vsub]');
      currentV = 'vsub';
    }

    // --- Mix global BGM & SFX timeline tracks (preserving dialogue!) ---
    final mixInputs = <String>['[$currentA]'];
    for (var i = 0; i < request.musicClips.length; i++) {
      final m = request.musicClips[i];
      final key = 'music:${m.id}';
      if (!inputIndexByKey.containsKey(key) || m.isMuted) continue;
      final idx = inputIndexByKey[key]!;
      final label = 'gmus$i';
      final dur = (m.sourceDurationMs / 1000.0).clamp(0.1, totalTimelineSec);
      final delayMs = m.timelineStartMs.clamp(0, 86400000);
      final vol = m.volume.clamp(0.0, 2.0).toStringAsFixed(3);
      final chain = <String>[
        'atrim=start=${Timecode.formatFfmpegSec(m.sourceStartMs)}:end=${(m.sourceStartMs / 1000.0 + dur).toStringAsFixed(3)}',
        'asetpts=PTS-STARTPTS',
        'volume=$vol',
        if (m.fadeInMs > 0) 'afade=t=in:st=0:d=${Timecode.formatFfmpegSec(m.fadeInMs)}',
        if (m.fadeOutMs > 0 && m.fadeOutMs < dur * 1000)
          'afade=t=out:st=${(dur - m.fadeOutMs / 1000.0).toStringAsFixed(3)}:d=${Timecode.formatFfmpegSec(m.fadeOutMs)}',
        if (delayMs > 0) 'adelay=$delayMs|$delayMs',
        'aformat=sample_rates=48000:channel_layouts=stereo',
      ];
      filters.add('[$idx:a]${chain.join(',')}[$label]');
      mixInputs.add('[$label]');
    }

    for (var i = 0; i < request.sfxClips.length; i++) {
      final s = request.sfxClips[i];
      final key = 'sfx:${s.id}';
      if (!inputIndexByKey.containsKey(key) || s.isMuted) continue;
      final idx = inputIndexByKey[key]!;
      final label = 'gsfx$i';
      final delayMs = s.timelineStartMs.clamp(0, 86400000);
      final vol = s.volume.clamp(0.0, 2.5).toStringAsFixed(3);
      final chain = <String>[
        'atrim=start=${Timecode.formatFfmpegSec(s.sourceStartMs)}:end=${Timecode.formatFfmpegSec(s.sourceEndMs)}',
        'asetpts=PTS-STARTPTS',
        'volume=$vol',
        if (delayMs > 0) 'adelay=$delayMs|$delayMs',
        'aformat=sample_rates=48000:channel_layouts=stereo',
      ];
      filters.add('[$idx:a]${chain.join(',')}[$label]');
      mixInputs.add('[$label]');
    }

    if (mixInputs.length > 1) {
      filters.add(
        '${mixInputs.join()}amix=inputs=${mixInputs.length}:duration=first:dropout_transition=2:normalize=0[amixed]',
      );
      currentA = 'amixed';
    }

    // Optional user-enabled branding attribution (OFF by default — zero unwanted watermarks!)
    if (request.exportBranding == ExportBrandingOption.subtleCorner) {
      filters.add(
        "[$currentV]drawtext=text='Steeve Flashedits':x=w-tw-28:y=28:fontsize=24:fontcolor=white@0.65:box=1:boxcolor=black@0.35:boxborderw=8[vbrand]",
      );
      currentV = 'vbrand';
    } else if (request.exportBranding == ExportBrandingOption.endCard &&
        totalTimelineSec > 2.0) {
      final showFrom = (totalTimelineSec - 2.0).toStringAsFixed(2);
      filters.add(
        "[$currentV]drawtext=text='Edited with Steeve Flashedits • Developed By Steeve Rohith':"
        "x=(w-tw)/2:y=h-th-64:fontsize=26:fontcolor=white@0.9:box=1:boxcolor=black@0.5:boxborderw=10:"
        "enable='gte(t\\,$showFrom)'[vbrand]",
      );
      currentV = 'vbrand';
    }

    // Subtle broadcast loudness safety limiter (-1 dBTP)
    filters.add('[$currentA]alimiter=limit=0.95[afinal]');
    currentA = 'afinal';

    args.addAll(['-filter_complex', filters.join(';')]);
    args.addAll(['-map', '[$currentV]', '-map', '[$currentA]']);

    // Video encoder config (HW accel when requested & supported, else libx264 high quality)
    final bitrate = request.videoBitrate ?? request.project.resolution.defaultBitrate;
    if (request.useHardwareAcceleration && hwEncoderOverride != null) {
      args.addAll([
        '-c:v', hwEncoderOverride,
        '-b:v', bitrate,
        '-pix_fmt', 'yuv420p',
      ]);
    } else {
      args.addAll([
        '-c:v', 'libx264',
        '-preset', request.x264Preset,
        '-crf', request.crf.toString(),
        '-maxrate', bitrate,
        '-bufsize', bitrate,
        '-pix_fmt', 'yuv420p',
        '-profile:v', 'high',
        '-level', '4.2',
      ]);
    }

    args.addAll([
      '-c:a', 'aac',
      '-b:a', request.audioBitrate,
      '-ar', '48000',
      '-ac', '2',
      '-movflags', '+faststart',
      '-r', fps.toString(),
      '-s', '${outW}x$outH',
      request.outputPath,
    ]);

    return args;
  }

  /// Extracts a 16kHz mono 16-bit PCM WAV for Silero VAD, Whisper.cpp, and Beat DSP.
  List<String> buildExtractWavArgs({
    required String inputPath,
    required String outputWavPath,
    int sampleRate = AppConstants.defaultSampleRate,
  }) {
    return [
      '-y',
      '-i', inputPath,
      '-vn',
      '-acodec', 'pcm_s16le',
      '-ar', sampleRate.toString(),
      '-ac', '1',
      outputWavPath,
    ];
  }

  /// Detects scene boundaries via FFmpeg `scdet` filter.
  List<String> buildSceneDetectArgs({
    required String inputPath,
    double threshold = 10.0,
  }) {
    return [
      '-i', inputPath,
      '-filter:v', 'scdet=t=${threshold.toStringAsFixed(1)}',
      '-f', 'null',
      '-',
    ];
  }

  /// Extracts evenly spaced JPEG frames for ML Kit face tracking & emotion scoring.
  List<String> buildSampleFramesArgs({
    required String inputPath,
    required String outputPattern,
    double fps = 0.5,
  }) {
    return [
      '-y',
      '-i', inputPath,
      '-vf', 'fps=${fps.toStringAsFixed(2)},scale=480:-2',
      '-q:v', '5',
      outputPattern,
    ];
  }

  List<String> _buildColorGradeFilters(
    ColorGradeSpec grade,
    Map<String, String> lutFilesByAssetName,
  ) {
    final out = <String>[];
    if (grade.lutAssetName != null &&
        lutFilesByAssetName.containsKey(grade.lutAssetName)) {
      final lutPath = _escapeFilterPath(lutFilesByAssetName[grade.lutAssetName]!);
      out.add('lut3d=file=$lutPath');
    }

    if (grade.brightness.abs() > 0.005 ||
        (grade.contrast - 1.0).abs() > 0.005 ||
        (grade.saturation - 1.0).abs() > 0.005) {
      out.add(
        'eq=brightness=${grade.brightness.toStringAsFixed(3)}:'
        'contrast=${grade.contrast.toStringAsFixed(3)}:'
        'saturation=${grade.saturation.toStringAsFixed(3)}',
      );
    }

    if (grade.temperature.abs() > 0.01 || grade.tint.abs() > 0.01) {
      final rs = (grade.temperature * 0.12).clamp(-0.3, 0.3).toStringAsFixed(3);
      final gs = (-grade.tint * 0.08).clamp(-0.3, 0.3).toStringAsFixed(3);
      final bs = (-grade.temperature * 0.12).clamp(-0.3, 0.3).toStringAsFixed(3);
      out.add('colorbalance=rm=$rs:gm=$gs:bm=$bs');
    }

    if (grade.sharpen > 0.05) {
      final amount = (grade.sharpen * 1.2).clamp(0.1, 1.5).toStringAsFixed(2);
      out.add('unsharp=5:5:$amount:5:5:0.0');
    }

    if (grade.vignette > 0.05) {
      final angle = (0.25 + grade.vignette * 0.55).toStringAsFixed(3);
      out.add('vignette=angle=$angle');
    }

    return out;
  }

  /// Chains `atempo` filters cleanly for speeds outside 0.5..2.0.
  String _buildAtempoChain(double speed) {
    final parts = <String>[];
    var remaining = speed;
    while (remaining > 2.0) {
      parts.add('atempo=2.0');
      remaining /= 2.0;
    }
    while (remaining < 0.5) {
      parts.add('atempo=0.5');
      remaining /= 0.5;
    }
    parts.add('atempo=${remaining.toStringAsFixed(3)}');
    return parts.join(',');
  }

  String _escapeFilterPath(String raw) {
    return raw
        .replaceAll(r'\', '/')
        .replaceAll(':', r'\:')
        .replaceAll("'", r"\'");
  }
}
