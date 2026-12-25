import 'dart:math' as math;

import 'package:flutter/material.dart';

enum PaperSlipMotion { tabs, forward, backward, compose, dismissCompose }

/// Paper Slip from the prototype, played at half speed by default.
///
/// Keep the paper backdrop outside this widget so its grain stays stationary.
class PaperSlipSwitcher extends StatefulWidget {
  const PaperSlipSwitcher({
    super.key,
    required this.pageKey,
    required this.child,
    this.motion = PaperSlipMotion.forward,
    this.direction = 1,
    this.playbackRate = .5,
  }) : assert(playbackRate > 0),
       assert(direction == 1 || direction == -1);

  final Object pageKey;
  final Widget child;
  final PaperSlipMotion motion;
  final int direction;
  final double playbackRate;

  @override
  State<PaperSlipSwitcher> createState() => _PaperSlipSwitcherState();
}

class _PaperSlipSwitcherState extends State<PaperSlipSwitcher>
    with SingleTickerProviderStateMixin {
  static const _enter = Cubic(.22, 1.18, .36, 1);
  static const _exit = Cubic(.32, .72, .24, 1);
  static const _restore = Cubic(.22, 1, .36, 1);
  static const _rest = _PaperPose();
  // Page bodies are transparent over the shared paper canvas. Retire their
  // content early so it cannot show through the new page's settling animation.
  static const _outgoingEndTime = .42;
  late final AnimationController _controller;
  late Widget _current;
  Widget? _previous;
  var _serial = 0;
  var _incoming = _rest;
  var _outgoingStart = _rest;
  var _outgoingEnd = _rest;
  Curve _incomingCurve = _enter;
  Curve _outgoingCurve = _exit;
  bool _returning = false;

  Widget _layer(Widget child) => KeyedSubtree(
    key: ValueKey(_serial++),
    child: RepaintBoundary(child: child),
  );

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, value: 1)
      ..addListener(_retirePrevious);
    _current = _layer(widget.child);
  }

  void _retirePrevious() {
    if (_previous != null && _controller.value >= _outgoingEndTime) {
      setState(() => _previous = null);
    }
  }

  bool get _skipAnimation =>
      MediaQuery.disableAnimationsOf(context) ||
      !TickerMode.valuesOf(context).enabled;

  @override
  void didUpdateWidget(PaperSlipSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageKey == widget.pageKey) {
      // Preserve the active page's state during edits and theme changes.
      _current = KeyedSubtree(
        key: _current.key,
        child: RepaintBoundary(child: widget.child),
      );
      return;
    }

    // Only retain the latest outgoing page, even during rapid navigation.
    _outgoingStart = _PaperPose.lerp(
      _incoming,
      _rest,
      _incomingCurve.transform(_controller.value),
    );
    // Cancel the interrupted run before replacing its layers and timing.
    _controller.stop();
    _previous = _current;
    _current = _layer(widget.child);
    _returning =
        widget.motion == PaperSlipMotion.backward ||
        widget.motion == PaperSlipMotion.dismissCompose;
    _incomingCurve = _enter;
    _outgoingCurve = _exit;
    var milliseconds = 340;
    switch (widget.motion) {
      case PaperSlipMotion.tabs:
        _incoming = _PaperPose(
          x: .42 * widget.direction,
          angle: .8 * widget.direction,
          opacity: .35,
        );
        _outgoingEnd = _PaperPose(x: -.24 * widget.direction, opacity: 0);
      case PaperSlipMotion.forward:
        _incoming = const _PaperPose(x: 1, angle: .8, opacity: .9);
        _outgoingEnd = const _PaperPose(x: -.24, scale: .96, opacity: 0);
        _outgoingCurve = _restore;
      case PaperSlipMotion.backward:
        milliseconds = 300;
        _incoming = const _PaperPose(x: -.24, scale: .96, opacity: .75);
        _outgoingEnd = const _PaperPose(x: 1, opacity: 0);
        _incomingCurve = _restore;
      case PaperSlipMotion.compose:
        _incoming = const _PaperPose(y: 1.02, angle: .8, opacity: .9);
        _outgoingEnd = const _PaperPose(dy: 8, scale: .96, opacity: 0);
        _incomingCurve = const Cubic(.22, 1.15, .36, 1);
        _outgoingCurve = _restore;
      case PaperSlipMotion.dismissCompose:
        milliseconds = 280;
        _incoming = const _PaperPose(dy: 8, scale: .96, opacity: .75);
        _outgoingEnd = const _PaperPose(y: 1.04, opacity: 0);
        _incomingCurve = _restore;
    }
    _controller.duration = Duration(
      microseconds: (milliseconds * 1000 / widget.playbackRate).round(),
    );
    if (_skipAnimation) {
      _controller.stop();
      _controller.value = 1;
      _previous = null;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_skipAnimation) {
      _controller.stop();
      _controller.value = 1;
      _previous = null;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: LayoutBuilder(
      builder: (context, constraints) => AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          Widget paint(Widget child, _PaperPose pose, {required bool active}) =>
              KeyedSubtree(
                key: child.key,
                child: IgnorePointer(
                  ignoring: !active,
                  child: ExcludeFocus(
                    excluding: !active,
                    child: ExcludeSemantics(
                      excluding: !active,
                      child: TickerMode(
                        enabled: active,
                        child: Transform.translate(
                          offset: Offset(
                            pose.x * constraints.maxWidth,
                            pose.y * constraints.maxHeight + pose.dy,
                          ),
                          child: Transform.rotate(
                            angle: pose.angle * math.pi / 180,
                            child: Transform.scale(
                              scale: pose.scale,
                              child: Opacity(
                                opacity: pose.opacity.clamp(0, 1),
                                child: child,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
          final outgoing = _previous == null
              ? null
              : paint(
                  _previous!,
                  _PaperPose.lerp(
                    _outgoingStart,
                    _outgoingEnd,
                    _outgoingCurve.transform(
                      (_controller.value / _outgoingEndTime).clamp(0, 1),
                    ),
                  ),
                  active: false,
                );
          final incoming = paint(
            _current,
            _PaperPose.lerp(
              _incoming,
              _rest,
              _incomingCurve.transform(_controller.value),
            ),
            active: true,
          );
          return Stack(
            fit: StackFit.expand,
            children: _returning
                ? [incoming, ?outgoing]
                : [?outgoing, incoming],
          );
        },
      ),
    ),
  );
}

class _PaperPose {
  const _PaperPose({
    this.x = 0,
    this.y = 0,
    this.dy = 0,
    this.angle = 0,
    this.scale = 1,
    this.opacity = 1,
  });

  final double x, y, dy, angle, scale, opacity;

  static _PaperPose lerp(_PaperPose a, _PaperPose b, double t) {
    double mix(double start, double end) => start + (end - start) * t;
    return _PaperPose(
      x: mix(a.x, b.x),
      y: mix(a.y, b.y),
      dy: mix(a.dy, b.dy),
      angle: mix(a.angle, b.angle),
      scale: mix(a.scale, b.scale),
      opacity: mix(a.opacity, b.opacity),
    );
  }
}
