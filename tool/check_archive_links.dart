import 'package:chat_vault/chats/archive_links.dart';

void main() {
  final links = linksInArchiveText(
    'Read https://example.com/chat?id=12. Again (https://example.com/chat?id=12). '
    'Skip file:///note.txt, javascript:alert(1), and https://user@example.com/private.',
  );
  assert(links.single.toString() == 'https://example.com/chat?id=12');
  assert(linksInArchiveText(null).isEmpty);
}
