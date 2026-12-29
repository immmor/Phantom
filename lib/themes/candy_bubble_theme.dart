import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// 糖果泡泡：马卡龙粉彩 + 虹光气泡 + 四角星芒 + 棉花糖圆角。
const candyBubbleTheme = CandyBubbleTheme();

const _pink = Color(0xFFFF7EB6);
const _lilac = Color(0xFF8B7CFF);
const _mint = Color(0xFF5FE0C8);
const _cream = Color(0xFFFFF4FA);

const _scheme = ColorScheme.light(
  primary: _pink,
  onPrimary: Colors.white,
  primaryContainer: Color(0xFFFFE0EE),
  onPrimaryContainer: Color(0xFF5C1B3C),
  secondary: _lilac,
  onSecondary: Colors.white,
  secondaryContainer: Color(0xFFE7E2FF),
  onSecondaryContainer: Color(0xFF2A1E5C),
  tertiary: _mint,
  onTertiary: Color(0xFF07423A),
  tertiaryContainer: Color(0xFFD4F7EF),
  onTertiaryContainer: Color(0xFF0C3B34),
  error: Color(0xFFE8526B),
  onError: Colors.white,
  errorContainer: Color(0xFFFFDCE1),
  onErrorContainer: Color(0xFF4A0513),
  surface: _cream,
  onSurface: Color(0xFF3E2A3B),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFFFF0F8),
  surfaceContainer: Color(0xFFFFE9F4),
  surfaceContainerHigh: Color(0xFFFBE0EE),
  surfaceContainerHighest: Color(0xFFF6D6E7),
  onSurfaceVariant: Color(0xFF7D6379),
  outline: Color(0xFFE0B4CE),
  outlineVariant: Color(0xFFF2D3E4),
  inverseSurface: Color(0xFF3E2A3B),
  onInverseSurface: _cream,
  inversePrimary: Color(0xFFFFB3D5),
  surfaceTint: _pink,
  scrim: Color(0xFF3E2A3B),
);

class CandyBubbleTheme extends AppTheme {
  const CandyBubbleTheme()
      : super(
          id: 'candy_bubble',
          label: '糖果泡泡',
          description: '气泡虹光 · 粉彩渐变 · 棉花糖描边',
          previewAccent: _pink,
          previewSurface: _cream,
          uiBrightness: Brightness.light,
        );

  @override
  ColorScheme colorScheme(ColorScheme base) => _scheme;

  @override
  BorderRadiusGeometry cardRadius(BorderRadiusGeometry radius) =>
      radius == BorderRadius.zero ? radius : BorderRadius.circular(28);

  @override
  double get navBlur => 26;

  @override
  BorderSide? navTopBorder(ColorScheme scheme) =>
      BorderSide(color: Colors.white.withValues(alpha: 0.7), width: 1.5);

  @override
  Widget background({required Color accent, required double glowAlpha}) =>
      CandyBubbleBackground(accent: accent, glowAlpha: glowAlpha);

  @override
  Widget buildPreview(Color accent) =>
      CandyBubbleBackground(accent: accent, glowAlpha: 0.24);

  @override
  UserCardTheme userCard(ColorScheme scheme) => CandyBubbleUserCardTheme(scheme);

  @override
  Widget surface(
    BuildContext context, {
    required Widget child,
    EdgeInsetsGeometry? padding,
    BorderRadius? borderRadius,
    double blur = 20,
    Color? tint,
    double tintOpacity = 0.55,
    double borderOpacity = 0.5,
    List<BoxShadow>? boxShadow,
    bool clip = true,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final radius = cardRadius(borderRadius ?? BorderRadius.circular(24));
    final inner = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: (tint ?? Colors.white)
            .withOpacity(tintOpacity < 0.9 ? 0.86 : tintOpacity),
        borderRadius: radius,
        border: borderOpacity <= 0
            ? null
            : Border.all(
                color: Colors.white
                    .withOpacity((borderOpacity * 1.6).clamp(0.0, 0.9)),
                width: 1.5,
              ),
        boxShadow: boxShadow ??
            [
              BoxShadow(
                color: _pink.withOpacity(0.16),
                blurRadius: 26,
                offset: const Offset(0, 10),
              ),
              BoxShadow(
                color: _lilac.withOpacity(0.1),
                blurRadius: 36,
                offset: const Offset(0, 6),
              ),
            ],
      ),
      child: child,
    );
    final filtered = BackdropFilter(
      filter: ImageFilter.blur(sigmaX: blur * 0.5, sigmaY: blur * 0.5),
      child: inner,
    );
    return clip ? ClipRRect(borderRadius: radius, child: filtered) : filtered;
  }
}

