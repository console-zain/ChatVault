import 'package:web/web.dart';

Future<void> openArchiveLink(Uri uri) async {
  HTMLAnchorElement()
    ..href = uri.toString()
    ..target = '_blank'
    ..rel = 'noopener noreferrer'
    ..click();
}
