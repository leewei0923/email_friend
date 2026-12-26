import 'dart:math' as math;

import 'package:flutter/material.dart';

/// A decorative impression, using the sender and date already on the letter.
class LetterPostmark extends StatelessWidget {
  const LetterPostmark({
    super.key,
    required this.senderEmail,
    required this.sentAt,
  });

  final String senderEmail, sentAt;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return ExcludeSemantics(
      child: IgnorePointer(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
          duration: Duration(milliseconds: reduceMotion ? 0 : 460),
          curve: Curves.easeOutCubic,
          builder: (context, value, child) => Opacity(
            opacity: .62 * value,
            child: Transform.rotate(
              angle: -.14 - .05 * (1 - value),
              child: Transform.scale(
                scale: 1 + .16 * (1 - value),
                child: child,
              ),
            ),
          ),
          child: RepaintBoundary(
            child: CustomPaint(
              size: const Size.square(104),
              painter: _PostmarkPainter(senderEmail, sentAt),
            ),
          ),
        ),
      ),
    );
  }
}

class _PostmarkPainter extends CustomPainter {
  _PostmarkPainter(this.senderEmail, this.sentAt);

  final String senderEmail, sentAt;

  ({String title, String caption, Color ink, String icon}) get source {
    final domain = senderEmail.trim().toLowerCase().split('@').last;
    return switch (domain) {
      'qq.com' || 'foxmail.com' => (
        title: domain == 'qq.com' ? 'QQ MAIL' : 'FOXMAIL',
        caption: '经由腾讯投递',
        ink: const Color(0xFF4A5D75),
        icon: 'mail',
      ),
      'gmail.com' || 'googlemail.com' => (
        title: 'GMAIL',
        caption: 'VIA GOOGLE',
        ink: const Color(0xFFA65246),
        icon: 'mail',
      ),
      '163.com' || '126.com' || 'yeah.net' => (
        title: domain.toUpperCase(),
        caption: '网易邮局',
        ink: const Color(0xFF9A4848),
        icon: 'mail',
      ),
      'outlook.com' || 'hotmail.com' || 'live.com' || 'msn.com' => (
        title: 'OUTLOOK',
        caption: 'MICROSOFT',
        ink: const Color(0xFF3E607A),
        icon: 'globe',
      ),
      'icloud.com' || 'me.com' || 'mac.com' => (
        title: 'ICLOUD',
        caption: 'APPLE MAIL',
        ink: const Color(0xFF5A6B70),
        icon: 'cloud',
      ),
      _ => (
        title: 'LETTER',
        caption: '经由电子邮件',
        ink: const Color(0xFF68625A),
        icon: 'mail',
      ),
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    final provider = source;
    final paint = Paint()
      ..color = provider.ink
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.save();
    canvas.scale(size.width / 104, size.height / 104);

    // Small gaps and uneven pressure keep the rings from looking machine-cut.
    void ring(double radius, double width, List<double> gaps) {
      paint.strokeWidth = width;
      var start = 0.0;
      for (var i = 0; i <= gaps.length; i++) {
        final end = i < gaps.length ? gaps[i] : math.pi * 2;
        paint.color = provider.ink.withValues(alpha: i.isEven ? 1 : .72);
        canvas.drawArc(
          Rect.fromCircle(center: const Offset(52, 52), radius: radius),
          start,
          end - start,
          false,
          paint,
        );
        start = end + .045;
      }
    }

    ring(44, 1.7, [.7, 2.65, 4.5, 5.3]);
    ring(39, .85, [1.6, 4.15]);
    canvas.save();
    canvas.clipPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(const Rect.fromLTWH(0, 0, 104, 104)),
        Path()..addRect(const Rect.fromLTRB(16, 53, 88, 64)),
      ),
    );
    ring(24, .8, [2.9, 5.8]);
    canvas.restore();
    paint
      ..color = provider.ink
      ..strokeWidth = .8;
    canvas.drawLine(const Offset(16, 53), const Offset(88, 53), paint);
    canvas.drawLine(const Offset(16, 64), const Offset(88, 64), paint);

    void label(String value, double y, double fontSize, double spacing) {
      final text = TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(
            fontFamily: 'Microsoft YaHei',
            fontFamilyFallback: const ['PingFang SC', 'Noto Sans SC'],
            fontSize: fontSize,
            fontWeight: FontWeight.w600,
            letterSpacing: spacing,
            color: provider.ink,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      text.paint(canvas, Offset(52 - text.width / 2, y));
      text.dispose();
    }

    label(provider.title, 15, 8.2, 1.3);
    label(provider.caption, 81, 6.8, .8);
    final date = DateTime.tryParse(sentAt);
    String two(int value) => value.toString().padLeft(2, '0');
    if (date != null) {
      label(
        '${two(date.year % 100)}.${two(date.month)}.${two(date.day)}'
        ' · ${two(date.hour)}:${two(date.minute)}',
        54.3,
        6.2,
        .1,
      );
    }

    paint.strokeWidth = 1.1;
    switch (provider.icon) {
      case 'globe':
        canvas.drawCircle(const Offset(52, 40), 5.2, paint);
        canvas.drawOval(const Rect.fromLTWH(49.8, 34.8, 4.4, 10.4), paint);
        canvas.drawLine(const Offset(46.8, 40), const Offset(57.2, 40), paint);
      case 'cloud':
        canvas.drawPath(
          Path()
            ..moveTo(48, 43)
            ..lineTo(56, 43)
            ..cubicTo(60, 43, 60, 38, 56.5, 38)
            ..cubicTo(56, 32, 48, 32, 47.5, 38)
            ..cubicTo(43, 38, 44, 43, 48, 43),
          paint,
        );
      default:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(46, 36, 12, 8.5),
            const Radius.circular(1),
          ),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(46, 36)
            ..lineTo(52, 41)
            ..lineTo(58, 36),
          paint,
        );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PostmarkPainter oldDelegate) =>
      senderEmail != oldDelegate.senderEmail || sentAt != oldDelegate.sentAt;
}
