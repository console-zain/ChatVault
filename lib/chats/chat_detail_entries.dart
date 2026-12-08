import 'package:flutter/material.dart';

import '../archive/archive_models.dart';
import '../archive/archive_store.dart';
import 'archive_attachment_viewer.dart';
import 'archive_links.dart';

List<Widget> chatDetailEntries(
  BuildContext context,
  PreviewChat chat,
  ValueChanged<int> onJump,
) {
  final text = Theme.of(context).textTheme;
  final links = [
    for (final (index, event) in chat.events.indexed)
      if (event.media == null && event.call == null)
        for (final link in linksInArchiveText(event.text)) (index: index, link: link),
  ];
  return [
  if (hasPrivateArchive) ...[
    Text('Starred', style: text.titleMedium),
    if (!chat.events.any((event) => event.starred))
      const ListTile(title: Text('Touch and hold an entry in the chat to star it.')),
    for (final (index, event) in chat.events.indexed)
      if (event.starred)
      ListTile(
        title: Text(
          event.call ?? event.text ?? 'Archived entry',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () {
          Navigator.of(context).pop();
          onJump(index);
        },
      ),
    const SizedBox(height: 16),
  ],
  if (chat.events.any((event) => event.media != null || event.attachments.isNotEmpty)) ...[
    Text('Attachments', style: text.titleMedium),
    for (final (index, event) in chat.events.indexed)
      if (event.attachments.isNotEmpty)
        for (final attachment in event.attachments)
          ListTile(
            title: Text(attachment.name, maxLines: 2, overflow: TextOverflow.ellipsis),
            onTap: () => viewArchiveAttachment(context, attachment),
            trailing: TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                onJump(index);
              },
              child: const Text('Go to message'),
            ),
          )
      else if (event.media case final reference?)
        ListTile(
          title: Text(reference, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: event.mediaOmittedAtSource
              ? null
              : Text(event.unavailableMediaTitle),
          onTap: () {
            Navigator.of(context).pop();
            onJump(index);
          },
        ),
    const SizedBox(height: 16),
  ],
  if (chat.unmatchedMedia.isNotEmpty) ...[
    Text('Unattached files', style: text.titleMedium),
    for (final attachment in chat.unmatchedMedia)
      ListTile(
        title: Text(attachment.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        onTap: () => viewArchiveAttachment(context, attachment),
      ),
    const SizedBox(height: 16),
  ],
  if (links.isNotEmpty) ...[
    Text('Links', style: text.titleMedium),
    for (final entry in links)
      ListTile(
        title: Text(entry.link.toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
        onTap: () {
          Navigator.of(context).pop();
          onJump(entry.index);
        },
      ),
    const SizedBox(height: 16),
  ],
  ];
}
