import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;

import '../archive/archive_models.dart';
import '../archive/archive_store.dart';

Future<void> viewArchiveAttachment(
  BuildContext context,
  ArchiveAttachment attachment,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Open in another app?'),
      content: Text('The app you choose will get read access to ${attachment.name}.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Choose app')),
      ],
    ),
  );
  if (!context.mounted || confirmed != true) return;
  try {
    await openArchiveAttachment(attachment.id);
  } on PlatformException catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
      error.code == 'missing_media'
          ? 'This attachment is no longer available.'
          : 'Android could not open this file type.',
    )));
  }
}
