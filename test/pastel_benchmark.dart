// Run before/after with the same renderer and machine. These timings measure
// this drawing workload, not application FPS or release-mode performance.
// flutter test --platform chrome test/pastel_benchmark.dart
import 'dart:ui' as ui;

import 'package:email_friend/ui/design.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('measure repeated pastel outlines and texture rasterization', (
    tester,
  ) async {
    await tester.runAsync(() async {
      const shape = PastelBorder();
      final clock = Stopwatch()..start();
      for (var i = 0; i < 500; i++) {
        final path = shape.getOuterPath(const ui.Rect.fromLTWH(0, 0, 358, 80));
        expect(path.getBounds().width, greaterThan(350));
      }
      clock.stop();
      debugPrint('PASTEL_BENCH outline_500_us=${clock.elapsedMicroseconds}');

      clock.reset();
      clock.start();
      for (var i = 0; i < 12; i++) {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        PastelCanvasPainter(
          palettes.first,
        ).paint(canvas, const ui.Size(390, 844));
        final picture = recorder.endRecording();
        final image = await picture.toImage(390, 844);
        // Wait for raster work, including any deferred toImageSync textures.
        final bytes = await image.toByteData();
        expect(bytes, isNotNull);
        image.dispose();
        picture.dispose();
      }
      clock.stop();
      debugPrint('PASTEL_BENCH backdrop_12_us=${clock.elapsedMicroseconds}');
    });
  });
}
