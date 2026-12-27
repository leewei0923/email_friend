import 'dart:io';

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/data/storage.dart';
import 'package:email_friend/ui/compose_history_preview.dart';
import 'package:email_friend/ui/design.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/memory_store.dart';

class _CountingController extends MailController {
  _CountingController() : super(MemoryStore());

  int historyReads = 0;

  @override
  List<Json> get letters {
    historyReads++;
    return super.letters;
  }
}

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

final _window = find.byKey(const ValueKey('compose-history-window'));
final _handle = find.text('历史来往');

Future<_CountingController> _boot(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 700));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final c = _CountingController();
  await c.initialize(
    seedJson: File('test/fixtures/seed.json').readAsStringSync(),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: PhoneSurface(
        palette: palettes.first,
        child: ComposeHistoryPreview(
          controller: c,
          recipient: 'chenmo@gmail.com',
          onClose: () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return c;
}

void main() {
  testWidgets(
    'mouse follows the first pixel without waiting for a pan threshold',
    (tester) async {
      await _boot(tester);
      final origin = tester.getTopLeft(_window);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(_handle));
      await mouse.down(tester.getCenter(_handle));
      await mouse.moveBy(const Offset(-1, -1));
      await tester.pump();
      expect(tester.getTopLeft(_window), origin + const Offset(-1, -1));
      await mouse.up();
      await mouse.removePointer();
    },
  );

  testWidgets(
    'mouse bursts retain all motion without rebuilding or repainting history',
    (tester) async {
      final c = await _boot(tester);
      final paint = tester.renderObject<RenderCustomPaint>(
        find
            .descendant(
              of: find.byType(ComposeHistoryPreview),
              matching: find.byWidgetPredicate(
                (w) => w is CustomPaint && w.painter != null,
              ),
            )
            .first,
      );
      final counter = _CountingPainter(paint.painter!);
      paint.painter = counter;
      await tester.pump();
      final paints = counter.paints;
      final reads = c.historyReads;
      final origin = tester.getTopLeft(_window);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(_handle));
      await mouse.down(tester.getCenter(_handle));
      for (var frame = 1; frame <= 5; frame++) {
        // Several mouse events commonly arrive between two display frames.
        for (var event = 0; event < 10; event++) {
          await mouse.moveBy(const Offset(-2, -2));
        }
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          tester.getTopLeft(_window),
          origin + Offset(-20.0 * frame, -20.0 * frame),
        );
      }
      expect(
        c.historyReads,
        reads,
        reason: 'Moving the window must not requery or sort mail.',
      );
      expect(
        counter.paints,
        paints,
        reason: 'The history surface should move as a cached layer.',
      );
      await mouse.up();
      await mouse.removePointer();
    },
  );

  testWidgets(
    'mouse drag resumes correctly after cancellation and at window boundaries',
    (tester) async {
      await _boot(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(_handle));
      await mouse.down(tester.getCenter(_handle));
      await mouse.moveBy(const Offset(-1500, -1500));
      await tester.pump();
      expect(tester.getTopLeft(_window), Offset.zero);
      await mouse.cancel();
      await mouse.down(tester.getCenter(_handle));
      await mouse.moveBy(const Offset(35, 40));
      await tester.pump();
      expect(tester.getTopLeft(_window), const Offset(35, 40));
      await mouse.up();
      await mouse.removePointer();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('secondary mouse button does not drag or expand the window', (
    tester,
  ) async {
    await _boot(tester);
    await tester.tap(find.byTooltip('收起历史小窗'));
    await tester.pumpAndSettle();
    final origin = tester.getTopLeft(_window);
    final mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await mouse.addPointer(
      location: tester.getCenter(find.byTooltip('展开历史小窗')),
    );
    await mouse.down(tester.getCenter(find.byTooltip('展开历史小窗')));
    await mouse.moveBy(const Offset(-30, -30));
    await mouse.up();
    await tester.pump();
    expect(tester.getTopLeft(_window), origin);
    expect(tester.getSize(_window), const Size(44, 64));
    await mouse.removePointer();
  });

  testWidgets('release docks to the nearest edge while preserving height', (
    tester,
  ) async {
    final c = await _boot(tester);
    final reads = c.historyReads;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(_handle));
    final origin = tester.getTopLeft(_window);
    await mouse.down(tester.getCenter(_handle));
    await mouse.moveBy(const Offset(-80, -70));
    await tester.pump();
    expect(tester.getTopLeft(_window), origin + const Offset(-80, -70));
    await mouse.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(_window).right, 800);
    expect(tester.getTopLeft(_window).dy, origin.dy - 70);
    await mouse.down(tester.getCenter(_handle));
    await mouse.moveBy(const Offset(-430, -30));
    await mouse.up();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(_window), Offset(0, origin.dy - 100));
    expect(
      c.historyReads,
      reads,
      reason: 'Docking must retain the fast drag path.',
    );
    await mouse.removePointer();
  });

  testWidgets('compact tab stays docked and expands on the same side', (
    tester,
  ) async {
    await _boot(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(_handle));
    await mouse.down(tester.getCenter(_handle));
    await mouse.moveBy(const Offset(-600, -120));
    await mouse.up();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('收起历史小窗'));
    await tester.pumpAndSettle();
    expect(tester.getSize(_window), const Size(44, 64));
    expect(tester.getRect(_window).left, 0);
    final compact = find.byTooltip('展开历史小窗');
    await mouse.down(tester.getCenter(compact));
    await mouse.moveBy(const Offset(600, -30));
    await mouse.up();
    await tester.pumpAndSettle();
    expect(tester.getSize(_window), const Size(44, 64));
    expect(tester.getRect(_window).right, 800);
    await tester.tap(compact);
    await tester.pumpAndSettle();
    expect(tester.getSize(_window).width, 288);
    expect(tester.getRect(_window).right, 800);
    await tester.binding.setSurfaceSize(const Size(600, 500));
    await tester.pumpAndSettle();
    expect(tester.getRect(_window).right, 600);
    expect(tester.getRect(_window).bottom, lessThanOrEqualTo(500));
    await mouse.removePointer();
    expect(tester.takeException(), isNull);
  });
}
