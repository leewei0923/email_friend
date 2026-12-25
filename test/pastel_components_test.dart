import 'dart:ui' show Tristate;

import 'package:email_friend/ui/design.dart';
import 'package:flutter/material.dart';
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
        Tristate.isTrue,
      );
      expect(controller.text, '纸上见', reason: 'Repainting must preserve input');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
