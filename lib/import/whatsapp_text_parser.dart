import 'dart:convert';

enum WhatsAppDateOrder { unknown, monthFirst, dayFirst }

const whatsAppOmittedMedia = 'Media omitted by WhatsApp';

enum WhatsAppMediaKind {
  media('Media'),
  image('Image'),
  document('Document'),
  audio('Audio'),
  video('Video'),
  sticker('Sticker');

  const WhatsAppMediaKind(this.label);

  final String label;
}

typedef WhatsAppEvent = ({
  String rawTimestamp,
  String? date,
  String time,
  String? sender,
  String body,
  ({String label, String? detail})? call,
  String? callSortKey,
  String? localDateTime,
  String timePrecision,
  String? attachment,
});

typedef WhatsAppTranscript = ({
  String preamble,
  List<WhatsAppEvent> events,
  WhatsAppDateOrder dateOrder,
  int ambiguousDates,
});

final _header = RegExp(
  r'^[\u200e\u200f\ufeff]*(\[)?'
  r'((\d{1,4})([./-])(\d{1,2})\4(\d{1,4}),[ \u00a0\u202f]*'
  r'(\d{1,2}):(\d{2})(?::(\d{2}))?(?:[ \u00a0\u202f]+(AM|PM))?)'
  r'(?:(\])[ \u00a0\u202f]+|[ \u00a0\u202f]+-[ \u00a0\u202f]+)',
  caseSensitive: false,
);

final _sender = RegExp(r'^[\u200e\u200f]*([^:\r\n]{1,128}): (.*)$');
final _encryptionNotice = RegExp(
  r'^[\u200e\u200f]*(?:Messages and calls|Messages) are end-to-end encrypted\b',
  caseSensitive: false,
);

WhatsAppTranscript parseWhatsAppText(
  String source, {
  WhatsAppDateOrder? dateOrder,
  WhatsAppDateOrder fallbackDateOrder = WhatsAppDateOrder.unknown,
}) {
  final lines = const LineSplitter().convert(source);
  final detected = dateOrder ?? _detectDateOrder(lines);
  final order = dateOrder ?? (detected == WhatsAppDateOrder.unknown ? fallbackDateOrder : detected);
  var ambiguousDates = 0;
  final preamble = <String>[];
  final events = <WhatsAppEvent>[];
  ({
    String rawTimestamp,
    String? date,
    String time,
    String? sender,
    RegExpMatch header,
  })? current;
  var body = StringBuffer();

  void finishEvent() {
    final entry = current;
    if (entry == null) return;
    final content = body.toString();
    final call = _callRecord(content, hasSender: entry.sender != null);
    final date = entry.date;
    final localDateTime =
        date == null ? null : '${date}T${_sortableClock(entry.header)}';
    events.add((
      rawTimestamp: entry.rawTimestamp,
      date: date,
      time: entry.time,
      sender: entry.sender,
      body: content,
      call: call,
      callSortKey: call == null ? null : localDateTime,
      localDateTime: localDateTime,
      timePrecision: entry.header[9] == null ? 'minute' : 'second',
      attachment: _attachmentReference(content),
    ));
  }

  for (final line in lines) {
    final header = _header.firstMatch(line);
    final sourceDate = header == null ? null : _parseDate(header, WhatsAppDateOrder.unknown);
    if (header == null || sourceDate == null || !_validClock(header)) {
      if (current == null) {
        preamble.add(line);
      } else {
        body.write('\n');
        body.write(line);
      }
      continue;
    }
    finishEvent();
    final ambiguous = sourceDate.isEmpty;
    if (ambiguous) ambiguousDates++;
    final date = ambiguous ? _parseDate(header, order)! : sourceDate;
    final payload = line.substring(header.end);
    final match = _encryptionNotice.hasMatch(payload) ||
            (header[1] != null && whatsAppSystemNotice(payload) != null)
        ? null
        : _sender.firstMatch(payload);
    final sender = match?[1]?.trim();
    final stamp = header[2]!;
    current = (
      rawTimestamp: stamp,
      date: date.isEmpty ? null : date,
      time: stamp.substring(stamp.indexOf(',') + 1).trim(),
      sender: sender?.isNotEmpty == true ? sender : null,
      header: header,
    );
    body = StringBuffer(sender?.isNotEmpty == true ? match![2]! : payload);
  }
  if (current == null) {
    throw const FormatException('No supported WhatsApp entries were found.');
  }
  finishEvent();
  return (
    preamble: preamble.join('\n'),
    events: events,
    dateOrder: order,
    ambiguousDates: ambiguousDates,
  );
}

