import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart';

import '../import/browser_whatsapp_files.dart';
import '../import/whatsapp_folder_sources.dart';
import '../import/whatsapp_text_parser.dart';

Future<Uint8List?> pickBrowserBackup(int limit) async {
  final file = await _chooseFile('.txt,.zip');
  if (file == null) return null;
  if (file.size > limit) throw const FormatException('Backup exceeds the size limit.');
  return _read(file);
}

void downloadBrowserFile(Uint8List bytes, String name, String mimeType) {
  final blob = Blob([bytes.toJS].toJS, BlobPropertyBag(type: mimeType));
  final url = URL.createObjectURL(blob);
  final link = HTMLAnchorElement()..href = url..download = name;
  document.body!.appendChild(link);
  try {
    link.click();
  } finally {
    link.remove();
    Timer(const Duration(seconds: 10), () => URL.revokeObjectURL(url));
  }
}

const _maxPictureBytes = 8 * 1024 * 1024;

Future<Map<String, Object?>?> pickWhatsAppText({bool multiple = false}) async {
  final files = await _chooseFiles('', multiple: true);
  if (files.isEmpty) return null;
  if (files.length > maxWhatsAppFiles ||
      files.fold(0, (total, file) => total + file.size) > maxWhatsAppBatchBytes) {
    return {'error': 'too_many_files'};
  }

  final texts = <String, Uint8List>{};
  final media = <String, BrowserWhatsAppMedia>{};
  final entries = <Map<String, Object?>>[];
  final skipped = <String>[];
  final invalidArchives = <String>[];
  var expanded = 0;

  void add(BrowserWhatsAppFiles batch) {
    final byName = <String, List<BrowserWhatsAppMedia>>{};
    for (final entry in batch.media.entries) {
      (byName[browserMediaName(entry.key)] ??= []).add(entry.value);
    }
    final companions = {
      for (final entry in byName.entries)
        if (entry.value.length == 1) entry.key: entry.value.single,
    };
    skipped.addAll([
      ...batch.skipped,
      for (final entry in byName.entries)
        if (entry.value.length > 1) entry.key,
    ]);
    if (batch.texts.isEmpty) {
      skipped.addAll(batch.media.keys);
      return;
    }
    for (final entry in batch.texts.entries) {
      entries.add({
        'name': entry.key,
        'bytes': entry.value,
        'browserMedia': companions,
        'canKeepUnmatched': batch.texts.length == 1,
      });
    }
  }

  for (final file in files) {
    final name = file.name;
    final zip = name.toLowerCase().endsWith('.zip');
    final text = isWhatsAppTextName(name);
    final mime = whatsAppAttachmentMime(name);
    final limit = zip ? maxWhatsAppZipBytes : text ? maxWhatsAppTextBytes : maxWhatsAppAttachmentBytes;
    if (file.size <= 0 || file.size > limit || (!zip && !text && mime == null)) {
      if (zip) {
        invalidArchives.add(name);
      } else {
        skipped.add(name);
      }
      continue;
    }
    try {
      final bytes = await _read(file);
      final remaining = maxWhatsAppBatchBytes - expanded;
      if (zip) {
        final batch = readBrowserWhatsAppZip(bytes, remaining);
        expanded += batch.texts.values.fold(0, (total, bytes) => total + bytes.length) +
            batch.media.values.fold(0, (total, file) => total + file.bytes.length);
        add(batch);
      } else if (bytes.length > remaining || texts.containsKey(name)) {
        skipped.add(name);
      } else {
        expanded += bytes.length;
        if (text) {
          texts[name] = bytes;
        } else {
          // Keep duplicate names separate until attachment matching marks them ambiguous.
          media['${media.length}/$name'] = (bytes: bytes, mimeType: mime!);
        }
      }
    } catch (_) {
      if (zip) {
        invalidArchives.add(name);
      } else {
        skipped.add(name);
      }
    }
  }
  add((texts: texts, media: media, skipped: const []));
  if (entries.isEmpty && invalidArchives.isNotEmpty) {
    return {'error': 'invalid_archive'};
  }
  return {
    'texts': entries,
    'skippedNames': [...invalidArchives, ...skipped],
  };
}

Future<String> browserSourceDigest(Uint8List bytes) async {
  final digest = await window.crypto.subtle.digest('SHA-256'.toJS, bytes.toJS).toDart;
  return base64Encode((digest as JSArrayBuffer).toDart.asUint8List());
}

