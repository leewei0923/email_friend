// flutter test tool/render_pastel_pages_test.dart
// Generates real Flutter page previews; only demo data and a local font are used.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/support/memory_store.dart';
import '../test/support/navigation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = File('C:/Windows/Fonts/msyh.ttc');
    if (font.existsSync()) {
      await (FontLoader('Microsoft YaHei')..addFont(
            Future.value(ByteData.sublistView(font.readAsBytesSync())),
          ))
          .load();
    }
  });

  for (final palette in palettes) {
    testWidgets(
      'render ten pastel pages in ${palette.id}',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final c = MailController(MemoryStore());
        await c.initialize(
          seedJson: File('assets/seed.json').readAsStringSync(),
        );
        c.state['theme'] = palette.id;
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MyApp(controller: c),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> capture(String name) async {
          expect(tester.takeException(), isNull, reason: '${palette.id}/$name');
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          await tester.runAsync(() async {
            final directory = Directory('build/previews/pastel/${palette.id}');
            await directory.create(recursive: true);
            final image = await boundary.toImage(pixelRatio: 2);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await File(
              '${directory.path}/$name.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }

        Future<void> tap(String label) async {
          final target = ['信箱', '笔友', '我的'].contains(label)
              ? navigationTab(label)
              : find.text(label);
          await tester.ensureVisible(target);
          await tester.tap(target);
          await tester.pumpAndSettle();
        }

        Future<void> back() async {
          await tester.tap(find.bySemanticsLabel('返回').first);
          await tester.pumpAndSettle();
        }

        await capture('inbox');
        await tap('陈默');
        await capture('reading');
        await tap('回信');
        await capture('compose');
        await tester.tap(find.bySemanticsLabel('添加图片或附件'));
        await tester.pumpAndSettle();
        await capture('attachment-sheet');
        await tester.tap(find.bySemanticsLabel('关闭').first);
        await tester.pumpAndSettle();
        await back();
        await tap('笔友');
        await capture('penpals');
        await tap('陈默');
        await capture('penpal-detail');
        await tap('已发送');
        await capture('penpal-history-sent');
        await tap('已接收');
        await tester.tap(find.bySemanticsLabel('编辑笔友'));
        await tester.pumpAndSettle();
        await capture('penpal-edit-existing');
        await back();
        await back();
        await tap('添加');
        await capture('penpal-edit');
        await back();
        await tap('我的');
        await capture('profile');
        await tap('草稿箱');
        await capture('drafts');
        await back();
        await tap('邮箱账号与同步设置');
        await capture('settings');
        await back();
        await tap('重新绑定 / 切换账号');
        await capture('bind');
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }
}
