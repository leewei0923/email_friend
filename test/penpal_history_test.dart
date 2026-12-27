import 'dart:io';
import 'dart:typed_data';

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/mail.dart';
import 'support/memory_store.dart';
import 'support/navigation.dart';

Future<MailController> _boot(WidgetTester tester, MemoryStore store) async {
  await tester.binding.setSurfaceSize(const Size(320, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final c = testController(store);
  await c.initialize(
    seedJson: File('test/fixtures/seed.json').readAsStringSync(),
  );
  return c;
}

Future<void> _openHistory(WidgetTester tester) async {
  await tester.tap(navigationTab('笔友'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('陈默'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('history switches direction across every penpal address', (
    tester,
  ) async {
    final c = await _boot(tester, MemoryStore());
    c.letters.addAll([
      {
        ...c.letters.first,
        'id': 'sent-old',
        'direction': 'sent',
        'fromEmail': c.account['email'],
        'toEmail': ' CM_NOTES@QQ.COM ',
        'toName': '陈默',
        'subject': '较早寄出的信',
        'fullTime': '2026-12-20 10:00',
        'unread': false,
      },
      {
        ...c.letters.first,
        'id': 'sent-new',
        'direction': 'sent',
        'fromEmail': c.account['email'],
        'toEmail': 'chenmo@gmail.com',
        'toName': '陈默',
        'subject': '最近寄出的信',
        'fullTime': '2026-12-25 10:00',
        'unread': false,
      },
      {
        ...c.letters.first,
        'id': 'sent-other',
        'direction': 'sent',
        'fromEmail': c.account['email'],
        'toEmail': 'linzhi@outlook.com',
        'subject': '寄给其他笔友的信',
        'unread': false,
      },
    ]);
    await tester.pumpWidget(MyApp(controller: c));
    await tester.pumpAndSettle();
    expect(find.text('最近寄出的信'), findsNothing);
    await _openHistory(tester);
    expect(find.text('历史信'), findsOneWidget);
    expect(find.text('历史来信'), findsNothing);
    expect(find.text('今晚沿着河边多走了两站'), findsOneWidget);
    final heading = tester.getTopLeft(find.text('历史信'));
    final sent = tester.getTopLeft(find.text('已发送'));
    final received = tester.getTopLeft(find.text('已接收'));
    expect(sent.dx, greaterThan(heading.dx));
    expect(received.dx, greaterThan(sent.dx));
    expect((sent.dy - received.dy).abs(), lessThan(1));
    await tester.tap(find.text('已发送'));
    await tester.pumpAndSettle();
    expect(find.text('共 2 封 · 最近寄出在前'), findsOneWidget);
    expect(find.text('今晚沿着河边多走了两站'), findsNothing);
    expect(find.text('寄给其他笔友的信'), findsNothing);
    expect(
      tester.getTopLeft(find.text('最近寄出的信')).dy,
      lessThan(tester.getTopLeft(find.text('较早寄出的信')).dy),
    );
    await tester.tap(find.text('最近寄出的信'));
    await tester.pumpAndSettle();
    expect(find.text('寄给 陈默'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();
    expect(find.text('共 2 封 · 最近寄出在前'), findsOneWidget);
    await tester.tap(find.text('已接收'));
    await tester.pumpAndSettle();
    expect(find.text('今晚沿着河边多走了两站'), findsOneWidget);
    expect(find.text('最近寄出的信'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'sent history and attachments survive reopening the local store',
    (tester) async {
      final store = MemoryStore();
      final c = await _boot(tester, store);
      c.drafts.first.addAll({
        'toEmail': 'cm_notes@qq.com',
        'toName': '陈默',
        'subject': '新的寄信记录',
        'body': '<你好> & 一封寄出的信',
        'attachments': [
          {
            'name': 'note.txt',
            'size': '3 B',
            'mb': .000003,
            'blobId': 'sent-file',
          },
        ],
      });
      await store.putBlob('sent-file', Uint8List.fromList([1, 2, 3]));
      await c.save();
      await tester.pumpWidget(MyApp(controller: c));
      await tester.pumpAndSettle();
      await tester.tap(navigationTab('我的'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('草稿箱'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('继续编辑').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('发送'));
      await tester.pumpAndSettle();
      expect(c.sentLetters.single['subject'], '新的寄信记录');
      expect(c.sentLetters.single['rawHtml'], contains('&lt;你好&gt; &amp;'));
      expect(find.text('新的寄信记录'), findsNothing);
      expect(await store.getBlob('sent-file'), orderedEquals([1, 2, 3]));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpWidget(const SizedBox());
      final restored = testController(store);
      await restored.initialize(
        seedJson: File('test/fixtures/seed.json').readAsStringSync(),
      );
      expect(restored.sentLetters.single['body'], '<你好> & 一封寄出的信');
      expect(restored.receivedLetters.length, 5);
      await tester.pumpWidget(MyApp(controller: restored));
      await tester.pumpAndSettle();
      await _openHistory(tester);
      await tester.tap(find.text('已发送'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('新的寄信记录'));
      await tester.pumpAndSettle();
      expect(find.text('<你好> & 一封寄出的信'), findsOneWidget);
      expect(find.text('note.txt'), findsOneWidget);
      await tester.tap(find.text('再写一封'));
      await tester.pumpAndSettle();
      final email = tester.widget<EmailAddressField>(
        find.byType(EmailAddressField),
      );
      expect(email.controller.text, 'cm_notes@qq.com');
      expect(tester.takeException(), isNull);
    },
  );
}
