import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design.dart';

const _paper = Color(0xFFFDFCFB);

/// Variant A from the supplied prototype: drop, rebound, then gently float.
class ReceivedLettersPrompt extends StatefulWidget {
  const ReceivedLettersPrompt({
    super.key,
    required this.count,
    required this.onOpen,
    required this.onCancel,
  });

  final int count;
  final VoidCallback onOpen, onCancel;

  @override
  State<ReceivedLettersPrompt> createState() => _ReceivedLettersPromptState();
}

class _ReceivedLettersPromptState extends State<ReceivedLettersPrompt>
    with TickerProviderStateMixin {
  late final AnimationController _landing, _floating;
  late final Animation<double> _copy;
  late final Listenable _motion;
  bool? _reduceMotion;

  @override
  void initState() {
    super.initState();
    _landing =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 1150),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && _reduceMotion == false) {
            _floating.repeat();
          }
        });
    _floating = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    );
    _copy = _landing.drive(
      CurveTween(curve: const Interval(.2, .85, curve: Curves.easeOut)),
    );
    _motion = Listenable.merge([_landing, _floating]);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion == reduce) return;
    _reduceMotion = reduce;
    if (reduce) {
      _landing.value = 1;
      _floating.stop();
      _floating.value = 0;
    } else if (_landing.isCompleted) {
      _floating.repeat();
    } else {
      _landing.forward();
    }
  }

  @override
  void dispose() {
    _landing.dispose();
    _floating.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasMail = widget.count > 0;
    final title = hasMail ? '收到 ${widget.count} 封来信' : '暂无未读来信';
    return BlockSemantics(
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        namesRoute: true,
        label: title,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape): widget.onCancel,
          },
          child: FocusScope(
            autofocus: true,
            child: Material(
              color: _paper,
              child: Column(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 32,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                ExcludeSemantics(
                                  child: RepaintBoundary(
                                    child: CustomPaint(
                                      size: const Size(210, 168),
                                      painter: _EnvelopePainter(
                                        _landing,
                                        _floating,
                                        _motion,
                                        p.ink,
                                        p.accent,
                                        hasMail,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 24),
                                FadeTransition(
                                  opacity: _copy,
                                  child: Column(
                                    children: [
                                      Text(
                                        title,
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w500,
                                          color: p.ink,
                                          height: 1.5,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        hasMail
                                            ? '这些未读来信，等你慢慢拆开'
                                            : '信箱已经查看完，稍后再来看看',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: p.secondary,
                                          height: 1.6,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 36),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 12,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    if (hasMail)
                                      FilledButton(
                                        onPressed: widget.onOpen,
                                        style: FilledButton.styleFrom(
                                          backgroundColor: p.ink,
                                          foregroundColor: _paper,
                                          minimumSize: const Size(148, 48),
                                          shape: const StadiumBorder(),
                                        ),
                                        child: const Text('拆开第一封'),
                                      ),
                                    OutlinedButton(
                                      onPressed: widget.onCancel,
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: p.secondary,
                                        minimumSize: const Size(88, 48),
                                        side: BorderSide(
                                          color: p.muted.withValues(alpha: .3),
                                        ),
                                        shape: const StadiumBorder(),
                                      ),
                                      child: Text(hasMail ? '取消' : '返回信箱'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    child: Text(
                      '演示同步 · 根据当前未读来信展示',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: p.muted,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EnvelopePainter extends CustomPainter {
  _EnvelopePainter(
    this.landing,
    this.floating,
    Listenable motion,
    this.ink,
    this.accent,
    this.hasMail,
  ) : super(repaint: motion);

  final Animation<double> landing, floating;
  final Color ink, accent;
  final bool hasMail;

  // The original prototype's 0%, 45%, 70%, 100% landing poses.
  double pose(List<double> values) {
    const stops = [0.0, .45, .7, 1.0];
    for (var i = 1; i < stops.length; i++) {
      if (landing.value <= stops[i]) {
        final t = Curves.easeOut.transform(
          (landing.value - stops[i - 1]) / (stops[i] - stops[i - 1]),
        );
        return values[i - 1] + (values[i] - values[i - 1]) * t;
      }
    }
    return values.last;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = landing.value;
    final float = (1 - math.cos(floating.value * math.pi * 2)) / 2;
    final opacity = (t / .45).clamp(0.0, 1.0);
    canvas.save();
    canvas.scale(size.width / 200, size.height / 160);

    final guide = Paint()
      ..color = ink.withValues(alpha: .16 * opacity)
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;
    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(96, 4, 8, 42));
    for (var y = -54.0; y < 46; y += 10) {
      final offset = (1 - t) * 60;
      canvas.drawLine(
        Offset(100, y + offset),
        Offset(100, y + offset + 4),
        guide,
      );
    }
    canvas.restore();

    final shadowWidth = 44 * pose([.2, 1.08, .92, 1]) * (1 - .16 * float);
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(100, 142),
        width: shadowWidth * 2,
        height: 7,
      ),
      Paint()..color = ink.withValues(alpha: .08 * opacity * (1 - .45 * float)),
    );

    canvas.save();
    canvas.translate(100, 90 + pose([-72, 8, -4, 0]) - 6 * float);
    canvas.rotate(pose([-7, 2, -1, 0]) * math.pi / 180);
    canvas.scale(pose([.94, 1.02, .99, 1]), pose([.94, .97, 1.01, 1]));
    canvas.translate(-100, -90);
    final stroke = Paint()
      ..color = ink.withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final envelope = RRect.fromRectAndRadius(
      const Rect.fromLTWH(48, 60, 104, 66),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      envelope,
      Paint()..color = _paper.withValues(alpha: opacity),
    );
    canvas.drawRRect(envelope, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(49, 62)
        ..lineTo(100, 98)
        ..lineTo(151, 62),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(51, 123)
        ..lineTo(82, 93)
        ..moveTo(149, 123)
        ..lineTo(118, 93),
      Paint()
        ..color = ink.withValues(alpha: .28 * opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round,
    );
    if (hasMail) {
      final dot = ((t - .826) / .174).clamp(0.0, 1.0);
      canvas.drawCircle(
        const Offset(152, 58),
        6,
        Paint()..color = _paper.withValues(alpha: opacity),
      );
      canvas.drawCircle(
        const Offset(152, 58),
        3.5 * dot * (1 - .25 * float),
        Paint()..color = accent.withValues(alpha: dot * (1 - .65 * float)),
      );
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_EnvelopePainter oldDelegate) =>
      landing != oldDelegate.landing ||
      floating != oldDelegate.floating ||
      ink != oldDelegate.ink ||
      accent != oldDelegate.accent ||
      hasMail != oldDelegate.hasMail;
}
