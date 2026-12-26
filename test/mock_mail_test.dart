import 'dart:convert';
import 'dart:io';

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_store.dart';
import 'support/navigation.dart';

String get _seed => File('assets/seed.json').readAsStringSync();
String get _mock => File('assets/mock_mail.json').readAsStringSync();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('mock mail covers both directions, aliases and display states', () {
    final data = jsonDecode(_mock) as Map;
    final pals = (data['penpals'] as List).cast<Map>();
    final letters = (data['letters'] as List).cast<Map>();
    final ids = <String>{};
    for (final collection in ['penpals', 'letters', 'drafts']) {
      for (final row in data[collection] as List) {
        expect(ids.add(row['id'] as String), true);
      }
    }
    expect(letters.length, 36);
    expect(letters.where((l) => l['direction'] == 'sent').length, 18);
    expect(letters.where((l) => l['direction'] == 'received').length, 18);
    for (final pal in pals) {
      final addresses = (pal['emails'] as List).toSet();
      expect(
        letters
            .where(
              (l) =>
                  l['direction'] == 'sent' && addresses.contains(l['toEmail']),
            )
            .length,
        greaterThanOrEqualTo(2),
      );
      expect(
        letters
            .where(
              (l) =>
                  l['direction'] == 'received' &&
                  addresses.contains(l['fromEmail']),
            )
            .length,
        greaterThanOrEqualTo(2),
      );
    }
    for (final letter in letters) {
      expect(DateTime.tryParse(letter['fullTime'] as String), isNotNull);
      expect(validEmail(letter['fromEmail'] as String), true);
      expect(validEmail(letter['toEmail'] as String), true);
      for (final attachment in letter['attachments'] as List) {
        expect(attachment['blobId'], isNull);
      }
    }
    expect(letters.any((l) => l['subject'] == ''), true);
    expect(letters.any((l) => (l['body'] as String).length > 300), true);
    expect(letters.any((l) => l['unread'] == true), true);
    expect(letters.any((l) => l['starred'] == true), true);
    expect(letters.any((l) => (l['attachments'] as List).length > 1), true);
  });

  test(
    'import preserves existing content, uses the account and is idempotent',
    () async {
      final store = MemoryStore();
      final c = MailController(store);
      await c.initialize(seedJson: _seed);
      c.account['email'] = 'my-address@example.com';
      c.state['theme'] = 'mint';
      c.penpals.first['name'] = '保留我的备注';
      c.letters.first['body'] = '保留已有正文';
      final originalDrafts = jsonEncode(c.drafts);
      final counts = await c.importDemoData(json: _mock);
      expect(counts, (penpals: 3, letters: 36, drafts: 4));
      expect(c.penpals.first['name'], '保留我的备注');
      expect(c.letters.singleWhere((l) => l['id'] == 'l1')['body'], '保留已有正文');
      expect(jsonEncode(c.drafts.take(2).toList()), originalDrafts);
      expect(c.state['theme'], 'mint');
      expect(
        c.sentLetters.every((l) => l['fromEmail'] == c.account['email']),
        true,
      );
      expect(
        c.receivedLetters
            .where((l) => l['mock'] == true)
            .every((l) => l['toEmail'] == c.account['email']),
        true,
      );
      final writes = store.writes;
      expect(await c.importDemoData(json: _mock), (
        penpals: 0,
        letters: 0,
        drafts: 0,
      ));
      expect(store.writes, writes);
      final restored = MailController(store);
      await restored.initialize(seedJson: _seed);
      expect(restored.letters.length, 41);
      expect(restored.sentLetters.length, 18);
      expect(restored.drafts.length, 6);
      expect(restored.penpals.length, 8);
      expect(restored.account['email'], 'my-address@example.com');
    },
  );

  test(
    'failed demo import restores all lists and remains safe to retry',
    () async {
      final store = MemoryStore();
      final c = MailController(store);
      await c.initialize(seedJson: _seed);
      final before = {
        for (final name in ['penpals', 'letters', 'drafts'])
          name: jsonEncode(c.state[name]),
      };
      store.failNext = true;
      await expectLater(c.importDemoData(json: _mock), throwsStateError);
      for (final name in before.keys) {
        expect(jsonEncode(c.state[name]), before[name]);
      }
      expect((await store.readAll())['letters']!.length, 5);
      expect(await c.importDemoData(json: _mock), (
        penpals: 3,
        letters: 36,
        drafts: 4,
      ));
      expect(c.letters.length, 41);
    },
  );

  testWidgets('settings imports mocks and both history tabs display them', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final c = MailController(MemoryStore());
    await c.initialize(seedJson: _seed);
    await tester.pumpWidget(MyApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(navigationTab('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('邮箱账号与同步设置'));
    await tester.pumpAndSettle();
    final importButton = find.text('补充演示数据');
    await tester.scrollUntilVisible(
      importButton,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(importButton);
    await tester.pumpAndSettle();
    expect(c.letters.length, 41);
    expect(find.text('已补充 36 封信、3 位笔友、4 份草稿'), findsOneWidget);
    await tester.tap(importButton);
    await tester.pumpAndSettle();
    expect(c.letters.length, 41);
    expect(find.text('演示数据已齐全，无需重复添加'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();
    await tester.tap(navigationTab('笔友'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('陈默'));
    await tester.pumpAndSettle();
    expect(find.text('共 5 封 · 3 封未读 · 最近来信在前'), findsOneWidget);
    await tester.tap(find.text('已发送'));
    await tester.pumpAndSettle();
    expect(find.text('共 4 封 · 最近寄出在前'), findsOneWidget);
    expect(find.text('还没有已发送的信'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
