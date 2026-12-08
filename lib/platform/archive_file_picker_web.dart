import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart';

const _maxTextBytes = 2 * 1024 * 1024;
const _maxPictureBytes = 8 * 1024 * 1024;

Future<Map<String, Object?>?> pickWhatsAppText({bool multiple = false}) async {
  try {
    final file = await _chooseFile('.txt,text/plain');
    if (file == null) return null;
    if (!file.name.toLowerCase().endsWith('.txt')) return {'error': 'unsupported'};
    if (file.size > _maxTextBytes) return {'error': 'too_large'};
    return {'name': file.name, 'bytes': await _read(file)};
  } catch (_) {
    return {'error': 'open_failed'};
  }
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

Future<File?> _chooseFile(String accept) async {
  final selected = Completer<File?>();
  final input = HTMLInputElement()
    ..type = 'file'
    ..accept = accept
    ..style.display = 'none';
  input.addEventListener(
    'change',
    ((Event _) {
      if (!selected.isCompleted) selected.complete(input.files?.item(0));
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((Event _) {
      if (!selected.isCompleted) selected.complete(null);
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
