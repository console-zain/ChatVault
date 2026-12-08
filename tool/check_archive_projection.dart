import 'package:chat_vault/archive/archive_models.dart';

void main() {
  final chat = PreviewChat.fromArchive({
    'id': 'chat',
    'name': 'Sample',
    'initials': 'S',
    'avatar': 'archive',
    'picture': 'AQID',
    'pinned': true,
    'summary': true,
    'type': 'WhatsApp text export',
    'file': 'sample.txt',
    'imports': [
      {'id': 'file-1', 'name': 'sample.txt'},
    ],
    'messages': [
      {'id': 'first', 'sourceDate': '2026-11-28', 'text': 'Same text'},
      {'id': 'second', 'sourceDate': '2026-11-28', 'text': 'Same text'},
      {'id': 'unknown', 'text': 'Unknown date'},
      {
        'id': 'call',
        'sourceDate': '2026-11-28',
        'callSortKey': '2026-11-28T13:28:09',
        'rawTimestamp': '11/28/26, 1:28:09 PM',
        'time': '1:28:09 PM',
        'call': 'Call was made',
      },
    ],
  });
  assert(chat.imports.single.id == 'file-1');
  assert(chat.picture?.join(',') == '1,2,3');
  assert(chat.pinned && chat.summary);
  assert(chat.events.map((event) => event.id).join(',') ==
      'null,first,second,unknown,null,call');
  final call = callsInArchives([chat]).single;
  assert(call.index == 5);
  assert(call.event.displayTime == '1:28 PM');
  assert(call.event.rawTimestamp == '11/28/26, 1:28:09 PM');
  assert(formatArchiveDate(chat.events.first.date!) == '28/Nov/2026');
  assert(PreviewEvent({'time': '00:02:10 · Date uncertain'}).dateUncertain);
  assert(PreviewEvent({'time': '00:02:10'}).displayTime == '12:02 AM');
  assert(chat.events[1].id != chat.events[2].id);
  final catalog = PreviewChat.catalog(chat);
  assert(catalog.summary && catalog.events.single.id == 'call');
  assert(catalog.picture == chat.picture && catalog.imports.single.id == 'file-1');
}
