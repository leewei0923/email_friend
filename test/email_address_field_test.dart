import 'package:email_friend/data/controller.dart';
import 'package:email_friend/ui/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget form(
  TextEditingController controller, {
  ValueChanged<String>? onChanged,
}) => MaterialApp(
  home: Scaffold(
    body: PhoneSurface(
      palette: palettes.first,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            EmailAddressField(controller: controller, onChanged: onChanged),
          ],
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'split input supports full-address paste, custom domains and clearing',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final changes = <String>[];
      await tester.pumpWidget(form(controller, onChanged: changes.add));
      final username = find.byType(TextField).at(0);
      final domain = find.byType(TextField).at(1);
      await tester.enterText(username, 'alice+notes');
      await tester.enterText(domain, 'letters.example.org');
      expect(controller.text, 'alice+notes@letters.example.org');
      expect(changes.last, controller.text);

      await tester.enterText(username, ' bob@gmail.com ');
      expect(tester.widget<TextField>(username).controller!.text, 'bob');
      expect(tester.widget<TextField>(domain).controller!.text, 'gmail.com');
      expect(controller.text, 'bob@gmail.com');
      await tester.enterText(domain, 'carol@custom.example');
      expect(tester.widget<TextField>(username).controller!.text, 'carol');
      expect(controller.text, 'carol@custom.example');

      await tester.enterText(domain, '');
      expect(controller.text, 'carol');
      expect(validEmail(controller.text), false);
      await tester.enterText(username, '');
      expect(controller.text, '');
      await tester.enterText(domain, 'qq.com');
      expect(controller.text, '@qq.com');
      expect(validEmail(controller.text), false);
      await tester.enterText(username, 'broken@@qq.com');
      expect(validEmail(controller.text), false);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('common domain picker and next key work at narrow width', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = TextEditingController(text: 'alice@custom.example');
    addTearDown(controller.dispose);
    var changed = '';
    await tester.pumpWidget(
      form(controller, onChanged: (value) => changed = value),
    );
    await tester.tap(find.byTooltip('选择常用邮箱域名'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('163.com'));
    await tester.pumpAndSettle();
    expect(controller.text, 'alice@163.com');
    expect(changed, 'alice@163.com');
    await tester.tap(find.byType(TextField).first);
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField).last).focusNode!.hasFocus,
      true,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'external selection, controller replacement and clearing refresh both parts',
    (tester) async {
      final first = TextEditingController(text: 'alice@qq.com');
      final second = TextEditingController(text: 'bob@outlook.com');
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      await tester.pumpWidget(form(first));
      first.text = 'selected@gmail.com';
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'selected',
      );
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        'gmail.com',
      );
      await tester.pumpWidget(form(second));
      first.text = 'ignored@163.com';
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'bob',
      );
      second.clear();
      await tester.pump();
      for (final field in tester.widgetList<TextField>(
        find.byType(TextField),
      )) {
        expect(field.controller!.text, isEmpty);
      }
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );
}
