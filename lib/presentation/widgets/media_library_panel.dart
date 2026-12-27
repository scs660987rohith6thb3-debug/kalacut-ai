import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/timecode.dart';
import '../../domain/models/timeline_models.dart';
import '../../state/editor_providers.dart';
import '../components/studio_components.dart';

/// Media Library dock area showing project videos, images, audio, and reference assets
/// with thumbnails, durations, file sizes, and direct local import controls.
class MediaLibraryPanel extends ConsumerWidget {
  const MediaLibraryPanel({super.key});

  Future<void> _import(WidgetRef ref, MediaKind kind) async {
    final files = await FilePicker.pickFiles(
      type: switch (kind) {
        MediaKind.audio => FileType.audio,
        MediaKind.image => FileType.image,
        _ => FileType.video,
      },
    );
    for (final f in files) {
      if (f.path != null) {
        await ref.read(activeEditorProvider.notifier).importMediaFile(
              f.path!,
              kind: kind,
            );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editor = ref.watch(activeEditorProvider);
    final assets = editor.assets;

    return InspectorPanel(
      title: 'Media Library (${assets.length})',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: Size.zero,
            ),
            icon: const Icon(Icons.video_call_outlined, size: 14, color: AppColors.amber),
            label: const Text('Video', style: TextStyle(fontSize: 11, color: AppColors.amber)),
            onPressed: () => _import(ref, MediaKind.video),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: Size.zero,
            ),
            icon: const Icon(Icons.audio_file_outlined, size: 14, color: AppColors.teal),
            label: const Text('Audio', style: TextStyle(fontSize: 11, color: AppColors.teal)),
            onPressed: () => _import(ref, MediaKind.audio),
          ),
        ],
      ),
      child: assets.isEmpty
          ? const Center(
              child: Text(
                'No media imported yet. Add video or audio clips above.',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(8),
              itemCount: assets.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (_, i) {
                final a = assets[i];
                final hasThumb = a.thumbnailPath != null &&
                    a.thumbnailPath!.isNotEmpty &&
                    File(a.thumbnailPath!).existsSync();
                final kindLabel = switch (a.kind) {
                  MediaKind.video => 'VIDEO',
                  MediaKind.audio => 'AUDIO',
                  MediaKind.image => 'IMAGE',
                  MediaKind.referenceVideo => 'REF',
                };
                return Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          width: 52,
                          height: 36,
                          color: AppColors.surfaceHigh,
                          child: hasThumb
                              ? Image.file(
                                  File(a.thumbnailPath!),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => const Icon(
                                    Icons.videocam_outlined,
                                    size: 16,
                                    color: AppColors.textMuted,
                                  ),
                                )
                              : Icon(
                                  a.kind == MediaKind.audio
                                      ? Icons.graphic_eq_rounded
                                      : (a.kind == MediaKind.image
                                          ? Icons.image_outlined
                                          : Icons.videocam_outlined),
                                  size: 16,
                                  color: AppColors.textMuted,
                                ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              a.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$kindLabel • ${Timecode.formatShort(a.durationMs)} • ${a.width}×${a.height} • ${Timecode.formatBytes(a.fileSizeBytes)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.textMuted,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
