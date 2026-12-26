// flutter test tool/render_mock_mail_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/support/memory_store.dart';
import '../test/support/navigation.dart';

void main() {
  testWidgets('render expanded mock mail', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final font = File('C:/Windows/Fonts/msyh.ttc');
    if (font.existsSync()) {
      await (FontLoader('Microsoft YaHei')..addFont(
            Future.value(ByteData.sublistView(font.readAsBytesSync())),
          ))
          .load();
    }
    final c = MailController(MemoryStore());
    await c.initialize(seedJson: File('assets/seed.json').readAsStringSync());
    await c.importDemoData();
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MyApp(controller: c),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> capture(String name) async {
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory('build/previews/mock').create(recursive: true);
        await File(
          'build/previews/mock/$name.png',
        ).writeAsBytes(png!.buffer.asUint8List());
        image.dispose();
      });
    }

    await capture('inbox');
    await tester.tap(navigationTab('笔友'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('陈默'));
    await tester.pumpAndSettle();
    await capture('received');
    await tester.tap(find.text('已发送'));
    await tester.pumpAndSettle();
    await capture('sent');
  });
}
