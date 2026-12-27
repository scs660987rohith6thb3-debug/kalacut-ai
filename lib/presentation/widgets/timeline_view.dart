import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../domain/models/analysis_and_director_models.dart';
import '../../domain/models/editor_enums_and_specs.dart';
import '../../domain/models/timeline_models.dart';

/// Interactive multi-track NLE timeline with:
/// - Zoomable timecode ruler & playhead scrubbing
/// - Beat markers from DSP BeatDetectionEngine
/// - Hook 1 & Hook 2 bars
/// - Separate tracks (Video, B-Roll, Original Dialogue [LOCKABLE], Music/BGM, SFX, Telugu Captions)
/// - Waveform bars painted per clip
/// - Tap clip to select, drag ruler to scrub
class MultiTrackTimelineView extends StatelessWidget {
  const MultiTrackTimelineView({
    super.key,
    required this.tracks,
    required this.clips,
    required this.captions,
    required this.hooks,
    required this.beatMarkers,
    required this.selectedClipId,
    required this.playheadMs,
    required this.totalDurationMs,
    required this.zoom,
    required this.captionMode,
    required this.onSelectClip,
    required this.onScrub,
    required this.onToggleTrackMute,
    required this.onToggleTrackLock,
    required this.onZoomChanged,
  });

  final List<TimelineTrack> tracks;
  final List<TimelineClip> clips;
  final List<CaptionCue> captions;
  final List<HookSpec> hooks;
  final List<BeatMarker> beatMarkers;
  final String? selectedClipId;
  final int playheadMs;
  final int totalDurationMs;
  final double zoom;
  final CaptionDisplayMode captionMode;
  final ValueChanged<String> onSelectClip;
  final ValueChanged<int> onScrub;
  final ValueChanged<String> onToggleTrackMute;
  final ValueChanged<String> onToggleTrackLock;
  final ValueChanged<double> onZoomChanged;

  static const double _headerWidth = 86;
  static const double _trackHeight = 40;
  static const double _rulerHeight = 24;

  double get _pxPerSec => 58.0 * zoom;

