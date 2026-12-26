import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'pastel.dart';
import 'hand_drawn.dart';
export 'pastel.dart';
export 'hand_drawn.dart';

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
          'primary' => p.accent,
          'tint' => p.accent,
          'danger' => danger,
          _ => p.ink,
        };
    final labelContent = Row(
      mainAxisSize: MainAxisSize.min,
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
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: MouseRegion(
        cursor: onTap == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Opacity(
              opacity: onTap == null ? .5 : 1,
              child: Container(
                width: full ? double.infinity : null,
                padding: const EdgeInsets.symmetric(vertical: 2),
                alignment: full ? Alignment.center : null,
                child: kind == 'soft'
                    ? Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: small ? 12 : 16,
                          vertical: small ? 7 : 10,
                        ),
                        child: labelContent,
                      )
                    : CrayonOutline(
                        color: fg,
                        padding: EdgeInsets.symmetric(
                          horizontal: small ? 13 : 18,
                          vertical: small ? 7 : 11,
                        ),
                        child: labelContent,
                      ),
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
    this.highlight = false,
  });
  final String icon;
  final VoidCallback onTap;
  final Color? color;
  final String? label;
  final bool highlight;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label ?? icon,
    child: Tooltip(
      message: label ?? icon,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 32,
            height: 32,
            child: highlight
                ? CrayonOutline(
                    color: color ?? context.palette.accent,
                    padding: EdgeInsets.zero,
                    child: Center(
                      child: LineIcon(icon, size: 20, color: color),
                    ),
                  )
                : Center(child: LineIcon(icon, size: 20, color: color)),
          ),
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
    this.highlight = false,
    this.highlightColor,
    this.radius = 14,
    this.seed = 17,
  });
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final bool highlight;
  final Color? highlightColor;
  final double radius;
  final int seed;
  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    final shape = PastelBorder(radius: radius, seed: seed);
    return Material(
      type: MaterialType.transparency,
      textStyle: DefaultTextStyle.of(context).style,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: highlight
            ? CrayonOutline(
                color: highlightColor ?? context.palette.accent,
                padding: EdgeInsets.zero,
                child: content,
              )
            : content,
      ),
    );
  }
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
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: () => onChanged(!value),
        child: CrayonOutline(
          color: value ? context.palette.accent : context.palette.muted,
          padding: EdgeInsets.zero,
          child: SizedBox(
            width: 40,
            height: 22,
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: AnimatedAlign(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: value
                          ? context.palette.accent
                          : context.palette.muted,
                      width: 1.4,
                    ),
                  ),
                  child: value
                      ? CrayonTick(color: context.palette.accent)
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Edits two address parts while keeping the form's full-address controller.
class EmailAddressField extends StatefulWidget {
  const EmailAddressField({
    super.key,
    required this.controller,
    this.onChanged,
    this.label = '邮箱',
  });

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final String label;

  @override
  State<EmailAddressField> createState() => _EmailAddressFieldState();
}

class _EmailAddressFieldState extends State<EmailAddressField> {
  static const domains = [
    'qq.com',
    '163.com',
    '126.com',
    'gmail.com',
    'outlook.com',
    'hotmail.com',
    'icloud.com',
  ];
  final username = TextEditingController();
  final domain = TextEditingController();
  final domainFocus = FocusNode();
  bool updating = false;

  @override
  void initState() {
    super.initState();
    readAddress();
    widget.controller.addListener(readAddress);
  }

  @override
  void didUpdateWidget(EmailAddressField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(readAddress);
      widget.controller.addListener(readAddress);
      readAddress();
    }
  }

  void setText(TextEditingController controller, String text) {
    if (controller.text == text) return;
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void splitAddress(String address) {
    final separator = address.indexOf('@');
    setText(
      username,
      separator < 0 ? address : address.substring(0, separator),
    );
    setText(domain, separator < 0 ? '' : address.substring(separator + 1));
  }

  void readAddress() {
    if (!updating) splitAddress(widget.controller.text);
  }

  void edited(String value) {
    // Full addresses pasted or autofilled into either part remain supported.
    if (value.contains('@')) splitAddress(value.trim());
    final local = username.text.trim();
    final host = domain.text.trim();
    final address = host.isEmpty ? local : '$local@$host';
    updating = true;
    try {
      setText(widget.controller, address);
    } finally {
      updating = false;
    }
    widget.onChanged?.call(address);
  }

  @override
  void dispose() {
    widget.controller.removeListener(readAddress);
    username.dispose();
    domain.dispose();
    domainFocus.dispose();
    super.dispose();
  }

  Widget part(
    BuildContext context,
    TextEditingController controller,
    String hint, {
    bool isDomain = false,
  }) => Semantics(
    label: '${widget.label}$hint',
    child: Material(
      type: MaterialType.transparency,
      child: TextField(
        controller: controller,
        focusNode: isDomain ? domainFocus : null,
        onChanged: edited,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.emailAddress,
        textInputAction: isDomain ? TextInputAction.done : TextInputAction.next,
        onSubmitted: (_) => isDomain
            ? FocusScope.of(context).unfocus()
            : domainFocus.requestFocus(),
        cursorColor: context.palette.accent,
        style: TextStyle(
          fontSize: 14,
          height: 1.45,
          color: context.palette.ink,
        ),
        decoration: InputDecoration(
          constraints: const BoxConstraints(minHeight: 44),
          isDense: true,
          hintText: hint,
          hintStyle: TextStyle(color: context.palette.muted),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 11,
          ),
          filled: false,
          border: UnderlineInputBorder(
            borderSide: BorderSide(
              color: context.palette.muted.withValues(alpha: .3),
            ),
          ),
          enabledBorder: UnderlineInputBorder(
            borderSide: BorderSide(
              color: context.palette.muted.withValues(alpha: .3),
            ),
          ),
          focusedBorder: UnderlineInputBorder(
            borderSide: BorderSide(color: context.palette.accent, width: 1.2),
          ),
          suffixIconConstraints: const BoxConstraints(
            minWidth: 30,
            maxWidth: 30,
            minHeight: 42,
            maxHeight: 42,
          ),
          suffixIcon: isDomain
              ? PopupMenuButton<String>(
                  tooltip: '选择常用邮箱域名',
                  padding: EdgeInsets.zero,
                  icon: RotatedBox(
                    quarterTurns: 1,
                    child: LineIcon(
                      'chev',
                      size: 14,
                      color: context.palette.muted,
                    ),
                  ),
                  onSelected: (value) {
                    setText(domain, value);
                    edited(value);
                  },
                  itemBuilder: (_) => [
                    for (final value in domains)
                      PopupMenuItem(value: value, child: Text(value)),
                  ],
                )
              : null,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(flex: 5, child: part(context, username, '用户名')),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        child: Text(
          '@',
          style: TextStyle(fontSize: 15, color: context.palette.secondary),
        ),
      ),
      Expanded(flex: 6, child: part(context, domain, '域名', isDomain: true)),
    ],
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
        border: bare
            ? InputBorder.none
            : UnderlineInputBorder(
                borderSide: BorderSide(
                  color: context.palette.muted.withValues(alpha: .3),
                ),
              ),
        enabledBorder: bare
            ? InputBorder.none
            : UnderlineInputBorder(
                borderSide: BorderSide(
                  color: context.palette.muted.withValues(alpha: .3),
                ),
              ),
        focusedBorder: bare
            ? InputBorder.none
            : UnderlineInputBorder(
                borderSide: BorderSide(
                  color: context.palette.accent,
                  width: 1.2,
                ),
              ),
      ),
    );
    return field;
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
    return CrayonLabel(text, color: c, textColor: c);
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
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: CustomPaint(
      painter: PastelCanvasPainter(
        context.palette,
        pixelRatio: View.of(context).devicePixelRatio,
      ),
      child: Material(
        type: MaterialType.transparency,
        textStyle: DefaultTextStyle.of(context).style,
        child: child,
      ),
    ),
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
    return SizedBox(
      height: 64,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (final item in destinations)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Semantics(
                    label: item.label,
                    value: item.badge ? '有待处理的草稿' : null,
                    button: true,
                    selected: item.id == selected,
                    child: Tooltip(
                      message: item.label,
                      excludeFromSemantics: true,
                      child: Material(
                        type: MaterialType.transparency,
                        borderRadius: BorderRadius.circular(13),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(13),
                          overlayColor: const WidgetStatePropertyAll(
                            Colors.transparent,
                          ),
                          onTap: () => onSelected(item.id),
                          child: ExcludeSemantics(
                            child: Stack(
                              children: [
                                Center(
                                  child: SizedBox(
                                    width: 68,
                                    height: 52,
                                    child: _NavigationSelection(
                                      selected: item.id == selected,
                                      color: p.accent,
                                      variant: destinations.indexOf(item) % 3,
                                      child: LineIcon(
                                        item.icon,
                                        size: 24,
                                        color: item.id == selected
                                            ? p.accent
                                            : p.muted,
                                      ),
                                    ),
                                  ),
                                ),
                                if (item.badge)
                                  Positioned.fill(
                                    child: Align(
                                      alignment: Alignment.topRight,
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          top: 10,
                                          right: 20,
                                        ),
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
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Variant A's overlapping start/end stroke, centered on the icon alone.
class _NavigationSelection extends StatefulWidget {
  const _NavigationSelection({
    required this.selected,
    required this.color,
    required this.variant,
    required this.child,
  });

  final bool selected;
  final Color color;
  final int variant;
  final Widget child;

  @override
  State<_NavigationSelection> createState() => _NavigationSelectionState();
}

class _NavigationSelectionState extends State<_NavigationSelection>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    );
  }

  void _animateSelection() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = widget.selected ? 1 : 0;
    } else if (widget.selected) {
      _controller.forward();
    } else {
      // Only the newly selected tab animates. Keeping the old stroke visible
      // while it reverses makes a completed navigation look undecided.
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animateSelection();
  }

  @override
  void didUpdateWidget(_NavigationSelection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) _animateSelection();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _NavigationRingPainter(
              widget.color,
              widget.variant,
              _controller,
            ),
          ),
        ),
      ),
      AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final lift = widget.selected
              ? math.sin(math.pi * _controller.value)
              : 0.0;
          return Transform.translate(
            offset: Offset(0, -2.5 * lift),
            child: Transform.scale(scale: 1 + .12 * lift, child: child),
          );
        },
      ),
    ],
  );
}

