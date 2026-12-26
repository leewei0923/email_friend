import 'package:email_friend/ui/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

class _CountingPainter extends CustomPainter {
  _CountingPainter(this.delegate);
  final CustomPainter delegate;
  int paints = 0;

  @override
  void paint(Canvas canvas, Size size) {
    paints++;
    delegate.paint(canvas, size);
  }

  @override
  bool shouldRepaint(_CountingPainter oldDelegate) =>
      delegate != oldDelegate.delegate;
}

void main() {
  testWidgets(
    'typing and child animation leave the static backdrop untouched',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: PhoneSurface(
            palette: palettes.first,
            child: Column(
              children: [
                MailField(controller: controller, hint: '写信'),
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(),
                ),
              ],
            ),
          ),
        ),
      );
      final background = tester.renderObject<RenderCustomPaint>(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint && widget.painter is PastelCanvasPainter,
        ),
      );
      final counter = _CountingPainter(background.painter!);
      background.painter = counter;
      await tester.pump();
      final initial = counter.paints;
      expect(initial, greaterThan(0));
      await tester.enterText(find.byType(TextField), '信');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.enterText(find.byType(TextField), '信件');
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        counter.paints,
        initial,
        reason:
            'Input, cursor and loading animation must not repaint the backdrop',
      );
      expect(controller.text, '信件');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
