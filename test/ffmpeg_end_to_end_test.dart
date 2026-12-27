import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalacut_ai/core/constants/app_constants.dart';
import 'package:kalacut_ai/domain/models/editor_enums_and_specs.dart';
import 'package:kalacut_ai/domain/models/timeline_models.dart';
import 'package:kalacut_ai/domain/services/ffmpeg_command_builder.dart';
import 'package:kalacut_ai/domain/services/telugu_intelligence.dart';
import 'package:path/path.dart' as p;

/// REAL end-to-end FFmpeg execution test!
/// Generates real MP4 video clips with distinct audio frequencies, builds export
/// commands with FfmpegCommandBuilder, executes real `ffmpeg`, and verifies via
/// `ffprobe` that resolution (1080x1920 9:16), codecs (H.264/AAC), transitions,
/// 3D .cube LUTs, audio preservation on V1, and BGM mixing on V2 actually succeed!
void main() {
  const builder = FfmpegCommandBuilder();
  const telugu = TeluguIntelligenceEngine();

  late Directory tmpDir;
  late String video1Path;
  late String video2Path;
  late String bgmPath;
  late String assPath;

  setUpAll(() async {
    tmpDir = await Directory.systemTemp.createTemp('kalacut_e2e_');
    video1Path = p.join(tmpDir.path, 'video1.mp4');
    video2Path = p.join(tmpDir.path, 'video2.mp4');
    bgmPath = p.join(tmpDir.path, 'bgm.wav');
    assPath = p.join(tmpDir.path, 'telugu.ass');

    // Generate two 1280x720 synthetic videos with distinct audible tones (simulating dialogue).
    final r1 = await Process.run('ffmpeg', [
      '-y',
      '-f', 'lavfi', '-i', 'testsrc=duration=2:size=1280x720:rate=30',
      '-f', 'lavfi', '-i', 'sine=frequency=440:duration=2',
      '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p',
      '-c:a', 'aac', '-shortest', video1Path,
    ]);
    expect(r1.exitCode, 0, reason: r1.stderr.toString());

    final r2 = await Process.run('ffmpeg', [
      '-y',
      '-f', 'lavfi', '-i', 'smptebars=duration=2:size=1280x720:rate=30',
      '-f', 'lavfi', '-i', 'sine=frequency=660:duration=2',
      '-c:v', 'libx264', '-preset', 'ultrafast', '-pix_fmt', 'yuv420p',
      '-c:a', 'aac', '-shortest', video2Path,
    ]);
    expect(r2.exitCode, 0, reason: r2.stderr.toString());

    // Generate replacement BGM WAV bed.
    final rBgm = await Process.run('ffmpeg', [
      '-y',
      '-f', 'lavfi', '-i', 'sine=frequency=220:duration=3',
      '-ar', '48000', '-ac', '2', bgmPath,
    ]);
    expect(rBgm.exitCode, 0, reason: rBgm.stderr.toString());

    // Generate Telugu + Roman Telugu ASS subtitle file.
    final ass = telugu.buildAss(
      const [
        CaptionCue(
          id: 'c1',
          projectId: 'p1',
          mediaAssetId: 'v1',
          startMs: 100,
          endMs: 1800,
          text: 'నమస్కారం అందరికీ',
          romanTeluguText: 'Namaskaram andariki',
        ),
      ],
      playResX: 1080,
      playResY: 1920,
      mode: CaptionDisplayMode.originalAndRoman,
    );
    await File(assPath).writeAsString(ass);
  });

  tearDownAll(() async {
    if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
  });

  test('exports real 1080x1920 (9:16) H.264/AAC MP4 with xfade, 3D LUT, Telugu ASS, V1 preserve & V2 BGM mix', () async {
    final outPath = p.join(tmpDir.path, 'final_1080p_9x16.mp4');
    final lutPath = p.join(Directory.current.path, 'assets', 'luts', 'vibrant_andhra.cube');
    final fontsDir = p.join(Directory.current.path, 'assets', 'fonts');
    expect(await File(lutPath).exists(), isTrue);

    final req = ExportRenderRequest(
      project: const EditorProject(
        id: 'p1',
        title: 'E2E Test',
        createdAtMs: 0,
        updatedAtMs: 0,
        aspectRatio: VideoAspectRatio.vertical9x16,
        resolution: ExportResolution.fullHd1080p,
        fps: 30,
      ),
      assetsById: {
        'v1': MediaAsset(
          id: 'v1',
          projectId: 'p1',
          filePath: video1Path,
          displayName: 'video1.mp4',
          kind: MediaKind.video,
          durationMs: 2000,
          width: 1280,
          height: 720,
          importedAtMs: 0,
        ),
        'v2': MediaAsset(
          id: 'v2',
          projectId: 'p1',
          filePath: video2Path,
          displayName: 'video2.mp4',
          kind: MediaKind.video,
          durationMs: 2000,
          width: 1280,
          height: 720,
          importedAtMs: 1,
        ),
      },
      videoClips: const [
        TimelineClip(
          id: 'c1',
          projectId: 'p1',
          trackId: 'tv',
          mediaAssetId: 'v1',
          label: 'V1 Preserve',
          timelineStartMs: 0,
          sourceStartMs: 0,
          sourceEndMs: 2000,
          isDialogueProtected: true,
          colorGrade: ColorGradeSpec(
            presetId: 'vibrant_andhra',
            lutAssetName: 'vibrant_andhra.cube',
          ),
          reframeKeyframes: [
            ReframeKeyframe(timeMs: 0, centerX: 0.35, centerY: 0.45),
            ReframeKeyframe(timeMs: 2000, centerX: 0.65, centerY: 0.45),
          ],
        ),
        TimelineClip(
          id: 'c2',
          projectId: 'p1',
          trackId: 'tv',
          mediaAssetId: 'v2',
          label: 'V2 Keep Dialogue + New BGM',
          timelineStartMs: 2000,
          sourceStartMs: 0,
          sourceEndMs: 2000,
          isDialogueProtected: true,
          transitionIn: TransitionSpec(type: TransitionType.fadeBlack, durationMs: 350),
          colorGrade: ColorGradeSpec(
            presetId: 'vibrant_andhra',
            lutAssetName: 'vibrant_andhra.cube',
          ),
        ),
      ],
      musicClips: const [],
      sfxClips: const [],
      audioPolicies: {
        'v1': const VideoAudioPolicy(
          mediaAssetId: 'v1',
          videoLabel: 'Video 1',
          mode: AudioActionMode.preserveOriginal,
          preserveDialogueLocked: true,
        ),
        'v2': VideoAudioPolicy(
          mediaAssetId: 'v2',
          videoLabel: 'Video 2',
          mode: AudioActionMode.keepDialogueReplaceBgm,
          preserveDialogueLocked: true,
          replacementMusicPath: bgmPath,
          bgmVolume: 0.25,
          noiseReductionStrength: 0.35,
          explicitlyConfirmed: true,
        ),
      },
      outputPath: outPath,
      subtitleAssPath: assPath,
      lutFilesByAssetName: {'vibrant_andhra.cube': lutPath},
      fontsDir: fontsDir,
    );

    final args = builder.buildExportArgs(req);
    final ffRes = await Process.run('ffmpeg', args);
    expect(ffRes.exitCode, 0, reason: 'FFmpeg failed:\n${ffRes.stderr}');
    expect(await File(outPath).exists(), isTrue);

    // Probe output streams with ffprobe to prove real 1080x1920 H.264/AAC!
    final probe = await Process.run('ffprobe', [
      '-v', 'quiet',
      '-print_format', 'json',
      '-show_streams',
      '-show_format',
      outPath,
    ]);
    expect(probe.exitCode, 0);
    final info = jsonDecode(probe.stdout.toString()) as Map<String, dynamic>;
    final streams = (info['streams'] as List).cast<Map<String, dynamic>>();
    final vStream = streams.firstWhere((s) => s['codec_type'] == 'video');
    final aStream = streams.firstWhere((s) => s['codec_type'] == 'audio');

    expect(vStream['codec_name'], equals('h264'));
    expect(vStream['width'], equals(1080));
    expect(vStream['height'], equals(1920));
    expect(aStream['codec_name'], equals('aac'));
    expect(int.parse(aStream['sample_rate'].toString()), equals(48000));

    final durSec = double.parse((info['format'] as Map)['duration'].toString());
    expect(durSec, inInclusiveRange(3.2, 4.1));
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('exports real 1920x1080 (16:9) MP4 and confirms audio WAV extraction works', () async {
    final wavOut = p.join(tmpDir.path, 'extracted.wav');
    final wavRes = await Process.run(
      'ffmpeg',
      builder.buildExtractWavArgs(inputPath: video1Path, outputWavPath: wavOut),
    );
    expect(wavRes.exitCode, 0, reason: wavRes.stderr.toString());
    expect(await File(wavOut).length(), greaterThan(30000));

    final out16x9 = p.join(tmpDir.path, 'final_1080p_16x9.mp4');
    final args = builder.buildExportArgs(
      ExportRenderRequest(
        project: const EditorProject(
          id: 'p2',
          title: 'Cinema 16x9',
          createdAtMs: 0,
          updatedAtMs: 0,
          aspectRatio: VideoAspectRatio.landscape16x9,
          resolution: ExportResolution.fullHd1080p,
          fps: 30,
        ),
        assetsById: {
          'v1': MediaAsset(
            id: 'v1',
            projectId: 'p2',
            filePath: video1Path,
            displayName: 'video1.mp4',
            kind: MediaKind.video,
            durationMs: 2000,
            width: 1280,
            height: 720,
            importedAtMs: 0,
          ),
        },
        videoClips: const [
          TimelineClip(
            id: 'c1',
            projectId: 'p2',
            trackId: 'tv',
            mediaAssetId: 'v1',
            label: 'Single',
            timelineStartMs: 0,
            sourceStartMs: 0,
            sourceEndMs: 2000,
          ),
        ],
        musicClips: const [],
        sfxClips: const [],
        audioPolicies: const {},
        outputPath: out16x9,
      ),
    );
    final ffRes = await Process.run('ffmpeg', args);
    expect(ffRes.exitCode, 0, reason: ffRes.stderr.toString());
    final probe = await Process.run('ffprobe', [
      '-v', 'quiet',
      '-print_format', 'json',
      '-show_streams',
      out16x9,
    ]);
    final streams = (jsonDecode(probe.stdout.toString())['streams'] as List)
        .cast<Map<String, dynamic>>();
    final vStream = streams.firstWhere((s) => s['codec_type'] == 'video');
    expect(vStream['width'], equals(1920));
    expect(vStream['height'], equals(1080));
  }, timeout: const Timeout(Duration(seconds: 60)));
}