WhatsAppDateOrder _detectDateOrder(List<String> lines) {
  var evidence = WhatsAppDateOrder.unknown;
  for (final line in lines) {
    final header = _header.firstMatch(line);
    if (header == null || header[3]!.length > 2) continue;
    final first = int.parse(header[3]!);
    final second = int.parse(header[5]!);
    if ((first > 12) == (second > 12) ||
        !_validClock(header) ||
        _parseDate(header, WhatsAppDateOrder.unknown) == null) {
      continue;
    }
    final order = first > 12
        ? WhatsAppDateOrder.dayFirst
        : WhatsAppDateOrder.monthFirst;
    if (evidence != WhatsAppDateOrder.unknown && evidence != order) {
      return WhatsAppDateOrder.unknown;
    }
    evidence = order;
  }
  return evidence;
}

final _attachmentMarker = RegExp(r'^<attached: ([^<>\n\r]+)>$', caseSensitive: false);
final _androidAttachmentMarker = RegExp(
  r'^([^<>/\\\n\r]+\.[A-Za-z0-9]{2,5}) \(file attached\)$',
  caseSensitive: false,
);
final _directionMarks = RegExp(r'[\u200e\u200f\u202a-\u202e]');

// shortcut: recognizes English markers, extend with redacted locale samples.
final _forwardedMarker = RegExp(r'^[\u200e\u200f]*\[Forwarded\](?:\s+|$)');
final _omittedMarker = RegExp(
  r'^<(media|image|document|audio|voice message|video|video message|sticker) omitted>'
  r'(?=[ \t\r\n\u00a0\u202f]|$)',
  caseSensitive: false,
);

String? whatsAppForwardedBody(String? body) {
  if (body == null) return null;
  final marker = _forwardedMarker.firstMatch(body);
  return marker == null ? null : body.substring(marker.end);
}

final _leadingMarks = RegExp(r'^[\u200e\u200f\u202a-\u202e]+');
final _documentName = RegExp(r'^[^<>/\\\r\n]+\.[A-Za-z0-9]{1,12}$');
final _mediaName = RegExp(
  r'^[^<>/\\\r\n]+\.(?:jpe?g|png|webp|gif|heic|mp4|mov|3gp|opus|ogg|mp3|m4a|wav)$',
  caseSensitive: false,
);
final _systemNotice = RegExp(r'^[\u200e\u200f]*-[ \t]+([^\r\n]+)$');
final _historyAction = RegExp(r'\.\s+Send (?:message|chat) history\.?$', caseSensitive: false);

String? whatsAppSystemNotice(String? body) {
  if (body == null) return null;
  final message = _systemNotice.firstMatch(body.trim())?[1];
  return message?.replaceFirst(_historyAction, '');
}

({WhatsAppMediaKind kind, String? name, String? caption})? whatsAppOmission(String? body) {
  if (body == null) return null;
  final normalized = body.trimLeft().replaceFirst(_leadingMarks, '');
  final marker = _omittedMarker.firstMatch(normalized);
  if (marker == null) return null;
  final kind = switch (marker[1]!.toLowerCase()) {
    'image' => WhatsAppMediaKind.image,
    'document' => WhatsAppMediaKind.document,
    'audio' || 'voice message' => WhatsAppMediaKind.audio,
    'video' || 'video message' => WhatsAppMediaKind.video,
    'sticker' => WhatsAppMediaKind.sticker,
    _ => WhatsAppMediaKind.media,
  };
  final tail = normalized.substring(marker.end).trim();
  final isName = (kind == WhatsAppMediaKind.document ? _documentName : _mediaName).hasMatch(tail);
  return (
    kind: kind,
    name: isName ? tail : null,
    caption: tail.isEmpty || isName ? null : tail,
  );
}

