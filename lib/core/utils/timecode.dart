/// Accurate timecode utilities for timeline ruler, SRT, and ASS subtitles.
class Timecode {
  Timecode._();

  /// Formats milliseconds as `MM:SS.cc` (or `HH:MM:SS.cc` if >= 1 hour).
  static String formatMs(int ms) {
    final safeMs = ms < 0 ? 0 : ms;
    final hours = safeMs ~/ 3600000;
    final minutes = (safeMs % 3600000) ~/ 60000;
    final seconds = (safeMs % 60000) ~/ 1000;
    final centis = (safeMs % 1000) ~/ 10;
    if (hours > 0) {
      return '${_p2(hours)}:${_p2(minutes)}:${_p2(seconds)}.${_p2(centis)}';
    }
    return '${_p2(minutes)}:${_p2(seconds)}.${_p2(centis)}';
  }

  /// Short ruler label: `0:05`, `1:23`.
  static String formatShort(int ms) {
    final safeMs = ms < 0 ? 0 : ms;
    final totalSec = safeMs ~/ 1000;
    final m = totalSec ~/ 60;
    final s = totalSec % 60;
    return '$m:${_p2(s)}';
  }

  /// SRT timestamp: `00:01:23,450`.
  static String formatSrt(int ms) {
    final safeMs = ms < 0 ? 0 : ms;
    final h = safeMs ~/ 3600000;
    final m = (safeMs % 3600000) ~/ 60000;
    final s = (safeMs % 60000) ~/ 1000;
    final millis = safeMs % 1000;
    return '${_p2(h)}:${_p2(m)}:${_p2(s)},${_p3(millis)}';
  }

  /// ASS/SSA timestamp: `0:01:23.45`.
  static String formatAss(int ms) {
    final safeMs = ms < 0 ? 0 : ms;
    final h = safeMs ~/ 3600000;
    final m = (safeMs % 3600000) ~/ 60000;
    final s = (safeMs % 60000) ~/ 1000;
    final cs = (safeMs % 1000) ~/ 10;
    return '$h:${_p2(m)}:${_p2(s)}.${_p2(cs)}';
  }

  /// Seconds decimal formatted safely for FFmpeg filtergraphs.
  static String formatFfmpegSec(int ms) {
    final safe = ms < 0 ? 0 : ms;
    return (safe / 1000.0).toStringAsFixed(3);
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  static String _p2(int n) => n.toString().padLeft(2, '0');
  static String _p3(int n) => n.toString().padLeft(3, '0');
}
