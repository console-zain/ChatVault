import 'dart:js_interop';
import 'dart:ui' show loadFontFromList;

import 'package:web/web.dart';

Future<void> loadVaultEmojiFont(String family) async {
  try {
    final response = await window.fetch('NotoColorEmoji.ttf'.toJS).toDart;
    if (!response.ok) return;
    final bytes = await response.arrayBuffer().toDart;
    await loadFontFromList(bytes.toDart.asUint8List(), fontFamily: family);
  } catch (_) {
    // Keep the archive accessible if a deployed font asset is unavailable.
  }
}
