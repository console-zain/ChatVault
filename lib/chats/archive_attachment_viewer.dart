import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../archive/archive_models.dart';
import '../archive/archive_store.dart';
import 'archive_video.dart' if (dart.library.js_interop) 'archive_video_web.dart';

bool isAndroidArchiveVideo(ArchiveAttachment attachment) =>
    hasPrivateArchive && attachment.mimeType.startsWith('video/');

String archiveEntryDisplayTitle(PreviewEvent event) =>
    event.attachments.any(isAndroidArchiveVideo) ? 'Video' : event.entryTitle;

class ArchiveVideoThumbnail extends StatefulWidget {
  const ArchiveVideoThumbnail({super.key, required this.attachment, this.width = 168});

  final ArchiveAttachment attachment;
  final double width;

  @override
  State<ArchiveVideoThumbnail> createState() => _ArchiveVideoThumbnailState();
}

class _ArchiveVideoThumbnailState extends State<ArchiveVideoThumbnail> {
  late Future<Uint8List?> thumbnail = loadAndroidVideoThumbnail(widget.attachment.id);
  bool playIconHovered = false;

  @override
  void didUpdateWidget(covariant ArchiveVideoThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attachment.id != widget.attachment.id) {
      thumbnail = loadAndroidVideoThumbnail(widget.attachment.id);
    }
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: widget.width,
        height: widget.width * 9 / 16,
        child: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FutureBuilder<Uint8List?>(
                future: thumbnail,
                builder: (_, snapshot) => switch (snapshot.data) {
                  final Uint8List bytes => Image.memory(bytes, fit: BoxFit.cover),
                  null => const SizedBox.shrink(),
                },
              ),
              Center(
                child: MouseRegion(
                  onEnter: (_) => setState(() => playIconHovered = true),
                  onExit: (_) => setState(() => playIconHovered = false),
                  child: CircleAvatar(
                    radius: 14,
                    backgroundColor: Colors.black87,
                    child: Icon(
                      Icons.play_arrow,
                      size: 20,
                      color: playIconHovered ? const Color(0xffb8ff3b) : Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> viewArchiveAttachment(
  BuildContext context,
  ArchiveAttachment attachment,
) async {
  final androidVideo = isAndroidArchiveVideo(attachment);
  final confirmed = kIsWeb || androidVideo || (await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Open in another app?'),
      content: Text('The app you choose will get read access to ${attachment.name}.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Choose app')),
      ],
    ),
  )) == true;
  if (!context.mounted || !confirmed) return;
  try {
    if (androidVideo) {
      await playAndroidArchiveVideo(attachment.id);
      return;
    }
    final image = const {'image/jpeg', 'image/png', 'image/gif', 'image/webp'}
        .contains(attachment.mimeType);
    final video = const {'video/mp4', 'video/webm', 'video/quicktime'}
        .contains(attachment.mimeType);
    if (kIsWeb && (image || video)) {
      final bytes = await readBrowserArchiveAttachment(attachment.id);
      if (!context.mounted) return;
      final download = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(attachment.name),
          content: video
              ? SizedBox(width: 560, child: browserArchiveVideo(bytes, attachment.name, attachment.mimeType))
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560, maxHeight: 360),
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    semanticLabel: attachment.name,
                    errorBuilder: (_, _, _) => const Text('This image could not be displayed.'),
                  ),
                ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Download')),
          ],
        ),
      );
      if (download != true || !context.mounted) return;
    }
    await openArchiveAttachment(attachment.id, attachment.name);
  } on PlatformException catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
      error.code == 'missing_media'
          ? 'This attachment is no longer available.'
          : error.code == 'chat_locked'
              ? 'Locked chat files cannot be opened in another app. Remove the lock to open this file.'
          : androidVideo
              ? 'The video player could not be opened.'
              : kIsWeb ? 'The attachment could not be downloaded.' : 'Android could not open this file type.',
    )));
  }
}
