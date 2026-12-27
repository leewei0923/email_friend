import 'dart:io';
import 'dart:typed_data';
import 'package:email_friend/data/storage.dart';
import 'package:email_friend/data/storage_sqlite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'support/mail.dart';
import 'support/memory_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'SQLite retains records and binary attachments after reopening',
    () async {
      sqfliteFfiInit();
      final directory = await Directory.systemTemp.createTemp('laixin_test_');
      final path = '${directory.path}/mail.sqlite';
      LocalStore store = await SqliteStore.open(
        databaseFactoryFfiNoIsolate,
        path,
      );
      try {
        await store.commit({
          'letters': [
            {
              'id': 'l1',
              'body': '长信\n${'正文' * 100000}',
              'direction': 'sent',
              'toEmail': 'penpal@example.com',
            },
          ],
        }, {});
        await store.putBlob('attachment', Uint8List.fromList([0, 1, 127, 255]));
        await store.close();
        store = await SqliteStore.open(databaseFactoryFfiNoIsolate, path);
        expect(
          (await store.readAll())['letters']!.single['body'],
          startsWith('长信\n正文'),
        );
        expect((await store.readAll())['letters']!.single['direction'], 'sent');
        expect((await store.getBlob('attachment'))!.toList(), [0, 1, 127, 255]);
        expect(await store.blobSize(), 4);
        await store.commit({}, {
          'letters': ['l1'],
        });
        await store.deleteBlobs(['attachment']);
        expect((await store.readAll())['letters'], isEmpty);
        expect(await store.getBlob('attachment'), isNull);
      } finally {
        await store.close();
        await directory.delete(recursive: true);
      }
    },
  );
  test(
    'controller saves diffs, retries failed writes and never reseeds empty lists',
    () async {
      final store = MemoryStore();
      final c = testController(store);
      await c.initialize(
        seedJson: File('test/fixtures/seed.json').readAsStringSync(),
      );
      final originalWrites = store.writes;
      await c.save();
      expect(store.writes, originalWrites);
      c.state['theme'] = 'mint';
      store.failNext = true;
      await expectLater(c.save(), throwsStateError);
      await c.flush();
      expect(c.storageError, isNotNull);
      await c.save();
      expect(c.storageError, isNull);
      c.state['penpals'] = <Json>[];
      c.state['letters'] = <Json>[];
      c.state['drafts'] = <Json>[];
      await c.save();
      final restored = testController(store);
      await restored.initialize(
        seedJson: File('test/fixtures/seed.json').readAsStringSync(),
      );
      expect(restored.state['theme'], 'mint');
      expect(restored.penpals, isEmpty);
      expect(restored.letters, isEmpty);
      expect(restored.drafts, isEmpty);
    },
  );
  test(
    'draft deletion rolls back on failure and cleans attachments after commit',
    () async {
      final store = MemoryStore();
      final c = testController(store);
      await c.initialize(
        seedJson: File('test/fixtures/seed.json').readAsStringSync(),
      );
      c.drafts.first['attachments'] = [
        {'blobId': 'saved_file'},
      ];
      await store.putBlob('saved_file', Uint8List.fromList([1, 2, 3]));
      await c.save();
      final id = c.drafts.first['id'] as String;
      store.failNext = true;
      await expectLater(c.deleteDraft(id), throwsStateError);
      expect(c.drafts.any((d) => d['id'] == id), true);
      expect(await store.getBlob('saved_file'), isNotNull);
      await c.deleteDraft(id);
      expect(c.drafts.any((d) => d['id'] == id), false);
      expect(await store.getBlob('saved_file'), isNull);
    },
  );
}
