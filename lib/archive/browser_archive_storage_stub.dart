typedef BrowserArchiveData = Map<String, dynamic>;

Future<T> browserArchive<T>(T Function(BrowserArchiveData) action, {bool write = false}) =>
    throw UnsupportedError('Browser archive is available on the web only.');
