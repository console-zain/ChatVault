import 'dart:js_interop';
import 'dart:typed_data';

@JS('crypto.subtle')
external _SubtleCrypto get _subtle;

extension type _SubtleCrypto(JSObject _) implements JSObject {
  external JSPromise<JSObject> importKey(
    String format, JSUint8Array bytes, String algorithm, bool extractable,
    JSArray<JSString> uses,
  );

  external JSPromise<JSArrayBuffer> deriveBits(
    _PasswordParameters algorithm, JSObject key, int length,
  );
}

extension type _PasswordParameters._(JSObject _) implements JSObject {
  external factory _PasswordParameters({
    String name, JSUint8Array salt, int iterations, String hash,
  });
}

Future<Uint8List> deriveChatPassword(Uint8List password, Uint8List salt) async {
  final key = await _subtle.importKey(
    'raw', password.toJS, 'PBKDF2', false, ['deriveBits'.toJS].toJS,
  ).toDart;
  final bits = await _subtle.deriveBits(_PasswordParameters(
    name: 'PBKDF2', salt: salt.toJS, iterations: 600000, hash: 'SHA-256',
  ), key, 256).toDart;
  return bits.toDart.asUint8List();
}
