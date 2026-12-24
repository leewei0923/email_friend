import 'dart:convert';
import 'dart:typed_data';
import 'package:email_friend/data/storage.dart';

class MemoryStore implements LocalStore {
  final rows = <String, Map<String, Json>>{
    for (final name in collections) name: {},
  };
  final blobs = <String, Uint8List>{};
  bool failNext = false;
  int writes = 0;
  @override
  String get engine => 'Memory (test)';
  Json clone(Json value) => Json.from(jsonDecode(jsonEncode(value)) as Map);
  @override
  Future<Map<String, List<Json>>> readAll() async => {
    for (final name in collections)
      name: rows[name]!.values.map(clone).toList(),
  };
  @override
  Future<void> commit(
    Map<String, List<Json>> upserts,
    Map<String, List<String>> deletes,
  ) async {
    if (failNext) {
      failNext = false;
      throw StateError('disk full');
    }
    for (final name in collections) {
      for (final row in upserts[name] ?? <Json>[]) {
        rows[name]![row['id'] as String] = clone(row);
        writes++;
      }
      for (final id in deletes[name] ?? <String>[]) {
        rows[name]!.remove(id);
      }
    }
  }

  @override
  Future<void> putBlob(String id, Uint8List bytes) async {
    blobs[id] = Uint8List.fromList(bytes);
  }

  @override
  Future<Uint8List?> getBlob(String id) async => blobs[id];
  @override
  Future<void> deleteBlobs(Iterable<String> ids) async {
    ids.forEach(blobs.remove);
  }

  @override
  Future<int> blobSize() async =>
      blobs.values.fold<int>(0, (sum, b) => sum + b.length);
  @override
  Future<void> close() async {}
}
