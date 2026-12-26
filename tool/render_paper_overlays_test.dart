// flutter test tool/render_paper_overlays_test.dart
// Render actual Flutter overlays with demo data, without packaging the app.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/design.dart';
import 'package:email_friend/ui/mail_list.dart';
import 'package:email_friend/ui/paper_overlays.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/support/memory_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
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
      'render prototype overlays in ${palette.id}',
      (tester) async {
        final previousShadows = debugDisableShadows;
        debugDisableShadows = false;
        try {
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
            expect(
              tester.takeException(),
              isNull,
              reason: '${palette.id}/$name',
            );
            final boundary =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            await tester.runAsync(() async {
              final directory = Directory(
                'build/previews/overlays/${palette.id}',
              );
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

          await tester.longPress(find.widgetWithText(MailListRow, '陈默'));
          await tester.pumpAndSettle();
          await capture('quick-menu');
          await tester.tap(
            find.descendant(
              of: find.byType(MailQuickMenu),
              matching: find.bySemanticsLabel('移出'),
            ),
          );
          await tester.pumpAndSettle();
          await capture('fold-confirmation');
          await tester.tap(find.text('取消'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('写信'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('选笔友'));
          await tester.pumpAndSettle();
          await capture('penpal-picker');
          await tester.tap(find.bySemanticsLabel('关闭'));
          await tester.pumpAndSettle();
          await tester.pumpWidget(const SizedBox());
          c.dispose();
        } finally {
          debugDisableShadows = previousShadows;
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }
}
