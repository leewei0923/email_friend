import 'dart:typed_data';

import 'storage_stub.dart'
    if (dart.library.io) 'storage_sqlite.dart'
    if (dart.library.js_interop) 'storage_web.dart'
    as platform;

typedef Json = Map<String, dynamic>;

abstract class LocalStore {
  static Future<LocalStore> open() => platform.openStore();
  String get engine;
  Future<Map<String, List<Json>>> readAll();
  Future<void> commit(
    Map<String, List<Json>> upserts,
    Map<String, List<String>> deletes,
  );
  Future<void> putBlob(String id, Uint8List bytes);
  Future<Uint8List?> getBlob(String id);
  Future<void> deleteBlobs(Iterable<String> ids);
  Future<int> blobSize();
  Future<void> close();
}

const collections = ['settings', 'penpals', 'letters', 'drafts'];
