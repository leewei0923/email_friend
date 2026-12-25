import 'dart:io';

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/editors.dart';
import 'package:email_friend/ui/paper_slip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_store.dart';
import 'support/navigation.dart';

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
    'half-speed slip retains editor state and retires outgoing pages',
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
                  builder: (context, name, _) => PaperSlipSwitcher(
                    pageKey: name,
                    motion: PaperSlipMotion.tabs,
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
      await tester.pump(const Duration(milliseconds: 100));
      expect(disposed, ['A'], reason: 'Old content must not linger underneath');
      final field = find.byType(TextField);
      expect(field, findsOneWidget);
      final incomingState = tester.state<_PageState>(find.byType(_Page));
      await tester.enterText(field, '新页面可以继续编辑');
      await tester.pump(const Duration(milliseconds: 379));
      expect(
        tester.hasRunningAnimations,
        true,
        reason: 'The incoming page still settles over 680ms at 0.5x',
      );
      // Cross the endpoint to allow for floating-point ticker timestamps.
      await tester.pump(const Duration(milliseconds: 2));
      expect(disposed, ['A']);
      expect(find.byType(_Page), findsOneWidget);
      expect(tester.state<_PageState>(find.byType(_Page)), same(incomingState));
      expect(incomingState.controller.text, '新页面可以继续编辑');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rapid switches keep at most two pages and settle on the latest',
    (tester) async {
      final page = ValueNotifier('A');
      addTearDown(page.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder(
            valueListenable: page,
            builder: (context, name, _) => PaperSlipSwitcher(
              pageKey: name,
              direction: -1,
              motion: PaperSlipMotion.tabs,
              child: Center(child: Text(name)),
            ),
          ),
        ),
      );
      for (final name in ['B', 'C', 'A', 'D']) {
        page.value = name;
        await tester.pump();
        expect(find.byType(Text), findsNWidgets(2));
        expect(tester.getCenter(find.text(name)).dx, lessThan(400));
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
            builder: (context, name, _) => PaperSlipSwitcher(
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

  for (final motion in PaperSlipMotion.values) {
    testWidgets('interrupted $motion retires old content before settling', (
      tester,
    ) async {
      final page = ValueNotifier('A');
      addTearDown(page.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder(
            valueListenable: page,
            builder: (context, name, _) => PaperSlipSwitcher(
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
        reason: 'An interrupted outgoing page must not linger until 680ms',
      );
      expect(tester.hasRunningAnimations, true);
      await tester.pumpAndSettle();
      expect(find.byType(Text), findsOneWidget);
      expect(tester.getCenter(find.text('D')), const Offset(400, 300));
      expect(tester.takeException(), isNull);
    });
  }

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
              builder: (context, name, _) => PaperSlipSwitcher(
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
      final transition = tester.widget<PaperSlipSwitcher>(
        find.byType(PaperSlipSwitcher),
      );
      expect(transition.pageKey, ('profile', null));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'an outgoing editor callback cannot override a newer navigation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final controller = MailController(MemoryStore());
      await controller.initialize(
        seedJson: File('assets/seed.json').readAsStringSync(),
      );
      await tester.pumpWidget(MyApp(controller: controller));
      await tester.pumpAndSettle();
      await tester.tap(find.text('写信'));
      await tester.pumpAndSettle();
      final editor = tester.widget<ComposePage>(find.byType(ComposePage));
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(find.byType(ComposePage), findsOneWidget);
      await tester.tap(navigationTab('我的'));
      // Simulate an async completion before the outgoing editor is unmounted.
      editor.onSent();
      await tester.pumpAndSettle();
      final transition = tester.widget<PaperSlipSwitcher>(
        find.byType(PaperSlipSwitcher),
      );
      expect(transition.pageKey, ('profile', null));
      expect(find.text('重新绑定 / 切换账号'), findsOneWidget);
      expect(find.text('演示信件已发送'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('app tabs, details, back and compose use Paper Slip', (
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
    PaperSlipSwitcher transition() =>
        tester.widget<PaperSlipSwitcher>(find.byType(PaperSlipSwitcher));

    await tester.tap(navigationTab('笔友'));
    await tester.pumpAndSettle();
    expect(transition().motion, PaperSlipMotion.tabs);
    expect(transition().direction, 1);
    await tester.tap(find.text('陈默'));
    await tester.pumpAndSettle();
    expect(transition().motion, PaperSlipMotion.forward);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(transition().motion, PaperSlipMotion.backward);
    await tester.tap(navigationTab('信箱'));
    await tester.pumpAndSettle();
    expect(transition().direction, -1);
    await tester.tap(find.text('写信'));
    await tester.pumpAndSettle();
    expect(transition().motion, PaperSlipMotion.compose);
    await tester.tap(find.bySemanticsLabel('返回'));
    await tester.pumpAndSettle();
    expect(transition().motion, PaperSlipMotion.dismissCompose);
    expect(tester.takeException(), isNull);
  });
}
