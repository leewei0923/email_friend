import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'pastel.dart';
export 'pastel.dart';

const canvasColor = Color(0xFFF6F7F9);
const danger = Color(0xFFC25353);
const warn = Color(0xFFB27B2F);
const okay = Color(0xFF3B8269);

class MailPalette {
  const MailPalette(
    this.id,
    this.name,
    this.label,
    this.ink,
    this.secondary,
    this.muted,
    this.accent,
    this.toggle,
    this.dot,
    this.base,
    this.glows,
    this.centers,
    this.stops,
  );
  final String id, name, label;
  final Color ink, secondary, muted, accent, toggle, dot;
  final List<Color> base, glows;
  final List<Offset> centers;
  final List<double> stops;
  Color get tint => accent.withValues(alpha: id == 'apricot' ? .12 : .11);
}

const palettes = [
  MailPalette(
    'sky',
    '晴光蓝青',
    'A · 晴光蓝青',
    Color(0xFF1E2B38),
    Color(0xFF5E7082),
    Color(0xFF8B9AAA),
    Color(0xFF3E78A8),
    Color(0xFF4F8AB8),
    Color(0xFF6AA6D4),
    [Color(0xFFF5FAFF), Color(0xFFEDF6FF), Color(0xFFF3FBF8)],
    [Color(0xFFDCEEFF), Color(0xFFD9F5EC), Color(0xFFE6ECFF)],
    [Offset(.12, .10), Offset(.88, .20), Offset(.75, .88)],
    [.52, .48, .52],
  ),
  MailPalette(
    'apricot',
    '晨露杏桃',
    'B · 晨露杏桃',
    Color(0xFF332522),
    Color(0xFF7A635D),
    Color(0xFFA58F89),
    Color(0xFFC46E5A),
    Color(0xFFCC7A67),
    Color(0xFFE29785),
    [Color(0xFFFFFAF6), Color(0xFFFFF3EC), Color(0xFFFDF4F6)],
    [Color(0xFFFFE5D4), Color(0xFFFDE1EA), Color(0xFFFFF0DF)],
    [Offset(.14, .12), Offset(.88, .18), Offset(.60, .88)],
    [.50, .48, .54],
  ),
  MailPalette(
    'mint',
    '青提薄雾',
    'C · 青提薄雾',
    Color(0xFF1F3029),
    Color(0xFF5A7067),
    Color(0xFF889B93),
    Color(0xFF43856F),
    Color(0xFF4F917B),
    Color(0xFF6FB09A),
    [Color(0xFFF5FCF8), Color(0xFFEDF8F3), Color(0xFFF4F2FC)],
    [Color(0xFFD7F3E5), Color(0xFFE8E4FC), Color(0xFFE5F6F1)],
    [Offset(.10, .14), Offset(.86, .24), Offset(.70, .90)],
    [.50, .48, .54],
  ),
];

class PaletteScope extends InheritedWidget {
  const PaletteScope({super.key, required this.palette, required super.child});
  final MailPalette palette;
  @override
  bool updateShouldNotify(PaletteScope oldWidget) =>
      palette != oldWidget.palette;
}

extension PaletteContext on BuildContext {
  MailPalette get palette =>
      dependOnInheritedWidgetOfExactType<PaletteScope>()!.palette;
}

class PastelCanvasPainter extends CustomPainter {
  PastelCanvasPainter(this.palette, {this.pixelRatio = 1});
  final MailPalette palette;
  final double pixelRatio;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-.26, -1),
          end: const Alignment(.26, 1),
          colors: [
            for (final color in palette.base)
              Color.lerp(color, PastelStyle.paper, .35)!,
          ],
          stops: const [0, .46, 1],
        ).createShader(rect),
    );
    for (var i = 2; i >= 0; i--) {
      final point = Offset(
        palette.centers[i].dx * size.width,
        palette.centers[i].dy * size.height,
      );
      final radius =
          math.sqrt(
            math.pow(math.max(point.dx, size.width - point.dx), 2) +
                math.pow(math.max(point.dy, size.height - point.dy), 2),
          ) *
          palette.stops[i];
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [palette.glows[i], palette.glows[i].withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: point, radius: radius)),
      );
    }
    PastelGrainPainter(
      seed: 41,
      strength: .13,
      ink: palette.accent,
      wax: true,
      pixelRatio: pixelRatio,
    ).paint(canvas, size);
    PastelGrainPainter(
      seed: 73,
      strength: .32,
      ink: PastelStyle.paper,
      pixelRatio: pixelRatio,
    ).paint(canvas, size);
  }

  @override
  bool shouldRepaint(PastelCanvasPainter oldDelegate) =>
      palette != oldDelegate.palette || pixelRatio != oldDelegate.pixelRatio;
}

