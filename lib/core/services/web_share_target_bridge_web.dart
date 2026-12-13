// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;
import 'dart:js_util' as js_util;
import 'dart:typed_data';

/// Lê e consome o comprovante salvo pelo Service Worker Web (`/share-target`)
/// a partir de `window.__fcConsumeWebSharedReceipt()`.
Future<Map<Object?, Object?>?> consumeWebSharedReceipt() async {
  try {
    if (!js_util.hasProperty(html.window, '__fcConsumeWebSharedReceipt')) {
      return null;
    }
    final promise = js_util.callMethod<Object?>(
      html.window,
      '__fcConsumeWebSharedReceipt',
      const <Object?>[],
    );
    if (promise == null) return null;

    final rawResult = await js_util.promiseToFuture<Object?>(promise);
    if (rawResult == null) return null;

    final dartified = js_util.dartify(rawResult);
    if (dartified is! Map) return null;

    final error = dartified['error']?.toString();
    if (error != null && error.trim().isNotEmpty) {
      return <Object?, Object?>{'error': error};
    }

    final rawBytes = dartified['bytes'];
    Uint8List? bytes;
    if (rawBytes is Uint8List) {
      bytes = rawBytes;
    } else if (rawBytes is ByteBuffer) {
      bytes = rawBytes.asUint8List();
    } else if (rawBytes is List) {
      bytes = Uint8List.fromList(
        rawBytes.map((e) => (e as num).toInt()).toList(growable: false),
      );
    }

    return <Object?, Object?>{
      'bytes': bytes,
      'mimeType': dartified['mimeType']?.toString(),
      'fileName': dartified['fileName']?.toString(),
    };
  } catch (_) {
    return const <Object?, Object?>{
      'error': 'Não foi possível recuperar o comprovante compartilhado no navegador.',
    };
  }
}
