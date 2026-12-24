import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as native;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'storage.dart';

Future<LocalStore> openStore() async {
  final DatabaseFactory factory;
  if (Platform.isWindows || Platform.isLinux) {
    sqfliteFfiInit();
    factory = databaseFactoryFfi;
  } else {
    factory = native.databaseFactory;
  }
  final directory = await getApplicationSupportDirectory();
  await directory.create(recursive: true);
  return SqliteStore.open(factory, p.join(directory.path, 'laixin.sqlite'));
}

class SqliteStore implements LocalStore {
  SqliteStore._(this.db);
  final Database db;

  static Future<SqliteStore> open(DatabaseFactory factory, String path) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          for (final table in collections) {
            await db.execute(
              'CREATE TABLE $table (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
            );
          }
          await db.execute(
            'CREATE TABLE blobs (id TEXT PRIMARY KEY, bytes BLOB NOT NULL)',
          );
        },
      ),
    );
    return SqliteStore._(db);
  }

  @override
  String get engine => 'SQLite';

  @override
  Future<Map<String, List<Json>>> readAll() async {
    final result = <String, List<Json>>{};
    for (final table in collections) {
      result[table] = (await db.query(table, orderBy: 'rowid'))
          .map((row) => Json.from(jsonDecode(row['data'] as String) as Map))
          .toList();
    }
    return result;
  }

  @override
  Future<void> commit(
    Map<String, List<Json>> upserts,
    Map<String, List<String>> deletes,
  ) async {
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final table in collections) {
        for (final row in upserts[table] ?? <Json>[]) {
          batch.insert(table, {
            'id': row['id'],
            'data': jsonEncode(row),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        for (final id in deletes[table] ?? <String>[]) {
          batch.delete(table, where: 'id = ?', whereArgs: [id]);
        }
      }
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<void> putBlob(String id, Uint8List bytes) => db
      .insert('blobs', {
        'id': id,
        'bytes': bytes,
      }, conflictAlgorithm: ConflictAlgorithm.replace)
      .then((_) {});

  @override
  Future<Uint8List?> getBlob(String id) async {
    final rows = await db.query('blobs', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : rows.first['bytes'] as Uint8List;
  }

  @override
  Future<void> deleteBlobs(Iterable<String> ids) async {
    final batch = db.batch();
    for (final id in ids) {
      batch.delete('blobs', where: 'id = ?', whereArgs: [id]);
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<int> blobSize() async =>
      (await db.rawQuery(
            'SELECT COALESCE(SUM(length(bytes)), 0) AS n FROM blobs',
          )).first['n']
          as int;

  @override
  Future<void> close() => db.close();
}
