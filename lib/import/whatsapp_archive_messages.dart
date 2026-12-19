import 'whatsapp_text_parser.dart';

List<Map<String, dynamic>> whatsappArchiveMessages(
  List<WhatsAppEvent> events, {
  required String? ownSender,
  required Map<String, String> keys,
  required Map<int, String> matches,
  required Set<int> possible,
}) => <Map<String, dynamic>>[
    for (final (index, event) in events.indexed)
      {
        'side': ownSender != null && keys[event.sender] == ownSender ? 'out' : 'in',
        'sender': ownSender != null && keys[event.sender] == ownSender ? 'You' : event.sender,
        'sourceSender': event.sender,
        'memberKey': keys[event.sender],
        'mergeEventId': matches[index],
        'possibleDuplicate': possible.contains(index),
        'text': event.body,
        'media': event.attachment,
        'sourceDate': event.date,
        'rawTimestamp': event.rawTimestamp,
        'localDateTime': event.localDateTime,
        'timePrecision': event.timePrecision,
        'call': event.call?.label,
        'detail': event.call?.detail,
        'callSortKey': event.callSortKey,
        'time': event.date == null ? '${event.time} · Date uncertain' : event.time,
      },
  ];