String? _attachmentReference(String body) {
  final content = whatsAppForwardedBody(body) ?? body;
  if (whatsAppOmission(content) != null) return whatsAppOmittedMedia;
  final normalized = content.replaceAll(_directionMarks, '').trim();
  final captured = (_attachmentMarker.firstMatch(normalized)?[1] ??
      _androidAttachmentMarker.firstMatch(normalized)?[1])?.trim();
  return captured != null && captured.isNotEmpty ? captured : null;
}

// shortcut: recognizes explicit English markers, extend with redacted locale samples.
final _callMarker = RegExp(
  r'^((?:(?:missed|incoming|outgoing) )?(?:group )?(?:voice|video|audio) call'
  r'|call was made)(?:(?:[ \t]*[,·][ \t]*|\n[ \t]*)'
  r'(tap to call back|no answer|unavailable|declined'
  r'|\d{1,5} (?:h(?:r|ours?)?|m(?:in(?:ute)?s?)?|s(?:ec(?:ond)?s?)?)'
  r'(?: \d{1,5} (?:m(?:in(?:ute)?s?)?|s(?:ec(?:ond)?s?)?)){0,2}))?$',
  caseSensitive: false,
);

({String label, String? detail})? _callRecord(
  String body, {
  required bool hasSender,
}) {
  final normalized = body.replaceAll(_directionMarks, '').trim();
  if (!hasSender && (normalized == '[Call]' || normalized == '- [Call]')) {
    return (label: 'Call was made', detail: null);
  }
  final match = _callMarker.firstMatch(normalized);
  if (match == null || match.end != normalized.length) return null;
  final label = match[1]!;
  final detail = match[2];
  if (hasSender && detail == null &&
      const {'voice call', 'video call', 'audio call', 'call was made'}
          .contains(label.toLowerCase())) {
    return null;
  }
  return (
    label: label,
    detail: detail?.toLowerCase() == 'tap to call back' ? null : detail,
  );
}

String _sortableClock(RegExpMatch header) {
  final hour = int.parse(header[7]!);
  final period = header[10]?.toUpperCase();
  final hour24 = period == null ? hour : hour % 12 + (period == 'PM' ? 12 : 0);
  return '${hour24.toString().padLeft(2, '0')}:${header[8]}:${header[9] ?? '00'}';
}

// An empty date means both numeric orders were valid. Null means invalid.
String? _parseDate(RegExpMatch header, WhatsAppDateOrder order) {
  final first = int.parse(header[3]!);
  final second = int.parse(header[5]!);
  final last = int.parse(header[6]!);
  if (header[3]!.length == 4 && header[6]!.length <= 2) {
    return _calendarDate(first, second, last);
  }
  if (header[3]!.length > 2 ||
      (header[6]!.length != 2 && header[6]!.length != 4)) {
    return null;
  }
  final year = header[6]!.length == 2 ? 2000 + last : last;
  final monthFirst = _calendarDate(year, first, second);
  final dayFirst = _calendarDate(year, second, first);
  if (monthFirst != null && dayFirst != null && monthFirst != dayFirst) {
    return switch (order) {
      WhatsAppDateOrder.unknown => '',
      WhatsAppDateOrder.monthFirst => monthFirst,
      WhatsAppDateOrder.dayFirst => dayFirst,
    };
  }
  return monthFirst ?? dayFirst;
}

String? _calendarDate(int year, int month, int day) {
  if (year < 2009 || month < 1 || month > 12 || day < 1 || day > 31) {
    return null;
  }
  final date = DateTime.utc(year, month, day);
  return date.month == month && date.day == day
      ? date.toIso8601String().substring(0, 10)
      : null;
}

bool _validClock(RegExpMatch header) {
  final hour = int.parse(header[7]!);
  final minute = int.parse(header[8]!);
  final second = int.tryParse(header[9] ?? '') ?? 0;
  final validDelimiter = (header[1] == null) == (header[11] == null);
  final validHour = header[10] == null ? hour <= 23 : hour >= 1 && hour <= 12;
  return validDelimiter && validHour && minute <= 59 && second <= 59;
}