Future<WhatsAppFolder?> pickWhatsAppFolder(
  Future<WhatsAppDateOrder> Function() loadDateOrder,
) async {
  final files = await _chooseFiles('', directory: true);
  if (files.isEmpty) return null;
  final dateOrder = await loadDateOrder();
  final exports = <File>[];
  final companions = <String, List<File>>{};
  final skipped = <String>[], copies = <String>[];
  var remaining = maxWhatsAppBatchBytes;

  String path(File file) => file.webkitRelativePath;

  for (final file in files) {
    if (isWhatsAppTextName(file.name) || file.name.toLowerCase().endsWith('.zip')) {
      exports.add(file);
    } else if (whatsAppAttachmentMime(file.name) != null) {
      (companions[file.name] ??= []).add(file);
    } else {
      skipped.add(path(file));
    }
  }
  exports.sort((a, b) => path(a).compareTo(path(b)));
  final sources = <WhatsAppFolderSource>[];
  final zipEntries = <String, Map<String, BrowserWhatsAppMedia>>{};
  final zipContainers = <Map<String, BrowserWhatsAppMedia>, String>{};
  final digests = <String>{};

  Future<void> addSource(String name, Uint8List bytes) async {
    try {
      final parsed = parseWhatsAppText(utf8.decode(bytes), fallbackDateOrder: dateOrder);
      final digest = await browserSourceDigest(bytes);
      if (digests.add(digest)) {
        sources.add((name: name, digest: digest, events: parsed.events, media: const {}));
      } else {
        copies.add(name);
      }
    } on FormatException {
      skipped.add(name);
    }
  }

  for (final (index, file) in exports.indexed) {
    final zip = !isWhatsAppTextName(file.name);
    final limit = zip ? maxWhatsAppZipBytes : maxWhatsAppTextBytes;
    if (index >= maxWhatsAppFiles || file.size == 0 || file.size > limit ||
        file.size > remaining) {
      skipped.add(path(file));
      continue;
    }
    try {
      final bytes = await _read(file);
      if (zip) {
        final unpacked = readBrowserWhatsAppZip(bytes, remaining);
        remaining -= unpacked.media.values.fold(0, (sum, item) => sum + item.bytes.length);
        skipped.addAll(unpacked.skipped.map((entry) => '${path(file)}:$entry'));
        if (unpacked.texts.isEmpty) skipped.add(path(file));
        zipContainers[unpacked.media] = path(file);
        for (final entry in unpacked.texts.entries) {
          remaining -= entry.value.length;
          final name = '${path(file)}:${entry.key}';
          if (sources.length < maxWhatsAppFiles) {
            final before = sources.length;
            await addSource(name, entry.value);
            if (sources.length > before) zipEntries[name] = unpacked.media;
          } else {
            skipped.add(name);
          }
        }
      } else {
        remaining -= bytes.length;
        if (sources.length < maxWhatsAppFiles) {
          await addSource(path(file), bytes);
        } else {
          skipped.add(path(file));
        }
      }
    } catch (_) {
      skipped.add(path(file));
    }
  }

  return (
    sources: sources,
    skipped: skipped,
    copies: copies,
    loadMedia: (List<WhatsAppFolderSource> selected) async {
      final resolved = <WhatsAppFolderSource>[];
      final loaded = <String, BrowserWhatsAppMedia?>{};
      var mediaBudget = remaining;
      final unavailable = <String>[];
      final usedLoose = <String>{};
      final usedZip = <Map<String, BrowserWhatsAppMedia>, Set<String>>{};
      for (final source in selected) {
        final media = <String, BrowserWhatsAppMedia>{};
        final zipMedia = zipEntries[source.name];
        final directory = source.name.substring(0, source.name.lastIndexOf('/') + 1);
        final references = source.events.map((event) => event.attachment).nonNulls.toSet();
        for (final reference in references) {
          BrowserWhatsAppMedia? attachment;
          if (zipMedia != null) {
            final matches = zipMedia.entries.where((entry) => browserMediaName(entry.key) == reference);
            final match = matches.singleOrNull;
            if (match != null) {
              attachment = match.value;
              (usedZip[zipMedia] ??= {}).add(match.key);
            }
          } else {
            final matches = (companions[reference] ?? const <File>[])
                .where((file) => path(file).startsWith(directory));
            final adjacent = matches.where((file) => path(file) == '$directory$reference');
            final file = adjacent.singleOrNull ?? matches.singleOrNull;
            if (file != null) {
              final key = path(file);
              if (!loaded.containsKey(key)) {
                BrowserWhatsAppMedia? result;
                if (file.size > 0 && file.size <= maxWhatsAppAttachmentBytes && file.size <= mediaBudget) {
                  try {
                    result = (bytes: await _read(file), mimeType: whatsAppAttachmentMime(file.name)!);
                    mediaBudget -= file.size;
                  } catch (_) {
                    // An unavailable companion leaves its transcript importable.
                  }
                }
                loaded[key] = result;
              }
              attachment = loaded[key];
              if (attachment != null) usedLoose.add(key);
            }
          }
          if (attachment == null) {
            unavailable.add('${source.name} · $reference');
          } else {
            media[reference] = attachment;
          }
        }
        resolved.add((name: source.name, digest: source.digest, events: source.events, media: media));
      }
      final ignored = [
        for (final file in companions.values.expand((files) => files))
          if (!usedLoose.contains(path(file))) path(file),
        for (final container in zipContainers.entries)
          for (final name in container.key.keys)
            if (usedZip[container.key]?.contains(name) != true) '${container.value}:$name',
      ];
      return (sources: resolved, unavailable: unavailable, ignored: ignored);
    },
  );
}

