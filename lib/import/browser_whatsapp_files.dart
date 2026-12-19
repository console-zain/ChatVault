import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';

const maxWhatsAppTextBytes = 2 * 1024 * 1024;
const maxWhatsAppZipBytes = 32 * 1024 * 1024;
const maxWhatsAppBatchBytes = 64 * 1024 * 1024;
const maxWhatsAppAttachmentBytes = 24 * 1024 * 1024;
const maxWhatsAppFiles = 256;

typedef BrowserWhatsAppMedia = ({Uint8List bytes, String mimeType});
typedef BrowserWhatsAppFiles = ({
  Map<String, Uint8List> texts,
  Map<String, BrowserWhatsAppMedia> media,
  List<String> skipped,
});

String? whatsAppAttachmentMime(String name) => switch (name.split('.').last.toLowerCase()) {
  'jpg' || 'jpeg' => 'image/jpeg',
  'png' => 'image/png',
  'gif' => 'image/gif',
  'webp' => 'image/webp',
  'heic' => 'image/heic',
  'mp4' || 'm4v' => 'video/mp4',
  'mov' => 'video/quicktime',
  'webm' => 'video/webm',
  'opus' || 'ogg' => 'audio/ogg',
  'm4a' => 'audio/mp4',
  'aac' => 'audio/aac',
  'mp3' => 'audio/mpeg',
  'wav' => 'audio/wav',
  'pdf' => 'application/pdf',
  'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'vcf' => 'text/vcard',
  _ => null,
};

bool isWhatsAppTextName(String name) => name.toLowerCase().endsWith('.txt');

bool _safeZipPath(String name) {
  final path = name.endsWith('/') ? name.substring(0, name.length - 1) : name;
  return path.length <= 1024 && !RegExp(r'[\\:\x00-\x1f\x7f]').hasMatch(path) &&
      path.split('/').every((part) => part.isNotEmpty && part != '.' && part != '..');
}

BrowserWhatsAppFiles readBrowserWhatsAppZip(Uint8List bytes, int expandedBudget) {
  if (bytes.length > maxWhatsAppZipBytes) throw const FormatException('ZIP too large.');
  final directory = ZipDirectory()..read(InputMemoryStream(bytes), verify: true);
  final headers = directory.fileHeaders;
  if (headers.isEmpty || headers.length > maxWhatsAppFiles) {
    throw const FormatException('Invalid ZIP entry count.');
  }
  final names = <String>{};
  var expanded = 0;
  for (final header in headers) {
    final file = header.file!;
    final size = file.uncompressedSize;
    final compressed = file.compressedSize;
    final mode = (header.externalFileAttributes >> 16) & 0xf000;
    if (!_safeZipPath(file.filename) || header.filename != file.filename ||
        !names.add(file.filename) || mode == 0xa000 || file.flags & 1 != 0 ||
        file.unsupportedMethod != null ||
        (file.compressionMethod != CompressionType.none &&
            file.compressionMethod != CompressionType.deflate) ||
        compressed < 0 || compressed > bytes.length || size < 0 ||
        size > max(1024, compressed * 200) ||
        (file.compressionMethod == CompressionType.none && size != compressed)) {
      throw const FormatException('Invalid ZIP entry.');
    }
    expanded += size;
    if (expanded > expandedBudget) throw const FormatException('ZIP expands beyond the import limit.');
  }

  final texts = <String, Uint8List>{};
  final media = <String, BrowserWhatsAppMedia>{};
  final skipped = <String>[];
  for (final header in headers) {
    final file = header.file!;
    final name = file.filename;
    if (name.endsWith('/')) continue;
    final text = isWhatsAppTextName(name);
    final mime = whatsAppAttachmentMime(name);
    final limit = text ? maxWhatsAppTextBytes : maxWhatsAppAttachmentBytes;
    if (file.uncompressedSize == 0 || file.uncompressedSize > limit || (!text && mime == null)) {
      skipped.add(name);
      continue;
    }
    file
      ..verify = true
      ..throwOnError = true;
    final contents = file.readBytes();
    if (contents.length != file.uncompressedSize) throw const FormatException('Truncated ZIP entry.');
    if (text) {
      texts[name] = contents;
    } else {
      media[name] = (bytes: contents, mimeType: mime!);
    }
  }
  return (texts: texts, media: media, skipped: skipped);
}

String browserMediaName(String path) => path.split('/').last;
