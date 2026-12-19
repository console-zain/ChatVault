import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../import/whatsapp_folder_sources.dart';
import '../import/whatsapp_text_parser.dart' show WhatsAppDateOrder;

Future<WhatsAppFolder?> pickWhatsAppFolder(
  Future<WhatsAppDateOrder> Function() loadDateOrder,
) => throw UnsupportedError('Folder import requires the browser.');

Future<Uint8List?> pickBrowserBackup(int limit) =>
    throw UnsupportedError('Browser backups require the web.');

void downloadBrowserFile(Uint8List bytes, String name, String mimeType) =>
    throw UnsupportedError('Browser downloads require the web.');

Future<String> browserSourceDigest(Uint8List bytes) =>
    throw UnsupportedError('Browser source digests require the web.');

const _picker = MethodChannel('chat_vault/import');

Future<Uint8List?> pickBrowserPicture() =>
    throw UnsupportedError('Browser file picker is available on the web only.');

Future<Map<String, Object?>?> pickWhatsAppText({bool multiple = false}) async {
  if (defaultTargetPlatform != TargetPlatform.android) {
    return {'error': 'platform'};
  }
  return _picker.invokeMapMethod<String, Object?>('pickText', multiple);
}
