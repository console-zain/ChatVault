import 'package:flutter/services.dart';

Future<Uint8List> deriveChatPassword(Uint8List password, Uint8List salt) async =>
    (await const MethodChannel('chat_vault/archive').invokeMethod<Uint8List>(
      'deriveChatPassword', {'password': password, 'salt': salt},
    ))!;
