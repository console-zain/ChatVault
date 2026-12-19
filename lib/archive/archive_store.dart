import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/services.dart';

import 'browser_archive.dart';
import 'browser_backup.dart';
import 'browser_archive_storage_stub.dart'
    if (dart.library.js_interop) 'browser_archive_storage_web.dart';
import 'archive_models.dart';
import '../import/whatsapp_folder_sources.dart';
import '../import/whatsapp_text_parser.dart' show WhatsAppDateOrder;
import 'chat_lock_policy.dart';
import '../platform/chat_password_native.dart'
    if (dart.library.js_interop) '../platform/chat_password_web.dart';
import '../platform/archive_file_picker.dart'
    if (dart.library.js_interop) '../platform/archive_file_picker_web.dart';

const _archive = MethodChannel('chat_vault/archive');
const _import = MethodChannel('chat_vault/import');

final _passwordRandom = Random.secure();
String? _activeLockedChat;
int _chatAccessEpoch = 0;

void releaseChatAccess() {
  _activeLockedChat = null;
  _chatAccessEpoch++;
}

Future<String?> _chatLockRecord(String id) => kIsWeb
    ? browserArchive((data) => BrowserArchive(data).lockRecord(id))
    : _archive.invokeMethod<String>('chatLockRecord', id);

Future<bool> chatNeedsPassword(String id) async => await _chatLockRecord(id) != null;

Future<int> availableChatAttempts(String id) async {
  final encoded = await _chatLockRecord(id);
  if (encoded == null) return chatPasswordAttempts;
  final record = jsonDecode(encoded) as Map<String, dynamic>;
  return remainingChatAttempts(record['date'] as String?, record['failures'] as int, DateTime.now());
}

Future<bool> _replaceChatLock(String id, String? expected, String? updated) async {
  if (kIsWeb) {
    return browserArchive(
      (data) => BrowserArchive(data).replaceLock(id, expected, updated), write: true,
    );
  }
  return (await _archive.invokeMethod<bool>('replaceChatLock', {
    'chat': id, 'expected': expected, 'updated': updated,
  }))!;
}

Future<Uint8List> _passwordVerifier(String password, Uint8List salt) async {
  final bytes = Uint8List.fromList(utf8.encode(password));
  try {
    if (bytes.isEmpty || bytes.length > 1024) {
      throw const FormatException('Use a password between 1 and 1024 UTF-8 bytes.');
    }
    return await deriveChatPassword(bytes, salt);
  } finally {
    bytes.fillRange(0, bytes.length, 0);
  }
}

Future<void> lockArchiveChat(String id, String password) async {
  final salt = Uint8List.fromList(List.generate(16, (_) => _passwordRandom.nextInt(256)));
  final verifier = await _passwordVerifier(password, salt);
  final saved = await _replaceChatLock(id, null, jsonEncode({
    'version': 1, 'salt': base64Encode(salt), 'verifier': base64Encode(verifier),
    'failures': 0,
  }));
  if (!saved) throw PlatformException(code: 'chat_locked', message: 'This chat is already locked.');
}

// Null means success. A number is the remaining number of attempts.
Future<int?> unlockArchiveChat(
  String id,
  String password, {
  bool removeLock = false,
}) async {
  final epoch = _chatAccessEpoch;
  while (epoch == _chatAccessEpoch) {
    final encoded = await _chatLockRecord(id);
    if (encoded == null) return null;
    final record = jsonDecode(encoded) as Map<String, dynamic>;
    final salt = base64Decode(record['salt'] as String);
    final expected = base64Decode(record['verifier'] as String);
    final failures = record['failures'] as int;
    final date = record['date'] as String?;
    if (record['version'] != 1 || salt.length != 16 || expected.length != 32 ||
        failures < 0 || failures > chatPasswordAttempts) {
      throw const FormatException('Invalid chat lock.');
    }
    if (remainingChatAttempts(date, failures, DateTime.now()) == 0) return 0;
    final actual = await _passwordVerifier(password, salt);
    var different = 0;
    for (var i = 0; i < expected.length; i++) {
      different |= expected[i] ^ actual[i];
    }
    if (epoch != _chatAccessEpoch) break;
    final now = DateTime.now();
    final remaining = remainingChatAttempts(date, failures, now);
    final String? updated;
    if (different == 0) {
      updated = removeLock ? null : encoded;
    } else {
      updated = jsonEncode({
        ...record, 'date': chatAttemptDate(now), 'failures': chatPasswordAttempts - remaining + 1,
      });
    }
    if (!await _replaceChatLock(id, encoded, updated)) continue;
    if (different != 0) return remaining - 1;
    if (epoch != _chatAccessEpoch) break;
    if (removeLock) {
      if (_activeLockedChat == id) _activeLockedChat = null;
    } else {
      _activeLockedChat = id;
    }
    return null;
  }
  throw PlatformException(code: 'chat_locked');
}

