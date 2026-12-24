import 'dart:typed_data';

import 'package:idb_shim/idb_browser.dart';

import 'storage.dart';

Future<LocalStore> openStore() async {
  final db = await idbFactoryBrowser
      .open(
        'laixin_v1',
        version: 1,
        onUpgradeNeeded: (event) {
          for (final name in [...collections, 'blobs']) {
            event.database.createObjectStore(name, keyPath: 'id');
          }
        },
      )
      .timeout(
        const Duration(seconds: 12),
        onTimeout: () {
          throw StateError('打开数据库超时，请关闭其他旧版本来信标签页后重试');
        },
      );
  db.onVersionChange.listen((_) => db.close());
  return WebStore(db);
}

class WebStore implements LocalStore {
  WebStore(this.db);
  final Database db;

  @override
  String get engine => 'IndexedDB';

  @override
  Future<Map<String, List<Json>>> readAll() async {
    final txn = db.transactionList(collections, idbModeReadOnly);
    final result = <String, List<Json>>{};
    for (final name in collections) {
      result[name] = (await txn.objectStore(name).getAll())
          .map((row) => Json.from(row as Map))
          .toList();
    }
    await txn.completed;
    return result;
  }

  @override
  Future<void> commit(
    Map<String, List<Json>> upserts,
    Map<String, List<String>> deletes,
  ) async {
    final txn = db.transactionList(collections, idbModeReadWrite);
    final operations = <Future<dynamic>>[];
    for (final name in collections) {
      final store = txn.objectStore(name);
      for (final row in upserts[name] ?? <Json>[]) {
        operations.add(store.put(row));
      }
      for (final id in deletes[name] ?? <String>[]) {
        operations.add(store.delete(id));
      }
    }
    await Future.wait(operations);
    await txn.completed;
  }

  @override
  Future<void> putBlob(String id, Uint8List bytes) async {
    final txn = db.transaction('blobs', idbModeReadWrite);
    await txn.objectStore('blobs').put({'id': id, 'bytes': bytes});
    await txn.completed;
  }

  @override
  Future<Uint8List?> getBlob(String id) async {
    final txn = db.transaction('blobs', idbModeReadOnly);
    final row = await txn.objectStore('blobs').getObject(id);
    await txn.completed;
    if (row == null) return null;
    final value = (row as Map)['bytes'];
    return value is Uint8List
        ? value
        : Uint8List.fromList((value as List).cast<int>());
  }

  @override
  Future<void> deleteBlobs(Iterable<String> ids) async {
    final txn = db.transaction('blobs', idbModeReadWrite);
    await Future.wait(ids.map((id) => txn.objectStore('blobs').delete(id)));
    await txn.completed;
  }

  @override
  Future<int> blobSize() async {
    final txn = db.transaction('blobs', idbModeReadOnly);
    var total = 0;
    // Cursor iteration avoids loading every attachment into memory at once.
    await for (final cursor
        in txn.objectStore('blobs').openCursor(autoAdvance: true)) {
      total += ((cursor.value as Map)['bytes'] as List).length;
    }
    await txn.completed;
    return total;
  }

  @override
  Future<void> close() async => db.close();
}
