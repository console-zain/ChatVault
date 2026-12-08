import 'package:flutter/services.dart';

Future<void> openArchiveLink(Uri uri) =>
    const MethodChannel('chat_vault/import').invokeMethod<void>('openLink', uri.toString());
