import 'package:flutter/cupertino.dart';
import 'package:flutter/scheduler.dart';

enum AppPageMotion { tabs, push, pop, present, dismiss, none }

/// Cupertino navigation over the app's existing, stationary paper canvas.
class ApplePageSwitcher extends StatefulWidget {
  const ApplePageSwitcher({
    super.key,
    required this.pageKey,
    required this.child,
    this.motion = AppPageMotion.push,
  });

  final Object pageKey;
  final Widget child;
  final AppPageMotion motion;

  @override
  State<ApplePageSwitcher> createState() => _ApplePageSwitcherState();
}

class _ApplePageSwitcherState extends State<ApplePageSwitcher>
    with SingleTickerProviderStateMixin {
  static const _navigationDuration = Duration(milliseconds: 300);
  late final AnimationController _controller;
  late final CurvedAnimation _horizontal;
  late final CurvedAnimation _vertical;
  late final CurvedAnimation _fade;
  late final Animation<double> _opacity;
  late _PageEntry _current;
  _PageEntry? _previous;
  AppPageMotion _motion = AppPageMotion.push;
  bool _singlePage = false;
  bool _reversing = false;
  Duration? _lastPageChange;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      value: 1,
      duration: _navigationDuration,
    )..addStatusListener(_finished);
    // Match the primary position curves used by Flutter's Cupertino widgets.
    _horizontal = CurvedAnimation(
      parent: _controller,
      curve: Curves.fastEaseInToSlowEaseOut,
      reverseCurve: Curves.fastEaseInToSlowEaseOut.flipped,
    );
    _vertical = CurvedAnimation(
      parent: _controller,
      curve: Curves.linearToEaseOut,
      reverseCurve: Curves.linearToEaseOut.flipped,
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
    final now = SchedulerBinding.instance.currentFrameTimeStamp;
    final interrupted =
        _controller.isAnimating ||
        (_lastPageChange != null &&
            now - _lastPageChange! < _navigationDuration);
    _lastPageChange = now;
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
        : _navigationDuration;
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
    _horizontal.dispose();
    _vertical.dispose();
    _fade.dispose();
    _controller.dispose();
    super.dispose();
  }

  Widget _page(_PageEntry entry, {required bool active}) {
    final vertical =
        _motion == AppPageMotion.present || _motion == AppPageMotion.dismiss;
    final underneath = !_singlePage && (active == _reversing);
    final primary = _singlePage || underneath
        ? kAlwaysCompleteAnimation
        : _controller;
    final secondary = underneath && !vertical
        ? _controller
        : kAlwaysDismissedAnimation;
    final content = RepaintBoundary(key: entry.contentKey, child: entry.child);
    final Widget transition = _singlePage
        ? FadeTransition(opacity: _opacity, child: content)
        : vertical
        ? CupertinoFullscreenDialogTransition(
            primaryRouteAnimation: primary,
            secondaryRouteAnimation: secondary,
            linearTransition: false,
            child: content,
          )
        : CupertinoPageTransition(
            primaryRouteAnimation: primary,
            secondaryRouteAnimation: secondary,
            linearTransition: false,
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
            child: TickerMode(
              enabled: active,
              child: ClipRect(
                clipper: _UncoveredPageClipper(
                  progress: vertical ? _vertical : _horizontal,
                  enabled: underneath && _previous != null,
                  vertical: vertical,
                  textDirection: Directionality.of(context),
                ),
                child: transition,
              ),
            ),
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

/// Transparent page bodies must not show the other page's controls underneath.
/// Reveal only the uncovered strip; keep the existing paper background intact.
class _UncoveredPageClipper extends CustomClipper<Rect> {
  _UncoveredPageClipper({
    required this.progress,
    required this.enabled,
    required this.vertical,
    required this.textDirection,
  }) : super(reclip: progress);

  final Animation<double> progress;
  final bool enabled, vertical;
  final TextDirection textDirection;

  @override
  Rect getClip(Size size) {
    if (!enabled) return Offset.zero & size;
    final uncovered = (1 - progress.value).clamp(0.0, 1.0);
    if (vertical) {
      return Rect.fromLTWH(0, 0, size.width, size.height * uncovered);
    }
    final width = size.width * uncovered;
    return Rect.fromLTWH(
      textDirection == TextDirection.ltr ? 0 : size.width - width,
      0,
      width,
      size.height,
    );
  }

  @override
  bool shouldReclip(_UncoveredPageClipper oldClipper) =>
      progress != oldClipper.progress ||
      enabled != oldClipper.enabled ||
      vertical != oldClipper.vertical ||
      textDirection != oldClipper.textDirection;
}
