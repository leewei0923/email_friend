import 'dart:io';
import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/mail.dart';
import 'support/memory_store.dart';
import 'support/navigation.dart';

Finder get letterBody => find.byKey(const ValueKey('compose-body'));

Future<MailController> boot(
  WidgetTester tester, {
  bool legacyCompare = false,
  String? storedTheme,
}) async {
  final c = testController(MemoryStore());
  await c.initialize(
    seedJson: File('test/fixtures/seed.json').readAsStringSync(),
  );
  if (legacyCompare) c.state['viewMode'] = 'compare';
  if (storedTheme != null) c.state['theme'] = storedTheme;
  await tester.pumpWidget(MyApp(controller: c));
  await tester.pumpAndSettle();
  return c;
}

void main() {
  testWidgets(
    'launch uses white even with stored color and comparison preferences',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await boot(tester, legacyCompare: true, storedTheme: 'mint');
      expect(find.byType(PhoneSurface), findsOneWidget);
      expect(
        tester.widget<PhoneSurface>(find.byType(PhoneSurface)).palette.id,
        'white',
      );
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
      await tester.enterText(letterBody, '这是一封会自动保存的长信。');
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pumpAndSettle();
      expect(c.drafts.any((d) => d['body'] == '这是一封会自动保存的长信。'), true);
      await tester.tap(find.bySemanticsLabel('返回').first);
      await tester.pumpAndSettle();
      await tester.tap(navigationTab('笔友'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('添加'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), '新笔友');
      await tester.enterText(find.byType(TextField).at(1), 'new');
      await tester.enterText(find.byType(TextField).at(2), 'example.com');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(c.penpals.any((p) => p['name'] == '新笔友'), true);
      await tester.tap(navigationTab('我的'));
      await tester.pumpAndSettle();
      expect(find.text('配色氛围'), findsNothing);
      expect(find.text('青提薄雾'), findsNothing);
      expect(find.text('草稿箱'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'penpal history matches all addresses and returns from reading and editing',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = await boot(tester);
      c.letters.add({
        ...c.letters.first,
        'id': 'older-alias',
        'fromEmail': 'CM_NOTES@QQ.COM',
        'subject': '来自备用邮箱的旧信',
        'fullTime': '2026-12-01 09:00',
        'unread': false,
      });
      await tester.tap(navigationTab('笔友'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('陈默'));
      await tester.pumpAndSettle();
      expect(find.text('笔友详情'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('chenmo@gmail.com'), findsOneWidget);
      expect(find.text('cm_notes@qq.com'), findsOneWidget);
      expect(find.text('共 2 封 · 1 封未读 · 最近来信在前'), findsOneWidget);
      expect(find.text('这两天突然降温了'), findsNothing);
      final newer = find.text('今晚沿着河边多走了两站');
      final older = find.text('来自备用邮箱的旧信');
      expect(
        tester.getTopLeft(newer).dy,
        lessThan(tester.getTopLeft(older).dy),
      );
      expect(c.letters.first['unread'], true);

      await tester.ensureVisible(newer);
      await tester.tap(newer);
      await tester.pumpAndSettle();
      expect(c.letters.first['unread'], false);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('笔友详情'), findsOneWidget);
      expect(find.text('共 2 封 · 最近来信在前'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('编辑笔友'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '陈默的新备注');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.text('笔友详情'), findsOneWidget);
      expect(find.text('陈默的新备注'), findsOneWidget);
      expect(find.text('共 2 封 · 最近来信在前'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('返回'));
      await tester.pumpAndSettle();
      expect(navigationTab('笔友'), findsOneWidget);
      expect(find.text('陈默的新备注'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'paused penpal shows empty history and prefills a recoverable letter',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = await boot(tester);
      c.letters.removeWhere(
        (letter) => letter['fromEmail'] == 'xuqing@icloud.com',
      );
      await tester.tap(navigationTab('笔友'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('许清'));
      await tester.pumpAndSettle();
      expect(find.text('已暂缓接收'), findsOneWidget);
      expect(find.text('还没有历史来信'), findsOneWidget);
      await tester.tap(find.text('写一封信'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'xuqing',
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
        'icloud.com',
      );
      await tester.enterText(letterBody, '写给许清的新信');
      await tester.tap(find.bySemanticsLabel('返回'));
      await tester.pumpAndSettle();
      expect(find.text('笔友详情'), findsOneWidget);
      expect(c.drafts.any((draft) => draft['body'] == '写给许清的新信'), true);

      await tester.tap(find.bySemanticsLabel('编辑笔友'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('移除笔友'));
      await tester.tap(find.text('移除笔友'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('移除笔友').last);
      await tester.pumpAndSettle();
      expect(find.text('笔友详情'), findsNothing);
      expect(c.penpals.any((pal) => pal['name'] == '许清'), false);
      expect(find.text('仅接收下列白名单来信'), findsOneWidget);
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
      (c.state['sim'] as Map)['sendSim'] = 'network';
      await tester.tap(find.text('写信'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'chenmo@gmail.com');
      await tester.enterText(letterBody, '测试发送失败时保留这封信。');
      await tester.tap(find.text('发送'));
      await tester.pumpAndSettle();
      final failed = c.drafts.where((d) => d['body'] == '测试发送失败时保留这封信。').single;
      expect(failed['status'], 'network');
      expect(find.text('网络断开未发出'), findsOneWidget);
      (c.state['sim'] as Map)['sendSim'] = 'ok';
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
      await tester.enterText(letterBody, '退出前保留的草稿');
      await tester.tap(find.bySemanticsLabel('返回'));
      await tester.pumpAndSettle();
      expect(c.drafts.any((d) => d['body'] == '退出前保留的草稿'), true);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
  testWidgets(
    'split email fields preserve aliases, selected recipients and account binding',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = await boot(tester);
      Finder parts(int index) => find.descendant(
        of: find.byType(EmailAddressField).at(index),
        matching: find.byType(TextField),
      );
      await tester.tap(navigationTab('笔友'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('添加'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '新笔友');
      await tester.enterText(parts(0).first, 'new');
      await tester.enterText(parts(0).last, 'example.com');
      await tester.tap(find.text('+ 添加备用邮箱'));
      await tester.pumpAndSettle();
      await tester.enterText(parts(1).first, 'remove@163.com');
      await tester.tap(find.text('+ 添加备用邮箱'));
      await tester.pumpAndSettle();
      await tester.enterText(parts(2).first, 'keep');
      await tester.enterText(parts(2).last, 'custom.example');
      await tester.tap(find.bySemanticsLabel('移除备用邮箱').first);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(parts(1).first).controller!.text, 'keep');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(c.penpals.last['emails'], [
        'new@example.com',
        'keep@custom.example',
      ]);

      await tester.tap(navigationTab('信箱'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('写信'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('选笔友'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('新笔友'));
      await tester.tap(find.text('新笔友'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(parts(0).first).controller!.text, 'new');
      expect(
        tester.widget<TextField>(parts(0).last).controller!.text,
        'example.com',
      );
      await tester.enterText(parts(0).last, 'custom.example');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EmailAddressField>(find.byType(EmailAddressField))
            .controller
            .text,
        'new@custom.example',
      );
      await tester.enterText(letterBody, '拆分输入后的草稿');
      await tester.tap(find.bySemanticsLabel('返回'));
      await tester.pumpAndSettle();
      expect(
        c.drafts.any(
          (draft) =>
              draft['toEmail'] == 'new@custom.example' &&
              draft['body'] == '拆分输入后的草稿',
        ),
        true,
      );

      await tester.tap(navigationTab('我的'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('重新绑定 / 切换账号'));
      await tester.tap(find.text('重新绑定 / 切换账号'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gmail'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(parts(0).first).controller!.text,
        'linyuan',
      );
      expect(
        tester.widget<TextField>(parts(0).last).controller!.text,
        'gmail.com',
      );
      await tester.enterText(parts(0).first, '');
      await tester.ensureVisible(find.text('连接并继续'));
      await tester.tap(find.text('连接并继续'));
      await tester.pumpAndSettle();
      expect(find.text('请填写有效的邮箱地址'), findsOneWidget);
      expect(c.account['email'], 'linyuan@qq.com');
      await tester.ensureVisible(parts(0).last);
      await tester.tap(find.byTooltip('选择常用邮箱域名'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('163.com'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(parts(0).first);
      await tester.enterText(parts(0).first, 'updated');
      await tester.enterText(
        find.widgetWithText(TextField, '授权码 / 应用专用密码'),
        'fictional-test-authorization',
      );
      await tester.ensureVisible(find.text('连接并继续'));
      await tester.tap(find.text('连接并继续'));
      await tester.pumpAndSettle();
      expect(c.account['email'], 'updated@163.com');
      expect(c.account['imapHost'], 'imap.163.com');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
  testWidgets(
    'all nine pages are reached through app navigation at narrow width',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await boot(tester);
      expect(tester.getSize(find.byType(PhoneSurface)), const Size(360, 800));
      Future<void> tapText(String label) async {
        final target = ['信箱', '笔友', '我的'].contains(label)
            ? navigationTab(label)
            : find.text(label);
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
      expect(find.text('前台收信频率'), findsOneWidget);
      await back();
      await tapText('重新绑定 / 切换账号');
      expect(find.text('绑定邮箱'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
