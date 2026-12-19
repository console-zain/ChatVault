import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import '../import/browser_whatsapp_files.dart';
import '../import/whatsapp_archive_messages.dart';
import '../import/whatsapp_folder_sources.dart';
import 'archive_merge.dart';
import 'archive_models.dart';

typedef _Json = Map<String, dynamic>;
typedef BrowserDeleteImpact = ({int unique, int retained, int attachments});

typedef FolderImportResult = ({PreviewChat chat, int matches, int possible, int copies});

class BrowserArchiveConflict implements Exception {
  const BrowserArchiveConflict(this.message);

  final String message;
}

class BrowserArchive {
  BrowserArchive(this._data);

  final Map<String, dynamic> _data;

  _Json get _chats => (_data['chats'] ??= <String, dynamic>{}) as _Json;
  bool get light => _data['light'] == true;
  set light(bool value) => _data['light'] = value;
  List<PreviewChat> get catalog => _chats.keys.toList().reversed.map((id) {
    final chat = _chat(id);
    final names = chat['memberNames'] as _Json;
    final sources = _sources(chat);
    final locked = chat['lock'] != null;
    final calls = <_Json>[];
    if (!locked) {
      for (final event in _events(chat)) {
        if (event['call'] == null) continue;
        calls.add({
          ...event,
          if (event['side'] != 'out' && event['memberKey'] != null)
            'sender': names[event['memberKey']] ?? event['sender'],
        });
      }
    }
    return PreviewChat.catalog(PreviewChat.fromArchive({
      ...chat,
      'locked': locked,
      'file': (sources.values.first as _Json)['name'],
      'members': names.values.toList(),
      'imports': [
        for (final entry in sources.entries)
          {'id': entry.key, 'name': (entry.value as _Json)['name']},
      ],
      'messages': calls,
    }));
  }).toList();

  String? lockRecord(String id) => _chat(id)['lock'] as String?;

  bool replaceLock(String id, String? expected, String? updated) {
    final chat = _chat(id);
    if (chat['lock'] != expected) return false;
    if (updated == null) {
      chat.remove('lock');
    } else {
      chat['lock'] = updated;
    }
    return true;
  }

  void pin(String id, bool pinned) => _chat(id)['pinned'] = pinned;

  void removeChat(String id) {
    _chat(id);
    _chats.remove(id);
  }

  String _nextId() {
    final random = Random.secure();
    return 'web-${List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
  }

  Map<String, Map<String, dynamic>> backupChats(String? selected, {required bool access}) {
    final include = <String, _Json>{};
    for (final id in selected == null ? _chats.keys : [selected]) {
      final chat = _chat(id);
      if (chat['lock'] != null) {
        if (selected == null) continue;
        if (!access) throw const BrowserArchiveConflict('Unlock the chat before exporting it.');
      }
      final backupId = (chat['backupId'] ??= id.length == 36 ? id : _nextId()) as String;
      include[backupId] = {...chat, 'id': backupId};
    }
    if (include.isEmpty) throw const BrowserArchiveConflict('There are no unlocked chats to export.');
    return include;
  }

  Set<String> get _backupIds => {
    for (final entry in _chats.entries)
      ((entry.value as _Json)['backupId'] as String?) ?? entry.key,
  };

  int backupConflicts(Map<String, Map<String, dynamic>> chats) =>
      _backupIds.intersection(chats.keys.toSet()).length;

  int restoreBackup(Map<String, Map<String, dynamic>> chats) {
    final existing = _backupIds;
    final additions = {
      for (final entry in chats.entries)
        if (!existing.contains(entry.key) && !_chats.containsKey(entry.key)) entry.key: entry.value,
    };
    _chats.addAll(additions);
    return additions.length;
  }