class PhoneSurface extends StatelessWidget {
  const PhoneSurface({super.key, required this.palette, required this.child});
  final MailPalette palette;
  final Widget child;
  @override
  Widget build(BuildContext context) => PaletteScope(
    palette: palette,
    child: Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              isComplex: true,
              painter: PastelCanvasPainter(
                palette,
                pixelRatio: View.of(context).devicePixelRatio,
              ),
            ),
          ),
        ),
        Material(
          color: Colors.transparent,
          child: DefaultTextStyle(
            style: TextStyle(
              fontFamily: 'Microsoft YaHei',
              fontFamilyFallback: const [
                'PingFang SC',
                'Noto Sans SC',
                'sans-serif',
              ],
              color: palette.ink,
              fontSize: 14,
              height: 1.2,
            ),
            child: child,
          ),
        ),
      ],
    ),
  );
}

class LineIcon extends StatelessWidget {
  const LineIcon(this.name, {super.key, this.size = 19, this.color});
  final String name;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/icons/$name.svg',
    width: size,
    height: size,
    // Preserve the pastel pigments unless a control needs a foreground tint.
    colorFilter: color == null
        ? null
        : ColorFilter.mode(color!, BlendMode.srcIn),
  );
}

class ActionButton extends StatelessWidget {
  const ActionButton(
    this.label, {
    super.key,
    required this.onTap,
    this.kind = 'soft',
    this.small = false,
    this.icon,
    this.full = false,
    this.color,
  });
  final String label, kind;
  final VoidCallback? onTap;
  final bool small, full;
  final String? icon;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fg =
        color ??
        switch (kind) {
          'primary' => Colors.white,
          'tint' => p.accent,
          'danger' => danger,
          _ => p.ink,
        };
    final bg = switch (kind) {
      'primary' => p.accent,
      'tint' => p.tint,
      'danger' => danger.withValues(alpha: .10),
      _ => PastelStyle.paper,
    };
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: MouseRegion(
        cursor: onTap == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        child: PastelSurface(
          color: bg,
          finish: kind == 'soft' ? PastelFinish.paper : PastelFinish.wax,
          radius: small ? 10 : 12,
          seed: pastelSeed(label),
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null ? .5 : 1,
            child: Container(
              width: full ? double.infinity : null,
              padding: EdgeInsets.symmetric(
                horizontal: small ? 12 : 16,
                vertical: small
                    ? 7
                    : full
                    ? 12
                    : 10,
              ),
              child: Row(
                mainAxisSize: full ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    LineIcon(icon!, size: 18, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: small ? 12.5 : 13.5,
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                        color: fg,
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

class IconSquare extends StatelessWidget {
  const IconSquare(
    this.icon, {
    super.key,
    required this.onTap,
    this.color,
    this.label,
  });
  final String icon;
  final VoidCallback onTap;
  final Color? color;
  final String? label;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label ?? icon,
    child: Tooltip(
      message: label ?? icon,
      child: PastelSurface(
        radius: 10,
        seed: pastelSeed(icon),
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Center(child: LineIcon(icon, size: 20, color: color)),
        ),
      ),
    ),
  );
}

class TextAction extends StatelessWidget {
  const TextAction(
    this.label, {
    super.key,
    required this.onTap,
    this.color,
    this.size = 13,
  });
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Text(
          label,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w500,
            color: color ?? context.palette.secondary,
          ),
        ),
      ),
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(vertical: 15, horizontal: 17),
    this.color,
    this.radius = 14,
    this.grain = PastelStyle.paperGrain,
    this.seed = 17,
  });
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double radius, grain;
  final int seed;
  @override
  Widget build(BuildContext context) => PastelSurface(
    color: color == null
        ? PastelStyle.paper
        : Color.lerp(color, PastelStyle.paper, .08)!,
    radius: radius,
    grain: grain,
    seed: seed,
    onTap: onTap,
    padding: padding,
    borderColor: context.palette.accent.withValues(alpha: .07),
    child: child,
  );
}

class PillToggle extends StatelessWidget {
  const PillToggle({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
  });
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    toggled: value,
    label: label,
    child: PastelSurface(
      color: value ? context.palette.toggle : const Color(0x241E2B38),
      finish: PastelFinish.wax,
      radius: 99,
      seed: 23,
      onTap: () => onChanged(!value),
      child: SizedBox(
        width: 40,
        height: 22,
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 220),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: const PastelSurface(
              radius: 99,
              child: SizedBox(width: 16, height: 16),
            ),
          ),
        ),
      ),
    ),
  );
}

