import 'package:flutter/material.dart';

import '../data/profile_card.dart';

/// The fixed paper size is shared by the on-screen preview and PNG export.
class ProfileCardPreview extends StatelessWidget {
  const ProfileCardPreview({super.key, required this.data, this.onCopyEmail});
  final ProfileCardData data;
  final VoidCallback? onCopyEmail;

  @override
  Widget build(BuildContext context) {
    final dark = data.paper == 0xFF1C1C1E;
    final ink = dark ? const Color(0xFFF2F2F0) : const Color(0xFF2C2C2E);
    final muted = dark ? const Color(0xFFA1A1A6) : const Color(0xFF8A857C);
    return SizedBox(
      width: 340,
      height: 456,
      child: MediaQuery.withNoTextScaling(
        child: DefaultTextStyle(
          style: TextStyle(
            color: ink,
            fontFamily: 'Microsoft YaHei',
            fontFamilyFallback: const [
              'PingFang SC',
              'Noto Sans SC',
              'sans-serif',
            ],
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Color(data.paper),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: ink.withValues(alpha: .08), width: .7),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          '来信',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 2.8,
                            color: muted,
                          ),
                        ),
                      ),
                      CustomPaint(
                        size: const Size.square(48),
                        painter: _PostmarkPainter(
                          ink.withValues(alpha: .35),
                          data.month,
                        ),
                      ),
                    ],
                  ),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '收信地址',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 2,
                            color: muted,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Semantics(
                          button: onCopyEmail != null,
                          label: onCopyEmail == null ? null : '点击复制邮箱',
                          child: MouseRegion(
                            cursor: onCopyEmail == null
                                ? MouseCursor.defer
                                : SystemMouseCursors.click,
                            child: GestureDetector(
                              onTap: onCopyEmail,
                              child: SizedBox(
                                width: double.infinity,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    data.email,
                                    key: const ValueKey('card-email'),
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w500,
                                      letterSpacing: -.3,
                                      color: ink,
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
                  Divider(
                    color: ink.withValues(alpha: .08),
                    height: 1,
                    thickness: .7,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    '复制邮箱，加我为笔友',
                    style: TextStyle(fontSize: 10.5, height: 1.8, color: muted),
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

class _PostmarkPainter extends CustomPainter {
  _PostmarkPainter(this.color, this.month);
  final Color color;
  final String month;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7;
    final center = size.center(Offset.zero);
    canvas.drawCircle(center, 18, paint);
    paint.strokeWidth = .45;
    canvas.drawCircle(center, 14.25, paint);
    for (final y in [20.25, 27.75]) {
      canvas.drawLine(Offset(10.5, y), Offset(37.5, y), paint);
    }
    void label(String value, double y, double fontSize) {
      final text = TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(
            fontSize: fontSize,
            color: color,
            fontFamily: 'Microsoft YaHei',
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      text.paint(canvas, Offset((size.width - text.width) / 2, y));
      text.dispose();
    }

    label('POST', 12.5, 4.5);
    label(month, 21, 5.1);
    label('来信', 30, 4);
  }

  @override
  bool shouldRepaint(_PostmarkPainter oldDelegate) =>
      color != oldDelegate.color || month != oldDelegate.month;
}
