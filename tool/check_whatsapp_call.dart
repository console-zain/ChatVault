import 'dart:io';

import 'package:chat_vault/import/whatsapp_text_parser.dart';

void main() {
  final sample = File.fromUri(Platform.script.resolve('../web/sample-chat.txt'));
  final demo = parseWhatsAppText(sample.readAsStringSync()).events;
  assert(demo.length == 9);
  assert(demo.first.date == '2026-12-18');
  assert(demo.where((event) => event.call != null).single.call?.label == 'Missed voice call');

  final events = parseWhatsAppText(
    '[11/28/26, 1:28:09 PM] - [Call]\n'
    '[11/28/26, 1:28:09 PM] - [Call]\n'
    '[11/28/26, 1:28:10 PM] - [Calls]\n'
    '[11/28/26, 1:28:11 PM] - {calls}\n'
    '[11/28/26, 1:28:12 PM] - call\n'
    '[11/28/26, 1:28:13 PM] - calls\n'
    '[11/28/26, 1:28:14 PM] - [call]\n'
    '[11/28/26, 1:28:15 PM] - [Call] extra\n'
    '[11/28/26, 1:28:16 PM] Alex: [Call]\n'
    '[11/28/26, 1:28:17 PM] Alex: Missed voice call, Tap to call back\n',
  ).events;
  for (final event in events.take(2)) {
    assert(event.call?.label == 'Call was made');
    assert(event.call?.detail == null);
    assert(event.sender == null);
    assert(event.callSortKey == '2026-11-28T13:28:09');
    assert(event.body == '- [Call]');
  }
  assert(events.skip(2).take(7).every((event) => event.call == null));
  assert(events.last.call?.label == 'Missed voice call');

  const ambiguous = '[2/3/26, 1:28:09 PM] - [Call]\n'
      '[11/28/26, 1:28:10 PM] - [Call]';
  final suggested = parseWhatsAppText(ambiguous);
  assert(suggested.dateOrder == WhatsAppDateOrder.monthFirst);
  assert(suggested.ambiguousDates == 1);
  assert(suggested.events.first.callSortKey == '2026-02-03T13:28:09');
  final unknown = parseWhatsAppText(
    ambiguous,
    dateOrder: WhatsAppDateOrder.unknown,
  ).events;
  final monthFirst = parseWhatsAppText(ambiguous, dateOrder: WhatsAppDateOrder.monthFirst).events;
  final dayFirst = parseWhatsAppText(ambiguous, dateOrder: WhatsAppDateOrder.dayFirst).events;
  assert(unknown.first.callSortKey == null);
  assert(monthFirst.first.callSortKey == '2026-02-03T13:28:09');
  assert(dayFirst.first.callSortKey == '2026-03-02T13:28:09');
  assert(unknown.first.rawTimestamp == dayFirst.first.rawTimestamp);
  assert(unknown.last.callSortKey == dayFirst.last.callSortKey);

  const unresolved = '[2/3/26, 1:28:09 PM] - [Call]';
  const decisiveDayFirst = '28/11/26, 13:28:09 - Example';
  const decisiveMonthFirst = '[11/28/26, 13:28:09] Example';
  final inferredDayFirst = parseWhatsAppText('$unresolved\n$decisiveDayFirst');
  assert(inferredDayFirst.dateOrder == WhatsAppDateOrder.dayFirst);
  assert(inferredDayFirst.events.first.callSortKey == '2026-03-02T13:28:09');
  final mixed = parseWhatsAppText('$unresolved\n$decisiveDayFirst\n$decisiveMonthFirst');
  assert(mixed.dateOrder == WhatsAppDateOrder.unknown);
  assert(mixed.events.first.callSortKey == null);
  assert(parseWhatsAppText(unresolved).events.single.date == null);
  final fallback = parseWhatsAppText(unresolved, fallbackDateOrder: WhatsAppDateOrder.dayFirst);
  assert(fallback.events.single.date == '2026-03-02');
  final evidenced = parseWhatsAppText(ambiguous, fallbackDateOrder: WhatsAppDateOrder.dayFirst);
  assert(evidenced.events.first.date == '2026-02-03');
  assert(parseWhatsAppText('$unresolved\n[2/30/26, 4:55 PM] Invalid').events.single.date == null);
}
