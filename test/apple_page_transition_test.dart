import 'dart:io';
import 'dart:ui' as ui;

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/editors.dart';
import 'package:email_friend/ui/apple_page_transition.dart';
import 'package:email_friend/ui/compose_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_store.dart';
import 'support/navigation.dart';

Future<List<int>?> pixelAt(
  WidgetTester tester,
  GlobalKey boundaryKey,
  int x,
  int y,
) => tester.runAsync(() async {
  final boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage();
  final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final offset = (y * image.width + x) * 4;
  final result = [for (var i = 0; i < 4; i++) bytes!.getUint8(offset + i)];
  image.dispose();
  return result;
});

class _Page extends StatefulWidget {
  const _Page(this.name, this.disposed);
  final String name;
  final List<String> disposed;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  final controller = TextEditingController();

  @override
  void dispose() {
    widget.disposed.add(widget.name);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: 120,
      child: TextField(
        controller: controller,
        decoration: InputDecoration(labelText: widget.name),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'Cupertino push retains editor state and retires the old page at 300ms',
    (tester) async {
      final disposed = <String>[];
      final page = ValueNotifier('A');
      addTearDown(page.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                child: ValueListenableBuilder(
                  valueListenable: page,
                  builder: (context, name, _) => ApplePageSwitcher(
                    pageKey: name,
                    motion: AppPageMotion.push,
                    child: _Page(name, disposed),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '保留编辑内容');
      final original = tester.state<_PageState>(find.byType(_Page));
      page.value = 'B';
      await tester.pump();
      expect(disposed, isEmpty);
      expect(find.byType(_Page), findsNWidgets(2));
      expect(
        tester.state<_PageState>(find.byType(_Page).first),
        same(original),
      );
      expect(original.controller.text, '保留编辑内容');
      final previous = find.ancestor(
        of: find.byType(_Page).first,
        matching: find.byType(IgnorePointer),
      );
      expect(tester.widget<IgnorePointer>(previous.first).ignoring, true);
      await tester.pump(const Duration(milliseconds: 200));
      expect(disposed, isEmpty);
      await tester.pump(const Duration(milliseconds: 99));
      expect(disposed, isEmpty);
      // Cross the endpoint to allow for floating-point ticker timestamps.
      await tester.pump(const Duration(milliseconds: 2));
      expect(disposed, ['A'], reason: 'Old content must not linger underneath');
      final field = find.byType(TextField);
      expect(field, findsOneWidget);
      final incomingState = tester.state<_PageState>(find.byType(_Page));
      await tester.enterText(field, '新页面可以继续编辑');
      await tester.pump();
      expect(disposed, ['A']);
      expect(find.byType(_Page), findsOneWidget);
      expect(tester.state<_PageState>(find.byType(_Page)), same(incomingState));
      expect(incomingState.controller.text, '新页面可以继续编辑');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rapid switches discard interrupted pages and settle on the latest',
    (tester) async {
      final page = ValueNotifier('A');
      addTearDown(page.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder(
            valueListenable: page,
            builder: (context, name, _) => ApplePageSwitcher(
              pageKey: name,
              motion: AppPageMotion.tabs,
              child: Center(child: Text(name)),
            ),
          ),
        ),
      );
      for (final name in ['B', 'C', 'A', 'D']) {
        page.value = name;
        await tester.pump();
        expect(find.byType(Text), findsOneWidget);
        expect(
          tester.getCenter(find.text(name)),
          const Offset(400, 300),
          reason: 'Tab switches fade without horizontal movement',
        );
        await tester.pump(const Duration(milliseconds: 80));
      }
      await tester.pumpAndSettle();
      expect(find.text('D'), findsOneWidget);
      expect(find.byType(Text), findsOneWidget);
      expect(tester.getCenter(find.text('D')).dx, closeTo(400, .01));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion switches immediately without outgoing layers', (
    tester,
  ) async {
    final page = ValueNotifier('A');
    addTearDown(page.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: ValueListenableBuilder(
            valueListenable: page,
            builder: (context, name, _) => ApplePageSwitcher(
              pageKey: name,
              child: Center(child: Text(name)),
            ),
          ),
        ),
      ),
    );
    page.value = 'B';
    await tester.pump();
    expect(find.text('A'), findsNothing);
    expect(find.text('B'), findsOneWidget);
    expect(tester.hasRunningAnimations, false);
    expect(tester.takeException(), isNull);
  });

  for (final motion in AppPageMotion.values) {
    testWidgets('rapid $motion does not paint the interrupted page', (
      tester,
    ) async {
      final page = ValueNotifier('A');
      final boundaryKey = GlobalKey();
      addTearDown(page.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 200,
              height: 200,
              child: RepaintBoundary(
                key: boundaryKey,
                child: ColoredBox(
                  color: const Color(0xFF0000FF),
                  child: ValueListenableBuilder(
                    valueListenable: page,
                    builder: (context, name, _) => ApplePageSwitcher(
                      pageKey: name,
                      motion: motion,
                      child: name == 'C'
                          ? const Center(
                              child: SizedBox(
                                key: ValueKey('latest'),
                                width: 40,
                                height: 40,
                                child: ColoredBox(color: Color(0xFF00FF00)),
                              ),
                            )
                          : ColoredBox(
                              color: name == 'A'
                                  ? const Color(0xFFFF0000)
                                  : const Color(0xFFFFFF00),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      page.value = 'B';
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      page.value = 'C';
      await tester.pump();
      for (final elapsed in [0, 16, 64]) {
        await tester.pump(Duration(milliseconds: elapsed));
        final sample = await pixelAt(tester, boundaryKey, 170, 170);
        expect(
          sample,
          [0, 0, 255, 255],
          reason: 'The canvas must be visible instead of the interrupted page',
        );
        final latest = tester.getCenter(find.byKey(const ValueKey('latest')));
        expect(
          (latest - const Offset(400, 300)).distance,
          lessThan(20),
          reason:
              'The latest target must already be visible near its final position',
        );
      }
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('interrupted $motion retires old content before settling', (
      tester,
    ) async {
      final page = ValueNotifier('A');
      addTearDown(page.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder(
            valueListenable: page,
            builder: (context, name, _) => ApplePageSwitcher(
              pageKey: name,
              motion: motion,
              child: Center(child: Text(name)),
            ),
          ),
        ),
      );
      for (final (name, delay) in [
        ('B', 80),
        ('C', 320),
        ('A', 40),
        ('D', 300),
      ]) {
        page.value = name;
        await tester.pump();
        await tester.pump(Duration(milliseconds: delay));
      }
      expect(find.text('D'), findsOneWidget);
      expect(
        find.byType(Text),
        findsOneWidget,
        reason: 'An interrupted outgoing page must not remain visible',
      );
      expect(
        tester.hasRunningAnimations,
        false,
        reason: 'Rapid navigation uses a short settling animation',
      );
      await tester.pumpAndSettle();
      expect(find.byType(Text), findsOneWidget);
      expect(tester.getCenter(find.text('D')), const Offset(400, 300));
      expect(tester.takeException(), isNull);
    });
  }

  for (final motion in [AppPageMotion.push, AppPageMotion.present]) {
    testWidgets(
      'normal $motion clips underlying controls behind transparent content',
      (tester) async {
        final page = ValueNotifier(false);
        final boundaryKey = GlobalKey();
        addTearDown(page.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 200,
                height: 200,
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: ColoredBox(
                    color: const Color(0xFF0000FF),
                    child: ValueListenableBuilder(
                      valueListenable: page,
                      builder: (context, opened, _) => ApplePageSwitcher(
                        pageKey: opened,
                        motion: motion,
                        child: opened
                            ? const SizedBox.expand(
                                key: ValueKey('arriving'),
                                child: Center(
                                  child: SizedBox(
                                    width: 40,
                                    height: 40,
                                    child: ColoredBox(color: Color(0xFF00FF00)),
                                  ),
                                ),
                              )
                            : const ColoredBox(color: Color(0xFFFF0000)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        page.value = true;
        await tester.pump();
        final initial = tester.getTopLeft(
          find.byKey(const ValueKey('arriving')),
        );
        await tester.pump(const Duration(milliseconds: 40));
        final first = tester.getTopLeft(find.byKey(const ValueKey('arriving')));
        await tester.pump(const Duration(milliseconds: 100));
        final next = tester.getTopLeft(find.byKey(const ValueKey('arriving')));
        final horizontal = motion == AppPageMotion.push;
        expect(
          horizontal ? first.dx : first.dy,
          lessThan(horizontal ? initial.dx : initial.dy),
        );
        expect(
          horizontal ? next.dx : next.dy,
          lessThan(horizontal ? first.dx : first.dy),
        );
        final edge = horizontal ? next.dx - 300 : next.dy - 200;
        final inside = edge.ceil() + 16;
        expect(inside, lessThan(200));
        expect(
          await pixelAt(
            tester,
            boundaryKey,
            horizontal ? inside : 10,
            horizontal ? 10 : inside,
          ),
          [0, 0, 255, 255],
          reason: 'Underlying controls must not show through the arriving page',
        );
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('arriving'))),
          const Offset(300, 200),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final motion in [
    AppPageMotion.tabs,
    AppPageMotion.pop,
    AppPageMotion.dismiss,
  ]) {
    testWidgets(
      'normal $motion moves continuously without transparent overlap',
      (tester) async {
        final page = ValueNotifier('detail');
        final boundaryKey = GlobalKey();
        addTearDown(page.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 200,
                height: 200,
                child: RepaintBoundary(
                  key: boundaryKey,
                  child: ColoredBox(
                    color: const Color(0xFF0000FF),
                    child: ValueListenableBuilder(
                      valueListenable: page,
                      builder: (context, name, _) => ApplePageSwitcher(
                        pageKey: name,
                        motion: motion,
                        child: name == 'detail'
                            ? const ColoredBox(
                                key: ValueKey('old-detail'),
                                color: Color(0xFFFF0000),
                              )
                            : const Center(
                                child: SizedBox(
                                  key: ValueKey('return-target'),
                                  width: 40,
                                  height: 40,
                                  child: ColoredBox(color: Color(0xFF00FF00)),
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        // No previous transition is active: this must cover an ordinary return.
        await tester.pump(const Duration(seconds: 1));
        page.value = 'parent';
        await tester.pump();
        if (motion == AppPageMotion.tabs) {
          expect(await pixelAt(tester, boundaryKey, 170, 170), [
            0,
            0,
            255,
            255,
          ]);
          expect(find.byKey(const ValueKey('old-detail')), findsNothing);
          expect(
            tester.getCenter(find.byKey(const ValueKey('return-target'))),
            const Offset(400, 300),
          );
        } else {
          final departed = find.byKey(const ValueKey('old-detail'));
          final start = tester.getTopLeft(departed);
          await tester.pump(const Duration(milliseconds: 40));
          final first = tester.getTopLeft(departed);
          await tester.pump(const Duration(milliseconds: 100));
          final next = tester.getTopLeft(departed);
          if (motion == AppPageMotion.pop) {
            expect(first.dx, greaterThan(start.dx));
            expect(next.dx, greaterThan(first.dx));
            expect(next.dy, start.dy);
          } else {
            expect(first.dy, greaterThan(start.dy));
            expect(next.dy, greaterThan(first.dy));
            expect(next.dx, start.dx);
          }
          expect(
            await pixelAt(tester, boundaryKey, 10, 10),
            [0, 0, 255, 255],
            reason: 'The revealed paper must not contain outgoing controls',
          );
        }
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('old-detail')), findsNothing);
        expect(
          tester.getCenter(find.byKey(const ValueKey('return-target'))),
          const Offset(400, 300),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('toolbar and system back complete Cupertino exits in 300ms', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = MailController(MemoryStore());
    await controller.initialize(
      seedJson: File('assets/seed.json').readAsStringSync(),
    );
    await tester.pumpWidget(MyApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('陈默'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pump();
    expect(navigationTab('信箱'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 301));
    expect(find.bySemanticsLabel('星标收藏'), findsNothing);
    await tester.pumpAndSettle();
    await tester.tap(navigationTab('笔友'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('陈默'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(navigationTab('笔友'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 301));
    expect(find.text('笔友详情'), findsNothing);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a muted transition reveals the latest page without waiting', (
    tester,
  ) async {
    final page = ValueNotifier('A');
    final ticking = ValueNotifier(true);
    addTearDown(page.dispose);
    addTearDown(ticking.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder(
          valueListenable: ticking,
          builder: (context, enabled, _) => TickerMode(
            enabled: enabled,
            child: ValueListenableBuilder(
              valueListenable: page,
              builder: (context, name, _) => ApplePageSwitcher(
                pageKey: name,
                child: Center(child: Text(name)),
              ),
            ),
          ),
        ),
      ),
    );
    page.value = 'B';
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    ticking.value = false;
    await tester.pump();
    page.value = 'C';
    await tester.pump();
    expect(find.byType(Text), findsOneWidget);
    expect(tester.getCenter(find.text('C')), const Offset(400, 300));
    ticking.value = true;
    await tester.pumpAndSettle();
    expect(find.byType(Text), findsOneWidget);
    expect(find.text('C'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'rapid app navigation and an interrupted return keep the latest tab',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final controller = MailController(MemoryStore());
      await controller.initialize(
        seedJson: File('assets/seed.json').readAsStringSync(),
      );
      await tester.pumpWidget(MyApp(controller: controller));
      await tester.pumpAndSettle();
      for (final label in ['笔友', '我的', '信箱', '我的', '笔友']) {
        await tester.tap(navigationTab(label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
      }
      await tester.pumpAndSettle();
      await tester.tap(find.text('陈默'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 70));
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(navigationTab('我的'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('笔友详情'), findsNothing);
      expect(find.text('仅接收下列白名单来信'), findsNothing);
      expect(find.text('重新绑定 / 切换账号'), findsOneWidget);
      await tester.pumpAndSettle();
      final transition = tester.widget<ApplePageSwitcher>(
        find.byType(ApplePageSwitcher),
      );
      expect(transition.pageKey, ('profile', null));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a stale editor callback cannot override a newer navigation', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = MailController(MemoryStore());
    await controller.initialize(
      seedJson: File('assets/seed.json').readAsStringSync(),
    );
    await tester.pumpWidget(MyApp(controller: controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('陈默'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('回信'));
    await tester.pumpAndSettle();
    final editor = tester.widget<ComposePage>(find.byType(ComposePage));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.byType(ComposePage), findsOneWidget);
    await tester.tap(navigationTab('我的'));
    // Simulate an async completion while the previous editor is sliding out.
    editor.onSent('陈默');
    await tester.pumpAndSettle();
    final transition = tester.widget<ApplePageSwitcher>(
      find.byType(ApplePageSwitcher),
    );
    expect(transition.pageKey, ('profile', null));
    expect(find.text('重新绑定 / 切换账号'), findsOneWidget);
    expect(find.text('演示信件已发送'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('app navigation distinguishes sheets and fullscreen compose', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = MailController(MemoryStore());
    await controller.initialize(
      seedJson: File('assets/seed.json').readAsStringSync(),
    );
    await tester.pumpWidget(MyApp(controller: controller));
    await tester.pumpAndSettle();
    ApplePageSwitcher transition() =>
        tester.widget<ApplePageSwitcher>(find.byType(ApplePageSwitcher));

    await tester.tap(navigationTab('笔友'));
    await tester.pumpAndSettle();
    expect(transition().motion, AppPageMotion.tabs);
    await tester.tap(find.text('陈默'));
    await tester.pumpAndSettle();
    expect(transition().motion, AppPageMotion.push);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(transition().motion, AppPageMotion.pop);
    await tester.tap(navigationTab('信箱'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('写信'));
    await tester.pumpAndSettle();
    expect(transition().motion, AppPageMotion.none);
    expect(find.byType(ComposeSheet), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();
    expect(transition().motion, AppPageMotion.none);
    await tester.tap(find.text('陈默'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('回信'));
    await tester.pumpAndSettle();
    expect(transition().motion, AppPageMotion.present);
    expect(find.byType(ComposeSheet), findsNothing);
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();
    expect(transition().motion, AppPageMotion.dismiss);
    expect(tester.takeException(), isNull);
  });
}
