import 'package:material_ui/material_ui.dart';

import 'whatsapp_import_candidate.dart';
import 'whatsapp_text_parser.dart';

List<Widget> whatsappImportSummary(
  BuildContext context, {
  required List<WhatsAppEvent> events,
  required int senderCount,
  required String chatType,
  required WhatsAppImportCandidate candidate,
  required String? archiveNotice,
  required bool hasPreamble,
  required bool keepUnmatched,
  required ValueChanged<bool>? onKeepUnmatchedChanged,
}) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final text = theme.textTheme;
  final secondary = text.bodyMedium?.copyWith(color: colors.onSurfaceVariant);
  final uncertain = events.where((event) => event.date == null).length;
  final calls = events.where((event) => event.call != null).length;
  final omitted = events.where((event) => event.attachment == whatsAppOmittedMedia).length;
  final mediaNames = candidate.mediaNames;
  final references = events.map((event) => event.attachment).nonNulls
      .where((reference) => reference != whatsAppOmittedMedia).toSet();
  final matched = mediaNames.intersection(references);
  final unattached = mediaNames.difference(references);
  final missing = references.difference(mediaNames);
  final stats = [
    (count: events.length, label: 'Entries'),
    (count: senderCount, label: 'Senders'),
    (count: calls, label: 'Calls'),
  ];
  final notes = [
    ?archiveNotice,
    if (references.isNotEmpty)
      '${matched.length} of ${references.length} named attachments matched.',
    if (candidate.browserMedia != null && missing.isNotEmpty)
      'Referenced files not matched: ${missing.join(', ')}.',
    if (candidate.browserMedia != null && unattached.isNotEmpty)
      'Unattached files: ${unattached.join(', ')}.',
    if (candidate.ambiguousMedia.isNotEmpty)
      'Referenced by multiple chats: ${candidate.ambiguousMedia.join(', ')}.',
    if (omitted > 0)
      '$omitted entries refer to media that wasn’t included in the export.',
    if (uncertain > 0) 'Uncertain dates in $uncertain entries.',
    if (hasPreamble) 'Text before the first entry is outside the conversation.',
  ];
  return [
    Card(
      margin: EdgeInsets.zero,
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(Icons.description_outlined, color: colors.onSurfaceVariant),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(container: true, header: true, child: Text(candidate.name, style: text.titleMedium)),
                      Text(chatType, style: secondary),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 8),
            Wrap(
              spacing: 32,
              runSpacing: 12,
              children: [
                for (final stat in stats)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${stat.count}',
                        style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(stat.label, style: secondary),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
    if (notes.isNotEmpty) ...[
      const SizedBox(height: 12),
      Card(
        margin: EdgeInsets.zero,
        color: colors.surface,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 20, color: colors.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Semantics(container: true, header: true, child: Text('Import notes', style: text.titleSmall)),
                    for (final note in notes) Text(note, style: secondary),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ],
    if (candidate.canKeepUnmatched && unattached.isNotEmpty)
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('Keep ${unattached.length} unattached files'),
        subtitle: const Text('Find these under Media in Chat details.'),
        value: keepUnmatched,
        onChanged: onKeepUnmatchedChanged,
      ),
  ];
}
