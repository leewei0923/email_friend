import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/data/storage.dart';
import 'package:email_friend/data/storage_sqlite.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/memory_store.dart';
import 'support/mail.dart';
import 'support/navigation.dart';

String get seed => File('test/fixtures/seed.json').readAsStringSync();

Future<MailController> legacyController(LocalStore store) async {
  final c = MailController(store);
  await c.initialize(seedJson: seed);
  final mock =
      jsonDecode(File('test/fixtures/mock_mail.json').readAsStringSync())
          as Map;
  for (final name in ['penpals', 'letters', 'drafts']) {
    final rows = c.state[name] as List;
    final ids = rows.map((row) => row['id']).toSet();
    rows.addAll((mock[name] as List).where((row) => ids.add(row['id'])));
  }
  await c.save();
  return c;
}

void expectEmpty(MailController c) {
  expect(c.penpals, isEmpty);
  expect(c.letters, isEmpty);
  expect(c.drafts, isEmpty);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'first launch has no account or sample records, including after reopen',
    () async {
      final store = MemoryStore();
      final c = MailController(store);
      await c.initialize();
      expectEmpty(c);
      expect(c.account['email'], isEmpty);
      expect(c.account['bound'], isFalse);
      expect(c.state['page'], 'bind');
      expect(c.sync['lastText'], '尚未同步');
      expect(c.sync['cacheMB'], 0);
      final restored = MailController(store);
      await restored.initialize();
      expectEmpty(restored);
      expect(restored.state['page'], 'bind');
    },
  );

  test(
    'upgrade removes old bundled and imported samples and sample account',
    () async {
      final store = MemoryStore();
      final old = await legacyController(store);
      expect(old.letters.length, 41);
      final c = MailController(store);
      await c.initialize();
      expectEmpty(c);
      expect(c.account['bound'], isFalse);
      expect(c.account['email'], isEmpty);
      expect(c.state['page'], 'bind');
      final restored = MailController(store);
      await restored.initialize();
      expectEmpty(restored);
      expect((await store.readAll())['letters'], isEmpty);
    },
  );

  test(
    'cleanup preserves personal records, edited samples, files and preferences',
    () async {
      final store = MemoryStore();
      final old = await legacyController(store);
      old.account['email'] = 'owner@example.com';
      old.state['theme'] = 'mint';
      old.sync['freq'] = '仅手动';
      old.penpals.add({
        'id': 'p1700000000000',
        'name': '我的笔友',
        'emails': ['friend@example.com'],
        'keyword': '',
        'paused': false,
      });
      old.penpals.firstWhere((p) => p['id'] == 'p5')['name'] = '我的备注';
      old.letters.add(
        {
          ...old.letters.first,
          'id': 'l1700000000000',
          'direction': 'sent',
          'fromEmail': 'owner@example.com',
          'toEmail': 'friend@example.com',
          'body': '自行撰写的信件',
          'attachments': <Json>[],
        }..remove('mock'),
      );
      old.drafts.add({
        ...old.drafts.first,
        'id': 'd1700000000000',
        'toEmail': 'friend@example.com',
        'body': '自行撰写的草稿',
        'attachments': [
          {'blobId': 'user-file'},
        ],
      });
      old.drafts.firstWhere((d) => d['id'] == 'd1')['body'] = '编辑过的样例草稿';
      old.drafts.firstWhere((d) => d['id'] == 'mock-draft-1')
        ..remove('mock')
        ..['body'] = '编辑并保存过的导入草稿'
        ..['savedAt'] = '09:30';
      old.letters.firstWhere((l) => l['id'] == 'l4')['attachments'] = [
        {'blobId': 'kept-file'},
      ];
      await store.putBlob('user-file', Uint8List.fromList([1, 2, 3]));
      await store.putBlob('kept-file', Uint8List.fromList([4, 5]));
      await old.save();

      final c = MailController(store);
      await c.initialize();
      expect(c.account['email'], 'owner@example.com');
      expect(c.account['bound'], isTrue);
      expect(c.state['page'], 'inbox');
      expect(c.state['theme'], 'mint');
      expect(c.sync['freq'], '仅手动');
      expect(c.letters.map((l) => l['id']), ['l4', 'l1700000000000']);
      expect(c.drafts.map((d) => d['id']), [
        'd1',
        'mock-draft-1',
        'd1700000000000',
      ]);
      expect(c.penpals.map((p) => p['id']), [
        'p2',
        'p4',
        'p5',
        'mock-pal-wenning',
        'p1700000000000',
      ]);
      expect(await store.getBlob('user-file'), orderedEquals([1, 2, 3]));
      expect(await store.getBlob('kept-file'), orderedEquals([4, 5]));
      final before = jsonEncode(await store.readAll());
      await MailController(store).initialize();
      expect(jsonEncode(await store.readAll()), before);
    },
  );

  test(
    'failed cleanup keeps stored data and memory intact and can retry',
    () async {
      final store = MemoryStore();
      await legacyController(store);
      final before = jsonEncode(await store.readAll());
      final c = MailController(store);
      store.failNext = true;
      await expectLater(c.initialize(), throwsStateError);
      expect(c.letters.length, 41);
      expect(c.drafts.length, 6);
      expect(c.account['email'], 'linyuan@qq.com');
      expect(jsonEncode(await store.readAll()), before);
      await c.flush();
      await c.initialize();
      expectEmpty(c);
      expect(c.storageError, isNull);
    },
  );

  test(
    'cleanup persists in SQLite without deleting personal attachments',
    () async {
      sqfliteFfiInit();
      final directory = await Directory.systemTemp.createTemp(
        'laixin_upgrade_',
      );
      final path = '${directory.path}/mail.sqlite';
      LocalStore store = await SqliteStore.open(
        databaseFactoryFfiNoIsolate,
        path,
      );
      try {
        final old = await legacyController(store);
        old.account['email'] = 'owner@example.com';
        old.drafts.add({
          ...old.drafts.first,
          'id': 'd1700000000000',
          'toEmail': 'friend@example.com',
          'body': '保留正文',
          'attachments': [
            {'blobId': 'personal'},
          ],
        });
        await store.putBlob('personal', Uint8List.fromList([9, 8, 7]));
        await old.save();
        await store.close();
        store = await SqliteStore.open(databaseFactoryFfiNoIsolate, path);
        await MailController(store).initialize();
        await store.close();
        store = await SqliteStore.open(databaseFactoryFfiNoIsolate, path);
        final restored = MailController(store);
        await restored.initialize();
        expect(restored.letters, isEmpty);
        expect(restored.penpals, isEmpty);
        expect(restored.drafts.single['body'], '保留正文');
        expect(await store.getBlob('personal'), orderedEquals([9, 8, 7]));
      } finally {
        await store.close();
        await directory.delete(recursive: true);
      }
    },
  );

  testWidgets(
    'fresh install binds an empty account and exposes no demo import',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = testController(MemoryStore());
      await c.initialize(seedJson: File('assets/seed.json').readAsStringSync());
      await tester.pumpWidget(MyApp(controller: c));
      await tester.pumpAndSettle();
      expect(find.text('绑定邮箱'), findsOneWidget);
      final email = find.descendant(
        of: find.byType(EmailAddressField),
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(email.first).controller!.text, isEmpty);
      await tester.enterText(email.first, 'owner');
      await tester.enterText(email.last, 'example.com');
      await tester.enterText(
        find.widgetWithText(TextField, '授权码 / 应用专用密码'),
        'fictional-test-authorization',
      );
      await tester.ensureVisible(find.text('连接并继续'));
      await tester.tap(find.text('连接并继续'));
      await tester.pumpAndSettle();
      expect(find.text('还没有添加笔友'), findsOneWidget);
      expectEmpty(c);
      await tester.tap(navigationTab('我的'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('邮箱账号与同步设置'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('正文与附件独立保存'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('补充演示数据'), findsNothing);
      expect(find.text('演示数据'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
