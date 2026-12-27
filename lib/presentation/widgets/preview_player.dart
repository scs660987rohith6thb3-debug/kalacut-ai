import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../domain/models/editor_enums_and_specs.dart';
import '../../domain/models/timeline_models.dart';

class PreviewPlayer extends StatefulWidget {
  const PreviewPlayer({
    super.key,
    required this.aspectRatio,
    required this.activeClip,
    required this.activeAsset,
    required this.activeCaption,
    required this.captionMode,
    required this.activeHook,
    required this.playheadMs,
    required this.totalDurationMs,
    required this.onPositionChanged,
    this.subtitleStyle,
    this.showSafeZones = true,
    this.fps = 30,
    this.onToggleFullscreen,
  });

  final VideoAspectRatio aspectRatio;
  final TimelineClip? activeClip;
  final MediaAsset? activeAsset;
  final CaptionCue? activeCaption;
  final CaptionDisplayMode captionMode;
  final HookSpec? activeHook;
  final int playheadMs;
  final int totalDurationMs;
  final ValueChanged<int> onPositionChanged;
  final SubtitleStyleSpec? subtitleStyle;
  final bool showSafeZones;
  final int fps;
  final VoidCallback? onToggleFullscreen;

  @override
  State<PreviewPlayer> createState() => _PreviewPlayerState();
}

