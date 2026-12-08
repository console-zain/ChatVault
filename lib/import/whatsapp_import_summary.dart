import 'package:flutter/material.dart';

import 'whatsapp_import_candidate.dart';
import 'whatsapp_text_parser.dart';

List<Widget> whatsappImportSummary({
  required List<WhatsAppEvent> events,
  required int senderCount,
  required WhatsAppImportCandidate candidate,
  required String? archiveNotice,
  required WhatsAppDateOrder dateOrder,
  required bool hasPreamble,
  required bool keepUnmatched,
  required ValueChanged<bool>? onKeepUnmatchedChanged,
  required ValueChanged<WhatsAppDateOrder?>? onDateOrderChanged,
}) {
  final uncertain = events.where((event) => event.date == null).length;
  final calls = events.where((event) => event.call != null).length;
  final omitted = events.where((event) => event.attachment == whatsAppOmittedMedia).length;
  final mediaNames = candidate.mediaNames;
  final references = events.map((event) => event.attachment).nonNulls
      .where((reference) => reference != whatsAppOmittedMedia).toSet();
  final matched = mediaNames.intersection(references);
  final unattached = mediaNames.difference(references).length;
  return [
    Text(candidate.name),
    if (archiveNotice case final notice?) Text(notice),
    Text('${events.length} entries · $senderCount detected senders'),
    Text('Call records: $calls'),
    if (references.isNotEmpty)
      Text('${references.length} named attachments · ${matched.length} matching files'),
    if (omitted > 0)
      Text('$omitted entries marked as media omitted by WhatsApp.'),
    if (candidate.canKeepUnmatched && unattached > 0)
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('Keep $unattached unattached files'),
        subtitle: const Text('These will appear separately in Chat details.'),
        value: keepUnmatched,
        onChanged: onKeepUnmatchedChanged,
      ),
    if (uncertain > 0) Text('Uncertain dates in $uncertain entries.'),
    if (candidate.ambiguousDates > 0 &&
        candidate.dateOrder != WhatsAppDateOrder.unknown &&
        dateOrder == candidate.dateOrder)
      const Text('Date order suggested from dates that only fit one order.'),
    if (candidate.ambiguousDates > 0)
      InputDecorator(
        decoration: const InputDecoration(labelText: 'Ambiguous date order'),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<WhatsAppDateOrder>(
            isExpanded: true,
            value: dateOrder,
            onChanged: onDateOrderChanged,
            items: const [
              DropdownMenuItem(value: WhatsAppDateOrder.unknown, child: Text('Keep uncertain')),
              DropdownMenuItem(value: WhatsAppDateOrder.monthFirst, child: Text('Month / day / year')),
              DropdownMenuItem(value: WhatsAppDateOrder.dayFirst, child: Text('Day / month / year')),
            ],
          ),
        ),
      ),
    if (hasPreamble) const Text('Text before the first entry is outside the conversation.'),
  ];
}