/// 糖果泡泡背景：粉彩渐变 + 虹光气泡 + 四角星芒。
class CandyBubbleBackground extends StatelessWidget {
  final Color accent;
  final double glowAlpha;

  const CandyBubbleBackground({
    super.key,
    required this.accent,
    this.glowAlpha = 0.16,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _CandyBubblePainter(accent: accent, glowAlpha: glowAlpha),
      child: const SizedBox.expand(),
    );
  }
}

class _CandyBubblePainter extends CustomPainter {
  final Color accent;
  final double glowAlpha;

  const _CandyBubblePainter({required this.accent, required this.glowAlpha});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final unit = math.min(w, h);
    final strength = (glowAlpha / 0.16).clamp(0.55, 1.8);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFFFFF7FC),
            const Color(0xFFFFEAF5),
            const Color(0xFFEFE8FF),
            const Color(0xFFE4FAF5),
          ],
          stops: const [0.0, 0.35, 0.7, 1.0],
        ).createShader(rect),
    );

    // 大块柔光云团
    _drawBlob(canvas, Offset(w * 0.82, h * 0.16), unit * 0.55,
        _pink.withValues(alpha: 0.26 * strength));
    _drawBlob(canvas, Offset(w * 0.12, h * 0.28), unit * 0.48,
        _lilac.withValues(alpha: 0.22 * strength));
    _drawBlob(canvas, Offset(w * 0.5, h * 0.88), unit * 0.5,
        _mint.withValues(alpha: 0.22 * strength));
    _drawBlob(canvas, Offset(w * 0.9, h * 0.7), unit * 0.4,
        accent.withValues(alpha: 0.16 * strength));

    // 虹光气泡
    _drawBubble(canvas, Offset(w * 0.86, h * 0.12), unit * 0.22, strength);
    _drawBubble(canvas, Offset(w * 0.14, h * 0.6), unit * 0.16, strength);
    _drawBubble(canvas, Offset(w * 0.78, h * 0.86), unit * 0.13, strength);
    _drawBubble(canvas, Offset(w * 0.44, h * 0.2), unit * 0.08, strength);
    _drawBubble(canvas, Offset(w * 0.6, h * 0.52), unit * 0.055, strength);

    // 小气泡
    final dotPaint = Paint();
    for (var i = 0; i < 26; i++) {
      final rx = ((i * 127 + 31) % 1000) / 1000;
      final ry = ((i * 211 + 59) % 1000) / 1000;
      final r = 1.5 + (i % 4) * 1.2;
      dotPaint.color = Colors.white.withValues(alpha: 0.55);
      canvas.drawCircle(Offset(rx * w, ry * h), r, dotPaint);
      canvas.drawCircle(
        Offset(rx * w, ry * h),
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8
          ..color = [_pink, _lilac, _mint][i % 3].withValues(alpha: 0.28),
      );
    }

    // 四角星芒
    for (var i = 0; i < 10; i++) {
      final rx = ((i * 173 + 43) % 1000) / 1000;
      final ry = ((i * 97 + 71) % 1000) / 1000;
      final s = 6.0 + (i % 3) * 3.0;
      _drawSparkle(
        canvas,
        Offset(rx * w, ry * h),
        s,
        [_pink, _lilac, _mint, Colors.white][i % 4]
            .withValues(alpha: 0.5 * strength),
      );
    }
  }

  void _drawBlob(Canvas canvas, Offset center, double radius, Color color) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [color, Colors.transparent],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  void _drawBubble(
    Canvas canvas,
    Offset center,
    double radius,
    double strength,
  ) {
    final circle = Rect.fromCircle(center: center, radius: radius);
    // 透明泡体
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.36 * strength),
            Colors.white.withValues(alpha: 0.06 * strength),
          ],
          stops: const [0.55, 1.0],
        ).createShader(circle),
    );
    // 虹彩描边
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, radius * 0.045)
        ..shader = SweepGradient(
          colors: [
            _pink.withValues(alpha: 0.5 * strength),
            _lilac.withValues(alpha: 0.45 * strength),
            _mint.withValues(alpha: 0.5 * strength),
            Colors.white.withValues(alpha: 0.5 * strength),
            _pink.withValues(alpha: 0.5 * strength),
          ],
          transform: const GradientRotation(0.5),
        ).createShader(circle),
    );
    // 高光弧与小光斑
    canvas.drawArc(
      Rect.fromCircle(
        center: center,
        radius: radius * 0.98,
      ),
      -2.5,
      1.2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.max(1.2, radius * 0.06)
        ..color = Colors.white.withValues(alpha: 0.8 * strength),
    );
    canvas.drawCircle(
      center + Offset(-radius * 0.36, -radius * 0.4),
      radius * 0.14,
      Paint()..color = Colors.white.withValues(alpha: 0.78),
    );
  }

  void _drawSparkle(Canvas canvas, Offset center, double s, Color color) {
    final path = Path()
      ..moveTo(center.dx, center.dy - s)
      ..quadraticBezierTo(
          center.dx + s * 0.12, center.dy - s * 0.12, center.dx + s, center.dy)
      ..quadraticBezierTo(
          center.dx + s * 0.12, center.dy + s * 0.12, center.dx, center.dy + s)
      ..quadraticBezierTo(center.dx - s * 0.12, center.dy + s * 0.12,
          center.dx - s, center.dy)
      ..quadraticBezierTo(
          center.dx - s * 0.12, center.dy - s * 0.12, center.dx, center.dy - s)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _CandyBubblePainter old) =>
      old.accent != accent || old.glowAlpha != glowAlpha;
}