Future<Uint8List?> pickBrowserPicture() async {
  final file = await _chooseFile('.png,.jpg,.jpeg,.webp');
  if (file == null) return null;
  if (file.size > _maxPictureBytes) {
    throw const FormatException('This image is larger than 8 MiB.');
  }
  final url = URL.createObjectURL(file);
  try {
    final bytes = await _read(file);
    if (!_isRasterImage(bytes)) {
      throw const FormatException('The file is not a PNG, JPEG, or WebP image.');
    }
    final image = HTMLImageElement()..src = url;
    await image.decode().toDart;
    final width = image.naturalWidth;
    final height = image.naturalHeight;
    if (width < 1 || height < 1 || width > 8192 || height > 8192 ||
        width * height > 32000000) {
      throw const FormatException('Resize the image to at most 8,192 pixels per side and 32 megapixels.');
    }
    final scale = min(1.0, 256 / max(width, height));
    final canvas = HTMLCanvasElement()
      ..width = max(1, (width * scale).round())
      ..height = max(1, (height * scale).round());
    final context = canvas.getContext('2d') as CanvasRenderingContext2D;
    context.drawImage(image, 0, 0, canvas.width, canvas.height);
    return base64Decode(canvas.toDataURL().split(',').last);
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException('Edge could not read this image. Try saving a new copy as JPEG or PNG.');
  } finally {
    URL.revokeObjectURL(url);
  }
}

bool _isRasterImage(Uint8List bytes) {
  if (bytes.length < 12) return false;
  final header = ByteData.sublistView(bytes);
  return (header.getUint32(0) == 0x89504e47 && header.getUint32(4) == 0x0d0a1a0a) ||
      (header.getUint16(0) == 0xffd8 && bytes[2] == 0xff) ||
      (header.getUint32(0) == 0x52494646 && header.getUint32(8) == 0x57454250);
}

Future<Uint8List> _read(File file) async =>
    (await file.arrayBuffer().toDart).toDart.asUint8List();

Future<File?> _chooseFile(String accept) async =>
    (await _chooseFiles(accept)).firstOrNull;

Future<List<File>> _chooseFiles(
  String accept, {
  bool multiple = false,
  bool directory = false,
}) async {
  final selected = Completer<List<File>>();
  final input = HTMLInputElement()
    ..type = 'file'
    ..multiple = multiple
    ..accept = accept
    ..style.display = 'none';
  if (directory) input.setAttribute('webkitdirectory', '');
  input.addEventListener(
    'change',
    ((Event _) {
      if (selected.isCompleted) return;
      final files = input.files!;
      selected.complete([for (var index = 0; index < files.length; index++) files.item(index)!]);
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((Event _) {
      if (!selected.isCompleted) selected.complete([]);
    }).toJS,
  );
  document.body!.appendChild(input);
  try {
    input.click();
    return await selected.future;
  } finally {
    input.remove();
  }
}
