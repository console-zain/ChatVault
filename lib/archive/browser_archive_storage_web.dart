import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/services.dart';
import 'package:web/web.dart';

import 'browser_archive.dart';

typedef BrowserArchiveData = Map<String, dynamic>;

Future<T> browserArchive<T>(T Function(BrowserArchiveData) action, {bool write = false}) async {
  try {
    return await _runTransaction(action, write);
  } on BrowserArchiveConflict catch (error) {
    throw PlatformException(code: 'browser_archive', message: error.message);
  } on PlatformException {
    rethrow;
  } catch (_) {
    throw _storageError(null);
  }
}

PlatformException _storageError(String? name) => PlatformException(
  code: 'browser_archive',
  message: switch (name) {
    'QuotaExceededError' => 'Edge ran out of storage for ChatVault. Free some device space and try again.',
    'SecurityError' || 'NotAllowedError' => 'Edge blocked access to ChatVault storage. Check the site data settings for this address.',
    _ => 'Edge could not update ChatVault’s local storage. Check that site data is allowed and try again.',
  },
);

Future<T> _runTransaction<T>(T Function(BrowserArchiveData) action, bool write) async {
  final opened = Completer<IDBDatabase>();
  final request = window.indexedDB.open('chatvault', 1);
  request.onupgradeneeded = ((Event _) {
    (request.result as IDBDatabase).createObjectStore('archive');
  }).toJS;
  request.onsuccess = ((Event _) {
    final db = request.result as IDBDatabase;
    if (opened.isCompleted) {
      db.close();
    } else {
      opened.complete(db);
    }
  }).toJS;
  request.onerror = ((Event _) {
    if (!opened.isCompleted) opened.completeError(_storageError(request.error?.name));
  }).toJS;
  request.onblocked = ((Event _) {
    if (!opened.isCompleted) {
      opened.completeError(PlatformException(
        code: 'browser_archive',
        message: 'Close other ChatVault tabs and try again.',
      ));
    }
  }).toJS;
  final db = await opened.future;
  try {
    final completed = Completer<T>();
    final transaction = db.transaction('archive'.toJS, write ? 'readwrite' : 'readonly');
    final store = transaction.objectStore('archive');
    final read = store.get('state'.toJS);
    late T result;
    read.onsuccess = ((Event _) {
      try {
        final saved = (read.result as JSString?)?.toDart;
        final data = saved == null ? <String, dynamic>{} : jsonDecode(saved) as BrowserArchiveData;
        result = action(data);
        // shortcut: one archive snapshot per transaction, split by conversation when large-library testing starts.
        if (write) store.put(jsonEncode(data).toJS, 'state'.toJS);
      } catch (error, stack) {
        completed.completeError(error, stack);
        transaction.abort();
      }
    }).toJS;
    transaction.oncomplete = ((Event _) => completed.complete(result)).toJS;
    transaction.onabort = ((Event _) {
      if (!completed.isCompleted) {
        completed.completeError(_storageError(transaction.error?.name));
      }
    }).toJS;
    return await completed.future;
  } finally {
    db.close();
  }
}
