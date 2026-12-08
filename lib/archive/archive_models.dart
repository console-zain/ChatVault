import 'dart:convert';
import 'dart:typed_data';

import '../import/whatsapp_text_parser.dart' show whatsAppOmittedMedia;

typedef ArchiveAttachment = ({String id, String name, String mimeType});

List<ArchiveAttachment> _attachments(Object? data) => [
  for (final entry in data as List<dynamic>? ?? [])
    (id: entry['id'] as String, name: entry['name'] as String, mimeType: entry['mimeType'] as String),
];

class PreviewChat {
  factory PreviewChat.fromArchive(Map<String, dynamic> data) {
    final messages = <Map<String, dynamic>>[];
    String? previousDate;
    for (final item in data['messages'] as List<dynamic>) {
      final event = item as Map<String, dynamic>;
      final date = event['sourceDate'] as String?;
      if (date != null && date != previousDate) messages.add({'date': date});
      messages.add(event);
      previousDate = date;
    }
    return PreviewChat({...data, 'messages': messages});
  }

  PreviewChat.catalog(PreviewChat chat)
    : id = chat.id,
      name = chat.name,
      initials = chat.initials,
      avatar = chat.avatar,
      type = chat.type,
      kind = chat.kind,
      ownSender = chat.ownSender,
      pinned = chat.pinned,
      summary = true,
      picture = chat.picture,
      unmatchedMedia = const [],
      skippedMedia = 0,
      memberNames = chat.memberNames,
      sourceAliases = chat.sourceAliases,
      phone = chat.phone,
      file = chat.file,
      adjacentSourcePairs = const {},
      imports = chat.imports,
      members = chat.members,
      events = chat.events.where((event) => event.call != null).toList(growable: false);

  PreviewChat(Map<String, dynamic> json)
    : id = json['id'] as String,
      name = json['name'] as String,
      initials = json['initials'] as String,
      avatar = json['avatar'] as String,
      type = json['type'] as String,
      kind = json['kind'] as String?,
      ownSender = json['ownSender'] as String?,
      pinned = json['pinned'] == true,
      summary = json['summary'] == true,
      picture = json['picture'] is String ? base64Decode(json['picture'] as String) : null,
      unmatchedMedia = _attachments(json['unmatchedMedia']),
      skippedMedia = json['skippedMedia'] as int? ?? 0,
      sourceAliases = (json['sourceAliases'] as Map<String, dynamic>?)?.cast<String, String>() ?? {},
      memberNames = (json['memberNames'] as Map<String, dynamic>?)?.cast<String, String>()
          ?? {
            for (final label in (json['members'] as List<dynamic>? ?? []).cast<String>())
              label: label,
          },
      phone = json['phone'] as String?,
      file = json['file'] as String,
      adjacentSourcePairs = {
        for (final item in json['adjacentSourcePairs'] as List<dynamic>? ?? [])
          (item[0] as String, item[1] as String),
      },
      imports = [
        for (final item in json['imports'] as List<dynamic>? ?? [])
          (id: item['id'] as String, name: item['name'] as String),
      ],
      members = (json['members'] as List<dynamic>? ?? []).cast<String>(),
      events = (json['messages'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(PreviewEvent.new)
          .toList(growable: false);

  final String id, name, initials, avatar, type, file;
  final String? phone, kind, ownSender;
  final bool pinned, summary;
  final Uint8List? picture;
  final List<ArchiveAttachment> unmatchedMedia;
  final int skippedMedia;
  final List<String> members;
  final Map<String, String> memberNames, sourceAliases;
  final List<({String id, String name})> imports;
  final Set<(String, String)> adjacentSourcePairs;
  final List<PreviewEvent> events;
}

String formatArchiveDate(String isoDate) {
  final date = DateTime.tryParse(isoDate);
  if (date == null) return isoDate;
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${date.day.toString().padLeft(2, '0')}/${months[date.month - 1]}/${date.year.toString().padLeft(4, '0')}';
}

final _archiveClock = RegExp(
  r'^(\d{1,2}):(\d{2})(?::\d{2})?(?:[ \u00a0\u202f]+(AM|PM))?$',
  caseSensitive: false,
);

class PreviewEvent {
  PreviewEvent(Map<String, dynamic> json)
    : id = json['id'] as String?,
      outgoing = json['side'] == 'out',
      starred = json['starred'] == true,
      possibleDuplicate = json['possibleDuplicate'] == true,
      attachmentFormatUnsupported = json['attachmentFormatUnsupported'] == true,
      localDateTime = json['localDateTime'] as String?,
      rawTimestamp = json['rawTimestamp'] as String?,
      timePrecision = json['timePrecision'] as String?,
      memberKey = (json['memberKey'] ?? json['sourceSender']) as String?,
      date = json['date'] as String?,
      sender = json['sender'] as String?,
      text = json['text'] as String?,
      time = json['time'] as String?,
      media = json['media'] as String?,
      attachments = _attachments(json['attachments']),
      call = json['call'] as String?,
      callSortKey = json['callSortKey'] as String?,
      detail = json['detail'] as String?,
      quote = (json['quote'] as List<dynamic>?)?.cast<String>();

  final String? id;
  final bool outgoing, starred, possibleDuplicate, attachmentFormatUnsupported;
  final String? localDateTime, rawTimestamp, timePrecision, memberKey;
  final String? date, sender, text, time, media, call, callSortKey, detail;
  final List<String>? quote;
  final List<ArchiveAttachment> attachments;

  bool get mediaOmittedAtSource => media == whatsAppOmittedMedia;

  String get unavailableMediaTitle => mediaOmittedAtSource
      ? whatsAppOmittedMedia
      : attachmentFormatUnsupported
      ? 'Unsupported attachment format'
      : 'Media not found';

  bool get dateUncertain => time?.endsWith(' · Date uncertain') == true;

  String? get displayTime {
    final value = time?.split(' · ').first.trim();
    if (value == null) return null;
    final match = _archiveClock.firstMatch(value);
    if (match == null) return value;
    final hour = int.parse(match[1]!);
    final period = match[3]?.toUpperCase() ?? (hour < 12 ? 'AM' : 'PM');
    final hour12 = hour % 12 == 0 ? 12 : hour % 12;
    return '$hour12:${match[2]} $period';
  }

  bool matches(String query) =>
      date == null &&
      [
        sender,
        text,
        time,
        displayTime,
        media,
        call,
        detail,
        ...?quote,
      ].nonNulls.any((value) => value.toLowerCase().contains(query));
}

List<({PreviewChat chat, int index, PreviewEvent event})> callsInArchives(
  Iterable<PreviewChat> archives,
) {
  final calls = [
    for (final chat in archives)
      for (final (index, event) in chat.events.indexed)
        if (event.call != null) (chat: chat, index: index, event: event),
  ];
  calls.sort((a, b) {
    final time = (b.event.callSortKey ?? '').compareTo(a.event.callSortKey ?? '');
    if (time != 0) return time;
    final chat = a.chat.id.compareTo(b.chat.id);
    return chat != 0 ? chat : a.index.compareTo(b.index);
  });
  return calls;
}

