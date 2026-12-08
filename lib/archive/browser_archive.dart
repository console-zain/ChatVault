import 'dart:convert';
import 'dart:typed_data';

import 'archive_models.dart';

typedef _Json = Map<String, dynamic>;
typedef BrowserDeleteImpact = ({int unique, int retained, int attachments});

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
  List<PreviewChat> get catalog => _chats.keys.toList().reversed
      .map((id) => PreviewChat.catalog(open(id))).toList();

  String _nextId() {
    final next = (_data['nextId'] as int? ?? 0) + 1;
    _data['nextId'] = next;
    return 'web-$next';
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
            if (events[i]['side'] != 'out' && events[i]['memberKey'] != null)
              'sender': names[events[i]['memberKey']] ?? events[i]['sender'],
          },
      ],
    });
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
      if (merged != null) {
        final previous = existing[merged];
        if (previous == null || message['localDateTime'] == null ||
            !['text', 'memberKey', 'localDateTime', 'timePrecision']
                .every((key) => previous[key] == message[key])) {
          throw const BrowserArchiveConflict('A matched entry changed. Reopen the chat and review the merge again.');
        }
        ids.add(merged);
      } else {
        final eventId = _nextId();
        ids.add(eventId);
        events.add({...message, 'id': eventId, 'orderHint': orderHint}..remove('mergeEventId'));
      }
    }
    sources[_nextId()] = {'name': draft['file'], 'events': ids};
    if (target != null) chat['appended'] = true;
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

  BrowserDeleteImpact deletionImpact(String chatId, String id) {
    final sources = _sources(_chat(chatId));
    final source = sources[id] as _Json? ?? (throw StateError('Import was removed.'));
    final events = _sourceEvents(source);
    final retained = events.intersection(_retained(id, sources)).length;
    return (unique: events.length - retained, retained: retained, attachments: 0);
  }

  PreviewChat? delete(String chatId, String id, BrowserDeleteImpact impact) {
    if (deletionImpact(chatId, id) != impact) {
      throw StateError('Import impact changed.');
    }
    final chat = _chat(chatId);
    final sources = _sources(chat)..remove(id);
    if (sources.isEmpty) {
      _chats.remove(chatId);
      return null;
    }
    final retained = _retained(id, sources);
    _events(chat).removeWhere((event) => !retained.contains(event['id']));
    return open(chatId);
  }
}