  void validateBackupChat(String id) {
    final chat = _chat(id);
    final sources = _sources(chat);
    final events = _events(chat);
    final ids = events.map((event) => event['id'] as String).toSet();
    final sourced = <String>{};
    for (final source in sources.values.cast<_Json>()) {
      if ((source['name'] as String).isEmpty) throw const FormatException('Missing source name.');
      sourced.addAll((source['events'] as List).cast<String>());
    }
    if (sources.isEmpty || ids.length != events.length ||
        sourced.length != ids.length || !ids.containsAll(sourced)) {
      throw const FormatException('Invalid backup message provenance.');
    }
    for (final event in events) {
      if (event['orderHint'] is! String || event['date'] != null) {
        throw const FormatException('Invalid backup event.');
      }
    }
    final preview = open(id);
    if (preview.memberNames.values.any((name) => name.isEmpty) ||
        preview.sourceAliases.values.any((key) => !preview.memberNames.containsKey(key))) {
      throw const FormatException('Invalid backup participant mappings.');
    }
    final references = [
      ...preview.unmatchedMedia,
      for (final event in preview.events) ...event.attachments,
    ].map((attachment) => attachment.id).toSet();
    final files = (chat['attachmentBytes'] as _Json?) ?? {};
    if (references.length != files.length || !references.containsAll(files.keys)) {
      throw const FormatException('Invalid backup attachment links.');
    }
    for (final source in sources.values.cast<_Json>()) {
      final owned = (source['mediaIds'] as List?)?.cast<String>();
      if (owned != null && !owned.every(files.containsKey)) {
        throw const FormatException('Invalid backup attachment provenance.');
      }
    }
  }

  Uint8List attachmentBytes(String id, String? activeLockedChat) {
    final matches = [
      for (final key in _chats.keys)
        if (lockRecord(key) == null || key == activeLockedChat)
          (_chat(key)['attachmentBytes'] as _Json?)?[id] as String?,
    ].nonNulls.toSet();
    if (matches.length != 1) throw const BrowserArchiveConflict('This attachment is unavailable.');
    return base64Decode(matches.single);
  }

  _Json _chat(String id) => _chats[id] as _Json? ??
      (throw const BrowserArchiveConflict('This chat is missing from browser storage. Return to Chats and refresh the page.'));
  List<_Json> _events(_Json chat) => (chat['messages'] as List).cast<_Json>();
  _Json _sources(_Json chat) => chat['sources'] as _Json;

  PreviewChat open(String id) {
    final chat = _chat(id);
    final sources = _sources(chat);
    final pairs = <List<String>>[];
    for (final source in sources.values.cast<_Json>()) {
      final ids = (source['events'] as List).cast<String>();
      for (var i = 1; i < ids.length; i++) {
        pairs.add([ids[i - 1], ids[i]]);
      }
    }
    final events = _events(chat);
    final order = List<int>.generate(events.length, (index) => index);
    if (chat['appended'] == true) {
      order.sort((a, b) {
        final compared = (events[a]['orderHint'] as String).compareTo(events[b]['orderHint'] as String);
        return compared == 0 ? a.compareTo(b) : compared;
      });
    }
    final names = chat['memberNames'] as _Json;
    return PreviewChat.fromArchive({
      ...chat,
      'locked': chat['lock'] != null,
      'file': (sources.values.first as _Json)['name'],
      'adjacentSourcePairs': pairs,
      'imports': [
        for (final entry in sources.entries)
          {'id': entry.key, 'name': (entry.value as _Json)['name']},
      ],
      'memberNames': Map<String, dynamic>.of(names),
      'sourceAliases': Map<String, dynamic>.of(chat['sourceAliases'] as _Json),
      'members': names.values.toList(),
      'messages': [
        for (final i in order)
          {
            ...events[i],
            if (chat['ownSender'] != null && events[i]['memberKey'] == chat['ownSender']) ...{
              'side': 'out',
              'sender': 'You',
            } else if (events[i]['side'] != 'out' && events[i]['memberKey'] != null)
              'sender': names[events[i]['memberKey']] ?? events[i]['sender'],
          },
      ],
    });
  }

  FolderImportResult saveFolder(WhatsAppFolderDraft draft) {
    var chat = draft.target == null ? null : open(draft.target!);
    if (chat != null &&
        (chat.imports.length != draft.reviewedImports.length ||
            !chat.imports.every((source) => draft.reviewedImports.contains(source.id)))) {
      throw const BrowserArchiveConflict('This chat’s imports changed. Reopen the chat and review the folder again.');
    }
    final digests = <String>{
      if (chat != null)
        for (final source in _sources(_chat(chat.id)).values.cast<_Json>())
          if (source['digest'] case final String digest) digest,
    };
    var matches = 0, possible = 0, copies = 0;
    var additions = draft.newMembers;
    for (final source in draft.sources) {
      if (!digests.add(source.digest)) {
        copies++;
        continue;
      }
      final overlap = chat != null && draft.merge
          ? compareArchiveOverlap(
              chat.events, source.events, draft.keys,
              sourcePairs: chat.adjacentSourcePairs,
            )
          : (matches: <int, String>{}, possible: <int>{});
      matches += overlap.matches.length;
      possible += overlap.possible.length;
      chat = saveImport({
        'target': chat?.id,
        'reviewedImports': [for (final source in chat?.imports ?? []) source.id],
        'name': draft.name,
        'initials': draft.initials,
        'avatar': 'archive',
        'kind': draft.kind,
        'type': 'WhatsApp text export',
        'ownSender': draft.ownSender,
        'newMembers': additions,
        'file': source.name,
        'sourceDigest': source.digest,
        'browserMedia': source.media,
        'messages': whatsappArchiveMessages(
          source.events, ownSender: draft.ownSender, keys: draft.keys,
          matches: overlap.matches, possible: overlap.possible,
        ),
      });
      additions = const {};
    }
    if (chat == null) throw const BrowserArchiveConflict('Choose at least one export.');
    return (chat: chat, matches: matches, possible: possible, copies: copies);
  }

