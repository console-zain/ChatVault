import 'package:chat_vault/archive/archive_merge.dart';
import 'package:chat_vault/archive/archive_models.dart';
import 'package:chat_vault/import/whatsapp_text_parser.dart';

void main() {
  List<WhatsAppEvent> events(int start, int end) => parseWhatsAppText([
    for (var id = start; id < end; id++)
      '[11/28/26, 13:${(id == 20 ? 19 : id).toString().padLeft(2, '0')}] '
      'Alex: ${id == 19 || id == 20 ? 'Real repeated message' : 'Entry $id'}',
  ].join('\n')).events;

  final previous = [
    for (final (index, event) in events(0, 30).indexed)
      PreviewEvent({
        'id': 'old-$index',
        'localDateTime': event.localDateTime,
        'timePrecision': event.timePrecision,
        'sourceSender': event.sender,
        'text': event.body,
      }),
  ];
  final incoming = events(15, 45);
  final sourcePairs = {
    for (var i = 1; i < previous.length; i++)
      (previous[i - 1].id!, previous[i].id!),
  };
  final result = compareArchiveOverlap(previous, incoming, {'Alex': 'Alex'}, sourcePairs: sourcePairs);
  assert(result.matches.length == 15 && result.possible.isEmpty);
  assert(previous.length + incoming.length - result.matches.length == 45);
  assert(previous.length + incoming.length == 60);
  assert(result.matches[4] == 'old-19' && result.matches[5] == 'old-20');

  final isolated = compareArchiveOverlap(previous, [incoming.first], {'Alex': 'Alex'}, sourcePairs: sourcePairs);
  assert(isolated.matches.isEmpty && isolated.possible.contains(0));
  assert(compareArchiveOverlap(previous, incoming, {'Alex': 'Another Alex'}, sourcePairs: sourcePairs).matches.isEmpty);

  final pairWithoutSourceEvidence = compareArchiveOverlap(
    previous, incoming.take(2).toList(), {'Alex': 'Alex'}, sourcePairs: {},
  );
  assert(pairWithoutSourceEvidence.matches.isEmpty);
  assert(pairWithoutSourceEvidence.possible.length == 2);

  final crossed = parseWhatsAppText([
    for (final message in ['C', 'D', 'A', 'B'])
      '[11/28/26, 13:01] Alex: $message',
  ].join('\n')).events;
  final earlier = [
    for (final (i, message) in ['A', 'B', 'C', 'D'].indexed)
      PreviewEvent({
        'id': 'earlier-$i',
        'localDateTime': '2026-11-28T13:01:00',
        'timePrecision': 'minute',
        'sourceSender': 'Alex',
        'text': message,
      }),
  ];
  final crossedResult = compareArchiveOverlap(earlier, crossed, {'Alex': 'Alex'}, sourcePairs: {
    for (var i = 1; i < earlier.length; i++) (earlier[i - 1].id!, earlier[i].id!),
  });
  assert(crossedResult.matches.isEmpty && crossedResult.possible.length == 4);
}
