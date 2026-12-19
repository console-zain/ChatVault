import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;

import 'browser_whatsapp_files.dart';
import 'whatsapp_text_parser.dart';

typedef WhatsAppImportCandidate = ({
  String name,
  Uint8List bytes,
  String preamble,
  List<WhatsAppEvent> events,
  String? zipStage,
  Set<String> mediaNames,
  Map<String, BrowserWhatsAppMedia>? browserMedia,
  List<String> ambiguousMedia,
  bool canKeepUnmatched,
});

Future<({List<WhatsAppImportCandidate> candidates, int unreadable})>
    readWhatsAppImportCandidates(
  List<dynamic> entries,
  bool Function() isActive,
  WhatsAppDateOrder fallbackDateOrder,
) async {
  var unreadable = 0;
  final choices = <WhatsAppImportCandidate>[];
  for (final entry in entries) {
    if (!isActive()) break;
    final bytes = entry['bytes'] as Uint8List;
    try {
      final parsed = await compute(
        _parseCandidate, (source: utf8.decode(bytes), fallback: fallbackDateOrder),
      );
      choices.add((
        name: entry['name'] as String,
        bytes: bytes,
        preamble: parsed.preamble,
        events: parsed.events,
        zipStage: entry['zipStage'] as String?,
        mediaNames: (entry['mediaNames'] as List<dynamic>? ?? []).cast<String>().toSet(),
        canKeepUnmatched: entry['canKeepUnmatched'] == true,
        browserMedia: entry['browserMedia'] as Map<String, BrowserWhatsAppMedia>?,
        ambiguousMedia: const [],
      ));
    } on FormatException {
      unreadable++;
    }
  }
  final claims = <Map<String, BrowserWhatsAppMedia>, Map<String, int>>{};
  for (final choice in choices) {
    final media = choice.browserMedia;
    if (media == null) continue;
    final counts = claims.putIfAbsent(media, () => {});
    for (final reference in choice.events.map((event) => event.attachment).nonNulls.toSet()) {
      if (media.containsKey(reference)) counts.update(reference, (count) => count + 1, ifAbsent: () => 1);
    }
  }
  for (final (index, choice) in choices.indexed) {
    final media = choice.browserMedia;
    if (media == null) continue;
    final counts = claims[media]!;
    final usable = {
      for (final entry in media.entries)
        if ((counts[entry.key] ?? 0) <= 1) entry.key: entry.value,
    };
    choices[index] = (
      name: choice.name,
      bytes: choice.bytes,
      preamble: choice.preamble,
      events: choice.events,
      zipStage: choice.zipStage,
      mediaNames: usable.keys.toSet(),
      browserMedia: usable,
      canKeepUnmatched: choice.canKeepUnmatched,
      ambiguousMedia: [
        for (final name in media.keys)
          if ((counts[name] ?? 0) > 1) name,
      ],
    );
  }
  return (candidates: choices, unreadable: unreadable);
}

WhatsAppTranscript _parseCandidate(({String source, WhatsAppDateOrder fallback}) input) =>
    parseWhatsAppText(input.source, fallbackDateOrder: input.fallback);
