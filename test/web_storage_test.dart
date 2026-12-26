import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:email_friend/data/storage.dart';

void main() {
  test(
    'browser IndexedDB retains long text and binary attachments across reopen',
    () async {
      var store = await LocalStore.open();
      const id = 'qa_large_record';
      final body = '一封很长很长的信。' * 200000;
      final bytes = Uint8List.fromList(
        List.generate(1024 * 1024, (i) => i % 256),
      );
      try {
        expect(store.engine, 'IndexedDB');
        await store.commit({
          'letters': [
            {'id': id, 'body': body, 'direction': 'sent'},
          ],
        }, {});
        await store.putBlob(id, bytes);
        await store.close();
        store = await LocalStore.open();
        expect(
          (await store.readAll())['letters']!
              .where((r) => r['id'] == id)
              .single['body'],
          body,
        );
        expect(
          (await store.readAll())['letters']!
              .where((r) => r['id'] == id)
              .single['direction'],
          'sent',
        );
        final restored = await store.getBlob(id);
        expect(restored!.length, bytes.length);
        expect(restored[999999], bytes[999999]);
        await store.commit({}, {
          'letters': [id],
        });
        await store.deleteBlobs([id]);
        expect(await store.getBlob(id), isNull);
      } finally {
        await store.close();
      }
    },
    skip: !kIsWeb,
  );
}
