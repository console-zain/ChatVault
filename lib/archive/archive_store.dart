import 'dart:convert';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/services.dart';

import 'browser_archive.dart';
import 'browser_archive_storage_stub.dart'
    if (dart.library.js_interop) 'browser_archive_storage_web.dart';
import 'archive_models.dart';
import '../platform/archive_file_picker.dart'
    if (dart.library.js_interop) '../platform/archive_file_picker_web.dart';

const _archive = MethodChannel('chat_vault/archive');
const _import = MethodChannel('chat_vault/import');

typedef ArchiveBackupReview = ({int chats, int conflicts, bool media});

Future<String?> exportArchiveBackup(String? chat, bool media) =>
    _import.invokeMethod<String>('exportBackup', {'chat': chat, 'media': media});

Future<ArchiveBackupReview?> pickArchiveBackup() async {
  final data = await _import.invokeMapMethod<String, Object>('pickBackup');
  if (data == null) return null;
  return (
    chats: data['chats'] as int,
    conflicts: data['conflicts'] as int,
    media: data['media'] as bool,
  );
}

Future<int> restoreArchiveBackup() async =>
    (await _import.invokeMethod<int>('restoreBackup'))!;

Future<void> discardArchiveBackup() => _import.invokeMethod<void>('discardBackup');

Future<void> discardZipStages(Set<String> stages) =>
    _import.invokeMethod<void>('discardZipStages', stages.toList());

Future<void> openArchiveAttachment(String id) =>
    _import.invokeMethod<void>('openAttachment', id);

bool get hasPrivateArchive => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

bool get canManageArchive => kIsWeb || hasPrivateArchive;

Future<({bool light, List<PreviewChat> chats})> loadPrivateArchive() async {
  if (kIsWeb) {
    return browserArchive((data) {
      final archive = BrowserArchive(data);
      return (light: archive.light, chats: archive.catalog);
    });
  }
  final data = jsonDecode((await _archive.invokeMethod<String>('load'))!)
      as Map<String, dynamic>;
  return (
    light: data['light'] as bool,
    chats: (data['chats'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(PreviewChat.fromArchive)
        .toList(),
  );
}

typedef ArchiveGroupMember = ({
  String group,
  String groupName,
  String member,
  String memberName,
  bool confirmed,
});

Future<List<ArchiveGroupMember>> listArchiveGroupLinks(String id) async {
  final entries = (await _archive.invokeListMethod<Map<Object?, Object?>>('listGroupLinks', id))!;
  return [
    for (final entry in entries)
      (
        group: entry['group'] as String,
        groupName: entry['groupName'] as String,
        member: entry['member'] as String,
        memberName: entry['memberName'] as String,
        confirmed: entry['confirmed'] as bool,
      ),
  ];
}

Future<void> saveArchiveGroupLink(
  String chat,
  ArchiveGroupMember entry,
  bool confirmed,
) => _archive.invokeMethod<void>('changeGroupLink', {
  'chat': chat,
  'group': entry.group,
  'member': entry.member,
  'confirmed': confirmed,
});

Future<PreviewChat> openPrivateChat(String id) async {
  if (kIsWeb) return browserArchive((data) => BrowserArchive(data).open(id));
  final data = (await _archive.invokeMethod<String>('openChat', id))!;
  return PreviewChat.fromArchive(jsonDecode(data) as Map<String, dynamic>);
}

Future<PreviewChat> saveWhatsAppArchive(
  Map<String, dynamic> draft,
  Uint8List original,
) async {
  if (kIsWeb) {
    return browserArchive((data) => BrowserArchive(data).saveImport(draft), write: true);
  }
  if (!hasPrivateArchive) return PreviewChat.fromArchive(draft);
  final result = await _archive.invokeMethod<String>('saveText', {
    'draft': jsonEncode(draft),
    'original': original,
  });
  return PreviewChat.fromArchive(jsonDecode(result!) as Map<String, dynamic>);
}

Future<void> saveArchiveTheme(bool light) async {
  if (kIsWeb) {
    await browserArchive((data) { BrowserArchive(data).light = light; }, write: true);
    return;
  }
  await _archive.invokeMethod<void>('saveTheme', light);
}

Future<PreviewChat> editArchivedChat(
  String chat, String name, String initials, bool pinned,
) {
  if (kIsWeb) {
    return browserArchive(
      (data) => BrowserArchive(data).edit(chat, name, initials, pinned),
      write: true,
    );
  }
  return _changeArchive('editChat', {
    'chat': chat, 'name': name, 'initials': initials, 'pinned': pinned,
  });
}

Future<Uint8List?> chooseArchivePicture() => kIsWeb
    ? pickBrowserPicture()
    : _import.invokeMethod<Uint8List>('pickPicture');

Future<PreviewChat> saveArchivePicture(String id, Uint8List? picture) async {
  if (kIsWeb) {
    return browserArchive((data) => BrowserArchive(data).picture(id, picture), write: true);
  }
  final result = (await _archive.invokeMethod<String>(
    'savePicture', {'chat': id, 'picture': picture},
  ))!;
  return PreviewChat.fromArchive(jsonDecode(result) as Map<String, dynamic>);
}

Future<PreviewChat> renameArchiveMember(String chat, String label, String name) =>
    _changeArchive('renameMember', {'chat': chat, 'label': label, 'name': name});

Future<PreviewChat> starArchiveEvent(String chat, String event, bool starred) =>
    _changeArchive('starEvent', {'chat': chat, 'event': event, 'starred': starred});

Future<PreviewChat> _changeArchive(String method, Map<String, Object> arguments) async {
  final data = (await _archive.invokeMethod<String>(method, arguments))!;
  return PreviewChat.fromArchive(jsonDecode(data) as Map<String, dynamic>);
}

Future<Map<String, int>> loadArchiveStorage() async =>
    (await _archive.invokeMapMethod<String, int>('storageSummary'))!;

Future<({int unique, int retained, int attachments})> previewImportDeletion(String chat, String id) async {
  if (kIsWeb) return browserArchive((data) => BrowserArchive(data).deletionImpact(chat, id));
  final result = (await _archive.invokeMapMethod<String, int>('previewDelete', id))!;
  return (
    unique: result['unique']!,
    retained: result['retained']!,
    attachments: result['attachments']!,
  );
}

Future<PreviewChat?> deleteArchiveImport(
  String chat,
  String id,
  ({int unique, int retained, int attachments}) impact,
) async {
  if (kIsWeb) return browserArchive((data) => BrowserArchive(data).delete(chat, id, impact), write: true);
  final result = await _archive.invokeMethod<String>('deleteImport', {
    'id': id,
    'unique': impact.unique,
    'retained': impact.retained,
    'attachments': impact.attachments,
  });
  return result == null ? null
      : PreviewChat.fromArchive(jsonDecode(result) as Map<String, dynamic>);
}
