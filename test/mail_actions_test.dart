import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'support/mail.dart';
import 'support/memory_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'local folders persist and undo preserves later edits and attachments',
    () async {
      final store = MemoryStore();
      final c = testController(store);
      await c.initialize(
        seedJson: File('test/fixtures/seed.json').readAsStringSync(),
      );
      final letter = c.receivedLetters.first;
      final id = letter['id'] as String;
      final count = c.letters.length;
      letter['attachments'] = [
        {'blobId': 'letter-file'},
      ];
      await store.putBlob('letter-file', Uint8List.fromList([1, 2, 3]));
      await c.save();

      final before = await c.updateLetter(id, {'localFolder': 'archived'});
      expect(c.inboxLetters.any((l) => l['id'] == id), isFalse);
      expect(c.letters.length, count);
      var restored = testController(store);
      await restored.initialize(
        seedJson: File('test/fixtures/seed.json').readAsStringSync(),
      );
      expect(
        restored.letters.firstWhere((l) => l['id'] == id)['localFolder'],
        'archived',
      );
      expect(restored.inboxLetters.any((l) => l['id'] == id), isFalse);

      await c.updateLetter(id, {'starred': true, 'unread': false});
      await c.updateLetter(id, before);
      expect(c.inboxLetters.any((l) => l['id'] == id), isTrue);
      expect(letter['starred'], isTrue);
      expect(letter['unread'], isFalse);
      expect(await store.getBlob('letter-file'), orderedEquals([1, 2, 3]));

      await c.updateLetter(id, {'localFolder': 'removed'});
      restored = testController(store);
      await restored.initialize(
        seedJson: File('test/fixtures/seed.json').readAsStringSync(),
      );
      expect(
        restored.letters.firstWhere((l) => l['id'] == id)['localFolder'],
        'removed',
      );
      expect(restored.penpals.length, c.penpals.length);
      await restored.updateLetter(id, {'localFolder': null});
      expect(restored.inboxLetters.any((l) => l['id'] == id), isTrue);
    },
  );

  test(
    'failed actions and failed undo restore memory and stored fields',
    () async {
      final store = MemoryStore();
      final c = testController(store);
      await c.initialize(
        seedJson: File('test/fixtures/seed.json').readAsStringSync(),
      );
      final letter = c.receivedLetters.first;
      final id = letter['id'] as String;
      final unread = letter['unread'];
      store.failNext = true;
      await expectLater(
        c.updateLetter(id, {
          'unread': unread != true,
          'localFolder': 'archived',
        }),
        throwsStateError,
      );
      expect(letter['unread'], unread);
      expect(c.inboxLetters.any((l) => l['id'] == id), isTrue);
      await c.flush();
      var restored = testController(store);
      await restored.initialize(
        seedJson: File('test/fixtures/seed.json').readAsStringSync(),
      );
      expect(
        restored.letters.firstWhere((l) => l['id'] == id)['unread'],
        unread,
      );
      expect(restored.inboxLetters.any((l) => l['id'] == id), isTrue);

      final before = await c.updateLetter(id, {'localFolder': 'removed'});
      store.failNext = true;
      await expectLater(c.updateLetter(id, before), throwsStateError);
      expect(letter['localFolder'], 'removed');
      await c.save();
      restored = testController(store);
      await restored.initialize(
        seedJson: File('test/fixtures/seed.json').readAsStringSync(),
      );
      expect(restored.inboxLetters.any((l) => l['id'] == id), isFalse);
      await c.updateLetter(id, before);
      expect(c.inboxLetters.any((l) => l['id'] == id), isTrue);
      await expectLater(
        c.updateLetter('missing', {'starred': true}),
        throwsStateError,
      );
    },
  );
}