class CandyBubbleUserCardTheme extends UserCardTheme {
  const CandyBubbleUserCardTheme(super.scheme);

  Color _accent(bool isVip) => isVip ? _lilac : _pink;
  Color _deep(bool isVip) => isVip ? _pink : _lilac;

  @override
  Color accent(bool isVip) => _accent(isVip);

  @override
  Color accentDeep(bool isVip) => _deep(isVip);

  @override
  Color labelColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color badgeForeground(bool isVip) => Colors.white;

  @override
  Color actionForeground() => _pink;

  @override
  Color renewForeground(bool isVip) => isVip ? Colors.white : _lilac;

  @override
  Color checkInForeground(bool checked) =>
      checked ? scheme.onSurfaceVariant : Colors.white;

  @override
  Color messageForeground(bool hasUnread) =>
      hasUnread ? Colors.white : _mint;

  @override
  Color valueColor(Color accent, bool isVip) => _deep(isVip);

  @override
  Color sheetAccent(bool isVip) => _accent(isVip);

  @override
  Color sheetOnAccent() => Colors.white;

  @override
  Color sheetTitleColor(bool isVip) => _accent(isVip);

  @override
  Color sheetBalanceColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color sheetRechargeColor() => _mint;

  @override
  Color sheetOnRecharge() => const Color(0xFF07423A);

  @override
  Color sheetHandleColor() => _pink.withValues(alpha: 0.45);

  @override
  Color autoRenewColor(bool enabled) => enabled ? _mint : _lilac;

  @override
  Color autoRenewBackground(bool enabled) =>
      (enabled ? _mint : _lilac).withValues(alpha: enabled ? 0.16 : 0.06);

  @override
  Color packPriceColor() => _lilac;

  @override
  Color? dividerColor() => _pink.withValues(alpha: 0.25);

  @override
  Color? sheetBackgroundColor() => const Color(0xFFFFF7FB);