class _PreviewPlayerState extends State<PreviewPlayer> {
  VideoPlayerController? _controller;
  String? _loadedPath;
  bool _isPlaying = false;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _syncVideoSource();
  }

  @override
  void didUpdateWidget(covariant PreviewPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeAsset?.filePath != widget.activeAsset?.filePath) {
      _syncVideoSource();
    } else if (!_isPlaying &&
        oldWidget.playheadMs != widget.playheadMs &&
        _initialized &&
        _controller != null &&
        widget.activeClip != null) {
      final relMs = (widget.playheadMs - widget.activeClip!.timelineStartMs)
          .clamp(0, widget.activeClip!.timelineDurationMs);
      final srcMs =
          widget.activeClip!.sourceStartMs + (relMs * widget.activeClip!.speed).round();
      _controller!.seekTo(Duration(milliseconds: srcMs));
    }
  }

  Future<void> _syncVideoSource() async {
    final path = widget.activeAsset?.filePath;
    if (path == null || path == _loadedPath) return;
    _loadedPath = path;

    final old = _controller;
    _controller = null;
    _initialized = false;
    await old?.dispose();

    if (!File(path).existsSync()) {
      if (mounted) setState(() {});
      return;
    }

    try {
      final ctrl = VideoPlayerController.file(File(path));
      await ctrl.initialize();
      ctrl.addListener(_onControllerTick);
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      _controller = ctrl;
      _initialized = true;
      if (widget.activeClip != null) {
        await ctrl.seekTo(
          Duration(milliseconds: widget.activeClip!.sourceStartMs),
        );
      }
      setState(() {});
    } catch (_) {
      if (mounted) setState(() {});
    }
  }

  void _onControllerTick() {
    final ctrl = _controller;
    if (ctrl == null || !_initialized || !_isPlaying) return;
    final clip = widget.activeClip;
    if (clip == null) return;
    final srcMs = ctrl.value.position.inMilliseconds;
    final timelineMs = clip.timelineStartMs +
        ((srcMs - clip.sourceStartMs) / clip.speed).round();
    widget.onPositionChanged(
      timelineMs.clamp(0, widget.totalDurationMs),
    );
    if (srcMs >= clip.sourceEndMs) {
      ctrl.pause();
      if (mounted) setState(() => _isPlaying = false);
    }
  }

  Future<void> _togglePlay() async {
    final ctrl = _controller;
    if (ctrl == null || !_initialized) return;
    if (_isPlaying) {
      await ctrl.pause();
      setState(() => _isPlaying = false);
    } else {
      await ctrl.setVolume(
        (widget.activeClip?.isMuted ?? false) ? 0.0 : (widget.activeClip?.volume ?? 1.0).clamp(0.0, 1.0),
      );
      await ctrl.setPlaybackSpeed(
        (widget.activeClip?.speed ?? 1.0).clamp(0.25, 2.0),
      );
      await ctrl.play();
      setState(() => _isPlaying = true);
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onControllerTick);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final grade = widget.activeClip?.colorGrade ?? const ColorGradeSpec();

    return Column(
      children: [
        Expanded(
          child: Container(
            width: double.infinity,
            color: const Color(0xFF05070A),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: AspectRatio(
              aspectRatio: widget.aspectRatio.ratio,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E121A),
                    border: Border.all(color: AppColors.borderStrong, width: 1),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Live video frame with real-time ColorMatrix grading
                      if (_initialized && _controller != null)
                        ColorFiltered(
                          colorFilter: ColorFilter.matrix(grade.toColorMatrix()),
                          child: FittedBox(
                            fit: BoxFit.cover,
                            clipBehavior: Clip.hardEdge,
                            child: SizedBox(
                              width: _controller!.value.size.width,
                              height: _controller!.value.size.height,
                              child: VideoPlayer(_controller!),
                            ),
                          ),
                        )
                      else if (widget.activeAsset?.thumbnailPath != null &&
                          File(widget.activeAsset!.thumbnailPath!).existsSync())
                        ColorFiltered(
                          colorFilter: ColorFilter.matrix(grade.toColorMatrix()),
                          child: Image.file(
                            File(widget.activeAsset!.thumbnailPath!),
                            fit: BoxFit.cover,
                          ),
                        )
                      else
                        _EmptyPreviewPlaceholder(ratio: widget.aspectRatio),

                      // Subtle vignette preview
                      if (grade.vignette > 0.05)
                        IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: RadialGradient(
                                radius: 0.9,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withValues(
                                    alpha: (grade.vignette * 0.75).clamp(0.0, 0.75),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                      // Social 9:16 safe-zone guide
                      if (widget.showSafeZones &&
                          widget.aspectRatio == VideoAspectRatio.vertical9x16)
                        IgnorePointer(
                          child: Container(
                            margin: const EdgeInsets.fromLTRB(12, 24, 34, 48),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.14),
                                width: 0.7,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),

                      // Active Two-Hook Engine badge (Hook 1 / Hook 2)
                      if (widget.activeHook != null && widget.activeHook!.isEnabled)
                        Positioned(
                          top: 10,
                          left: 10,
                          right: 10,
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: (widget.activeHook!.role ==
                                            HookRole.hook1ScrollStop
                                        ? AppColors.amber
                                        : AppColors.violet)
                                    .withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    widget.activeHook!.role ==
                                            HookRole.hook1ScrollStop
                                        ? Icons.bolt_rounded
                                        : Icons.auto_awesome_rounded,
                                    size: 13,
                                    color: Colors.black,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      widget.activeHook!.role ==
                                              HookRole.hook1ScrollStop
                                          ? 'HOOK 1: ${widget.activeHook!.headline}'
                                          : 'HOOK 2: ${widget.activeHook!.headline}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.black,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                      // Live synchronized multilingual / Roman / bilingual subtitle overlay
                      if (widget.activeCaption != null)
                        Positioned(
                          left: 10,
                          right: 10,
                          top: widget.subtitleStyle?.position == SubtitlePosition.top
                              ? 36
                              : (widget.subtitleStyle?.position == SubtitlePosition.middle ? 0 : null),
                          bottom: widget.subtitleStyle?.position == SubtitlePosition.top
                              ? null
                              : (widget.subtitleStyle?.position == SubtitlePosition.middle ? 0 : 18),
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: (widget.subtitleStyle?.showBackgroundBox ?? true)
                                  ? BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.68),
                                      borderRadius: BorderRadius.circular(6),
                                    )
                                  : null,
                              child: Text(
                                widget.activeCaption!
                                    .displayText(widget.captionMode),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: widget.subtitleStyle != null
                                      ? Color(widget.subtitleStyle!.primaryColorHex)
                                      : Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: (widget.subtitleStyle?.bold ?? true)
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  height: 1.25,
                                  fontFamilyFallback: const [
                                    AppConstants.teluguFontFamily,
                                  ],
                                  shadows: const [
                                    Shadow(
                                      blurRadius: 4,
                                      color: Colors.black,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),

                      // Dialogue protection indicator
                      if (widget.activeClip != null &&
                          widget.activeClip!.isDialogueProtected)
                        Positioned(
                          bottom: 6,
                          right: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.emerald.withValues(alpha: 0.2),
                              border: Border.all(
                                color: AppColors.emerald.withValues(alpha: 0.6),
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.lock_rounded,
                                  size: 10,
                                  color: AppColors.emerald,
                                ),
                                SizedBox(width: 3),
                                Text(
                                  'AUDIO SAFE',
                                  style: TextStyle(
                                    color: AppColors.emerald,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w700,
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
          ),
        ),
        // Compact NLE transport bar with frame stepping & fullscreen toggle
        Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(
              top: BorderSide(color: AppColors.border),
              bottom: BorderSide(color: AppColors.border),
            ),
          ),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  '${Timecode.formatMs(widget.playheadMs)} / ${Timecode.formatMs(widget.totalDurationMs)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.tabularTimecode.copyWith(color: AppColors.amber, fontSize: 10),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Previous Frame',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                icon: const Icon(Icons.chevron_left_rounded, size: 19),
                onPressed: () {
                  final frameMs = (1000 / widget.fps.clamp(1, 120)).round();
                  widget.onPositionChanged(
                    (widget.playheadMs - frameMs).clamp(0, widget.totalDurationMs),
                  );
                },
              ),
              InkWell(
                onTap: _togglePlay,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: const BoxDecoration(
                    color: AppColors.amber,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: const Color(0xFF140D04),
                    size: 18,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next Frame',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                icon: const Icon(Icons.chevron_right_rounded, size: 19),
                onPressed: () {
                  final frameMs = (1000 / widget.fps.clamp(1, 120)).round();
                  widget.onPositionChanged(
                    (widget.playheadMs + frameMs).clamp(0, widget.totalDurationMs),
                  );
                },
              ),
              const SizedBox(width: 4),
              Text(
                widget.aspectRatio.id,
                style: AppTypography.tabularTimecode.copyWith(
                  fontSize: 10,
                  color: AppColors.textSecondary,
                ),
              ),
              if (widget.onToggleFullscreen != null)
                IconButton(
                  tooltip: 'Full-screen Preview',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                  icon: const Icon(Icons.fullscreen_rounded, size: 18, color: AppColors.textSecondary),
                  onPressed: widget.onToggleFullscreen,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyPreviewPlaceholder extends StatelessWidget {
  const _EmptyPreviewPlaceholder({required this.ratio});
  final VideoAspectRatio ratio;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.video_library_outlined,
              size: 28,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 6),
            const Text(
              'Import a video to begin editing',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
            ),
            const SizedBox(height: 2),
            Text(
              'Canvas ${ratio.id}',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }
}
