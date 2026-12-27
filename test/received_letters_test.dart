import 'dart:io';
import 'dart:ui' as ui;

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/design.dart';
import 'package:email_friend/ui/received_letters_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/mail.dart';
import 'support/memory_store.dart';
import 'support/navigation.dart';

Future<MailController> boot(
  WidgetTester tester, {
  void Function(MailController)? configure,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final c = testController(MemoryStore());
  await c.initialize(
    seedJson: File('test/fixtures/seed.json').readAsStringSync(),
  );
  configure?.call(c);
  await c.save();
  await tester.pumpWidget(MyApp(controller: c));
  await tester.pumpAndSettle();
  return c;
}

Future<void> refreshInbox(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('刷新同步'));
  await tester.pump(const Duration(milliseconds: 850));
  // The prompt floats continuously; settle only after it has been dismissed.
  await tester.pump(const Duration(milliseconds: 1300));
}

Future<List<int>> envelopePixels(WidgetTester tester) async {
  final envelope = find
      .descendant(
        of: find.byType(ReceivedLettersPrompt),
        matching: find.byType(CustomPaint),
      )
      .first;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.ancestor(of: envelope, matching: find.byType(RepaintBoundary)).first,
  );
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return bytes!.buffer.asUint8List().toList();
    } finally {
      image.dispose();
    }
  }))!;
}

