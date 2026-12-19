import 'package:chat_vault/archive/browser_archive.dart';
import 'package:chat_vault/import/whatsapp_folder_sources.dart';
import 'package:chat_vault/import/whatsapp_text_parser.dart';

WhatsAppFolderSource source(String name, String digest, String body) => (
  name: name,
  digest: digest,
  events: parseWhatsAppText(body).events,
  media: const {},
);

void main() {
  final a = source('Monday.txt', 'a', '''
2026-06-01, 10:00:00 - Me: Booked the room
2026-06-01, 10:01:00 - Sam: I will bring the keys
2026-06-01, 10:02:00 - Me: See you there
2026-06-01, 10:02:00 - Me: See you there''');
  final b = source('Tuesday.txt', 'b', '''
2026-06-01, 10:00:00 - 🎧: Booked the room
2026-06-01, 10:01:00 - Sam Work: I will bring the keys
2026-06-01, 10:02:00 - 🎧: See you there
2026-06-02, 10:02:00 - Sam Work: New message''');
  final c = source('Different.txt', 'c', '''
2026-06-01, 10:00:00 - Me: Booked the room
2026-06-01, 10:01:00 - Sam: I am in a different chat
2026-06-01, 10:02:00 - Me: See you there''');
  final groups = groupWhatsAppFolderSources([a, b, c]);
  assert(groups.length == 2 && groups.first.length == 2 && groups.last.single == c);
  final archive = BrowserArchive({});
  final keys = {'Me': 'self', '🎧': 'self', 'Sam': 'sam', 'Sam Work': 'sam'};
  final folder = (
    target: null,
    reviewedImports: <String>[],
    name: 'Sam',
    initials: 'S',
    kind: 'personal',
    ownSender: 'self',
    keys: keys,
    newMembers: {'self': 'You', 'sam': 'Sam'},
    sources: [a, b],
    merge: true,
  );
  final saved = archive.saveFolder(folder);
  assert(saved.matches == 3 && saved.chat.imports.length == 2);
  assert(saved.chat.events.where((event) => event.outgoing).length == 3);
  assert(saved.chat.events.any((event) => event.text == 'New message'));
  assert(saved.chat.sourceAliases['Sam Work'] == 'sam');
  final repeated = archive.saveFolder((
    target: saved.chat.id,
    reviewedImports: saved.chat.imports.map((file) => file.id).toList(),
    name: 'Sam',
    initials: 'S',
    kind: 'personal',
    ownSender: 'self',
    keys: keys,
    newMembers: <String, String>{},
    sources: [b],
    merge: false,
  ));
  assert(repeated.copies == 1 && repeated.chat.imports.length == 2);

}
