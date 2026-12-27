import 'dart:io';
import 'dart:ui' as ui;

import 'package:email_friend/main.dart';
import 'package:email_friend/ui/apple_page_transition.dart';
import 'package:email_friend/ui/editors.dart';
import 'package:email_friend/ui/paper_plane_send_transition.dart';
import 'package:email_friend/data/controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/mail.dart';
import 'support/memory_store.dart';
import 'support/navigation.dart';

Finder get _flight => find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is PaperPlanePainter,
);
Finder get _body => find.byKey(const ValueKey('compose-body'));

Future<MailController> _compose(
  WidgetTester tester,
  MemoryStore store, {
  bool reducedMotion = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reducedMotion);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  final c = testController(store);
  await c.initialize(
    seedJson: File('test/fixtures/seed.json').readAsStringSync(),
  );
  await tester.pumpWidget(MyApp(controller: c));
  await tester.pumpAndSettle();
  await tester.tap(find.text('写信'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, 'chenmo@gmail.com');
  await tester.enterText(_body, '折成飞机，寄给远方的你。');
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pumpAndSettle();
  return c;
}

void main() {
  testWidgets(
    'committed send folds for 2400ms and finishes without a dismissal',
    (tester) async {
      final store = MemoryStore();
      final c = await _compose(tester, store);
      final draftId = c.drafts.first['id'];
      final sentCount = c.sentLetters.length;
      await tester.tap(find.text('发送'));
      await tester.pump();
      await tester.pump();
      expect(_flight, findsOneWidget);
      expect(c.drafts.any((d) => d['id'] == draftId), false);
      expect(store.rows['drafts']!.containsKey(draftId), false);
      expect(c.sentLetters.length, sentCount + 1);
      expect(find.byType(PaperPlaneSentNotice), findsNothing);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(ComposePage), findsOneWidget);
      expect(
        (tester.widget<CustomPaint>(_flight).painter! as PaperPlanePainter)
            .progress,
        closeTo(.25, .001),
      );
      // Back must not interrupt a committed send and restore a removed draft.
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(_flight, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1656));
      expect(find.text('信件已寄往 陈默'), findsOneWidget);
      expect(find.byType(ComposePage), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 144));
      // A final frame accounts for the ticker's microsecond rounding at 2.4s.
      await tester.pump(const Duration(milliseconds: 1));
      expect(_flight, findsNothing);
      expect(find.byType(ComposePage), findsNothing);
      expect(navigationTab('信箱'), findsOneWidget);
      expect(
        tester.widget<ApplePageSwitcher>(find.byType(ApplePageSwitcher)).motion,
        AppPageMotion.none,
      );
      expect(find.text('信件已寄往 陈默'), findsOneWidget);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(PaperPlaneSentNotice), findsNothing);
      // A second letter gets a fresh flight, without retaining the first notice.
      await tester.tap(find.text('写信'));
      await tester.pumpAndSettle();
      expect(_flight, findsNothing);
      await tester.enterText(find.byType(TextField).first, 'chenmo@gmail.com');
      await tester.enterText(_body, '第二封信');
      await tester.tap(find.text('发送'));
      await tester.pump();
      await tester.pump();
      expect(_flight, findsOneWidget);
      expect(find.byType(PaperPlaneSentNotice), findsNothing);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('failed commit keeps the draft and never starts a flight', (
    tester,
  ) async {
    final store = MemoryStore();
    final c = await _compose(tester, store);
    final draftId = c.drafts.first['id'];
    final sentCount = c.sentLetters.length;
    store.failNext = true;
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(_flight, findsNothing);
    expect(find.byType(PaperPlaneSentNotice), findsNothing);
    expect(find.byType(ComposePage), findsOneWidget);
    expect(c.drafts.any((d) => d['id'] == draftId), true);
    expect(store.rows['drafts']!.containsKey(draftId), true);
    expect(c.sentLetters.length, sentCount);
    expect(tester.widget<TextField>(_body).controller!.text, '折成飞机，寄给远方的你。');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(find.byType(ComposePage), findsNothing);
    expect(c.drafts.any((d) => d['id'] == draftId), false);
    expect(c.sentLetters.length, sentCount + 1);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion completes the send and retains its notice', (
    tester,
  ) async {
    await _compose(tester, MemoryStore(), reducedMotion: true);
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(_flight, findsNothing);
    expect(find.byType(ComposePage), findsNothing);
    expect(find.text('信件已寄往 陈默'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('flight returns to the originating penpal detail', (
    tester,
  ) async {
    await _compose(tester, MemoryStore());
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();
    await tester.tap(navigationTab('笔友'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('陈默'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('写一封信'));
    await tester.pumpAndSettle();
    await tester.enterText(_body, '从笔友详情寄出的信');
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(find.text('笔友详情'), findsOneWidget);
    expect(find.byType(ComposePage), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });

  test(
    'all folding and flight frames render at phone and wide sizes',
    () async {
      for (final size in [const Size(390, 844), const Size(520, 720)]) {
        for (var frame = 0; frame <= 100; frame++) {
          final recorder = ui.PictureRecorder();
          PaperPlanePainter(frame / 100).paint(Canvas(recorder), size);
          final picture = recorder.endRecording();
          final image = await picture.toImage(
            size.width.toInt(),
            size.height.toInt(),
          );
          image.dispose();
          picture.dispose();
        }
      }
    },
  );
}