void main() {
  testWidgets('refresh counts unread received mail and cancel preserves it', (
    tester,
  ) async {
    final c = await boot(tester);
    final unread = c.receivedLetters.where((l) => l['unread'] == true).length;
    final before = [for (final l in c.letters) l['unread']];
    await refreshInbox(tester);
    expect(find.text('收到 $unread 封来信'), findsOneWidget);
    expect(find.text('拆开第一封'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);
    expect(find.byType(ReceivedLettersPrompt), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(ReceivedLettersPrompt), findsNothing);
    expect([for (final l in c.letters) l['unread']], before);
    await refreshInbox(tester);
    expect(find.text('收到 $unread 封来信'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await c.flush();
    final restored = testController(c.store);
    await restored.initialize(
      seedJson: File('test/fixtures/seed.json').readAsStringSync(),
    );
    expect([for (final l in restored.letters) l['unread']], before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('open skips read and sent mail and marks only the first unread', (
    tester,
  ) async {
    final c = await boot(
      tester,
      configure: (c) {
        c.letters[0]['unread'] = false;
        c.letters[1]['direction'] = 'sent';
        c.letters[1]['unread'] = true;
        c.letters[2]['unread'] = true;
        c.letters[3]['unread'] = true;
      },
    );
    final pending = c.receivedLetters
        .where((l) => l['unread'] == true)
        .toList();
    final first = pending.first;
    await refreshInbox(tester);
    expect(find.text('收到 ${pending.length} 封来信'), findsOneWidget);
    await tester.tap(find.text('拆开第一封'));
    await tester.pumpAndSettle();
    expect(find.byType(ReceivedLettersPrompt), findsNothing);
    expect(find.text(first['subject'] as String), findsOneWidget);
    expect(
      c.letters.firstWhere((row) => row['id'] == first['id'])['unread'],
      false,
    );
    expect(pending.skip(1).every((l) => l['unread'] == true), isTrue);
    expect(c.letters[1]['unread'], true);
    await c.flush();
    final stored = (await c.store.readAll())['letters']!;
    expect(stored.firstWhere((l) => l['id'] == first['id'])['unread'], false);
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();
    expect(find.text('信箱'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('zero unread reports no mail without an open action', (
    tester,
  ) async {
    final c = await boot(
      tester,
      configure: (c) {
        for (final letter in c.letters) {
          letter['unread'] = false;
        }
      },
    );
    await refreshInbox(tester);
    expect(find.byType(ReceivedLettersPrompt), findsOneWidget);
    expect(find.text('暂无未读来信'), findsOneWidget);
    expect(find.text('拆开第一封'), findsNothing);
    expect(find.text('返回信箱'), findsOneWidget);
    final count = c.letters.length;
    await tester.tap(find.text('返回信箱'));
    await tester.pumpAndSettle();
    expect(find.byType(ReceivedLettersPrompt), findsNothing);
    expect(c.letters.length, count);
    expect(c.letters.every((letter) => letter['unread'] == false), isTrue);
  });

  testWidgets(
    'Android refresh animates even after every letter has been read',
    (tester) async {
      await boot(
        tester,
        configure: (c) {
          for (final letter in c.letters) {
            letter['unread'] = false;
          }
        },
      );
      await tester.tap(find.bySemanticsLabel('刷新同步'));
      await tester.pump(const Duration(milliseconds: 850));
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.byType(ReceivedLettersPrompt), findsOneWidget);
      final firstFrame = await envelopePixels(tester);
      await tester.pump(const Duration(milliseconds: 400));
      final laterFrame = await envelopePixels(tester);
      expect(
        laterFrame,
        isNot(equals(firstFrame)),
        reason:
            'The envelope must visibly move on Android even with zero unread mail.',
      );
      expect(find.text('暂无未读来信'), findsOneWidget);
      expect(find.text('拆开第一封'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ReceivedLettersPrompt), findsNothing);
      await refreshInbox(tester);
      expect(find.byType(ReceivedLettersPrompt), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(ReceivedLettersPrompt), findsNothing);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'empty mailbox refresh shows the animated result without inventing mail',
    (tester) async {
      final c = await boot(
        tester,
        configure: (c) => c.state['letters'] = <Map<String, dynamic>>[],
      );
      await refreshInbox(tester);
      expect(find.byType(ReceivedLettersPrompt), findsOneWidget);
      expect(find.text('暂无未读来信'), findsOneWidget);
      expect(find.text('拆开第一封'), findsNothing);
      expect(c.letters, isEmpty);
      await tester.tap(find.text('返回信箱'));
      await tester.pumpAndSettle();
      expect(find.text('暂无白名单来信'), findsOneWidget);
    },
  );

  testWidgets(
    'Android reduced motion keeps the empty refresh result readable and still',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await boot(
        tester,
        configure: (c) {
          for (final letter in c.letters) {
            letter['unread'] = false;
          }
        },
      );
      await refreshInbox(tester);
      await tester.pumpAndSettle();
      final firstFrame = await envelopePixels(tester);
      await tester.pump(const Duration(milliseconds: 500));
      expect(await envelopePixels(tester), equals(firstFrame));
      expect(find.text('暂无未读来信'), findsOneWidget);
      await tester.tap(find.text('返回信箱'));
      await tester.pumpAndSettle();
      expect(find.byType(ReceivedLettersPrompt), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('expired authorization prevents the arrival prompt', (
    tester,
  ) async {
    await boot(tester, configure: (c) => c.account['authExpired'] = true);
    await refreshInbox(tester);
    expect(find.byType(ReceivedLettersPrompt), findsNothing);
    expect(find.text('请先重新授权 QQ 邮箱'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('refresh completion does not interrupt a different page', (
    tester,
  ) async {
    await boot(tester);
    await tester.tap(find.bySemanticsLabel('刷新同步'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(navigationTab('笔友'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ReceivedLettersPrompt), findsNothing);
    expect(find.text('搜索昵称、邮箱或暗号'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('back and Escape cancel without marking letters read', (
    tester,
  ) async {
    final c = await boot(tester);
    final before = c.receivedLetters.where((l) => l['unread'] == true).length;
    await refreshInbox(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ReceivedLettersPrompt), findsNothing);
    await refreshInbox(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ReceivedLettersPrompt), findsNothing);
    expect(c.receivedLetters.where((l) => l['unread'] == true).length, before);
  });

  testWidgets('repeated refreshes produce one prompt and dispose cleanly', (
    tester,
  ) async {
    await boot(tester);
    await tester.tap(find.bySemanticsLabel('刷新同步'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.bySemanticsLabel('刷新同步'));
    await tester.pump(const Duration(milliseconds: 850));
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(ReceivedLettersPrompt), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });

  for (final palette in palettes) {
    testWidgets('prompt fits large text and reduced motion in ${palette.id}', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 480));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 480),
              disableAnimations: true,
              textScaler: TextScaler.linear(2),
            ),
            child: PhoneSurface(
              palette: palette,
              child: ReceivedLettersPrompt(
                count: 12,
                onOpen: () => opened = true,
                onCancel: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('收到 12 封来信'), findsOneWidget);
      await tester.ensureVisible(find.text('拆开第一封'));
      await tester.tap(find.text('拆开第一封'));
      expect(opened, isTrue);
      expect(tester.takeException(), isNull);
    });
  }
}
