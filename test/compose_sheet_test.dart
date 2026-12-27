import 'dart:io';

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/compose_sheet.dart';
import 'package:email_friend/ui/editors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/mail.dart';
import 'support/memory_store.dart';
import 'support/navigation.dart';

Finder get surface => find.byKey(const ValueKey('compose-sheet-surface'));
Finder get handle => find.byKey(const ValueKey('compose-sheet-handle'));
Finder get body => find.byKey(const ValueKey('compose-body'));

Future<MailController> boot(
  WidgetTester tester,
  MemoryStore store, {
  String tab = 'inbox',
  bool open = true,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final c = testController(store);
  await c.initialize(
    seedJson: File('test/fixtures/seed.json').readAsStringSync(),
  );
  c.state['page'] = tab;
  await tester.pumpWidget(MyApp(controller: c));
  await tester.pumpAndSettle();
  if (open) {
    await tester.tap(find.text('写信'));
    await tester.pumpAndSettle();
  }
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
  return c;
}

void main() {
  testWidgets('opening and closing retain the inbox scroll position', (
    tester,
  ) async {
    final c = await boot(tester, MemoryStore(), open: false);
    final template = c.letters.first;
    for (var i = 0; i < 12; i++) {
      c.letters.add({...template, 'id': 'scroll-$i', 'subject': '滚动测试信 $i'});
    }
    c.changed();
    await tester.pumpAndSettle();
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(220);
    await tester.pumpAndSettle();
    final letter = find.text('新买的那包咖啡豆还不错');
    final before = tester.getTopLeft(letter).dy;
    await tester.tap(find.text('写信'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(letter).dy, before);
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(letter).dy, before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bottom write opens over home and snaps between two heights', (
    tester,
  ) async {
    await boot(tester, MemoryStore());
    expect(find.byType(ComposeSheet), findsOneWidget);
    expect(tester.getTopLeft(surface).dy, closeTo(844 * .4, 1));
    expect(tester.getBottomLeft(surface).dy, 844);
    expect(find.text('今晚沿着河边多走了两站'), findsOneWidget);
    expect(navigationTab('信箱'), findsNothing);

    await tester.drag(handle, const Offset(0, -430));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(surface).dy, closeTo(0, 1));
    expect(
      tester.getRect(find.byKey(const ValueKey('compose-toolbar'))).bottom,
      closeTo(844, 1),
    );
    await tester.enterText(body, '展开、收起都保留这段文字。');
    await tester.pumpAndSettle();
    await tester.drag(handle, const Offset(0, 430));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(surface).dy, closeTo(844 * .4, 1));
    expect(tester.widget<TextField>(body).controller!.text, '展开、收起都保留这段文字。');
    expect(tester.takeException(), isNull);
  });

  testWidgets('swiping content expands before scrolling the editor', (
    tester,
  ) async {
    await boot(tester, MemoryStore());
    final top = tester.getTopLeft(surface).dy;
    await tester.dragFrom(Offset(18, top + 130), const Offset(0, -430));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(surface).dy, closeTo(0, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('outside tap saves the draft and blocks the home underneath', (
    tester,
  ) async {
    final store = MemoryStore();
    final c = await boot(tester, store);
    await tester.enterText(body, '点遮罩后保存到草稿。');
    await tester.pumpAndSettle();
    await tester.tap(find.text('半屏'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(190, 100));
    await tester.pumpAndSettle();
    expect(find.byType(ComposePage), findsNothing);
    expect(navigationTab('信箱'), findsOneWidget);
    expect(find.bySemanticsLabel('星标收藏'), findsNothing);
    final draft = c.drafts.singleWhere((d) => d['body'] == '点遮罩后保存到草稿。');
    expect(store.rows['drafts']![draft['id']]!['body'], draft['body']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed close retains text until saving succeeds', (
    tester,
  ) async {
    final store = MemoryStore();
    final c = await boot(tester, store);
    await tester.enterText(body, '保存失败也不能丢失。');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    store.failNext = true;
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ComposeSheet), findsOneWidget);
    expect(tester.widget<TextField>(body).controller!.text, '保存失败也不能丢失。');
    expect(find.text('草稿保存失败，内容仍保留，请重试'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ComposePage), findsNothing);
    expect(c.drafts.any((d) => d['body'] == '保存失败也不能丢失。'), true);
    expect(tester.takeException(), isNull);
  });

  testWidgets('input expands the sheet and accommodates the keyboard', (
    tester,
  ) async {
    await boot(tester, MemoryStore());
    await tester.enterText(body, '键盘出现前后的内容。');
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(surface).dy, closeTo(0, 1));
    tester.view.viewInsets = FakeViewPadding(
      bottom: 300 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(surface).dy, closeTo(0, 1));
    expect(tester.getBottomLeft(surface).dy, closeTo(544, 1));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(body).controller!.text, '键盘出现前后的内容。');
    expect(tester.takeException(), isNull);
  });

  testWidgets('sheet returns to its original tab and reply stays fullscreen', (
    tester,
  ) async {
    await boot(tester, MemoryStore(), tab: 'penpals');
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();
    expect(navigationTab('笔友'), findsOneWidget);
    expect(find.text('仅接收下列白名单来信'), findsOneWidget);
    await tester.tap(navigationTab('信箱'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('陈默'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('回信'));
    await tester.pumpAndSettle();
    expect(find.byType(ComposePage), findsOneWidget);
    expect(find.byType(ComposeSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
