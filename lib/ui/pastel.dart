import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Shared material settings for paper, wax pigment and handmade edges.
abstract final class PastelStyle {
  static const paper = Color(0xFFFCF9F2);
  static const paperEdge = .65;
  static const waxEdge = 1.05;
  static const paperGrain = .035;
  static const waxGrain = .24;
}

enum PastelFinish { paper, wax }

/// Stable across rebuilds and platforms, unlike a new random seed per frame.
int pastelSeed(String label) =>
    label.codeUnits.fold(17, (value, unit) => (value * 31 + unit) & 0x7fffffff);

/// A gently irregular rounded shape. Its path also clips ink and hit testing.
class PastelBorder extends OutlinedBorder {
  const PastelBorder({
    super.side = BorderSide.none,
    this.radius = 14,
    this.roughness = PastelStyle.paperEdge,
    this.seed = 17,
  });

  final double radius, roughness;
  final int seed;
  static final _paths = <(Rect, double, double, int), Path>{};

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  PastelBorder copyWith({BorderSide? side}) => PastelBorder(
    side: side ?? this.side,
    radius: radius,
    roughness: roughness,
    seed: seed,
  );

  @override
  PastelBorder scale(double t) => PastelBorder(
    side: side.scale(t),
    radius: radius * t,
    roughness: roughness * t,
    seed: seed,
  );

  Path _path(Rect rect) {
    if (rect.isEmpty) return Path();
    final key = (rect, radius, roughness, seed);
    final cached = _paths.remove(key);
    if (cached != null) {
      _paths[key] = cached;
      return cached;
    }
    final result = _buildPath(rect);
    if (_paths.length >= 128) _paths.remove(_paths.keys.first);
    return _paths[key] = result;
  }

  Path _buildPath(Rect rect) {
    // Leave room for tooth so pigment never escapes the widget's bounds.
    final inset = math.min(roughness + .4, rect.shortestSide / 4);
    final bounds = rect.deflate(inset);
    final outline = Path()
      ..addRRect(RRect.fromRectAndRadius(bounds, Radius.circular(radius)));
    final metric = outline.computeMetrics().first;
    // Extremely tall reading sheets keep the basic rounded outline so their
    // clip path stays bounded too; the visible paper grain is still painted.
    if (metric.length > 7200) return outline;
    final count = (metric.length / 3).ceil().clamp(12, 512);
    final rng = math.Random(seed);
    final path = Path();
    for (var i = 0; i < count; i++) {
      final tangent = metric.getTangentForOffset(metric.length * i / count)!;
      final tooth =
          roughness * (.5 * (rng.nextDouble() - .5) + .25 * math.sin(i * .63));
      final point =
          tangent.position +
          Offset(-tangent.vector.dy, tangent.vector.dx) * tooth;
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    return path..close();
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect.deflate(side.width));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    canvas.drawPath(_path(rect.deflate(side.width / 2)), side.toPaint());
  }

  @override
  bool operator ==(Object other) =>
      other is PastelBorder &&
      other.side == side &&
      other.radius == radius &&
      other.roughness == roughness &&
      other.seed == seed;

  @override
  int get hashCode => Object.hash(side, radius, roughness, seed);
}

/// Reusable paper or pigment surface with standard Material interaction.
/// Texture is painted behind the child; it never blurs text or receives taps.
class PastelSurface extends StatelessWidget {
  const PastelSurface({
    super.key,
    required this.child,
    this.color = PastelStyle.paper,
    this.finish = PastelFinish.paper,
    this.radius = 14,
    this.seed = 17,
    this.padding = EdgeInsets.zero,
    this.onTap,
    this.grain,
    this.borderColor,
  });

  final Widget child;
  final Color color;
  final PastelFinish finish;
  final double radius;
  final int seed;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double? grain;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final wax = finish == PastelFinish.wax;
    final shape = PastelBorder(
      radius: radius,
      seed: seed,
      roughness: wax ? PastelStyle.waxEdge : PastelStyle.paperEdge,
      side: borderColor == null
          ? BorderSide.none
          : BorderSide(color: borderColor!, width: .8),
    );
    final content = Padding(padding: padding, child: child);
    return Material(
      color: color,
      textStyle: DefaultTextStyle.of(context).style,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: CustomPaint(
        painter: PastelGrainPainter(
          seed: seed,
          strength:
              grain ?? (wax ? PastelStyle.waxGrain : PastelStyle.paperGrain),
          ink: color.computeLuminance() < .45
              ? PastelStyle.paper
              : const Color(0xFF817562),
          wax: wax,
          pixelRatio: View.of(context).devicePixelRatio,
        ),
        child: onTap == null
            ? content
            : InkWell(customBorder: shape, onTap: onTap, child: content),
      ),
    );
  }
}

