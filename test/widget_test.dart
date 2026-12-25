import 'dart:io';
import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/memory_store.dart';

Future<MailController> boot(
  WidgetTester tester, {
  bool legacyCompare = false,
}) async {
  final c = MailController(MemoryStore());
  await c.initialize(seedJson: File('assets/seed.json').readAsStringSync());
  if (legacyCompare) c.state['viewMode'] = 'compare';
  await tester.pumpWidget(MyApp(controller: c));
  await tester.pumpAndSettle();
  return c;
}

void main() {
  testWidgets(
    'launch shows one inbox even with a stored comparison preference',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await boot(tester, legacyCompare: true);
      expect(find.byType(PhoneSurface), findsOneWidget);
      expect(find.text('陈默'), findsOneWidget);
      expect(find.text('三色对比'), findsNothing);
      expect(find.text('完整体验'), findsNothing);
      expect(find.text('演示状态 ▾'), findsNothing);
      expect(find.text('A · 晴光蓝青'), findsNothing);
      expect(tester.getSize(find.byType(PhoneSurface)), const Size(520, 900));
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'reading, penpal edits and autosaved drafts work at phone width',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = await boot(tester);
      await tester.tap(find.text('陈默'));
      await tester.pumpAndSettle();
      expect(find.text('今晚沿着河边多走了两站'), findsOneWidget);
      expect(c.letters.first['unread'], false);
      await tester.tap(find.bySemanticsLabel('星标收藏'));
      await tester.pumpAndSettle();
      expect(c.letters.first['starred'], true);
      await tester.tap(find.text('回信'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(2), '这是一封会自动保存的长信。');
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pumpAndSettle();
      expect(c.drafts.any((d) => d['body'] == '这是一封会自动保存的长信。'), true);
      await tester.tap(find.bySemanticsLabel('返回').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('笔友'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('添加'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), '新笔友');
      await tester.enterText(find.byType(TextField).at(1), 'new@example.com');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(c.penpals.any((p) => p['name'] == '新笔友'), true);
      await tester.tap(find.text('我的'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('青提薄雾'));
      await tester.pumpAndSettle();
      expect(c.state['theme'], 'mint');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'failed send stays recoverable and retry completes the local demo',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = await boot(tester);
      c.sim['sendSim'] = 'network';
      await tester.tap(find.text('写信'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'chenmo@gmail.com');
      await tester.enterText(find.byType(TextField).at(2), '测试发送失败时保留这封信。');
      await tester.tap(find.text('发送'));
      await tester.pumpAndSettle();
      final failed = c.drafts.where((d) => d['body'] == '测试发送失败时保留这封信。').single;
      expect(failed['status'], 'network');
      expect(find.text('网络断开未发出'), findsOneWidget);
      c.sim['sendSim'] = 'ok';
      await tester.tap(find.text('发送'));
      await tester.pumpAndSettle();
      expect(c.drafts.any((d) => d['id'] == failed['id']), false);
      expect(find.text('陈默'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'native mobile uses the available screen and preserves a draft on back',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = await boot(tester);
      expect(find.text('完整体验'), findsNothing);
      expect(tester.getSize(find.byType(PhoneSurface)).width, 390);
      await tester.tap(find.text('写信'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(2), '退出前保留的草稿');
      await tester.tap(find.bySemanticsLabel('返回'));
      await tester.pumpAndSettle();
      expect(c.drafts.any((d) => d['body'] == '退出前保留的草稿'), true);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'all nine pages are reached through app navigation at narrow width',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await boot(tester);
      expect(tester.getSize(find.byType(PhoneSurface)), const Size(360, 800));
      Future<void> tapText(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: label);
      }

      Future<void> back() async {
        await tester.tap(find.bySemanticsLabel('返回').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await tapText('陈默');
      await back();
      await tapText('写信');
      await back();
      await tapText('笔友');
      await tapText('添加');
      await back();
      await tapText('我的');
      await tapText('草稿箱');
      await back();
      await tapText('邮箱账号与同步设置');
      expect(find.byType(PillToggle), findsOneWidget);
      await back();
      await tapText('重新绑定 / 切换账号');
      expect(find.text('绑定邮箱'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