  PreviewChat saveImport(Map<String, dynamic> draft) {
    final target = draft['target'] as String?;
    final id = target ?? _nextId();
    final chat = target == null
        ? (_chats[id] = {
            'id': id,
            for (final key in ['name', 'initials', 'avatar', 'kind', 'type', 'ownSender'])
              key: draft[key],
            'messages': <_Json>[],
            'sources': <String, dynamic>{},
            'memberNames': <String, dynamic>{},
            'sourceAliases': <String, dynamic>{},
          })
        : _chat(id);
    final sources = _sources(chat);
    final reviewed = (draft['reviewedImports'] as List).cast<String>();
    if (reviewed.length != sources.length || !reviewed.every(sources.containsKey)) {
      throw const BrowserArchiveConflict('This chat’s imports changed. Reopen the chat and review the file again.');
    }
    final events = _events(chat);
    final existing = {for (final event in events) event['id'] as String: event};
    final names = chat['memberNames'] as _Json;
    final additions = draft['newMembers'] as Map<String, String>;
    final usedNames = names.values.cast<String>().map((name) => name.toLowerCase()).toSet();
    for (final entry in additions.entries) {
      if (names.containsKey(entry.key) || !usedNames.add(entry.value.toLowerCase())) {
        throw const BrowserArchiveConflict('Participant mappings changed. Reopen the chat and review the senders again.');
      }
      names[entry.key] = entry.value;
    }
    final aliases = chat['sourceAliases'] as _Json;
    final ids = <String>[];
    final companions = draft['browserMedia'] as Map<String, BrowserWhatsAppMedia>?;
    final usedMedia = <String, _Json>{};
    final mediaIds = <String>{};
    final trackedMedia = {
      for (final source in sources.values.cast<_Json>())
        ...((source['mediaIds'] as List?) ?? const []).cast<String>(),
    };
    _Json attach(String name, BrowserWhatsAppMedia file, List<_Json> existing) {
      final bytes = base64Encode(file.bytes);
      final blobs = (chat['attachmentBytes'] ??= <String, dynamic>{}) as _Json;
      final matching = existing.where((attachment) =>
          trackedMedia.contains(attachment['id']) && attachment['name'] == name &&
          attachment['mimeType'] == file.mimeType && blobs[attachment['id']] == bytes).firstOrNull;
      final result = matching ?? usedMedia[name] ?? {
        'id': _nextId(), 'name': name, 'mimeType': file.mimeType,
      };
      usedMedia[name] = result;
      mediaIds.add(result['id'] as String);
      blobs[result['id'] as String] = bytes;
      return result;
    }

    var orderHint = '';
    for (final message in (draft['messages'] as List).cast<_Json>()) {
      final sender = message['sourceSender'] as String?;
      final member = message['memberKey'] as String?;
      if (sender != null && member != null) {
        if (aliases.putIfAbsent(sender, () => member) != member) {
          throw const BrowserArchiveConflict('Participant mappings changed. Reopen the chat and review the senders again.');
        }
      }
      orderHint = message['localDateTime'] as String? ?? orderHint;
      final merged = message['mergeEventId'] as String?;
      final _Json saved;
      if (merged != null) {
        final previous = existing[merged];
        if (previous == null || message['localDateTime'] == null ||
            !['text', 'memberKey', 'localDateTime', 'timePrecision']
                .every((key) => previous[key] == message[key])) {
          throw const BrowserArchiveConflict('A matched entry changed. Reopen the chat and review the merge again.');
        }
        ids.add(merged);
        saved = previous;
      } else {
        final eventId = _nextId();
        ids.add(eventId);
        saved = {...message, 'id': eventId, 'orderHint': orderHint}..remove('mergeEventId');
        events.add(saved);
      }
      final reference = message['media'] as String?;
      final file = companions?[reference];
      if (reference != null && file != null) {
        final linked = ((saved['attachments'] ??= <_Json>[]) as List).cast<_Json>();
        final attachment = attach(reference, file, linked);
        if (!linked.any((item) => item['id'] == attachment['id'])) linked.add(attachment);
      }
    }
    if (companions != null && draft['keepUnmatched'] == true) {
      final unmatched = ((chat['unmatchedMedia'] ??= <_Json>[]) as List).cast<_Json>();
      for (final entry in companions.entries) {
        if (usedMedia.containsKey(entry.key)) continue;
        final attachment = attach(entry.key, entry.value, unmatched);
        if (!unmatched.any((item) => item['id'] == attachment['id'])) unmatched.add(attachment);
      }
    }
    sources[_nextId()] = {
      'name': draft['file'],
      'events': ids,
      if (draft['sourceDigest'] case final String digest) 'digest': digest,
      if (mediaIds.isNotEmpty) 'mediaIds': mediaIds.toList(),
    };
    if (target != null) {
      chat['appended'] = true;
      chat['ownSender'] ??= draft['ownSender'];
    }
    return open(id);
  }

