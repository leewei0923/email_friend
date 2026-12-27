// Local visual review: flutter test tool/render_preview_test.dart
// Uses an installed system font only for rendering; no system fonts are bundled.
import '../test/support/mail.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:email_friend/main.dart';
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
  testWidgets(
    'render review images',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      final c = testController(MemoryStore());
      await c.initialize(
        seedJson: File('test/fixtures/seed.json').readAsStringSync(),
      );
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MyApp(controller: c),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> capture(String name) async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await boundary.toImage();
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          await Directory('build/previews').create(recursive: true);
          await File(
            'build/previews/$name.png',
          ).writeAsBytes(bytes.buffer.asUint8List());
          image.dispose();
        });
      }

      await capture('inbox');
      await tester.tap(find.text('陈默'));
      await tester.pumpAndSettle();
      await capture('reading');
      await tester.tap(find.text('回信'));
      await tester.pumpAndSettle();
      await capture('compose');
      await tester.tap(find.bySemanticsLabel('返回').first);
      await tester.pumpAndSettle();
      await tester.tap(navigationTab('我的'));
      await tester.pumpAndSettle();
      await capture('profile');
      await tester.pumpWidget(const SizedBox());
      await tester.binding.setSurfaceSize(null);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
