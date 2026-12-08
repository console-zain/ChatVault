import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _picker = MethodChannel('chat_vault/import');

Future<Uint8List?> pickBrowserPicture() =>
    throw UnsupportedError('Browser file picker is available on the web only.');

Future<Map<String, Object?>?> pickWhatsAppText({bool multiple = false}) async {
  if (defaultTargetPlatform != TargetPlatform.android) {
    return {'error': 'platform'};
  }
  return _picker.invokeMapMethod<String, Object?>('pickText', multiple);
}
