import 'dart:io';
import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/memory_store.dart';

Future<MailController> boot(WidgetTester tester, {bool compare = false}) async {
  final c = MailController(MemoryStore());
  await c.initialize(seedJson: File('assets/seed.json').readAsStringSync());
  c.state['viewMode'] = compare ? 'compare' : 'full';
  await tester.pumpWidget(MyApp(controller: c));
  await tester.pumpAndSettle();
  return c;
}

void main() {
  testWidgets(
    'three palettes match the reference comparison layout',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await boot(tester, compare: true);
      expect(find.text('信箱'), findsNWidgets(6));
      expect(find.text('A · 晴光蓝青'), findsOneWidget);
      expect(find.text('B · 晨露杏桃'), findsOneWidget);
      expect(find.text('C · 青提薄雾'), findsOneWidget);
      expect(tester.getRect(find.byType(PhoneSurface).first).left, 125);
      await tester.tap(find.text('B · 晨露杏桃'));
      await tester.pumpAndSettle();
      expect(find.text('陈默'), findsOneWidget);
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
    'all nine pages fit a narrow viewport',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await boot(tester);
      for (final page in [
        '1. 绑定',
        '2. 信箱',
        '3. 阅读',
        '4. 写信',
        '5. 草稿',
        '6. 笔友',
        '7. 编辑',
        '8. 我的',
        '9. 设置',
      ]) {
        final toggle = find.text('演示状态 ▾');
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        final button = find.text(page);
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: page);
      }
      expect(find.byType(PillToggle), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
