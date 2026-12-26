import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The supplied SVG prototype's 390 × 844 stage, rendered without a WebView.
class PaperPlaneSendTransition extends StatefulWidget {
  const PaperPlaneSendTransition({
    super.key,
    required this.sending,
    required this.background,
    required this.child,
    required this.onNotice,
    required this.onCompleted,
  });

  final bool sending;
  final Widget background, child;
  final VoidCallback onNotice, onCompleted;

  @override
  State<PaperPlaneSendTransition> createState() =>
      _PaperPlaneSendTransitionState();
}

class _PaperPlaneSendTransitionState extends State<PaperPlaneSendTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _noticed = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..addListener(_tick);
  }

  void _tick() {
    if (!_noticed && _controller.value >= .94) {
      _noticed = true;
      widget.onNotice();
    }
    if (_controller.isCompleted) widget.onCompleted();
  }

  @override
  void didUpdateWidget(PaperPlaneSendTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.sending && !oldWidget.sending) {
      _start();
    }
  }

  void _start() {
    _started = true;
    _noticed = false;
    if (MediaQuery.disableAnimationsOf(context)) {
      // Avoid calling the parent's navigation callback during its build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.value = 1;
      });
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.sending && !_started) {
      _start();
    } else if (widget.sending && MediaQuery.disableAnimationsOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_controller.isCompleted) _controller.value = 1;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: widget.sending,
    child: ExcludeFocus(
      excluding: widget.sending,
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final p = _controller.value;
          final viewFade = 1 - _out(_segment(p, .02, .18));
          return ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (widget.sending) widget.background,
                _ComposeProgress(
                  progress: p,
                  child: Transform.scale(
                    scale: _lerp(1, .94, 1 - viewFade),
                    child: Opacity(
                      opacity: viewFade,
                      child: ColoredBox(
                        color: widget.sending
                            ? const Color(0xFFFFFDF9)
                            : Colors.transparent,
                        child: child,
                      ),
                    ),
                  ),
                ),
                if (widget.sending)
                  Positioned.fill(
                    child: ExcludeSemantics(
                      child: CustomPaint(painter: PaperPlanePainter(p)),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _ComposeProgress extends InheritedWidget {
  const _ComposeProgress({required this.progress, required super.child});
  final double progress;

  @override
  bool updateShouldNotify(_ComposeProgress oldWidget) =>
      progress != oldWidget.progress;
}

/// The letter text fades faster than the editor chrome in the prototype.
class PaperPlaneComposeBody extends StatelessWidget {
  const PaperPlaneComposeBody({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p =
        context
            .dependOnInheritedWidgetOfExactType<_ComposeProgress>()
            ?.progress ??
        0;
    return Opacity(opacity: 1 - _out(_segment(p, 0, .16)), child: child);
  }
}

/// Kept above the page switcher so the notice survives the completed flight.
class PaperPlaneSentNotice extends StatelessWidget {
  const PaperPlaneSentNotice({super.key, required this.recipient});

  final String recipient;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 350),
    tween: Tween(begin: 0, end: 1),
    curve: const Cubic(.22, 1, .36, 1),
    builder: (context, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(
        offset: Offset(0, -12 * (1 - value)),
        child: child,
      ),
    ),
    child: Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xE62D2A26),
          borderRadius: BorderRadius.circular(99),
          boxShadow: const [
            BoxShadow(
              color: Color(0x29483C30),
              offset: Offset(0, 8),
              blurRadius: 20,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CustomPaint(
              size: Size(14, 14),
              painter: _NoticeIconPainter(),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '信件已寄往 $recipient',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFFF7F4F0),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _NoticeIconPainter extends CustomPainter {
  const _NoticeIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(
      Path()
        ..moveTo(22, 2)
        ..lineTo(11, 13)
        ..moveTo(22, 2)
        ..lineTo(15, 22)
        ..lineTo(11, 13)
        ..lineTo(2, 9)
        ..close(),
      Paint()
        ..color = const Color(0xFFF7F4F0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NoticeIconPainter oldDelegate) => false;
}

double _segment(double p, double start, double end) =>
    ((p - start) / (end - start)).clamp(0.0, 1.0);
double _lerp(double a, double b, double t) => a + (b - a) * t;
double _out(double t) => 1 - math.pow(1 - t, 3).toDouble();
double _inOut(double t) =>
    t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3).toDouble() / 2;

// Shared vertices preserve the prototype's four-face topology at every frame.
// Order: nose, left wing, right wing, left keel, right keel, spine tail.
const _flat = [
  Offset(0, -195),
  Offset(-142, 195),
  Offset(142, 195),
  Offset(-142, 195),
  Offset(142, 195),
  Offset(0, 195),
];
const _fold = [
  Offset(0, -182),
  Offset(-112, 162),
  Offset(112, 162),
  Offset(-32, 174),
  Offset(32, 174),
  Offset(0, 176),
];
const _plane = [
  Offset(0, -162),
  Offset(-118, 92),
  Offset(118, 92),
  Offset(-26, 128),
  Offset(26, 128),
  Offset(0, 102),
];

class PaperPlanePainter extends CustomPainter {
  const PaperPlanePainter(this.progress);

  final double progress;
  static final _trail = Path()
    ..moveTo(195, 422)
    ..cubicTo(218, 320, 286, 210, 425, -20);
  static final _trailMetric = _trail.computeMetrics().single;

  Path _polygon(List<Offset> points) => Path()..addPolygon(points, true);

  void _face(
    Canvas canvas,
    List<Offset> points,
    Color start,
    Color end,
    Alignment from,
    Alignment to,
    double edgeAlpha,
  ) {
    final path = _polygon(points);
    final bounds = path.getBounds();
    // The first frame has degenerate wings, as in the original SVG.
    if (bounds.isEmpty) return;
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          from.withinRect(const Rect.fromLTWH(0, 0, 1, 1)),
          to.withinRect(const Rect.fromLTWH(0, 0, 1, 1)),
          [start, end],
          null,
          TileMode.clamp,
          // SVG gradients use objectBoundingBox coordinates, including the
          // nonuniform transform of diagonal gradients on tall triangles.
          Float64List.fromList([
            bounds.width,
            0,
            0,
            0,
            0,
            bounds.height,
            0,
            0,
            0,
            0,
            1,
            0,
            bounds.left,
            bounds.top,
            0,
            1,
          ]),
        ),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF483C30).withValues(alpha: edgeAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .6
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress.clamp(0.0, 1.0);
    if (p <= .004) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // SVG's default xMidYMid meet, including on short or wide screens.
    final fit = math.min(size.width / 390, size.height / 844);
    canvas.translate(
      (size.width - 390 * fit) / 2,
      (size.height - 844 * fit) / 2,
    );
    canvas.scale(fit);

    final flyRaw = _segment(p, .55, 1);
    final fly = flyRaw * flyRaw;
    final pre = _inOut(_segment(p, .48, .62));
    final u = 1 - fly;
    final cx =
        u * u * u * 195 +
        3 * u * u * fly * 218 +
        3 * u * fly * fly * 286 +
        fly * fly * fly * 425;
    final cy =
        u * u * u * 422 +
        3 * u * u * fly * 320 +
        3 * u * fly * fly * 210 -
        fly * fly * fly * 20;
    final rotation = _lerp(0, 26, _out(_segment(p, .35, .62))) + 14 * flyRaw;
    final scale = p < .55
        ? _lerp(1.06, .80, _inOut(_segment(p, 0, .55)))
        : _lerp(.80, .09, fly);
    final a = p < .25 ? _flat : _fold;
    final b = p < .25 ? _fold : _plane;
    final t = p < .25
        ? _inOut(_segment(p, 0, .25))
        : _inOut(_segment(p, .25, .55));
    final vertices = List.generate(6, (i) => Offset.lerp(a[i], b[i], t)!);
    final [nose, left, right, keelL, keelR, tail] = vertices;

    if (p >= .55) _paintTrail(canvas, p);

    final shadowX = 18 * _segment(p, .1, .55) + 86 * flyRaw;
    final shadowY = _lerp(8, 34, _segment(p, .1, .55)) + 112 * flyRaw;
    final shadowScale = scale * _lerp(1, 1.32, flyRaw);
    final shadowBlur = _lerp(8, 16, _segment(p, .1, .55)) + 22 * flyRaw;
    final shadowOpacity = p < .55
        ? _lerp(.10, .24, _segment(p, .05, .55))
        : _lerp(.24, 0, _out(flyRaw));
    canvas.save();
    canvas.translate(cx + shadowX, cy + shadowY);
    canvas.rotate((rotation + 3) * math.pi / 180);
    canvas.scale(shadowScale);
    canvas.drawPath(
      _polygon([nose, right, keelR, tail, keelL, left]),
      Paint()
        ..color = const Color(0xFF483C30).withValues(alpha: shadowOpacity)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadowBlur),
    );
    canvas.restore();

    final opacity = p < .86 ? 1.0 : 1 - _segment(p, .86, 1);
    canvas.save();
    canvas.translate(cx, cy + math.sin(pre * math.pi) * 14);
    canvas.rotate(rotation * math.pi / 180);
    canvas.scale(scale);
    canvas.saveLayer(
      const Rect.fromLTRB(-144, -197, 144, 197),
      Paint()..color = Color.fromRGBO(255, 255, 255, opacity),
    );
    _face(
      canvas,
      [nose, keelL, tail],
      const Color(0xFFE6DFD5),
      const Color(0xFFDBD2C6),
      Alignment.centerLeft,
      Alignment.centerRight,
      .06,
    );
    _face(
      canvas,
      [nose, tail, keelR],
      const Color(0xFFDBD2C6),
      const Color(0xFFCEC4B7),
      Alignment.centerRight,
      Alignment.centerLeft,
      .06,
    );
    _face(
      canvas,
      [nose, left, keelL],
      const Color(0xFFFFFDF9),
      const Color(0xFFF3EEE6),
      Alignment.topLeft,
      Alignment.bottomRight,
      .08,
    );
    _face(
      canvas,
      [nose, keelR, right],
      const Color(0xFFF3EEE6),
      const Color(0xFFE6DFD5),
      Alignment.topRight,
      Alignment.bottomLeft,
      .08,
    );
    final crease = _out(_segment(p, .08, .45));
    for (final (end, alpha, width) in [
      (tail, .16 * crease, 1.0),
      (keelL, .10 * crease * .85, .8),
      (keelR, .12 * crease * .95, .8),
    ]) {
      canvas.drawLine(
        nose,
        end,
        Paint()
          ..color = const Color(0xFF483C30).withValues(alpha: alpha)
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();
    canvas.restore();
    canvas.restore();
  }

  void _paintTrail(Canvas canvas, double p) {
    final reveal = _segment(p, .55, .94);
    final opacity = .48 * (1 - _segment(p, .88, 1));
    final offset = (1 - reveal) * _trailMetric.length;
    final paint = Paint()
      ..color = const Color(0xFF7B7469).withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, (1 - reveal) * 844, 390, 844));
    for (
      double start = -(offset % 10);
      start < _trailMetric.length;
      start += 10
    ) {
      if (start + 4 > 0) {
        canvas.drawPath(
          _trailMetric.extractPath(math.max(0, start), start + 4),
          paint,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PaperPlanePainter oldDelegate) =>
      oldDelegate.progress != progress;
}
