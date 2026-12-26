import 'package:flutter/material.dart';

class CrayonTick extends StatelessWidget {
  const CrayonTick({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _TickPainter(color));
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width * .2, size.height * .5)
      ..lineTo(size.width * .42, size.height * .72)
      ..lineTo(size.width * .8, size.height * .28);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter oldDelegate) => color != oldDelegate.color;
}

/// A transparent, double-stroke emphasis mark from the supplied prototype.
class CrayonOutline extends StatelessWidget {
  const CrayonOutline({
    super.key,
    required this.child,
    required this.color,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    this.strokeWidth = 1.6,
  });

  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _CrayonOutlinePainter(color, strokeWidth),
    child: Padding(padding: padding, child: child),
  );
}

class CrayonLabel extends StatelessWidget {
  const CrayonLabel(
    this.text, {
    super.key,
    required this.color,
    this.textColor,
    this.fontSize = 11,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
  });

  final String text;
  final Color color;
  final Color? textColor;
  final double fontSize;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => CrayonOutline(
    color: color,
    padding: padding,
    child: Text(
      text,
      style: TextStyle(
        fontSize: fontSize,
        height: 1.15,
        fontWeight: FontWeight.w500,
        color: textColor ?? color,
      ),
    ),
  );
}

class _CrayonOutlinePainter extends CustomPainter {
  _CrayonOutlinePainter(this.color, this.strokeWidth);
  final Color color;
  final double strokeWidth;

  static final _outline = Path()
    ..moveTo(10, 5)
    ..cubicTo(24, 2, 44, 2, 56, 5)
    ..cubicTo(63, 7, 63, 16, 54, 19)
    ..cubicTo(40, 22, 18, 22, 6, 18)
    ..cubicTo(0, 16, 1, 7, 14, 4);
  static final _echo = _dashedOutline();

  static Path _dashedOutline() {
    final metric = _outline.computeMetrics().first;
    const pattern = [9.0, 2.0, 14.0, 2.0];
    final result = Path();
    var offset = 0.0;
    var segment = 0;
    while (offset < metric.length) {
      final end = (offset + pattern[segment % pattern.length]).clamp(
        0.0,
        metric.length,
      );
      if (segment.isEven) {
        result.addPath(metric.extractPath(offset, end), Offset.zero);
      }
      offset = end;
      segment++;
    }
    return result;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    // Scale the geometry, not the pen: large actions keep the same fine line.
    final scale = Matrix4.diagonal3Values(
      size.width / 64,
      size.height / 23,
      1,
    ).storage;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = strokeWidth
      ..color = color.withValues(alpha: .78);
    canvas.drawPath(_outline.transform(scale), paint);
    canvas.save();
    canvas.translate(.7, .5);
    paint
      ..strokeWidth = strokeWidth * .5
      ..color = color.withValues(alpha: .32);
    canvas.drawPath(_echo.transform(scale), paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CrayonOutlinePainter oldDelegate) =>
      color != oldDelegate.color || strokeWidth != oldDelegate.strokeWidth;
}
