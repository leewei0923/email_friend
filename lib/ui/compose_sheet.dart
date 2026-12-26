import 'package:flutter/material.dart';

import 'design.dart';

/// A writing surface with two detents, above the page the writer came from.
class ComposeSheet extends StatefulWidget {
  const ComposeSheet({
    super.key,
    required this.background,
    required this.onDismiss,
    required this.builder,
  });

  final Widget background;
  final VoidCallback onDismiss;
  final Widget Function(BuildContext, ScrollController) builder;

  @override
  ComposeSheetState createState() => ComposeSheetState();
}

class ComposeSheetState extends State<ComposeSheet>
    with SingleTickerProviderStateMixin {
  static const half = .6;
  final sheet = DraggableScrollableController();
  late final AnimationController entrance;
  late final CurvedAnimation curve;
  late final Animation<Offset> position;
  late final Animation<double> shade;
  double availableHeight = 1;

  @override
  void initState() {
    super.initState();
    entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      reverseDuration: const Duration(milliseconds: 240),
    );
    curve = CurvedAnimation(parent: entrance, curve: Curves.easeOutCubic);
    position = Tween(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(curve);
    shade = Tween(begin: 0.0, end: .18).animate(curve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      entrance.value = 1;
    } else if (entrance.status == AnimationStatus.dismissed) {
      entrance.forward();
    }
  }

  Future<void> dismiss() async {
    if (MediaQuery.disableAnimationsOf(context)) return;
    await entrance.reverse().orCancel;
  }

  void resize(double size) {
    if (!sheet.isAttached) return;
    if (size == half) FocusManager.instance.primaryFocus?.unfocus();
    if (MediaQuery.disableAnimationsOf(context)) {
      sheet.jumpTo(size);
    } else {
      sheet.animateTo(
        size,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    sheet.dispose();
    curve.dispose();
    entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      availableHeight = constraints.maxHeight;
      return Stack(
        children: [
          Positioned.fill(
            child: ExcludeFocus(
              child: ExcludeSemantics(
                child: IgnorePointer(child: widget.background),
              ),
            ),
          ),
          Positioned.fill(
            child: AnimatedBuilder(
              animation: shade,
              builder: (context, _) => ModalBarrier(
                color: Colors.black.withValues(alpha: shade.value),
                onDismiss: widget.onDismiss,
                semanticsLabel: '关闭写信',
              ),
            ),
          ),
          SlideTransition(
            position: position,
            child: DraggableScrollableSheet(
              controller: sheet,
              initialChildSize: half,
              minChildSize: half,
              maxChildSize: 1,
              snap: true,
              snapAnimationDuration: const Duration(milliseconds: 240),
              shouldCloseOnMinExtent: false,
              builder: (context, scroll) => AnimatedBuilder(
                animation: sheet,
                child: Focus(
                  onFocusChange: (focused) {
                    if (focused) resize(1);
                  },
                  child: widget.builder(context, scroll),
                ),
                builder: (context, content) {
                  final full = sheet.isAttached && sheet.size > .98;
                  final extent = sheet.isAttached ? sheet.size : half;
                  return Material(
                    key: const ValueKey('compose-sheet-surface'),
                    color: Colors.white,
                    elevation: 12,
                    shadowColor: Colors.black.withValues(alpha: .16),
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24 * (1 - extent) / (1 - half)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        Semantics(
                          label: '调整写信面板高度',
                          value: full ? '全屏' : '半屏',
                          increasedValue: '全屏',
                          decreasedValue: '半屏',
                          onIncrease: () => resize(1),
                          onDecrease: () => resize(half),
                          child: GestureDetector(
                            key: const ValueKey('compose-sheet-handle'),
                            behavior: HitTestBehavior.opaque,
                            onVerticalDragUpdate: (details) {
                              if (!sheet.isAttached) return;
                              FocusManager.instance.primaryFocus?.unfocus();
                              sheet.jumpTo(
                                (sheet.size -
                                        details.delta.dy / availableHeight)
                                    .clamp(half, 1),
                              );
                            },
                            onVerticalDragEnd: (details) {
                              final velocity = details.primaryVelocity ?? 0;
                              resize(
                                velocity.abs() > 300
                                    ? (velocity < 0 ? 1 : half)
                                    : sheet.size > .8
                                    ? 1
                                    : half,
                              );
                            },
                            onVerticalDragCancel: () =>
                                resize(sheet.size > .8 ? 1 : half),
                            child: SizedBox(
                              width: double.infinity,
                              height: 36,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Container(
                                    width: 34,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: context.palette.ink.withValues(
                                        alpha: .16,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ),
                                  Positioned(
                                    right: 12,
                                    child: TextAction(
                                      full ? '半屏' : '全屏',
                                      size: 11.5,
                                      onTap: () => resize(full ? half : 1),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Expanded(child: content!),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      );
    },
  );
}
