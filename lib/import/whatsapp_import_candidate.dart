import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;

import 'whatsapp_text_parser.dart';

typedef WhatsAppImportCandidate = ({
  String name,
  Uint8List bytes,
  String preamble,
  List<WhatsAppEvent> events,
  WhatsAppDateOrder dateOrder,
  int ambiguousDates,
  String? zipStage,
  Set<String> mediaNames,
  bool canKeepUnmatched,
});

Future<({List<WhatsAppImportCandidate> candidates, int unreadable})>
    readWhatsAppImportCandidates(
  List<dynamic> entries,
  bool Function() isActive,
) async {
  var unreadable = 0;
  final choices = <WhatsAppImportCandidate>[];
  for (final entry in entries) {
    if (!isActive()) break;
    final bytes = entry['bytes'] as Uint8List;
    try {
      final parsed = await compute(parseWhatsAppText, utf8.decode(bytes));
      choices.add((
        name: entry['name'] as String,
        bytes: bytes,
        preamble: parsed.preamble,
        events: parsed.events,
        dateOrder: parsed.dateOrder,
        ambiguousDates: parsed.ambiguousDates,
        zipStage: entry['zipStage'] as String?,
        mediaNames: (entry['mediaNames'] as List<dynamic>? ?? []).cast<String>().toSet(),
        canKeepUnmatched: entry['canKeepUnmatched'] == true,
      ));
    } on FormatException {
      unreadable++;
    }
  }
  return (candidates: choices, unreadable: unreadable);
}