class MailField extends StatelessWidget {
  const MailField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.bare = false,
    this.password = false,
    this.lines = 1,
    this.keyboard,
    this.prefix,
  });
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final bool bare, password;
  final int lines;
  final TextInputType? keyboard;
  final Widget? prefix;
  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: controller,
      onChanged: onChanged,
      obscureText: password,
      maxLines: lines,
      keyboardType:
          keyboard ??
          (lines > 1 ? TextInputType.multiline : TextInputType.text),
      cursorColor: context.palette.accent,
      style: TextStyle(
        fontSize: lines > 1 ? 15 : 14,
        height: lines > 1 ? 1.85 : 1.45,
        color: context.palette.ink,
      ),
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: TextStyle(color: context.palette.muted),
        filled: false,
        contentPadding: bare
            ? const EdgeInsets.symmetric(vertical: 2)
            : const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        prefixIcon: prefix,
        prefixIconConstraints: const BoxConstraints(
          minWidth: 36,
          minHeight: 20,
        ),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
      ),
    );
    return bare
        ? field
        : PastelSurface(
            radius: 12,
            grain: .02,
            borderColor: context.palette.accent.withValues(alpha: .16),
            child: field,
          );
  }
}

Widget columnGap(List<Widget> children, [double gap = 10]) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (var i = 0; i < children.length; i++) ...[
      if (i > 0) SizedBox(height: gap),
      children[i],
    ],
  ],
);

class PastelHeading extends StatelessWidget {
  const PastelHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        text,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          height: 1.25,
          letterSpacing: -.2,
        ),
      ),
      const SizedBox(width: 10),
      PastelStroke(color: context.palette.accent.withValues(alpha: .6)),
    ],
  );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 7),
    child: Text(
      text,
      style: TextStyle(fontSize: 12, color: context.palette.muted),
    ),
  );
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.palette.accent;
    return PastelSurface(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      color: c.withValues(alpha: .11),
      finish: PastelFinish.wax,
      radius: 99,
      child: Text(
        text,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: c),
      ),
    );
  }
}

class SubHeader extends StatelessWidget {
  const SubHeader({
    super.key,
    this.title,
    this.onBack,
    this.trailing,
    this.leading,
  });
  final String? title;
  final VoidCallback? onBack;
  final Widget? trailing, leading;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
    child: Row(
      children: [
        if (onBack != null) ...[
          IconSquare('back', onTap: onBack!, label: '返回'),
          const SizedBox(width: 8),
        ],
        if (title != null)
          Text(
            title!,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          ),
        if (leading != null) Flexible(child: leading!),
        const Spacer(),
        ?trailing,
      ],
    ),
  );
}

class PageScroll extends StatelessWidget {
  const PageScroll({super.key, required this.child, this.noTab = false});
  final Widget child;
  final bool noTab;
  @override
  Widget build(BuildContext context) => Expanded(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, noTab ? 84 : 96),
      child: child,
    ),
  );
}

class PaperSheet extends StatelessWidget {
  const PaperSheet({super.key, required this.child, this.radius = 18});
  final Widget child;
  final double radius;
  @override
  Widget build(BuildContext context) => PastelSurface(
    radius: radius,
    seed: 61,
    borderColor: context.palette.accent.withValues(alpha: .06),
    child: child,
  );
}

class PastelDestination {
  const PastelDestination(this.id, this.icon, this.label, {this.badge = false});
  final String id, icon, label;
  final bool badge;
}

/// Bottom navigation owns appearance and selection semantics, not app routing.
class PastelNavigation extends StatelessWidget {
  const PastelNavigation({
    super.key,
    required this.destinations,
    required this.selected,
    required this.onSelected,
  });
  final List<PastelDestination> destinations;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PaperSheet(
      child: SizedBox(
        height: 54,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Row(
            children: [
              for (final item in destinations)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Semantics(
                      button: true,
                      selected: item.id == selected,
                      child: PastelSurface(
                        color: item.id == selected
                            ? p.tint
                            : Colors.transparent,
                        finish: PastelFinish.wax,
                        grain: item.id == selected ? .18 : 0,
                        radius: 13,
                        seed: pastelSeed(item.id),
                        onTap: () => onSelected(item.id),
                        child: Stack(
                          children: [
                            Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  LineIcon(
                                    item.icon,
                                    size: 24,
                                    color: item.id == selected ? null : p.muted,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.label,
                                    style: TextStyle(
                                      fontSize: 11,
                                      height: 1.1,
                                      fontWeight: FontWeight.w500,
                                      color: item.id == selected
                                          ? p.accent
                                          : p.secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (item.badge)
                              Positioned.fill(
                                child: Align(
                                  alignment: const Alignment(.26, -.72),
                                  child: Semantics(
                                    label: '有待处理的草稿',
                                    child: const DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: danger,
                                        shape: BoxShape.circle,
                                      ),
                                      child: SizedBox(width: 6, height: 6),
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
            ],
          ),
        ),
      ),
    );
  }
}
