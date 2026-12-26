import 'package:flutter/cupertino.dart';

enum AppPageMotion { tabs, push, pop, present, dismiss, none }

/// Directional navigation with a shared, non-overshooting easing curve.
class ApplePageSwitcher extends StatefulWidget {
  const ApplePageSwitcher({
    super.key,
    required this.pageKey,
    required this.child,
    this.motion = AppPageMotion.push,
    this.backgroundColor = CupertinoColors.white,
  });

  final Object pageKey;
  final Widget child;
  final AppPageMotion motion;
  final Color backgroundColor;

  @override
  State<ApplePageSwitcher> createState() => _ApplePageSwitcherState();
}

class _ApplePageSwitcherState extends State<ApplePageSwitcher>
    with SingleTickerProviderStateMixin {
  static const _navigationDuration = Duration(milliseconds: 280);
  late final AnimationController _controller;
  late final CurvedAnimation _position;
  late final CurvedAnimation _fade;
  late final Animation<double> _opacity;
  late _PageEntry _current;
  _PageEntry? _previous;
  AppPageMotion _motion = AppPageMotion.push;
  bool _singlePage = false;
  bool _reversing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      value: 1,
      duration: _navigationDuration,
    )..addStatusListener(_finished);
    // Use the same deceleration on entry and exit, without a speed spike or
    // spring overshoot. Reversing the controller must also reverse the curve.
    _position = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeOutCubic.flipped,
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _opacity = Tween<double>(begin: .92, end: 1).animate(_fade);
    _current = _PageEntry(widget.child);
  }

  void _finished(AnimationStatus status) {
    final finished = _reversing
        ? status == AnimationStatus.dismissed
        : status == AnimationStatus.completed;
    if (finished && _previous != null) setState(() => _previous = null);
  }

  bool get _skipAnimation =>
      MediaQuery.disableAnimationsOf(context) ||
      !TickerMode.valuesOf(context).enabled;

  @override
  void didUpdateWidget(ApplePageSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageKey == widget.pageKey) {
      _current.child = widget.child;
      return;
    }
    // Tabs only fade in place. Opening a detail during that fade should still
    // slide normally, rather than randomly losing its direction for 300 ms.
    final interrupted = _controller.isAnimating && !_singlePage;
    _controller.stop();
    _motion = widget.motion;
    _singlePage = interrupted || _motion == AppPageMotion.tabs;
    _reversing =
        !_singlePage &&
        (_motion == AppPageMotion.pop || _motion == AppPageMotion.dismiss);
    _previous = _singlePage ? null : _current;
    _current = _PageEntry(widget.child);
    _controller.duration = _singlePage
        ? Duration(milliseconds: interrupted ? 120 : 160)
        : _motion == AppPageMotion.present || _motion == AppPageMotion.dismiss
        ? const Duration(milliseconds: 300)
        : _navigationDuration;
    _controller.reverseDuration = const Duration(milliseconds: 240);
    if (_skipAnimation || _motion == AppPageMotion.none) {
      _completeImmediately();
    } else if (_reversing) {
      _controller.reverse(from: 1);
    } else {
      _controller.forward(from: 0);
    }
  }

  void _completeImmediately() {
    _controller.stop();
    _previous = null;
    _controller.value = _reversing ? 0 : 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_skipAnimation) _completeImmediately();
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_finished);
    _position.dispose();
    _fade.dispose();
    _controller.dispose();
    super.dispose();
  }

  Widget _page(_PageEntry entry, {required bool active}) {
    final vertical =
        _motion == AppPageMotion.present || _motion == AppPageMotion.dismiss;
    final underneath = !_singlePage && (active == _reversing);
    final content = RepaintBoundary(
      key: entry.contentKey,
      child: ColoredBox(color: widget.backgroundColor, child: entry.child),
    );
    final position = underneath
        ? Tween<Offset>(
            begin: Offset.zero,
            end: vertical ? Offset.zero : const Offset(-.25, 0),
          )
        : Tween<Offset>(
            begin: vertical ? const Offset(0, 1) : const Offset(1, 0),
            end: Offset.zero,
          );
    final Widget transition = _singlePage
        ? FadeTransition(opacity: _opacity, child: content)
        : SlideTransition(
            position: position.animate(_position),
            textDirection: Directionality.of(context),
            child: content,
          );
    return KeyedSubtree(
      key: ObjectKey(entry),
      child: IgnorePointer(
        ignoring: !active,
        child: ExcludeFocus(
          excluding: !active,
          child: ExcludeSemantics(
            excluding: !active,
            child: TickerMode(enabled: active, child: transition),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final incoming = _page(_current, active: true);
    final outgoing = _previous == null
        ? null
        : _page(_previous!, active: false);
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: _reversing ? [incoming, ?outgoing] : [?outgoing, incoming],
      ),
    );
  }
}

class _PageEntry {
  _PageEntry(this.child);

  Widget child;
  // Keep editor state when a page changes between foreground/background roles
  // or between horizontal navigation and a fullscreen dialog transition.
  final contentKey = GlobalKey();
}
