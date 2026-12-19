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
  const document = '[Forwarded] <document omitted> Fees example.pdf';
  final forwarded = parseWhatsAppText(
    '[11/28/26, 13:28:15] You: $document\n'
    '[11/28/26, 13:28:16] You: \u200e[Forwarded] <image omitted>\n'
    '[11/28/26, 13:28:17] Alex: [Forwarded] <attached: Photo.jpg>\n'
    '[11/28/26, 13:28:18] Alex: [Forwarded] Shared text\n'
    '[11/28/26, 13:28:19] Alex: What does <document omitted> mean?\n'
    '[11/28/26, 13:28:20] Alex: <voice message omitted>\n'
    '[11/28/26, 13:28:21] Alex: <video message omitted>\n'
    '[11/28/26, 13:28:22] Alex: <sticker omitted>',
  ).events;
  assert(forwarded[0].body == document);
  assert(forwarded[0].attachment == whatsAppOmittedMedia);
  assert(forwarded[1].attachment == whatsAppOmittedMedia);
  assert(forwarded[2].attachment == 'Photo.jpg');
  assert(forwarded[3].attachment == null && forwarded[4].attachment == null);

  final oldDocument = PreviewEvent({'text': document});
  assert(oldDocument.forwarded && oldDocument.mediaOmittedAtSource);
  assert(oldDocument.omittedMediaKind == WhatsAppMediaKind.document);
  assert(oldDocument.entryTitle == 'Fees example.pdf');
  assert(oldDocument.matches('fees example.pdf'));
  assert(oldDocument.text == document);
  final image = PreviewEvent({'text': forwarded[1].body});
  assert(image.forwarded && image.mediaTitle == 'Image');
  final text = PreviewEvent({'text': forwarded[3].body});
  assert(text.forwarded && text.displayText == 'Shared text');
  final literal = PreviewEvent({'text': forwarded[4].body});
  assert(!literal.forwarded && literal.media == null);
  assert(whatsAppOmission(forwarded[5].body)?.kind == WhatsAppMediaKind.audio);
  assert(whatsAppOmission(forwarded[6].body)?.kind == WhatsAppMediaKind.video);
  assert(whatsAppOmission(forwarded[7].body)?.kind == WhatsAppMediaKind.sticker);

  const caption = 'An indoor court\n\nAre you in?';
  final group = parseWhatsAppText(
    '[11/28/26, 13:28:23] Alex: <image omitted> $caption\n'
    '[11/28/26, 13:28:24] - You added Sam. Send message history\n'
    '[11/28/26, 13:28:25] Alex: - You added Sam',
  ).events;
  assert(group.first.attachment == whatsAppOmittedMedia);
  final oldCaption = PreviewEvent({'text': group.first.body, 'sender': 'Alex'});
  assert(oldCaption.omittedMediaKind == WhatsAppMediaKind.image);
  assert(oldCaption.mediaName == null && oldCaption.displayText == caption);
  assert(oldCaption.matches('are you in?'));
  assert(oldCaption.text == '<image omitted> $caption');
  assert(whatsAppOmission('<image omitted> Photo.JPG')?.name == 'Photo.JPG');
  assert(group[1].sender == null);
  assert(PreviewEvent({'text': group[1].body}).systemNotice == 'You added Sam');
  assert(PreviewEvent({'text': group[2].body, 'sender': group[2].sender}).systemNotice == null);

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
