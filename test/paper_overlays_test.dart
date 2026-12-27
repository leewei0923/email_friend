import 'dart:io';

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/mail_list.dart';
import 'package:email_friend/ui/paper_overlays.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/mail.dart';
import 'support/memory_store.dart';
import 'support/navigation.dart';

Finder quickAction(String label) => find.descendant(
  of: find.byType(MailQuickMenu),
  matching: find.bySemanticsLabel(label),
);

Future<MailController> boot(
  WidgetTester tester, {
  Size size = const Size(390, 844),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final c = testController(MemoryStore());
  await c.initialize(
    seedJson: File('test/fixtures/seed.json').readAsStringSync(),
  );
  await tester.pumpWidget(MyApp(controller: c));
  await tester.pumpAndSettle();
  return c;
}

Future<void> menuFor(WidgetTester tester, String sender) async {
  final row = find.widgetWithText(MailListRow, sender).first;
  await tester.ensureVisible(row);
  await tester.longPress(row);
  await tester.pump(const Duration(milliseconds: 550));
  expect(find.byType(MailQuickMenu), findsOneWidget);
}

void main() {
  testWidgets('unread actions visibly update the row and survive reopening', (
    tester,
  ) async {
    final c = await boot(tester);
    final letter = c.receivedLetters.first;
    final row = find.widgetWithText(MailListRow, '陈默');
    final unread = find.descendant(of: row, matching: find.text('未读'));
    expect(unread, findsOneWidget);

    await menuFor(tester, '陈默');
    await tester.tap(quickAction('已读'));
    await tester.pumpAndSettle();
    expect(unread, findsNothing);
    expect(find.text('已标为已读'), findsOneWidget);

    await menuFor(tester, '陈默');
    await tester.tap(quickAction('未读'));
    await tester.pumpAndSettle();
    expect(letter['unread'], isTrue);
    expect(unread, findsOneWidget);
    expect(find.text('已标为未读'), findsOneWidget);

    final restored = testController(c.store);
    await restored.initialize(
      seedJson: File('test/fixtures/seed.json').readAsStringSync(),
    );
    await tester.pumpWidget(MyApp(controller: restored, key: UniqueKey()));
    await tester.pumpAndSettle();
    expect(unread, findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();
    expect(unread, findsNothing);
    await restored.flush();
    final reopened = testController(c.store);
    await reopened.initialize(
      seedJson: File('test/fixtures/seed.json').readAsStringSync(),
    );
    expect(
      reopened.letters.firstWhere((l) => l['id'] == letter['id'])['unread'],
      isFalse,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('failed unread action keeps the read state and can retry', (
    tester,
  ) async {
    final c = await boot(tester);
    final letter = c.receivedLetters.first;
    await c.updateLetter(letter['id'] as String, {'unread': false});
    await tester.pumpAndSettle();
    final row = find.widgetWithText(MailListRow, '陈默');
    final unread = find.descendant(of: row, matching: find.text('未读'));
    await menuFor(tester, '陈默');
    (c.store as MemoryStore).failNext = true;
    await tester.tap(quickAction('未读'));
    await tester.pumpAndSettle();
    expect(letter['unread'], isFalse);
    expect(unread, findsNothing);
    expect(find.text('已标为未读'), findsNothing);
    expect(find.text('操作保存失败，信件保持原样，请重试'), findsOneWidget);
    final restored = testController(c.store);
    await restored.initialize(
      seedJson: File('test/fixtures/seed.json').readAsStringSync(),
    );
    expect(
      restored.letters.firstWhere((l) => l['id'] == letter['id'])['unread'],
      isFalse,
    );

    await menuFor(tester, '陈默');
    await tester.tap(quickAction('未读'));
    await tester.pumpAndSettle();
    expect(unread, findsOneWidget);
    expect(find.text('已标为未读'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'long press keeps tap-to-read and exposes stateful mail actions',
    (tester) async {
      final c = await boot(tester);
      final letter = c.receivedLetters.first;
      await menuFor(tester, '陈默');
      expect(letter['unread'], isTrue);
      await tester.tap(quickAction('已读'));
      await tester.pumpAndSettle();
      expect(letter['unread'], isFalse);
      await menuFor(tester, '陈默');
      expect(quickAction('未读'), findsOneWidget);
      await tester.tap(quickAction('星标'));
      await tester.pumpAndSettle();
      expect(letter['starred'], isTrue);
      await menuFor(tester, '陈默');
      expect(quickAction('取消星标'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(MailQuickMenu), findsNothing);
      await tester.tap(find.text('陈默'));
      await tester.pumpAndSettle();
      expect(find.text('查看邮件头'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('返回'));
      await tester.pumpAndSettle();
      await menuFor(tester, '陈默');
      await tester.tap(quickAction('回信'));
      await tester.pumpAndSettle();
      expect(find.text('chenmo'), findsOneWidget);
      expect(find.text('Re: 今晚沿着河边多走了两站'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('archive supports undo and recovery after the undo window', (
    tester,
  ) async {
    final c = await boot(tester);
    final letter = c.receivedLetters.first;
    await menuFor(tester, '陈默');
    await tester.tap(quickAction('归档'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(letter['localFolder'], 'archived');
    expect(find.text('陈默'), findsNothing);
    expect(find.byType(MailUndoNotice), findsOneWidget);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(letter['localFolder'], isNull);
    expect(find.text('陈默'), findsOneWidget);

    await menuFor(tester, '陈默');
    await tester.tap(quickAction('归档'));
    await tester.pumpAndSettle();
    expect(find.byType(MailUndoNotice), findsNothing);
    await tester.tap(navigationTab('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('归档与移出'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('陈默'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();
    expect(find.text('归档与移出'), findsOneWidget);
    await menuFor(tester, '陈默');
    await tester.tap(quickAction('放回信箱'));
    await tester.pumpAndSettle();
    expect(letter['localFolder'], isNull);
    expect(find.text('还没有归档的信件'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fold cancel, short drag and dismiss never remove mail', (
    tester,
  ) async {
    final c = await boot(tester);
    final letter = c.receivedLetters.first;
    await menuFor(tester, '陈默');
    await tester.tap(quickAction('移出'));
    await tester.pumpAndSettle();
    final card = find.byType(FoldConfirmationCard);
    expect(card, findsOneWidget);
    final rect = tester.getRect(card);
    expect(rect.left, 16);
    expect(rect.right, 374);
    expect(rect.bottom, 820);
    await tester.drag(
      find.byKey(const ValueKey('confirmation-fold-corner')),
      const Offset(-24, -24),
    );
    await tester.pumpAndSettle();
    expect(letter['localFolder'], isNull);
    expect(card, findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    await menuFor(tester, '陈默');
    await tester.tap(quickAction('移出'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 100));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    await menuFor(tester, '陈默');
    await tester.tap(quickAction('移出'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(card, findsNothing);
    expect(letter['localFolder'], isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'corner confirmation removes only the selected local letter and can undo',
    (tester) async {
      final c = await boot(tester);
      final letter = c.receivedLetters.first;
      final penpals = c.penpals.length;
      await menuFor(tester, '陈默');
      await tester.tap(quickAction('移出'));
      await tester.pumpAndSettle();
      final corner = find.byKey(const ValueKey('confirmation-fold-corner'));
      final gesture = await tester.startGesture(tester.getCenter(corner));
      await gesture.moveBy(const Offset(-20, -20));
      await gesture.moveBy(const Offset(-70, -70));
      await tester.pump();
      expect(find.text('松开折角即可确认'), findsOneWidget);
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 500));
      expect(letter['localFolder'], 'removed');
      expect(c.penpals.length, penpals);
      expect(c.letters.contains(letter), isTrue);
      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();
      expect(letter['localFolder'], isNull);
      expect(find.text('陈默'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed archive and failed undo remain recoverable in the UI', (
    tester,
  ) async {
    final c = await boot(tester);
    final store = c.store as MemoryStore;
    final letter = c.receivedLetters.first;
    await menuFor(tester, '陈默');
    store.failNext = true;
    await tester.tap(quickAction('归档'));
    await tester.pumpAndSettle();
    expect(letter['localFolder'], isNull);
    expect(find.text('陈默'), findsOneWidget);
    expect(find.text('操作保存失败，信件保持原样，请重试'), findsOneWidget);
    await menuFor(tester, '陈默');
    await tester.tap(quickAction('归档'));
    await tester.pump(const Duration(milliseconds: 100));
    store.failNext = true;
    await tester.tap(find.text('撤销'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(letter['localFolder'], 'archived');
    expect(find.text('撤销保存失败，请重试'), findsOneWidget);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(letter['localFolder'], isNull);
    expect(find.text('陈默'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'compact screen and large text keep both overlays usable with reduced motion',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: true);
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await boot(tester, size: const Size(320, 568));
      await menuFor(tester, '陈默');
      expect(
        MediaQuery.textScalerOf(
          tester.element(find.byType(MailQuickMenu)),
        ).scale(10),
        18,
      );
      final menu = tester.getRect(quickAction('归档'));
      expect(menu.top, greaterThanOrEqualTo(0));
      expect(menu.bottom, lessThanOrEqualTo(568));
      await tester.tap(quickAction('移出'));
      await tester.pumpAndSettle();
      final cancel = find.widgetWithText(FilledButton, '取消');
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(find.byType(FoldConfirmationCard), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