Future<void> setArchivePinned(String id, bool pinned) async {
  if (kIsWeb) {
    await browserArchive((data) => BrowserArchive(data).pin(id, pinned), write: true);
  } else {
    await _archive.invokeMethod<void>('pinChat', {'chat': id, 'pinned': pinned});
  }
}

Future<void> deleteArchivedChat(String id) async {
  if (kIsWeb) {
    await browserArchive((data) => BrowserArchive(data).removeChat(id), write: true);
  } else {
    await _archive.invokeMethod<void>('deleteChat', id);
  }
}

typedef ArchiveBackupReview = ({int chats, int conflicts, bool media});

BrowserBackup? _reviewedBrowserBackup;

Future<String?> exportArchiveBackup(String? chat, bool media) async {
  final access = chat != null && _activeLockedChat == chat;
  if (!kIsWeb) {
    return _import.invokeMethod<String>('exportBackup', {
      'chat': chat, 'media': media, 'access': access,
    });
  }
  final epoch = _chatAccessEpoch;
  final backup = await browserArchive((data) {
    final chats = BrowserArchive(data).backupChats(chat, access: access && epoch == _chatAccessEpoch);
    return encodeBrowserBackup(chats, media);
  }, write: true);
  if (access && epoch != _chatAccessEpoch) throw PlatformException(code: 'chat_locked');
  final name = media ? 'ChatVault backup.zip' : 'ChatVault backup.txt';
  downloadBrowserFile(backup, name, media ? 'application/zip' : 'text/plain');
  return name;
}

Future<ArchiveBackupReview?> pickArchiveBackup() async {
  if (kIsWeb) {
    final bytes = await pickBrowserBackup(browserBackupLimit);
    if (bytes == null) return null;
    final backup = decodeBrowserBackup(bytes);
    final conflicts = await browserArchive((data) => BrowserArchive(data).backupConflicts(backup.chats));
    _reviewedBrowserBackup = backup;
    return (chats: backup.chats.length, conflicts: conflicts, media: backup.media);
  }
  final data = await _import.invokeMapMethod<String, Object>('pickBackup');
  if (data == null) return null;
  return (
    chats: data['chats'] as int,
    conflicts: data['conflicts'] as int,
    media: data['media'] as bool,
  );
}

Future<int> restoreArchiveBackup() async {
  if (!kIsWeb) return (await _import.invokeMethod<int>('restoreBackup'))!;
  final backup = _reviewedBrowserBackup;
  _reviewedBrowserBackup = null;
  if (backup == null) throw const FormatException('Choose a backup first.');
  return browserArchive(
    (data) => BrowserArchive(data).restoreBackup(backup.chats), write: true,
  );
}

Future<void> discardArchiveBackup() async {
  if (kIsWeb) {
    _reviewedBrowserBackup = null;
  } else {
    await _import.invokeMethod<void>('discardBackup');
  }
}

Future<void> discardZipStages(Set<String> stages) =>
    _import.invokeMethod<void>('discardZipStages', stages.toList());

Future<void> playAndroidArchiveVideo(String id) => _import.invokeMethod<void>(
  'playVideo', {'id': id, 'access': _activeLockedChat},
);

Future<Uint8List?> loadAndroidVideoThumbnail(String id) async {
  final epoch = _chatAccessEpoch;
  try {
    final bytes = await _import.invokeMethod<Uint8List>('videoThumbnail', {
      'id': id, 'access': _activeLockedChat,
    });
    return epoch == _chatAccessEpoch ? bytes : null;
  } on PlatformException {
    return null;
  }
}