  @override
  ShapeBorder? sheetShape() => const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        side: BorderSide(color: Colors.white, width: 2),
      );

  @override
  BorderRadius get outerRadius => BorderRadius.circular(28);
  @override
  BorderRadius get sectionRadius => BorderRadius.circular(22);
  @override
  BorderRadius get chipRadius => BorderRadius.circular(16);
  @override
  BorderRadius get badgeRadius => BorderRadius.circular(20);
  @override
  BorderRadius get actionRadius => BorderRadius.circular(18);
  @override
  BorderRadius get renewRadius => BorderRadius.circular(16);

  @override
  BoxDecoration outerDecoration(bool isVip) => BoxDecoration(
        borderRadius: outerRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isVip
              ? [
                  const Color(0xFFF3EEFF),
                  const Color(0xFFFFF7FD),
                  const Color(0xFFFFE9F6),
                ]
              : const [
                  Color(0xFFFFFFFF),
                  Color(0xFFFFF4FA),
                ],
        ),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: 0.2),
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: _mint.withValues(alpha: 0.12),
            blurRadius: 34,
            offset: const Offset(0, 6),
          ),
        ],
      );

  @override
  BoxDecoration sectionDecoration(bool isVip) => BoxDecoration(
        borderRadius: sectionRadius,
        gradient: LinearGradient(
          colors: isVip
              ? [
                  _lilac.withValues(alpha: 0.12),
                  _pink.withValues(alpha: 0.08),
                ]
              : [
                  _pink.withValues(alpha: 0.1),
                  _mint.withValues(alpha: 0.08),
                ],
        ),
        border: Border.all(color: Colors.white, width: 1.5),
      );

  @override
  BoxDecoration chipDecoration(bool isVip) => BoxDecoration(
        color: _accent(isVip).withValues(alpha: 0.1),
        borderRadius: chipRadius,
        border: Border.all(
          color: _accent(isVip).withValues(alpha: 0.25),
          width: 1.2,
        ),
      );

  @override
  BoxDecoration badgeDecoration(bool isVip) => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_accent(isVip), _deep(isVip)],
        ),
        borderRadius: badgeRadius,
        border: Border.all(color: Colors.white, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      );

  @override
  BoxDecoration actionDecoration(Color swissColor) => BoxDecoration(
        color: Colors.white.withValues(alpha: 0.85),
        borderRadius: actionRadius,
        border: Border.all(color: _pink.withValues(alpha: 0.25), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: _pink.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      );

  @override
  BoxDecoration checkInDecoration(bool checked) => BoxDecoration(
        gradient: checked
            ? null
            : const LinearGradient(colors: [_pink, _lilac]),
        color: checked ? Colors.white.withValues(alpha: 0.85) : null,
        borderRadius: actionRadius,
        border: Border.all(
          color: checkInForeground(checked).withValues(alpha: 0.25),
          width: 1.2,
        ),
      );

  @override
  BoxDecoration messageDecoration(bool hasUnread) => BoxDecoration(
        gradient: hasUnread
            ? const LinearGradient(colors: [_mint, _lilac])
            : null,
        color: hasUnread ? null : Colors.white.withValues(alpha: 0.85),
        borderRadius: actionRadius,
        border: Border.all(
          color: messageForeground(hasUnread).withValues(alpha: 0.25),
          width: 1.2,
        ),
      );

  @override
  BoxDecoration renewDecoration(bool isVip) => BoxDecoration(
        gradient: LinearGradient(
          colors: isVip
              ? [_lilac, _pink]
              : [_pink.withValues(alpha: 0.14), _lilac.withValues(alpha: 0.14)],
        ),
        borderRadius: renewRadius,
        border: Border.all(
          color: _accent(isVip).withValues(alpha: 0.35),
          width: 1.2,
        ),
      );

  @override
  BoxDecoration packDecoration() => BoxDecoration(
        borderRadius: chipRadius,
        border: Border.all(color: _pink.withValues(alpha: 0.22), width: 1.2),
        color: Colors.white.withValues(alpha: 0.7),
      );
}
