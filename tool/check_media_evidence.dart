import 'package:chat_vault/archive/archive_models.dart';
import 'package:chat_vault/import/whatsapp_text_parser.dart';

void main() {
  final events = parseWhatsAppText(
    '[11/28/26, 13:28:09] Alex: \u200e<attached: Photo.jpg>\n'
    '[11/28/26, 13:28:10] Alex: <Media omitted>\n'
    '[11/28/26, 13:28:11] Alex: See Photo.jpg\n'
    '[11/28/26, 13:28:12] Alex: What does <Media omitted> mean?\n'
    '[11/28/26, 13:28:13] Alex: IMG-20261128-WA0002.jpg (file attached)\n'
    '[11/28/26, 13:28:14] Alex: ../../photo.jpg (file attached)',
  ).events;
  assert(events[0].attachment == 'Photo.jpg');
  assert(events[0].body.endsWith('<attached: Photo.jpg>'));
  assert(events[1].attachment == 'Media omitted by WhatsApp');
  assert(events[2].attachment == null && events[3].attachment == null);
  assert(events[4].attachment == 'IMG-20261128-WA0002.jpg');
  assert(events[5].attachment == null);
  final omitted = PreviewEvent({'media': events[1].attachment});
  assert(omitted.mediaOmittedAtSource);
  assert(omitted.unavailableMediaTitle == whatsAppOmittedMedia);
  final missing = PreviewEvent({'media': 'Photo.jpg'});
  assert(missing.unavailableMediaTitle == 'Media not found');
  final unsupported = PreviewEvent({
    'media': 'recording.xyz',
    'attachmentFormatUnsupported': true,
  });
  assert(!unsupported.mediaOmittedAtSource);
  assert(unsupported.unavailableMediaTitle == 'Unsupported attachment format');
}
