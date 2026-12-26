import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design.dart';

const _spring = Cubic(.22, 1, .36, 1);
const _soft = Cubic(.16, 1, .3, 1);

const _paper = Colors.white;

/// The prototype's floating card, with its margins inside the phone safe area.
class PaperModalHost extends StatelessWidget {
  const PaperModalHost({
    super.key,
    required this.child,
    required this.onDismiss,
    required this.title,
    this.identity,
  });

  final Widget? child;
  final Object? identity;
  final String title;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: Duration(milliseconds: reduced ? 0 : 420),
      reverseDuration: Duration(milliseconds: reduced ? 0 : 240),
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      transitionBuilder: (card, animation) {
        if (card is SizedBox) return card;
        return AnimatedBuilder(
          animation: animation,
          child: card,
          builder: (context, content) {
            final leaving = animation.status == AnimationStatus.reverse;
            return IgnorePointer(
              ignoring: leaving,
              child: ExcludeFocus(
                excluding: leaving,
                child: ExcludeSemantics(
                  excluding: leaving,
                  child: BlockSemantics(
                    blocking: !leaving,
                    child: CallbackShortcuts(
                      bindings: {
                        const SingleActivator(LogicalKeyboardKey.escape):
                            onDismiss,
                      },
                      child: FocusScope(
                        autofocus: true,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: ModalBarrier(
                                color: context.palette.ink.withValues(
                                  alpha: .14 * animation.value,
                                ),
                                dismissible: true,
                                onDismiss: onDismiss,
                                semanticsLabel: '关闭弹窗',
                              ),
                            ),
                            Positioned.fill(
                              child: LayoutBuilder(
                                builder: (context, bounds) => Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    12,
                                    16,
                                    24,
                                  ),
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: FractionalTranslation(
                                      translation: Offset(
                                        0,
                                        1.2 *
                                            (1 -
                                                _spring.transform(
                                                  animation.value,
                                                )),
                                      ),
                                      child: Opacity(
                                        opacity: _soft.transform(
                                          animation.value,
                                        ),
                                        child: Semantics(
                                          scopesRoute: true,
                                          namesRoute: true,
                                          explicitChildNodes: true,
                                          label: title,
                                          child: ConstrainedBox(
                                            constraints: BoxConstraints(
                                              maxHeight: math.max(
                                                0,
                                                math.min(
                                                  bounds.maxHeight * .78,
                                                  bounds.maxHeight - 36,
                                                ),
                                              ),
                                            ),
                                            child: _PaperCard(
                                              child: SingleChildScrollView(
                                                child: content,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
      child: child == null
          ? const SizedBox.shrink()
          : KeyedSubtree(key: ValueKey(identity), child: child!),
    );
  }
}

class _PaperCard extends StatelessWidget {
  const _PaperCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: _paper,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: context.palette.ink.withValues(alpha: .14)),
    ),
    elevation: 5,
    shadowColor: context.palette.ink.withValues(alpha: .12),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

/// The corner gesture and the explicit button share the same confirm action.
class FoldConfirmationCard extends StatefulWidget {
  const FoldConfirmationCard({
    super.key,
    required this.title,
    required this.description,
    required this.onCancel,
    required this.onConfirm,
    this.destructive = false,
    this.confirmLabel = '确定',
  });

  final String title, description, confirmLabel;
  final bool destructive;
  final VoidCallback onCancel, onConfirm;

  @override
  State<FoldConfirmationCard> createState() => _FoldConfirmationCardState();
}

class _FoldConfirmationCardState extends State<FoldConfirmationCard> {
  Offset _drag = Offset.zero;
  bool _dragging = false, _submitted = false;
  double get _distance =>
      Offset(math.min(0, _drag.dx), math.min(0, _drag.dy)).distance;

  void _confirm() {
    if (_submitted) return;
    _submitted = true;
    widget.onConfirm();
  }

  void _reset() => setState(() {
    _drag = Offset.zero;
    _dragging = false;
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = widget.destructive ? danger : p.accent;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Transform.translate(
      offset: Offset(
        0,
        reduced ? 0.0 : -math.min(18.0, math.max(0.0, -_drag.dy) * .2),
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('轻掀确认', style: TextStyle(fontSize: 11, color: color)),
                const SizedBox(height: 6),
                Text(
                  widget.title,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Text(
                    widget.description,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.7,
                      color: p.secondary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _dragging
                      ? _distance > 68
                            ? '松开折角即可确认'
                            : '继续向左上方轻掀…'
                      : '按住右下角向左上方轻掀，或点${widget.confirmLabel}',
                  style: TextStyle(fontSize: 11, height: 1.5, color: p.muted),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(right: 24),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: widget.onCancel,
                          style: _buttonStyle(
                            p.ink.withValues(alpha: .06),
                            p.ink,
                          ),
                          child: const Text('取消'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: _confirm,
                          style: _buttonStyle(color, Colors.white),
                          child: Text(widget.confirmLabel),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Semantics(
              button: true,
              label: '轻掀折角确认',
              onTap: _confirm,
              child: GestureDetector(
                key: const ValueKey('confirmation-fold-corner'),
                behavior: HitTestBehavior.opaque,
                onPanStart: (_) => setState(() {
                  _dragging = true;
                  _drag = Offset.zero;
                }),
                onPanUpdate: (details) =>
                    setState(() => _drag += details.delta),
                onPanCancel: _reset,
                onPanEnd: (_) {
                  if (_distance > 68) {
                    _confirm();
                  } else {
                    _reset();
                  }
                },
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: Align(
                    alignment: Alignment.bottomRight,
                    child: AnimatedContainer(
                      duration: Duration(
                        milliseconds: _dragging || reduced ? 0 : 250,
                      ),
                      width:
                          28 *
                          (reduced ? 1 : math.min(2.2, 1 + _distance / 65)),
                      height:
                          28 *
                          (reduced ? 1 : math.min(2.2, 1 + _distance / 65)),
                      child: CustomPaint(
                        painter: _FoldPainter(p.ink, p.base[1]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  ButtonStyle _buttonStyle(Color background, Color foreground) =>
      FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        textStyle: Theme.of(context).textTheme.labelLarge!.copyWith(
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );
}

class _FoldPainter extends CustomPainter {
  _FoldPainter(this.ink, this.background);
  final Color ink, background;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final flap = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawRect(rect, Paint()..color = background);
    canvas.drawShadow(flap, ink.withValues(alpha: .14), 3, false);
    canvas.drawPath(
      flap,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color.lerp(background, ink, .08)!],
        ).createShader(rect),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height)
        ..lineTo(0, 0)
        ..lineTo(size.width, 0),
      Paint()
        ..color = ink.withValues(alpha: .085)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_FoldPainter oldDelegate) =>
      ink != oldDelegate.ink || background != oldDelegate.background;
}

class MailQuickAction {
  const MailQuickAction(this.id, this.label, this.icon, {this.color});
  final String id, label;
  final IconData icon;
  final Color? color;
}

/// A lifted copy of the pressed row keeps its original layout and scroll offset.
class MailQuickMenu extends StatefulWidget {
  const MailQuickMenu({
    super.key,
    required this.anchor,
    required this.letter,
    required this.actions,
    required this.onSelected,
    required this.onDismiss,
  });

  final Rect anchor;
  final Widget letter;
  final List<MailQuickAction> actions;
  final ValueChanged<String> onSelected;
  final VoidCallback onDismiss;

  @override
  State<MailQuickMenu> createState() => _MailQuickMenuState();
}

class _MailQuickMenuState extends State<MailQuickMenu>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.value = 1;
    } else {
      _animation.forward();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlockSemantics(
    child: Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: '信件快捷操作',
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): widget.onDismiss,
        },
        child: FocusScope(
          autofocus: true,
          child: LayoutBuilder(
            builder: (context, bounds) {
              final textSize = MediaQuery.textScalerOf(context).scale(11);
              final menuHeight = 48.0 + math.max(0.0, textSize - 11) * 2;
              final availableHeight = math.max(
                0.0,
                bounds.maxHeight - menuHeight - 42,
              );
              final rowHeight = math.min(widget.anchor.height, availableHeight);
              final top = widget.anchor.top
                  .clamp(
                    16.0,
                    math.max(16.0, bounds.maxHeight - rowHeight - 16.0),
                  )
                  .toDouble();
              final below = top + rowHeight + 10;
              final menuTop = below + menuHeight <= bounds.maxHeight - 16
                  ? below
                  : math.max(16.0, top - menuHeight - 10);
              return Stack(
                children: [
                  Positioned.fill(
                    child: FadeTransition(
                      opacity: _animation.drive(CurveTween(curve: _soft)),
                      child: ModalBarrier(
                        color: context.palette.ink.withValues(alpha: .14),
                        dismissible: true,
                        onDismiss: widget.onDismiss,
                        semanticsLabel: '关闭快捷菜单',
                      ),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    top: top,
                    height: rowHeight,
                    child: IgnorePointer(
                      child: ExcludeSemantics(
                        child: CustomPaint(
                          foregroundPainter: _RowCirclePainter(
                            context.palette.accent,
                            _animation,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: ColoredBox(
                              color: _paper,
                              child: SingleChildScrollView(
                                child: widget.letter,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    top: menuTop,
                    child: FadeTransition(
                      opacity: _animation.drive(
                        CurveTween(curve: const Interval(0, .45, curve: _soft)),
                      ),
                      child: ScaleTransition(
                        scale: _animation.drive(
                          Tween<double>(
                            begin: .98,
                            end: 1,
                          ).chain(CurveTween(curve: _spring)),
                        ),
                        child: _PaperCard(
                          child: SizedBox(
                            height: menuHeight,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: Row(
                                children: [
                                  for (final action in widget.actions)
                                    Expanded(
                                      child: Semantics(
                                        button: true,
                                        label: action.label,
                                        child: Tooltip(
                                          message: action.label,
                                          excludeFromSemantics: true,
                                          child: InkWell(
                                            onTap: () =>
                                                widget.onSelected(action.id),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            child: ExcludeSemantics(
                                              child: SizedBox.expand(
                                                child: Column(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Icon(
                                                      action.icon,
                                                      size: 16,
                                                      color:
                                                          action.color ??
                                                          context.palette.ink,
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      action.label,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        height: 1.1,
                                                        color:
                                                            action.color ??
                                                            context.palette.ink,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _RowCirclePainter extends CustomPainter {
  _RowCirclePainter(this.color, this.animation) : super(repaint: animation);
  final Color color;
  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(15, 15)
      ..cubicTo(92, 5, 262, 4, 344, 14)
      ..cubicTo(355, 18, 354, 78, 341, 83)
      ..cubicTo(252, 91, 82, 90, 17, 82)
      ..cubicTo(5, 78, 5, 19, 17, 15);
    final matrix = Matrix4.diagonal3Values(
      size.width / 360,
      size.height / 96,
      1,
    );
    final metric = path.transform(matrix.storage).computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * _soft.transform(animation.value)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_RowCirclePainter oldDelegate) =>
      color != oldDelegate.color || animation != oldDelegate.animation;
}

class MailUndoNotice extends StatelessWidget {
  const MailUndoNotice({
    super.key,
    required this.message,
    required this.onUndo,
    this.busy = false,
  });

  final String message;
  final VoidCallback onUndo;
  final bool busy;

  @override
  Widget build(BuildContext context) => Material(
    color: context.palette.ink,
    borderRadius: BorderRadius.circular(12),
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(fontSize: 12.5, color: Colors.white),
                ),
              ),
              TextButton(
                onPressed: busy ? null : onUndo,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white70,
                ),
                child: Text(busy ? '正在撤销…' : '撤销'),
              ),
            ],
          ),
        ),
        if (!busy && !MediaQuery.disableAnimationsOf(context))
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 1, end: 0),
              duration: const Duration(seconds: 4),
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 2,
                color: Colors.white70,
                backgroundColor: Colors.white12,
              ),
            ),
          ),
      ],
    ),
  );
}
