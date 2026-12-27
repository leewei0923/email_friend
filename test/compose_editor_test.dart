import 'dart:io';
import 'dart:typed_data';

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/editors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/mail.dart';
import 'support/memory_store.dart';

Finder get body => find.byKey(const ValueKey('compose-body'));
Finder get footer => find.byKey(const ValueKey('compose-toolbar'));
Finder get counter => find.byKey(const ValueKey('compose-character-count'));

Future<MailController> boot(WidgetTester tester, MemoryStore store) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final c = testController(store);
  await c.initialize(
    seedJson: File('test/fixtures/seed.json').readAsStringSync(),
  );
  await tester.pumpWidget(MyApp(controller: c));
  await tester.pumpAndSettle();
  await tester.tap(find.text('写信'));
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
  return c;
}

void main() {
  testWidgets(
    'quick penpal selection and clearing persist the actual address',
    (tester) async {
      final store = MemoryStore();
      final c = await boot(tester, store);
      expect(find.byKey(const ValueKey('compose-penpal-p4')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('compose-penpal-p1')));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('给 陈默'), findsOneWidget);
      final draft = c.drafts.first;
      expect(draft['toEmail'], 'chenmo@gmail.com');
      expect(draft['toName'], '陈默');
      expect(
        store.rows['drafts']![draft['id']]!['toEmail'],
        'chenmo@gmail.com',
      );
      await tester.tap(find.bySemanticsLabel('移除收件人'));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('给 陈默'), findsNothing);
      expect(find.byKey(const ValueKey('compose-penpal-p1')), findsOneWidget);
      expect(c.drafts.first['toEmail'], '');
      expect(c.drafts.first['toName'], '');
      expect(store.rows['drafts']![draft['id']]!['toEmail'], '');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('counter counts visible characters and the footer stays pinned', (
    tester,
  ) async {
    final c = await boot(tester, MemoryStore());
    await tester.enterText(body, '你好 \n🙂 👩‍💻a');
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(counter).data, '5 字');
    final original = tester.getRect(footer);
    final text = List.filled(40, '这是可以连续书写的一段长信。').join('\n');
    await tester.enterText(body, text);
    await tester.pumpAndSettle();
    expect(tester.getRect(footer), original);
    expect(tester.getSize(body).height, greaterThan(844));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(c.drafts.any((d) => d['body'] == text), true);
    expect(find.textContaining('已存草稿'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('添加图片或附件'));
    await tester.pumpAndSettle();
    expect(find.text('从设备选择文件'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('attachment toolbar and save failures remain usable', (
    tester,
  ) async {
    final store = MemoryStore();
    final c = await boot(tester, store);
    await tester.tap(find.bySemanticsLabel('添加图片或附件'));
    await tester.pumpAndSettle();
    expect(find.text('河边晚霞.jpg'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await store.putBlob('actual-file', Uint8List.fromList([1, 2, 3]));
    final editor = tester.state<ComposePageState>(find.byType(ComposePage));
    editor.attachments.add({
      'name': 'note.bin',
      'size': '3 B',
      'blobId': 'actual-file',
    });
    await editor.persist();
    await tester.pumpAndSettle();
    expect((c.drafts.first['attachments'] as List).single['name'], 'note.bin');
    await tester.enterText(body, '保存失败后继续写。');
    store.failNext = true;
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('保存失败，请重试'), findsOneWidget);
    expect(tester.widget<TextField>(body).controller!.text, '保存失败后继续写。');
    await tester.enterText(body, '保存失败后继续写，并恢复保存。');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.textContaining('已存草稿'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editor fits narrow width, long names and large text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await boot(tester, MemoryStore());
    await tester.binding.setSurfaceSize(const Size(320, 700));
    c.penpals.first['name'] = '一位名字很长的笔友';
    c.changed();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('compose-penpal-p1')));
    await tester.pumpAndSettle();
    await tester.enterText(body, '在窄屏和大字号下写信。');
    await tester.pumpAndSettle();
    tester.view.viewInsets = FakeViewPadding(
      bottom: 280 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getRect(footer).bottom, lessThanOrEqualTo(420));
    expect(tester.takeException(), isNull);
  });
}
