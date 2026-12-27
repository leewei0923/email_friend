import 'dart:io';

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/compose_history_preview.dart';
import 'package:email_friend/ui/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/mail.dart';
import 'support/memory_store.dart';

Finder get preview => find.byType(ComposeHistoryPreview);
Finder inPreview(Finder finder) =>
    find.descendant(of: preview, matching: finder);
Finder get bodyField => find.byKey(const ValueKey('compose-body'));
Finder get window => find.byKey(const ValueKey('compose-history-window'));

Future<MailController> compose(
  WidgetTester tester, {
  String recipient = 'chenmo@gmail.com',
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final c = testController(MemoryStore());
  await c.initialize(
    seedJson: File('test/fixtures/seed.json').readAsStringSync(),
  );
  final template = c.letters.first;
  c.state['letters'] = [
    {
      ...template,
      'id': 'received-main',
      'subject': '主要邮箱来信',
      'body': '这是一封历史来信的完整正文。',
      'preview': '来信摘要',
      'attachments': <Map<String, dynamic>>[],
      'fullTime': '2026-12-24 10:00',
      'unread': true,
    },
    {
      ...template,
      'id': 'received-alias',
      'fromEmail': ' CM_NOTES@QQ.COM ',
      'subject': '备用邮箱来信',
      'body': '备用邮箱的完整正文。',
      'preview': '备用来信摘要',
      'fullTime': '2026-12-25 10:00',
      'unread': true,
    },
    {
      ...template,
      'id': 'sent-alias',
      'direction': 'sent',
      'fromEmail': c.account['email'],
      'toEmail': 'cm_notes@qq.com',
      'subject': '最近寄出的信',
      'body': '之前寄出的完整正文。',
      'preview': '寄信摘要',
      'fullTime': '2026-12-26 10:00',
      'unread': false,
      'attachments': [
        {'name': '旧笔记.txt', 'size': '1 KB'},
      ],
    },
    {
      ...template,
      'id': 'other',
      'fromEmail': 'linzhi@outlook.com',
      'subject': '另一位笔友的来信',
      'body': '林栀的完整正文。',
      'fullTime': '2026-12-27 10:00',
    },
    {
      ...template,
      'id': 'unknown',
      'fromEmail': 'new@example.org',
      'subject': '未添加笔友的历史信',
      'body': '未添加笔友的完整正文。',
    },
  ];
  c.state['drafts'] = <Map<String, dynamic>>[];
  await c.save();
  await tester.pumpWidget(MyApp(controller: c));
  await tester.pumpAndSettle();
  await tester.tap(find.text('写信'));
  await tester.pumpAndSettle();
  if (recipient.isNotEmpty) {
    await tester.enterText(find.byType(TextField).first, recipient);
  }
  return c;
}

Future<void> openPreview(WidgetTester tester) async {
  await tester.tap(find.text('历史来往'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'preview combines every recipient alias and sorts both directions',
    (tester) async {
      await compose(tester, recipient: ' CM_NOTES@QQ.COM ');
      await openPreview(tester);
      expect(preview, findsOneWidget);
      expect(inPreview(find.text('陈默')), findsOneWidget);
      expect(find.text('合并 2 个邮箱的来往记录'), findsOneWidget);
      expect(find.text('共 3 封 · 最近来往在前'), findsOneWidget);
      expect(inPreview(find.text('另一位笔友的来信')), findsNothing);
      expect(inPreview(find.text('未添加笔友的历史信')), findsNothing);
      expect(
        tester.getTopLeft(inPreview(find.text('最近寄出的信'))).dy,
        lessThan(tester.getTopLeft(inPreview(find.text('备用邮箱来信'))).dy),
      );
      await tester.tap(inPreview(find.text('已接收')));
      await tester.pumpAndSettle();
      expect(find.text('共 2 封 · 最近来往在前'), findsOneWidget);
      expect(inPreview(find.text('最近寄出的信')), findsNothing);
      await tester.tap(inPreview(find.text('已发送')));
      await tester.pumpAndSettle();
      expect(find.text('共 1 封 · 最近来往在前'), findsOneWidget);
      await tester.tap(inPreview(find.text('最近寄出的信')));
      await tester.pumpAndSettle();
      expect(find.text('之前寄出的完整正文。'), findsOneWidget);
      expect(find.text('附件 · 旧笔记.txt (1 KB)'), findsOneWidget);
      await tester.tap(find.text('返回历史列表'));
      await tester.pumpAndSettle();
      expect(find.text('共 1 封 · 最近来往在前'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'preview preserves unread flags, editor text, focus and saved draft',
    (tester) async {
      final c = await compose(tester);
      await tester.enterText(bodyField, '正在写的新信，先保留这一段。');
      final field = tester.widget<TextField>(bodyField);
      field.controller!.selection = const TextSelection.collapsed(offset: 5);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.ensureVisible(find.text('历史来往'));
      await openPreview(tester);
      await tester.tap(inPreview(find.text('已接收')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(inPreview(find.text('备用邮箱来信')));
      await tester.tap(inPreview(find.text('备用邮箱来信')));
      await tester.pumpAndSettle();
      expect(find.text('备用邮箱的完整正文。'), findsOneWidget);
      expect(
        c.letters.firstWhere((l) => l['id'] == 'received-alias')['unread'],
        true,
      );
      expect(
        tester.widget<TextField>(bodyField).controller,
        same(field.controller),
      );
      expect(field.controller!.text, '正在写的新信，先保留这一段。');
      expect(field.controller!.selection.baseOffset, 5);
      await tester.drag(inPreview(find.text('历史来往')), const Offset(0, -1000));
      await tester.pumpAndSettle();
      // A point outside the floating window still reaches the editor beneath it.
      final fieldRect = tester.getRect(bodyField);
      await tester.tapAt(Offset(fieldRect.center.dx, fieldRect.bottom - 20));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.enterText(bodyField, '看完历史后，继续写新信。');
      await tester.pump(const Duration(milliseconds: 600));
      expect(preview, findsOneWidget);
      expect(c.drafts.single['body'], '看完历史后，继续写新信。');
      await tester.tap(find.byTooltip('关闭历史小窗'));
      await tester.pumpAndSettle();
      expect(preview, findsNothing);
      await c.flush();
      final restored = testController(c.store);
      await restored.initialize(
        seedJson: File('test/fixtures/seed.json').readAsStringSync(),
      );
      expect(restored.drafts.single['body'], '看完历史后，继续写新信。');
      expect(
        restored.letters.firstWhere(
          (l) => l['id'] == 'received-alias',
        )['unread'],
        true,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'recipient edits clear the previous letter and support unlisted addresses',
    (tester) async {
      await compose(tester);
      await openPreview(tester);
      await tester.tap(inPreview(find.text('最近寄出的信')));
      await tester.pumpAndSettle();
      expect(find.text('之前寄出的完整正文。'), findsOneWidget);
      // Text controller notifications must refresh even a programmatic selection.
      final recipient = tester
          .widget<EmailAddressField>(find.byType(EmailAddressField))
          .controller;
      recipient.text = 'linzhi@outlook.com';
      await tester.pumpAndSettle();
      expect(inPreview(find.text('林栀')), findsOneWidget);
      expect(inPreview(find.text('之前寄出的完整正文。')), findsNothing);
      expect(inPreview(find.text('另一位笔友的来信')), findsOneWidget);
      recipient.text = 'new@example.org';
      await tester.pumpAndSettle();
      expect(inPreview(find.text('未添加笔友的历史信')), findsOneWidget);
      recipient.text = 'nobody@example.org';
      await tester.pumpAndSettle();
      expect(find.text('还没有与对方的历史来往'), findsOneWidget);
      recipient.clear();
      await tester.pumpAndSettle();
      expect(find.text('填写收件人邮箱后，可查看历史来往。'), findsOneWidget);
      expect(inPreview(find.text('未添加笔友的历史信')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'failed autosave keeps the editor recoverable with preview open',
    (tester) async {
      final c = await compose(tester);
      await openPreview(tester);
      (c.store as MemoryStore).failNext = true;
      await tester.enterText(bodyField, '保存失败时也不能丢失。');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(preview, findsOneWidget);
      expect(find.text('保存失败，请重试'), findsOneWidget);
      expect(
        tester.widget<TextField>(bodyField).controller!.text,
        '保存失败时也不能丢失。',
      );
      await tester.tap(find.byTooltip('关闭历史小窗'));
      await tester.pumpAndSettle();
      await tester.enterText(bodyField, '恢复保存后继续写。');
      await tester.pump(const Duration(milliseconds: 600));
      await c.flush();
      expect((await c.store.readAll())['drafts']!.single['body'], '恢复保存后继续写。');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('sending closes the reference window and keeps the new letter', (
    tester,
  ) async {
    final c = await compose(tester);
    await tester.enterText(bodyField, '参考旧信后写下的新内容。');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.ensureVisible(find.text('历史来往'));
    await openPreview(tester);
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(preview, findsNothing);
    expect(
      c.sentLetters.where((l) => l['body'] == '参考旧信后写下的新内容。'),
      hasLength(1),
    );
    expect(c.drafts, isEmpty);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'empty recipient prompts for an address without opening a window',
    (tester) async {
      await compose(tester, recipient: '');
      await openPreview(tester);
      expect(preview, findsNothing);
      expect(find.text('请先填写收件人邮箱或选择笔友'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'window drags, collapses, and remains visible above the keyboard',
    (tester) async {
      await compose(tester);
      await openPreview(tester);
      final original = tester.getTopLeft(window);
      await tester.drag(inPreview(find.text('历史来往')), const Offset(-40, -220));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(window).dy, lessThan(original.dy));
      await tester.tap(find.byTooltip('收起历史小窗'));
      await tester.pumpAndSettle();
      expect(tester.getSize(window), const Size(44, 64));
      expect(find.text('历史'), findsOneWidget);
      await tester.tap(find.byTooltip('展开历史小窗'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = FakeViewPadding(
        bottom: 350 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(window).bottom,
        lessThanOrEqualTo(494),
        reason: 'Available editor bounds: ${tester.getRect(preview)}',
      );
      await tester.drag(inPreview(find.text('历史来往')), const Offset(1000, 1000));
      await tester.pumpAndSettle();
      expect(tester.getRect(window).right, lessThanOrEqualTo(390));
      expect(tester.getRect(window).bottom, lessThanOrEqualTo(494));
      await tester.tap(find.byTooltip('关闭历史小窗'));
      await tester.pumpAndSettle();
      expect(preview, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  for (final palette in palettes) {
    testWidgets(
      'history preview fits narrow width and large text in ${palette.id}',
      (tester) async {
        final c = await compose(tester);
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 480),
                textScaler: TextScaler.linear(2),
              ),
              child: PhoneSurface(
                palette: palette,
                child: SizedBox(
                  width: 320,
                  height: 480,
                  child: ComposeHistoryPreview(
                    controller: c,
                    recipient: 'chenmo@gmail.com',
                    onClose: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.binding.setSurfaceSize(const Size(320, 480));
        await tester.pumpAndSettle();
        expect(window, findsOneWidget);
        await tester.tap(find.byTooltip('收起历史小窗'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('展开历史小窗'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