Future<void> openArchiveAttachment(String id, String name) async {
  if (!kIsWeb) {
    await _import.invokeMethod<void>('openAttachment', id);
    return;
  }
  downloadBrowserFile(await readBrowserArchiveAttachment(id), name, 'application/octet-stream');
}

Future<Uint8List> readBrowserArchiveAttachment(String id) async {
  final epoch = _chatAccessEpoch;
  final bytes = await browserArchive(
    (data) => BrowserArchive(data).attachmentBytes(id, _activeLockedChat),
  );
  if (epoch != _chatAccessEpoch) throw PlatformException(code: 'chat_locked');
  return bytes;
}

bool get hasPrivateArchive => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

bool get canManageArchive => kIsWeb || hasPrivateArchive;

Future<({bool light, List<PreviewChat> chats, int legacyLocked})> loadPrivateArchive() async {
  if (kIsWeb) {
    return browserArchive((data) {
      final archive = BrowserArchive(data);
      return (light: archive.light, chats: archive.catalog, legacyLocked: 0);
    });
  }
  final data = jsonDecode((await _archive.invokeMethod<String>('load'))!)
      as Map<String, dynamic>;
  return (
    light: data['light'] as bool,
    legacyLocked: data['legacyLocked'] as int,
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
  if (kIsWeb) {
    return browserArchive((data) {
      final archive = BrowserArchive(data);
      if (archive.lockRecord(id) != null && _activeLockedChat != id) {
        throw PlatformException(code: 'chat_locked');
      }
      return archive.open(id);
    });
  }
  final data = (await _archive.invokeMethod<String>('openChat', {
    'chat': id, 'access': _activeLockedChat == id,
  }))!;
  return PreviewChat.fromArchive(jsonDecode(data) as Map<String, dynamic>);
}

Future<PreviewChat> saveWhatsAppArchive(
  Map<String, dynamic> draft,
  Uint8List original,
) async {
  final target = draft['target'] as String?;
  if (target != null && _activeLockedChat != target && await chatNeedsPassword(target)) {
    throw PlatformException(code: 'chat_locked');
  }
  if (kIsWeb) {
    final digest = await browserSourceDigest(original);
    return browserArchive((data) {
      final archive = BrowserArchive(data);
      if (target != null && archive.lockRecord(target) != null && _activeLockedChat != target) {
        throw PlatformException(code: 'chat_locked');
      }
      return archive.saveImport({...draft, 'sourceDigest': digest});
    }, write: true);
  }
  if (!hasPrivateArchive) return PreviewChat.fromArchive(draft);
  final result = await _archive.invokeMethod<String>('saveText', {
    'draft': jsonEncode(draft),
    'original': original,
  });
  return PreviewChat.fromArchive(jsonDecode(result!) as Map<String, dynamic>);
}

Future<FolderImportResult> reviewWhatsAppFolder(
  WhatsAppFolderDraft draft, {
  FolderImportResult? confirmed,
}) => browserArchive((data) {
  final archive = BrowserArchive(data);
  final target = draft.target;
  if (target != null && archive.lockRecord(target) != null && _activeLockedChat != target) {
    throw PlatformException(code: 'chat_locked');
  }
  final result = archive.saveFolder(draft);
  if (confirmed != null &&
      (confirmed.matches != result.matches || confirmed.possible != result.possible ||
          confirmed.copies != result.copies)) {
    throw const BrowserArchiveConflict('The import results changed. Review the folder again.');
  }
  return result;
}, write: confirmed != null);

Future<WhatsAppDateOrder> loadImportDateOrder() async {
  if (!canManageArchive) return WhatsAppDateOrder.dayFirst;
  final value = kIsWeb
      ? await browserArchive((data) => data['importDateOrder'] as String?)
      : await _archive.invokeMethod<String>('importDateOrder');
  return value == WhatsAppDateOrder.monthFirst.name
      ? WhatsAppDateOrder.monthFirst
      : WhatsAppDateOrder.dayFirst;
}

Future<void> saveImportDateOrder(WhatsAppDateOrder order) async {
  if (kIsWeb) {
    await browserArchive((data) => data['importDateOrder'] = order.name, write: true);
  } else {
    await _archive.invokeMethod<void>('saveImportDateOrder', order.name);
  }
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
