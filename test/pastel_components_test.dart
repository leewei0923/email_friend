import 'dart:ui' as ui;

import 'package:email_friend/ui/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/navigation.dart';

void main() {
  testWidgets(
    'textured controls preserve editing and pointer and keyboard input',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      var calls = 0;
      var enabled = false;
      var selected = 'inbox';

      await tester.pumpWidget(
        MaterialApp(
          home: PhoneSurface(
            palette: palettes.first,
            child: StatefulBuilder(
              builder: (context, setState) => Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    MailField(controller: controller, hint: '写一封信'),
                    Panel(onTap: () => calls++, child: const Text('打开信件')),
                    ActionButton('发送', kind: 'primary', onTap: () => calls++),
                    const ActionButton('正在发送', onTap: null),
                    PillToggle(
                      value: enabled,
                      label: '同步开关',
                      onChanged: (value) => setState(() => enabled = value),
                    ),
                    PastelNavigation(
                      selected: selected,
                      destinations: const [
                        PastelDestination('inbox', 'mail', '信箱'),
                        PastelDestination('penpals', 'penpals', '笔友'),
                      ],
                      onSelected: (value) => setState(() => selected = value),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(PastelNavigation),
          matching: find.byType(Text),
        ),
        findsNothing,
        reason: 'Navigation labels are accessible names, not visible captions',
      );
      await tester.tap(find.byType(TextField));
      await tester.enterText(find.byType(TextField), '纸上见');
      await tester.tap(find.text('打开信件'));
      await tester.tap(find.text('正在发送'));
      expect(calls, 1, reason: 'Disabled actions must stay inactive');

      Focus.of(tester.element(find.text('发送'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        calls,
        2,
        reason: 'The painted surface must keep keyboard activation',
      );

      await tester.tap(find.byType(PillToggle));
      await tester.pumpAndSettle();
      expect(enabled, isTrue);
      await tester.tap(navigationTab('笔友'));
      await tester.pumpAndSettle();
      expect(selected, 'penpals');
      expect(
        tester.getSemantics(navigationTab('笔友')).flagsCollection.isSelected,
        ui.Tristate.isTrue,
      );
      expect(controller.text, '纸上见', reason: 'Repainting must preserve input');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('tab selection removes the old circle on the first frame', (
    tester,
  ) async {
    final boundaryKey = GlobalKey();
    var selected = 'inbox';
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: boundaryKey,
            child: ColoredBox(
              color: Colors.white,
              child: PaletteScope(
                palette: palettes.first,
                child: SizedBox(
                  width: 300,
                  child: StatefulBuilder(
                    builder: (context, setState) => PastelNavigation(
                      selected: selected,
                      destinations: const [
                        PastelDestination('inbox', 'mail', '信箱'),
                        PastelDestination('penpals', 'penpals', '笔友'),
                        PastelDestination('profile', 'me', '我的'),
                      ],
                      onSelected: (value) => setState(() => selected = value),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Future<int?> accentPixels(int tab) => tester.runAsync(() async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      var count = 0;
      for (var y = 0; y < image.height; y++) {
        for (var x = tab * 100; x < (tab + 1) * 100; x++) {
          final offset = (y * image.width + x) * 4;
          final r = bytes!.getUint8(offset);
          final g = bytes.getUint8(offset + 1);
          final b = bytes.getUint8(offset + 2);
          if (r < 130 && g < 130 && b < 130) count++;
        }
      }
      image.dispose();
      return count;
    });
    await tester.pumpAndSettle();
    expect(await accentPixels(0), greaterThan(0));
    for (final (label, oldIndex) in [('笔友', 0), ('我的', 1), ('信箱', 2)]) {
      await tester.tap(navigationTab(label));
      await tester.pump();
      expect(
        await accentPixels(oldIndex),
        0,
        reason: 'The previous tab must not remain visually selected',
      );
      await tester.pump(const Duration(milliseconds: 80));
    }
    await tester.pumpAndSettle();
    expect(selected, 'inbox');
    expect(await accentPixels(0), greaterThan(0));
    expect(await accentPixels(1), 0);
    expect(await accentPixels(2), 0);
    expect(tester.takeException(), isNull);
  });
}