class _NavigationRingPainter extends CustomPainter {
  _NavigationRingPainter(this.color, this.variant, this.progress)
    : super(repaint: progress);

  final Color color;
  final int variant;
  final Animation<double> progress;

  // Original 76 × 58 paths supplied in the Variant A prototype.
  static final _paths = [
    Path()
      ..moveTo(18, 9)
      ..cubicTo(38, 3, 69, 9, 69, 29)
      ..cubicTo(69, 48, 42, 54, 17, 48)
      ..cubicTo(4, 44, 5, 18, 22, 9.5)
      ..cubicTo(29, 6.5, 36, 6, 44, 6.5),
    Path()
      ..moveTo(20, 8)
      ..cubicTo(42, 4, 68, 12, 68, 29)
      ..cubicTo(68, 47, 40, 53, 18, 47)
      ..cubicTo(5, 43, 6, 16, 24, 9)
      ..cubicTo(31, 6, 39, 5.5, 45, 6.5),
    Path()
      ..moveTo(17, 10)
      ..cubicTo(37, 3, 67, 10, 69, 29)
      ..cubicTo(70, 48, 41, 54, 16, 47)
      ..cubicTo(4, 42, 6, 17, 23, 8.5)
      ..cubicTo(30, 5.5, 38, 6, 43, 7),
  ];
  static final _metrics = [
    for (final path in _paths) path.computeMetrics().first,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (progress.value == 0) return;
    final drawn = const Cubic(.22, 1, .36, 1).transform(progress.value);
    final path = drawn == 1
        ? _paths[variant]
        : _metrics[variant].extractPath(0, _metrics[variant].length * drawn);
    canvas.save();
    canvas.scale(size.width / 76, size.height / 58);
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(
          alpha: .88 * (progress.value * 4).clamp(0, 1),
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.1
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NavigationRingPainter oldDelegate) =>
      color != oldDelegate.color ||
      variant != oldDelegate.variant ||
      progress != oldDelegate.progress;
}
