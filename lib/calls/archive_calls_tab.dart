import 'package:flutter/material.dart';

import '../archive/archive_models.dart';
import '../theme/vault_style.dart';

class ArchiveCallsTab extends StatelessWidget {
  const ArchiveCallsTab({super.key, required this.archives, required this.onOpen});

  final List<PreviewChat> archives;
  final void Function(PreviewChat chat, PreviewEvent event, int index) onOpen;

  @override
  Widget build(BuildContext context) {
    final records = callsInArchives(archives);
    if (records.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            archives.isEmpty
                ? 'Import a WhatsApp chat to see its call records.'
                : 'Your imported chats contain no recognized call records.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView.builder(
      key: const PageStorageKey('calls'),
      padding: const EdgeInsets.all(16),
      itemCount: records.length,
      itemBuilder: (context, index) {
        final record = records[index];
        final event = record.event;
        final date = event.callSortKey?.split('T').first;
        final showUnknownHeader = date == null &&
            (index == 0 || records[index - 1].event.callSortKey != null);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showUnknownHeader)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  'Unknown time',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
            ListTile(
              leading: ChatAvatar(record.chat),
              title: Text(record.chat.name),
              subtitle: Text([
                [event.call, event.detail].nonNulls.join(' · '),
                [if (date != null) formatArchiveDate(date), event.displayTime,
                  if (date == null && event.dateUncertain) 'Date uncertain',
                ].nonNulls.join(', '),
              ].join('\n')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => onOpen(record.chat, event, record.index),
            ),
          ],
        );
      },
    );
  }
}
