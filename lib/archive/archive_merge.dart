import 'archive_models.dart';
import '../import/whatsapp_text_parser.dart';

typedef _Identity = (String, String, String?, String);

({Map<int, String> matches, Set<int> possible}) compareArchiveOverlap(
  Iterable<PreviewEvent> previous,
  List<WhatsAppEvent> incoming,
  Map<String, String> memberKeys, {
  required Set<(String, String)> sourcePairs,
}) {
  final existing = previous.where((event) => event.id != null).toList();
  final oldKeys = [
    for (final event in existing)
      _identity(event.localDateTime, event.timePrecision, event.memberKey, event.text),
  ];
  final newKeys = [
    for (final event in incoming)
      _identity(event.localDateTime, event.timePrecision,
          memberKeys[event.sender] ?? event.sender, event.body),
  ];

  final indices = {for (final (i, event) in existing.indexed) event.id!: i};
  final oldPairs = <(_Identity, _Identity), (int, int)?>{};
  for (final (firstId, secondId) in sourcePairs) {
    final first = indices[firstId];
    final second = indices[secondId];
    if (first == null || second == null) continue;
    final left = oldKeys[first];
    final right = oldKeys[second];
    if (left == null || right == null) continue;
    final pair = (left, right);
    oldPairs[pair] = oldPairs.containsKey(pair) ? null : (first, second);
  }

  final newPairs = <(_Identity, _Identity), int?>{};
  for (var index = 1; index < newKeys.length; index++) {
    final left = newKeys[index - 1];
    final right = newKeys[index];
    if (left == null || right == null) continue;
    final pair = (left, right);
    newPairs[pair] = newPairs.containsKey(pair) ? null : index - 1;
  }
  final candidates = <int, Set<int>>{};
  for (final MapEntry(key: pair, value: newIndex) in newPairs.entries) {
    final oldIndex = oldPairs[pair];
    if (newIndex == null || oldIndex == null) continue;
    (candidates[newIndex] ??= {}).add(oldIndex.$1);
    (candidates[newIndex + 1] ??= {}).add(oldIndex.$2);
  }
  final oldClaims = <int, int>{};
  for (final claim in candidates.values.where((value) => value.length == 1)) {
    oldClaims.update(claim.single, (count) => count + 1, ifAbsent: () => 1);
  }
  final proposed = <(int, int)>[
    for (var index = 0; index < newKeys.length; index++)
      if (candidates[index] case final claim?)
        if (claim.length == 1 && oldClaims[claim.single] == 1)
          (index, claim.single),
  ];

  final crossed = <int>{};
  var highestEarlier = -1;
  for (final (incoming, previous) in proposed) {
    if (previous < highestEarlier) crossed.add(incoming);
    if (previous > highestEarlier) highestEarlier = previous;
  }
  var lowestLater = existing.length;
  for (final (incoming, previous) in proposed.reversed) {
    if (previous > lowestLater) crossed.add(incoming);
    if (previous < lowestLater) lowestLater = previous;
  }
  final matches = {
    for (final (incoming, previous) in proposed)
      if (!crossed.contains(incoming)) incoming: existing[previous].id!,
  };

  final oldKnown = oldKeys.nonNulls.toSet();
  final allRaw = <(String?, String?, String?)>{};
  final unclear = <(String?, String?, String?)>{};
  for (final event in existing) {
    final key = (event.rawTimestamp, event.memberKey, event.text);
    allRaw.add(key);
    if (event.localDateTime == null) unclear.add(key);
  }
  final possible = <int>{};
  for (final (index, key) in newKeys.indexed) {
    if (matches.containsKey(index)) continue;
    final event = incoming[index];
    final raw = (event.rawTimestamp, memberKeys[event.sender] ?? event.sender, event.body);
    if (key == null ? allRaw.contains(raw) : oldKnown.contains(key) || unclear.contains(raw)) {
      possible.add(index);
    }
  }
  return (matches: matches, possible: possible);
}

_Identity? _identity(String? time, String? precision, String? member, String? body) {
  if (time == null || precision == null || body == null) return null;
  return (time, precision, member, body);
}