/// A short swatch for headings, status marks and selected controls.
class PastelStroke extends StatelessWidget {
  const PastelStroke({
    super.key,
    required this.color,
    this.width = 36,
    this.height = 5,
    this.seed = 37,
  });

  final Color color;
  final double width, height;
  final int seed;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: PastelSurface(
      color: color,
      finish: PastelFinish.wax,
      radius: height / 2,
      seed: seed,
      child: SizedBox(width: width, height: height),
    ),
  );
}

/// Vector source for the small generated mask; compiled only on a cache miss.
class _GrainGeometry {
  _GrainGeometry(Size size, int seed, bool wax) {
    final rng = math.Random(seed);
    final step = wax ? 3.6 : 4.5;
    for (var y = 0.0; y < size.height; y += step) {
      for (var x = 0.0; x < size.width; x += step) {
        final dx = x + rng.nextDouble() * step;
        final dy = y + rng.nextDouble() * step;
        fibers.moveTo(dx, dy);
        fibers.lineTo(dx + .7 + rng.nextDouble() * 1.5, dy - .7);
        if (rng.nextDouble() < .4) {
          pores.addOval(
            Rect.fromCircle(
              center: Offset(dx, dy),
              radius: .16 + rng.nextDouble() * .25,
            ),
          );
        }
      }
    }
  }

  final fibers = Path(), pores = Path();
}

/// Four reusable grain variants, independent of pigment color and opacity.
/// Limit DPR to two and bound the LRU cache, including GPU resource disposal.
class _GrainTile {
  _GrainTile(int variant, bool wax, int pixels) {
    final ratio = pixels / extent;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(ratio);
    final geometry = _GrainGeometry(
      const Size(extent, extent),
      17 + variant * 97,
      wax,
    );
    canvas.drawPath(
      geometry.fibers,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = wax ? .8 : .5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      geometry.pores,
      Paint()..color = Colors.white.withValues(alpha: .75),
    );
    final picture = recorder.endRecording();
    image = picture.toImageSync(pixels, pixels);
    picture.dispose();
    final matrix = Float64List(16)
      ..[0] = 1 / ratio
      ..[5] = 1 / ratio
      ..[10] = 1
      ..[15] = 1;
    shader = ui.ImageShader(
      image,
      TileMode.repeated,
      TileMode.repeated,
      matrix,
      filterQuality: FilterQuality.low,
    );
  }

  static const extent = 96.0;
  late final ui.Image image;
  late final ui.ImageShader shader;
  static final _cache = <(int, bool, int), _GrainTile>{};

  static _GrainTile get(int seed, bool wax, double pixelRatio) {
    final pixels = (extent * pixelRatio.clamp(1, 2)).ceil();
    final key = (seed & 3, wax, pixels);
    final existing = _cache.remove(key);
    if (existing != null) {
      _cache[key] = existing;
      return existing;
    }
    if (_cache.length >= 24) {
      final oldest = _cache.remove(_cache.keys.first)!;
      oldest.shader.dispose();
      oldest.image.dispose();
    }
    return _cache[key] = _GrainTile(key.$1, wax, pixels);
  }
}

class PastelGrainPainter extends CustomPainter {
  const PastelGrainPainter({
    this.seed = 17,
    this.strength = PastelStyle.paperGrain,
    this.ink = const Color(0xFF817562),
    this.wax = false,
    this.pixelRatio = 1,
  });

  final int seed;
  final double strength, pixelRatio;
  final Color ink;
  final bool wax;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || strength == 0) return;
    final visible = (Offset.zero & size).intersect(canvas.getLocalClipBounds());
    if (visible.isEmpty) return;
    final tile = _GrainTile.get(seed, wax, pixelRatio);
    // One textured rectangle replaces all per-tile vector draw calls. Local
    // shader coordinates keep the grain fixed while the page scrolls.
    canvas.drawRect(
      visible,
      Paint()
        ..shader = tile.shader
        ..colorFilter = ColorFilter.mode(
          ink.withValues(alpha: strength),
          BlendMode.srcIn,
        ),
    );
  }

  @override
  bool shouldRepaint(PastelGrainPainter oldDelegate) =>
      seed != oldDelegate.seed ||
      strength != oldDelegate.strength ||
      ink != oldDelegate.ink ||
      wax != oldDelegate.wax ||
      pixelRatio != oldDelegate.pixelRatio;
}
