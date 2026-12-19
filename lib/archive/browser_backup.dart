import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'browser_archive.dart';

const browserBackupLimit = 64 * 1024 * 1024;
const _manifest = 'chatvault.txt';
const _maxEntries = 4096;

typedef _Json = Map<String, dynamic>;
typedef BrowserBackup = ({Map<String, Map<String, dynamic>> chats, bool media});

Never _invalid() => throw const FormatException('Invalid ChatVault web backup.');

Uint8List encodeBrowserBackup(Map<String, Map<String, dynamic>> chats, bool media) {
  final zip = Archive();
  var mediaBytes = 0;
  final rows = <String>[
    jsonEncode({'format': 'ChatVault', 'version': 1, 'storage': 'web', 'media': media}),
  ];
  for (final (index, saved) in chats.values.indexed) {
    final chat = _Json.of(saved)..remove('lock')..remove('backupId');
    final files = (chat.remove('attachmentBytes') as _Json?) ?? {};
    if (media) {
      chat['attachmentFiles'] = {
        for (final (number, entry) in files.entries.indexed)
          entry.key: 'media/$index/$number',
      };
      for (final (number, entry) in files.entries.indexed) {
        final bytes = base64Decode(entry.value as String);
        mediaBytes += bytes.length;
        if (mediaBytes > browserBackupLimit || zip.length >= _maxEntries - 1) _invalid();
        zip.addFile(ArchiveFile.noCompress('media/$index/$number', bytes.length, bytes));
      }
    } else {
      chat.remove('picture');
      chat.remove('unmatchedMedia');
      chat['sources'] = {
        for (final entry in (chat['sources'] as _Json).entries)
          entry.key: _Json.of(entry.value as _Json)..remove('mediaIds'),
      };
      chat['messages'] = [
        for (final message in (chat['messages'] as List).cast<_Json>())
          _Json.of(message)..remove('attachments'),
      ];
    }
    rows.add(jsonEncode({'type': 'chat', 'data': chat}));
  }
  rows.add(jsonEncode({'type': 'end', 'chats': chats.length}));
  final manifest = utf8.encode('${rows.join('\n')}\n');
  if (manifest.length + mediaBytes > browserBackupLimit) _invalid();
  if (!media) return manifest;
  zip.addFile(ArchiveFile.noCompress(_manifest, manifest.length, manifest));
  final bytes = ZipEncoder().encodeBytes(zip);
  if (bytes.length > browserBackupLimit) _invalid();
  return bytes;
}

BrowserBackup decodeBrowserBackup(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > browserBackupLimit) _invalid();
  final media = bytes.length >= 4 && bytes[0] == 0x50 && bytes[1] == 0x4b;
  final files = <String, Uint8List>{};
  if (media) {
    // shortcut: web backups use stored ZIP entries, support bounded decompression for compressed backups.
    final zip = ZipDirectory()..read(InputMemoryStream(bytes), verify: true);
    if (zip.fileHeaders.length > _maxEntries) _invalid();
    var total = 0;
    for (final header in zip.fileHeaders) {
      final file = header.file!;
      final name = file.filename;
      if ((name != _manifest && !_mediaPath.hasMatch(name)) ||
          file.compressionMethod != CompressionType.none ||
          file.flags & 1 != 0 ||
          (header.externalFileAttributes >> 16) & 0xf000 == 0xa000 ||
          file.compressedSize != file.uncompressedSize ||
          files.containsKey(name)) {
        _invalid();
      }
      total += file.uncompressedSize;
      if (total > browserBackupLimit) _invalid();
      final contents = file.readBytes();
      if (contents.length != file.uncompressedSize || !file.verifyCrc32()) _invalid();
      files[name] = contents;
    }
  }
  final manifest = media ? files.remove(_manifest) ?? _invalid() : bytes;
  final lines = const LineSplitter().convert(utf8.decode(manifest));
  if (lines.length < 3) _invalid();
  final header = jsonDecode(lines.first) as _Json;
  final end = jsonDecode(lines.last) as _Json;
  if (header['format'] != 'ChatVault' || header['version'] != 1 ||
      header['storage'] != 'web' || header['media'] != media ||
      end['type'] != 'end' || end['chats'] != lines.length - 2) {
    _invalid();
  }

  final chats = <String, _Json>{};
  for (final line in lines.getRange(1, lines.length - 1)) {
    final row = jsonDecode(line) as _Json;
    final chat = row['data'] as _Json;
    final id = chat['id'] as String;
    if (row['type'] != 'chat' || !_chatId.hasMatch(id) || chats.containsKey(id) ||
        chat.containsKey('lock') || chat.containsKey('backupId') ||
        chat.containsKey('attachmentBytes')) {
      _invalid();
    }
    final references = chat.remove('attachmentFiles') as _Json?;
    if (media != (references != null) || (!media && chat['picture'] != null)) _invalid();
    if (references != null) {
      chat['attachmentBytes'] = {
        for (final entry in references.entries)
          entry.key: base64Encode(files.remove(entry.value as String) ?? _invalid()),
      };
    }
    chats[id] = chat;
  }
  if (files.isNotEmpty) _invalid();
  final archive = BrowserArchive({'chats': chats});
  for (final id in chats.keys) {
    archive.validateBackupChat(id);
  }
  return (chats: chats, media: media);
}

final _mediaPath = RegExp(r'^media/[0-9]+/[0-9]+$');
final _chatId = RegExp(r'^web-[a-f0-9]{32}$');
