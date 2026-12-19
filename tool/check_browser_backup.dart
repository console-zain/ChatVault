import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:chat_vault/archive/browser_archive.dart';
import 'package:chat_vault/archive/browser_backup.dart';
import 'package:chat_vault/import/browser_whatsapp_files.dart';

void main() {
  const id = 'web-00000000000000000000000000000001';
  final source = <String, dynamic>{
    'id': id,
    'name': 'Sample',
    'initials': 'S',
    'avatar': '',
    'type': 'WhatsApp export',
    'memberNames': <String, dynamic>{},
    'sourceAliases': <String, dynamic>{},
    'messages': [
      <String, dynamic>{
        'id': 'first',
        'orderHint': '',
        'text': 'Attachment',
        'attachments': [
          {'id': 'media-1', 'name': 'sample.txt', 'mimeType': 'text/plain'},
        ],
      },
      <String, dynamic>{'id': 'second', 'orderHint': '', 'text': 'Keep this'},
    ],
    'sources': <String, dynamic>{
      'source-1': <String, dynamic>{'name': 'first.txt', 'events': ['first']},
      'source-2': <String, dynamic>{'name': 'second.txt', 'events': ['second']},
    },
    'attachmentBytes': <String, dynamic>{'media-1': 'aGVsbG8='},
  };
  final text = decodeBrowserBackup(encodeBrowserBackup({id: source}, false));
  final textArchive = BrowserArchive({});
  assert(textArchive.restoreBackup(text.chats) == 1);
  assert(textArchive.open(id).events.first.id == 'first');
  assert(textArchive.open(id).events.first.attachments.isEmpty);

  final zip = decodeBrowserBackup(encodeBrowserBackup({id: source}, true));
  final archive = BrowserArchive({});
  assert(archive.restoreBackup(zip.chats) == 1);
  assert(archive.open(id).events.first.attachments.single.id == 'media-1');
  final impact = archive.deletionImpact(id, 'source-1');
  assert(impact.attachments == 1);
  archive.delete(id, 'source-1', impact);
  final data = archive.backupChats(id, access: false);
  final exported = decodeBrowserBackup(encodeBrowserBackup(data, true));
  assert((exported.chats[id]!['attachmentBytes'] as Map).isEmpty);
  assert(archive.open(id).events.single.id == 'second');
  checkImportOwnership();
}

void checkImportOwnership() {
  final zip = Archive()
    ..addFile(ArchiveFile.string('chat.txt', 'sample transcript'))
    ..addFile(ArchiveFile.string('media/ticket.pdf', '%PDF-1.4 sample'));
  final imported = readBrowserWhatsAppZip(ZipEncoder().encodeBytes(zip), maxWhatsAppBatchBytes);
  final media = {'ticket.pdf': imported.media['media/ticket.pdf']!};
  final archive = BrowserArchive({});
  final timestamp = '2026-06-02T16:25:00';
  final event = <String, dynamic>{
    'text': 'ticket.pdf (file attached)',
    'media': 'ticket.pdf',
    'localDateTime': timestamp,
    'timePrecision': 'minute',
  };
  final draft = <String, dynamic>{
    'name': 'Sample',
    'initials': 'S',
    'avatar': 'archive',
    'kind': 'personal',
    'type': 'WhatsApp export',
    'file': 'chat.txt',
    'browserMedia': media,
    'newMembers': <String, String>{},
    'reviewedImports': <String>[],
    'messages': [event],
  };
  final first = archive.saveImport(draft);
  final originalEvent = first.events.single;
  final firstImport = first.imports.single.id;
  final appended = archive.saveImport({
    ...draft,
    'file': 'later.txt',
    'target': first.id,
    'reviewedImports': [firstImport],
    'messages': [{...event, 'mergeEventId': originalEvent.id}],
  });
  assert(appended.events.single.attachments.single.id == originalEvent.attachments.single.id);
  final impact = archive.deletionImpact(first.id, firstImport);
  assert(impact.attachments == 0);
  final remaining = archive.delete(first.id, firstImport, impact)!;
  final attachment = remaining.events.single.attachments.single;
  assert(utf8.decode(archive.attachmentBytes(attachment.id, null)) == '%PDF-1.4 sample');
  final backup = encodeBrowserBackup(archive.backupChats(first.id, access: false), true);
  assert(decodeBrowserBackup(backup).chats.containsKey(first.id));
}
