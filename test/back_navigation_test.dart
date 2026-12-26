import 'dart:io';

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/apple_page_transition.dart';
import 'package:email_friend/ui/editors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_store.dart';
import 'support/navigation.dart';

Future<MailController> boot(WidgetTester tester, MemoryStore store) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final controller = MailController(store);
  await controller.initialize(
    seedJson: File('test/fixtures/seed.json').readAsStringSync(),
  );
  await tester.pumpWidget(MyApp(controller: controller));
  await tester.pumpAndSettle();
  return controller;
}

ApplePageSwitcher transition(WidgetTester tester) =>
    tester.widget<ApplePageSwitcher>(find.byType(ApplePageSwitcher));

Future<void> follow(WidgetTester tester, List<String> path) async {
  for (final label in path) {
    final target = ['信箱', '笔友', '我的'].contains(label)
        ? navigationTab(label)
        : label == '编辑笔友'
        ? find.bySemanticsLabel(label)
        : find.text(label);
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }
}

Future<void> back(WidgetTester tester, {required bool system}) async {
  if (system) {
    await tester.binding.handlePopRoute();
  } else {
    await tester.tap(find.bySemanticsLabel('返回'));
  }
  await tester.pump();
}

void main() {
  for (final system in [false, true]) {
    final source = system ? 'system' : 'toolbar';
    for (final scenario in [
      (path: ['我的', '邮箱账号与同步设置'], target: 'profile'),
      (path: ['我的', '草稿箱'], target: 'profile'),
      (path: ['我的', '归档与移出'], target: 'profile'),
      (path: ['我的', '重新绑定 / 切换账号'], target: 'profile'),
      (path: ['陈默'], target: 'inbox'),
      (path: ['笔友', '陈默'], target: 'penpals'),
      (path: ['笔友', '添加'], target: 'penpals'),
      (path: ['笔友', '陈默', '编辑笔友'], target: 'penpal-detail'),
    ]) {
      testWidgets(
        '$source back from ${scenario.path.join('/')} returns with pop',
        (tester) async {
          await boot(tester, MemoryStore());
          await follow(tester, scenario.path);
          await back(tester, system: system);
          final returning = transition(tester);
          expect((returning.pageKey as (String, Object?)).$1, scenario.target);
          expect(returning.motion, AppPageMotion.pop);
          final arriving = find.byWidget(returning.child);
          expect(tester.getTopLeft(arriving).dx, closeTo(-390 * .25, .01));
          await tester.pump(const Duration(milliseconds: 80));
          expect(
            tester.getTopLeft(arriving).dx,
            inExclusiveRange(-390 * .25, 0),
          );
          await tester.pumpAndSettle();
          expect(tester.getTopLeft(arriving).dx, closeTo(0, .01));
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('$source back from standalone bind returns to settings', (
      tester,
    ) async {
      final controller = await boot(tester, MemoryStore());
      controller.state['page'] = 'bind';
      await tester.pumpWidget(MyApp(key: UniqueKey(), controller: controller));
      await tester.pumpAndSettle();
      await back(tester, system: system);
      expect(transition(tester).pageKey, ('settings', null));
      expect(transition(tester).motion, AppPageMotion.pop);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    for (final sheet in [false, true]) {
      testWidgets(
        '$source back saves a ${sheet ? 'sheet' : 'fullscreen'} draft',
        (tester) async {
          final store = MemoryStore();
          final controller = await boot(tester, store);
          await follow(tester, sheet ? ['写信'] : ['陈默', '回信']);
          final body = find.byKey(const ValueKey('compose-body'));
          await tester.enterText(body, '返回前需要保存的正文');
          await tester.pumpAndSettle();
          await back(tester, system: system);
          await tester.pumpAndSettle();
          expect(transition(tester).pageKey, ('inbox', null));
          expect(
            transition(tester).motion,
            sheet ? AppPageMotion.none : AppPageMotion.dismiss,
          );
          expect(find.byType(ComposePage), findsNothing);
          final draft = controller.drafts.singleWhere(
            (row) => row['body'] == '返回前需要保存的正文',
          );
          expect(store.rows['drafts']![draft['id']]!['body'], draft['body']);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('$source back retains a draft when saving fails', (
      tester,
    ) async {
      final store = MemoryStore();
      await boot(tester, store);
      await follow(tester, ['写信']);
      final body = find.byKey(const ValueKey('compose-body'));
      await tester.enterText(body, '保存失败时仍留在编辑页');
      await tester.pumpAndSettle();
      store.failNext = true;
      await back(tester, system: system);
      await tester.pumpAndSettle();
      expect(find.byType(ComposePage), findsOneWidget);
      expect(tester.widget<TextField>(body).controller!.text, '保存失败时仍留在编辑页');
      expect(find.text('草稿保存失败，内容仍保留，请重试'), findsOneWidget);
      await back(tester, system: system);
      await tester.pumpAndSettle();
      expect(transition(tester).pageKey, ('inbox', null));
      expect(find.byType(ComposePage), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      '$source back dismisses a confirmation before leaving settings',
      (tester) async {
        await boot(tester, MemoryStore());
        await follow(tester, ['我的', '邮箱账号与同步设置', '清除本地缓存']);
        if (system) {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tap(find.text('取消'));
        }
        await tester.pumpAndSettle();
        expect(transition(tester).pageKey, ('settings', null));
        await back(tester, system: system);
        await tester.pumpAndSettle();
        expect(transition(tester).pageKey, ('profile', null));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('system back on the initial bind page does not enter the inbox', (
    tester,
  ) async {
    final controller = await boot(tester, MemoryStore());
    controller.account['bound'] = false;
    controller.state['page'] = 'bind';
    await tester.pumpWidget(MyApp(key: UniqueKey(), controller: controller));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('返回'), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(transition(tester).pageKey, ('bind', null));
    expect(tester.takeException(), isNull);
  });
}
