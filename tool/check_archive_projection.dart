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
  assert(formatArchiveDate(chat.events.first.date!) == '28/November/2026');
  assert(formatArchiveDate('2026-06-02') == '02/June/2026');
  assert(PreviewEvent({'time': '00:02:10 · Date uncertain'}).dateUncertain);
  assert(PreviewEvent({'time': '00:02:10'}).displayTime == '12:02 AM');
  assert(chat.events[1].id != chat.events[2].id);
  assert(chat.dateStarts.length == 1 && chat.dateStarts['2026-11-28'] == 0);
  assert(chat.events[2].sourceDate == '2026-11-28');
  assert(chat.events[3].sourceDate == null);
  final catalog = PreviewChat.catalog(chat);
  assert(catalog.summary && catalog.events.single.id == 'call');
  assert(catalog.picture == chat.picture && catalog.imports.single.id == 'file-1');

  final personal = {
    'id': 'personal', 'name': 'Local contact', 'initials': 'L', 'avatar': 'archive',
    'type': 'WhatsApp text export', 'file': 'sample.txt', 'kind': 'personal',
    'ownSender': 'You',
    'memberNames': {'You': 'You', 'Moon': 'Moon'},
    'sourceAliases': {'Old contact': 'Moon'},
    'messages': [
      {'memberKey': 'Moon', 'sender': 'Moon', 'text': 'Incoming'},
      {'sender': 'Old contact', 'sourceSender': 'Old contact', 'text': 'Earlier export'},
      {'side': 'out', 'memberKey': 'You', 'sender': 'You', 'quote': ['Moon', 'Incoming']},
      {'text': 'System entry'},
    ],
  };
  final direct = PreviewChat.fromArchive(personal);
  assert(direct.displayMemberName('Moon') == 'Local contact');
  assert(direct.events[0].sender == 'Local contact' && direct.events[0].memberKey == 'Moon');
  assert(direct.events[0].matches('local contact'));
  assert(direct.events[1].sender == 'Local contact');
  assert(direct.events[2].sender == 'You' && direct.events[2].quote?.first == 'Local contact');
  assert(direct.events[3].sender == null);
  assert(PreviewChat.fromArchive({...personal, 'kind': 'group'}).events.first.sender == 'Moon');
  assert(PreviewChat.fromArchive({...personal, 'ownSender': null}).events.first.sender == 'Moon');

  PreviewChat callChat(String id, String name, String? timestamp, {bool locked = false}) =>
      PreviewChat({
        'id': id, 'name': name, 'initials': name[0], 'avatar': 'archive',
        'type': 'WhatsApp text export', 'file': 'sample.txt', 'locked': locked,
        'messages': [
          {'call': 'Call was made', 'callSortKey': timestamp},
        ],
      });
  final calls = [
    callChat('a', 'Alpha', '2026-11-28T08:00:00'),
    callChat('b', 'Beta', '2026-11-28T14:00:00'),
    callChat('c', 'ALPHABET', '2026-11-29T14:00:00'),
    callChat('d', 'Alpha', null),
    callChat('locked', 'Alpha', '2026-11-28T18:00:00', locked: true),
  ];
  const range = (start: '2026-11-28', end: '2026-11-29');
  final byDate = callsInArchives(calls, dateRange: range);
  assert(byDate.map((record) => record.chat.id).join(',') == 'c,b,a');
  final combined = callsInArchives(
    calls, name: '  alpha ', dateRange: range, sort: ArchiveCallSort.name,
  );
  assert(combined.map((record) => record.chat.id).join(',') == 'a,c');
  final sameDay = callsInArchives(
    calls, dateRange: (start: '2026-11-29', end: '2026-11-29'),
  );
  assert(sameDay.single.chat.id == 'c');
  assert(callsInArchives(calls, name: 'alpha').last.chat.id == 'd');
}
