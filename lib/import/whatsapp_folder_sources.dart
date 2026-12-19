import 'browser_whatsapp_files.dart';
import 'whatsapp_text_parser.dart';

typedef WhatsAppFolderSource = ({
  String name,
  String digest,
  List<WhatsAppEvent> events,
  Map<String, BrowserWhatsAppMedia> media,
});

typedef WhatsAppFolderDraft = ({
  String? target,
  List<String> reviewedImports,
  String name,
  String initials,
  String kind,
  String ownSender,
  Map<String, String> keys,
  Map<String, String> newMembers,
  List<WhatsAppFolderSource> sources,
  bool merge,
});

typedef WhatsAppFolder = ({
  List<WhatsAppFolderSource> sources,
  List<String> skipped,
  List<String> copies,
  Future<({
    List<WhatsAppFolderSource> sources,
    List<String> unavailable,
    List<String> ignored,
  })> Function(
    List<WhatsAppFolderSource>,
  ) loadMedia,
});

typedef _MessageEvidence = (String, String, String);
typedef _Sequence = (
  _MessageEvidence, _MessageEvidence, _MessageEvidence, bool, bool, bool,
);

List<List<WhatsAppFolderSource>> groupWhatsAppFolderSources(
  List<WhatsAppFolderSource> sources,
) {
  final parents = List.generate(sources.length, (index) => index);
  int root(int index) {
    while (parents[index] != index) {
      index = parents[index];
    }
    return index;
  }

  final seen = <_Sequence, int>{};
  for (final (index, source) in sources.indexed) {
    final events = source.events;
    for (var i = 2; i < events.length; i++) {
      final a = events[i - 2], b = events[i - 1], c = events[i];
      final first = _evidence(a), second = _evidence(b), third = _evidence(c);
      if (first == null || second == null || third == null ||
          {a.body, b.body, c.body}.length < 3) {
        continue;
      }
      final sequence = (
        first, second, third,
        a.sender == b.sender, a.sender == c.sender, b.sender == c.sender,
      );
      final previous = seen.putIfAbsent(sequence, () => index);
      final currentRoot = root(index), previousRoot = root(previous);
      if (currentRoot != previousRoot) parents[currentRoot] = previousRoot;
    }
  }
  final groups = <int, List<WhatsAppFolderSource>>{};
  for (final (index, source) in sources.indexed) {
    (groups[root(index)] ??= []).add(source);
  }
  return groups.values.toList();
}

_MessageEvidence? _evidence(WhatsAppEvent event) {
  final time = event.localDateTime;
  if (time == null || event.sender == null || event.call != null) return null;
  return (time, event.timePrecision, event.body);
}