  @override
  Widget build(BuildContext context) {
    final effectiveDurMs = math.max(10000, totalDurationMs + 3000);
    final totalWidth = (effectiveDurMs / 1000.0) * _pxPerSec;
    final playheadX = (playheadMs / 1000.0) * _pxPerSec;

    return Column(
      children: [
        // Mini zoom header bar
        Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          color: AppColors.surface,
          child: Row(
            children: [
              const Icon(Icons.layers_rounded, size: 14, color: AppColors.textMuted),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '${tracks.length} Tracks • ${clips.length} Clips',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 10.5),
                ),
              ),
              if (beatMarkers.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.teal.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${beatMarkers.length} beats',
                    style: const TextStyle(
                      color: AppColors.teal,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                icon: const Icon(Icons.zoom_out_rounded, size: 16),
                onPressed: () => onZoomChanged(zoom - 0.25),
              ),
              Text(
                '${(zoom * 100).round()}%',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                icon: const Icon(Icons.zoom_in_rounded, size: 16),
                onPressed: () => onZoomChanged(zoom + 0.25),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Fixed left track headers
              SizedBox(
                width: _headerWidth,
                child: Column(
                  children: [
                    Container(
                      height: _rulerHeight,
                      color: AppColors.surfaceElevated,
                      alignment: Alignment.center,
                      child: const Text(
                        'TIMELINE',
                        style: TextStyle(
                          fontSize: 9,
                          letterSpacing: 0.8,
                          color: AppColors.textMuted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        physics: const NeverScrollableScrollPhysics(),
                        child: Column(
                          children: tracks.map(_buildTrackHeader).toList(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(width: 1, color: AppColors.borderStrong),
              // Horizontally scrollable lanes
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: totalWidth,
                    child: Stack(
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Timecode ruler + beat dots + hook spans (tap/drag to scrub)
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapDown: (d) =>
                                  _scrubFromDx(d.localPosition.dx, effectiveDurMs),
                              onHorizontalDragUpdate: (d) =>
                                  _scrubFromDx(d.localPosition.dx, effectiveDurMs),
                              child: SizedBox(
                                height: _rulerHeight,
                                width: totalWidth,
                                child: CustomPaint(
                                  painter: _RulerPainter(
                                    pxPerSec: _pxPerSec,
                                    totalMs: effectiveDurMs,
                                    beats: beatMarkers,
                                    hooks: hooks,
                                  ),
                                ),
                              ),
                            ),
                            // Track lanes
                            Expanded(
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: tracks
                                      .map((t) => _buildTrackLane(t, totalWidth))
                                      .toList(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        // Vertical amber playhead needle
                        Positioned(
                          left: playheadX.clamp(0, totalWidth - 2),
                          top: 0,
                          bottom: 0,
                          child: IgnorePointer(
                            child: Column(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: const BoxDecoration(
                                    color: AppColors.amber,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                Expanded(
                                  child: Container(
                                    width: 2,
                                    color: AppColors.amber,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _scrubFromDx(double dx, int maxMs) {
    final ms = ((dx / _pxPerSec) * 1000).round().clamp(0, maxMs);
    onScrub(ms);
  }

  Widget _buildTrackHeader(TimelineTrack track) {
    final isDialogue = track.type == TrackType.originalAudio;
    return Container(
      height: _trackHeight,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: track.type.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  switch (track.type) {
                    TrackType.video => 'V1 Video',
                    TrackType.overlay => 'V2 Over',
                    TrackType.originalAudio => 'A1 Voice',
                    TrackType.music => 'A2 Music',
                    TrackType.sfx => 'SFX',
                    TrackType.captions => 'T1 Text',
                    TrackType.effects => 'FX LUT',
                  },
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              InkWell(
                onTap: () => onToggleTrackLock(track.id),
                child: Padding(
                  padding: const EdgeInsets.only(right: 6, top: 2),
                  child: Icon(
                    track.isLocked ? Icons.lock_rounded : Icons.lock_open_rounded,
                    size: 13,
                    color: track.isLocked
                        ? (isDialogue ? AppColors.emerald : AppColors.amber)
                        : AppColors.textMuted,
                  ),
                ),
              ),
              if (track.type != TrackType.captions)
                InkWell(
                  onTap: () => onToggleTrackMute(track.id),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      track.isMuted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      size: 13,
                      color: track.isMuted ? AppColors.rose : AppColors.textMuted,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTrackLane(TimelineTrack track, double totalWidth) {
    if (track.type == TrackType.captions) {
      return Container(
        height: _trackHeight,
        width: totalWidth,
        decoration: const BoxDecoration(
          color: Color(0xFF0E121B),
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Stack(
          children: captions.map((cue) {
            final left = (cue.startMs / 1000.0) * _pxPerSec;
            final width =
                math.max(24.0, ((cue.endMs - cue.startMs) / 1000.0) * _pxPerSec);
            return Positioned(
              left: left,
              top: 5,
              width: width,
              height: _trackHeight - 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: cue.isHookCandidate
                      ? AppColors.amber.withValues(alpha: 0.28)
                      : AppColors.cyan.withValues(alpha: 0.20),
                  border: Border.all(
                    color: cue.isHookCandidate ? AppColors.amber : AppColors.cyan,
                    width: 1,
                  ),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  cue.displayText(captionMode).replaceAll('\n', ' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    fontFamilyFallback: [AppConstants.teluguFontFamily],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      );
    }

    // Mirror original dialogue track visually from video clips that retain dialogue,
    // and mirror Effects / LUT track from video clips that have grading or effects!
    final laneClips = track.type == TrackType.originalAudio
        ? clips.where((c) => c.isDialogueProtected || c.volume > 0).toList()
        : track.type == TrackType.effects
            ? clips
                .where((c) => c.colorGrade.presetId != 'none' || c.effects.isNotEmpty)
                .toList()
            : clips.where((c) => c.trackId == track.id).toList();

    return Container(
      height: _trackHeight,
      width: totalWidth,
      decoration: BoxDecoration(
        color: track.isMuted ? const Color(0xFF0A0C10) : const Color(0xFF0D1119),
        border: const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Stack(
        children: laneClips.map((clip) {
          final left = (clip.timelineStartMs / 1000.0) * _pxPerSec;
          final width =
              math.max(20.0, (clip.timelineDurationMs / 1000.0) * _pxPerSec);
          final isSelected = clip.id == selectedClipId;
          final baseColor = track.type.color;

          return Positioned(
            left: left,
            top: 4,
            width: width,
            height: _trackHeight - 8,
            child: GestureDetector(
              onTap: () => onSelectClip(clip.id),
              child: Container(
                decoration: BoxDecoration(
                  color: baseColor.withValues(
                    alpha: track.isMuted ? 0.14 : (isSelected ? 0.42 : 0.28),
                  ),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isSelected
                        ? AppColors.amber
                        : baseColor.withValues(alpha: 0.75),
                    width: isSelected ? 1.8 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    // Real PCM waveform bars on dialogue/audio lanes
                    if (clip.waveformPeaks.isNotEmpty &&
                        (track.type == TrackType.originalAudio ||
                            track.type == TrackType.music ||
                            track.type == TrackType.sfx))
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _WaveformPainter(
                            peaks: clip.waveformPeaks,
                            color: track.type == TrackType.originalAudio
                                ? AppColors.emerald.withValues(alpha: 0.55)
                                : baseColor.withValues(alpha: 0.65),
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        children: [
                          if (clip.hookTag != null) ...[
                            Icon(
                              Icons.bolt_rounded,
                              size: 11,
                              color: clip.hookTag == 'hook1'
                                  ? AppColors.amber
                                  : AppColors.violet,
                            ),
                            const SizedBox(width: 2),
                          ],
                          if (track.type == TrackType.originalAudio &&
                              clip.isDialogueProtected) ...[
                            const Icon(
                              Icons.lock_rounded,
                              size: 10,
                              color: AppColors.emerald,
                            ),
                            const SizedBox(width: 2),
                          ],
                          Expanded(
                            child: Text(
                              track.type == TrackType.originalAudio
                                  ? 'Dialogue • ${(clip.volume * 100).round()}%'
                                  : track.type == TrackType.effects
                                      ? (clip.colorGrade.presetId != 'none'
                                          ? 'LUT: ${clip.colorGrade.presetId}'
                                          : clip.effects.join(', '))
                                      : clip.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (clip.transitionIn.type != TransitionType.none &&
                              track.type == TrackType.video)
                            const Icon(
                              Icons.compare_arrows_rounded,
                              size: 12,
                              color: AppColors.amber,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _RulerPainter extends CustomPainter {
  const _RulerPainter({
    required this.pxPerSec,
    required this.totalMs,
    required this.beats,
    required this.hooks,
  });

  final double pxPerSec;
  final int totalMs;
  final List<BeatMarker> beats;
  final List<HookSpec> hooks;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = AppColors.surfaceElevated;
    canvas.drawRect(Offset.zero & size, bg);

    // Draw Hook 1 & Hook 2 ribbons along bottom of ruler.
    for (final h in hooks.where((h) => h.isEnabled)) {
      final startX = (h.startMs / 1000.0) * pxPerSec;
      final endX = (h.endMs / 1000.0) * pxPerSec;
      final paint = Paint()
        ..color = (h.role == HookRole.hook1ScrollStop
                ? AppColors.amber
                : AppColors.violet)
            .withValues(alpha: 0.45);
      canvas.drawRect(
        Rect.fromLTRB(startX, size.height - 4, endX, size.height),
        paint,
      );
    }

    // Draw second ticks & labels.
    final tickPaint = Paint()
      ..color = AppColors.borderStrong
      ..strokeWidth = 1;
    final totalSec = totalMs ~/ 1000;
    final step = pxPerSec < 36 ? 2 : 1;

    for (var s = 0; s <= totalSec; s += step) {
      final x = s * pxPerSec;
      canvas.drawLine(Offset(x, size.height - 8), Offset(x, size.height), tickPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: Timecode.formatShort(s * 1000),
          style: const TextStyle(color: AppColors.textMuted, fontSize: 9.5),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x + 3, 2));
    }

    // Draw beat markers as teal diamonds.
    final beatPaint = Paint()..color = AppColors.teal;
    for (final b in beats) {
      final x = (b.timeMs / 1000.0) * pxPerSec;
      canvas.drawCircle(
        Offset(x, size.height - 3),
        b.isDownbeat ? 2.6 : 1.7,
        beatPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RulerPainter oldDelegate) =>
      oldDelegate.pxPerSec != pxPerSec ||
      oldDelegate.beats.length != beats.length ||
      oldDelegate.hooks.length != hooks.length;
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({
    required this.peaks,
    required this.color,
  });

  final List<double> peaks;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    final step = math.max(3.0, size.width / peaks.length);
    final midY = size.height / 2;
    for (var i = 0; i < peaks.length; i++) {
      final x = i * step;
      if (x > size.width) break;
      final h = (peaks[i].clamp(0.08, 1.0) * (size.height * 0.72)) / 2;
      canvas.drawLine(Offset(x, midY - h), Offset(x, midY + h), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.peaks != peaks;
}
