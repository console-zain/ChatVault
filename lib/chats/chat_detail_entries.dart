import 'package:material_ui/material_ui.dart';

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
      if ((event.media == null || event.omittedMedia?.caption != null) && event.call == null)
        for (final link in linksInArchiveText(event.displayText)) (index: index, link: link),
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
          archiveEntryDisplayTitle(event),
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

Widget chatMediaPage(PreviewChat chat) => _chatRecordsPage(
  title: 'All media',
  emptyLabel: 'No media in this chat.',
  rows: [
    for (final (index, event) in chat.events.indexed)
      if (event.attachments.isNotEmpty)
        for (final attachment in event.attachments)
          (context) => _attachmentTile(context, attachment, index: index)
      else if (event.media != null)
        (context) => ListTile(
          title: Text(
            event.mediaTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            event.mediaOmittedAtSource
                ? 'Not included in export'
                : event.unavailableMediaTitle,
          ),
          onTap: () => Navigator.pop(context, index),
        ),
    if (chat.unmatchedMedia.isNotEmpty)
      (context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Text(
          'Unattached files',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
    for (final attachment in chat.unmatchedMedia)
      (context) => _attachmentTile(context, attachment),
  ],
);

Widget chatCallsPage(PreviewChat chat) => _chatRecordsPage(
  title: 'Chat calls',
  emptyLabel: 'No call records in this chat.',
  rows: [
    for (final (index, event) in chat.events.indexed)
      if (event.call case final call?)
        (context) => ListTile(
          title: Text(call),
          subtitle: Text([
            [
              if (event.callDate case final date?) formatArchiveDate(date)
              else if (event.dateUncertain) 'Date uncertain'
              else 'Unknown date',
              event.displayTime,
            ].nonNulls.join(', '),
            ?event.detail,
          ].join('\n')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.pop(context, index),
        ),
  ],
);

Widget _attachmentTile(
  BuildContext context,
  ArchiveAttachment attachment, {
  int? index,
}) {
  final video = isAndroidArchiveVideo(attachment);
  return ListTile(
    leading: video
        ? ArchiveVideoThumbnail(attachment: attachment, width: 64)
        : null,
    title: Text(
      video ? 'Play video' : attachment.name,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    hoverColor: video ? Colors.transparent : null,
    onTap: () => viewArchiveAttachment(context, attachment),
    trailing: index == null
        ? null
        : TextButton(
            onPressed: () => Navigator.pop(context, index),
            child: const Text('Go to message'),
          ),
  );
}

Widget _chatRecordsPage({
  required String title,
  required String emptyLabel,
  required List<WidgetBuilder> rows,
}) => Scaffold(
  appBar: AppBar(title: Text(title)),
  body: SafeArea(
    child: rows.isEmpty
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(emptyLabel, textAlign: TextAlign.center),
            ),
          )
        : ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: rows.length,
            itemBuilder: (context, index) => rows[index](context),
          ),
  ),
);