  PreviewChat edit(String id, String name, String initials, bool pinned) {
    _chat(id).addAll({'name': name, 'initials': initials, 'pinned': pinned});
    return open(id);
  }

  PreviewChat picture(String id, Uint8List? picture) {
    _chat(id)['picture'] = picture == null ? null : base64Encode(picture);
    return open(id);
  }

  Set<String> _sourceEvents(_Json source) => (source['events'] as List).cast<String>().toSet();

  Set<String> _retained(String id, _Json sources) => {
    for (final entry in sources.entries)
      if (entry.key != id) ..._sourceEvents(entry.value as _Json),
  };

  Set<String> _removedAttachments(_Json chat, String sourceId, Set<String> retained) {
    final sources = _sources(chat);
    final owned = (sources[sourceId] as _Json)['mediaIds'] as List?;
    if (owned != null) {
      final shared = {
        for (final entry in sources.entries)
          if (entry.key != sourceId)
            ...(((entry.value as _Json)['mediaIds'] as List?) ?? const []).cast<String>(),
      };
      return owned.cast<String>().toSet().difference(shared);
    }
    final files = chat['attachmentBytes'] as _Json?;
    if (files == null) return {};
    final references = [
      ...((chat['unmatchedMedia'] as List?) ?? []),
      for (final event in _events(chat))
        if (retained.contains(event['id'])) ...((event['attachments'] as List?) ?? []),
    ].map((attachment) => attachment['id']).toSet();
    return files.keys.where((id) => !references.contains(id)).toSet();
  }

  BrowserDeleteImpact deletionImpact(String chatId, String id) {
    final chat = _chat(chatId);
    final sources = _sources(chat);
    final source = sources[id] as _Json? ?? (throw StateError('Import was removed.'));
    final events = _sourceEvents(source);
    final remaining = _retained(id, sources);
    final retained = events.intersection(remaining).length;
    final attachments = sources.length == 1
        ? (chat['attachmentBytes'] as _Json?)?.length ?? 0
        : _removedAttachments(chat, id, remaining).length;
    return (unique: events.length - retained, retained: retained, attachments: attachments);
  }

  PreviewChat? delete(String chatId, String id, BrowserDeleteImpact impact) {
    if (deletionImpact(chatId, id) != impact) {
      throw StateError('Import impact changed.');
    }
    final chat = _chat(chatId);
    final sources = _sources(chat);
    final retained = _retained(id, sources);
    final removed = _removedAttachments(chat, id, retained);
    sources.remove(id);
    if (sources.isEmpty) {
      _chats.remove(chatId);
      return null;
    }
    final files = chat['attachmentBytes'] as _Json?;
    for (final id in removed) {
      files!.remove(id);
    }
    final events = _events(chat)..removeWhere((event) => !retained.contains(event['id']));
    if (removed.isNotEmpty) {
      for (final event in events) {
        (event['attachments'] as List?)?.removeWhere((file) => removed.contains(file['id']));
      }
      (chat['unmatchedMedia'] as List?)?.removeWhere((file) => removed.contains(file['id']));
    }
    return open(chatId);
  }
}
