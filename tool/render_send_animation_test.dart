// Local visual review: flutter test tool/render_send_animation_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/support/memory_store.dart';

void main() {
  testWidgets('render send animation keyframes', (tester) async {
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
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MyApp(controller: c),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('写信'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'chenmo@gmail.com');
    await tester.enterText(
      find.byWidgetPredicate((w) => w is TextField && w.maxLines == 9),
      '好久没写信了。把最近的生活折成纸飞机，寄给远方的你。',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('发送'));
    await tester.pump();
    await tester.pump();
    final images = <ui.Image>[];
    var previous = 0;
    for (final ms in [0, 336, 600, 1008, 1320, 1872, 2256, 2401]) {
      await tester.pump(Duration(milliseconds: ms - previous));
      previous = ms;
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        images.add(await boundary.toImage());
      });
    }
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(const Color(0xFFECE9E3), BlendMode.src);
      for (var i = 0; i < images.length; i++) {
        canvas.drawImageRect(
          images[i],
          const Rect.fromLTWH(0, 0, 390, 844),
          Rect.fromLTWH((i % 4) * 195, (i ~/ 4) * 422, 195, 422),
          Paint(),
        );
      }
      final picture = recorder.endRecording();
      final sheet = await picture.toImage(780, 844);
      final png = await sheet.toByteData(format: ui.ImageByteFormat.png);
      await Directory('build/previews').create(recursive: true);
      await File(
        'build/previews/send-animation.png',
      ).writeAsBytes(png!.buffer.asUint8List());
      for (final image in images) {
        image.dispose();
      }
      sheet.dispose();
      picture.dispose();
    });
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
  });
}
