import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// 孟菲斯波普：奶油底色 + 撞色几何 + 粗黑描边 + 硬投影积木。
const memphisPopTheme = MemphisPopTheme();

const _pink = Color(0xFFFF4D8D);
const _yellow = Color(0xFFFFD93D);
const _blue = Color(0xFF3D6BFF);
const _cream = Color(0xFFFFF6E6);
const _ink = Color(0xFF18161C);

const _scheme = ColorScheme.light(
  primary: _pink,
  onPrimary: Colors.white,
  primaryContainer: Color(0xFFFFD9E5),
  onPrimaryContainer: _ink,
  secondary: _blue,
  onSecondary: Colors.white,
  secondaryContainer: Color(0xFFD6E0FF),
  onSecondaryContainer: _ink,
  tertiary: _yellow,
  onTertiary: _ink,
  tertiaryContainer: Color(0xFFFFF0B8),
  onTertiaryContainer: _ink,
  error: Color(0xFFE53935),
  onError: Colors.white,
  errorContainer: Color(0xFFFFDAD6),
  onErrorContainer: Color(0xFF410002),
  surface: _cream,
  onSurface: _ink,
  surfaceContainerLowest: Color(0xFFFFFCF5),
  surfaceContainerLow: Color(0xFFFFF3E0),
  surfaceContainer: Color(0xFFFFEDD6),
  surfaceContainerHigh: Color(0xFFFFE5C7),
  surfaceContainerHighest: Color(0xFFFFDCB3),
  onSurfaceVariant: Color(0xFF5C5562),
  outline: _ink,
  outlineVariant: Color(0xFFD5C7B2),
  inverseSurface: _ink,
  onInverseSurface: _cream,
  inversePrimary: Color(0xFFFFB3CE),
  surfaceTint: _pink,
  scrim: _ink,
);

class MemphisPopTheme extends AppTheme {
  const MemphisPopTheme()
      : super(
          id: 'memphis_pop',
          label: '孟菲斯波普',
          description: '撞色几何 · 粗黑描边 · 硬投影积木',
          previewAccent: _pink,
          previewSurface: _cream,
          uiBrightness: Brightness.light,
        );

  @override
  ColorScheme colorScheme(ColorScheme base) => _scheme;

  @override
  BorderRadiusGeometry cardRadius(BorderRadiusGeometry radius) =>
      radius == BorderRadius.zero ? radius : BorderRadius.circular(18);

  @override
  double get navBlur => 0;

  @override
  BorderSide? navTopBorder(ColorScheme scheme) =>
      const BorderSide(color: _ink, width: 2);

  @override
  Widget background({required Color accent, required double glowAlpha}) =>
      MemphisPopBackground(accent: accent, glowAlpha: glowAlpha);

  @override
  Widget buildPreview(Color accent) =>
      MemphisPopBackground(accent: accent, glowAlpha: 0.2);

  @override
  UserCardTheme userCard(ColorScheme scheme) => MemphisPopUserCardTheme(scheme);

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
        color: (tint ?? scheme.surfaceContainerLowest)
            .withOpacity(tintOpacity < 0.9 ? 0.94 : tintOpacity),
        borderRadius: radius,
        border: borderOpacity <= 0
            ? null
            : Border.all(color: _ink.withOpacity(0.9), width: 2),
        boxShadow: boxShadow ??
            [
              BoxShadow(
                color: _ink.withValues(alpha: 0.85),
                offset: const Offset(4, 4),
                blurRadius: 0,
              ),
            ],
      ),
      child: child,
    );
    return clip ? ClipRRect(borderRadius: radius, child: inner) : inner;
  }
}

/// 孟菲斯背景：奶油底 + 粗描边撞色几何 + 波点 + 波浪线。
class MemphisPopBackground extends StatelessWidget {
  final Color accent;
  final double glowAlpha;

  const MemphisPopBackground({
    super.key,
    required this.accent,
    this.glowAlpha = 0.12,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _MemphisPopPainter(accent: accent, glowAlpha: glowAlpha),
      child: const SizedBox.expand(),
    );
  }
}

class _MemphisPopPainter extends CustomPainter {
  final Color accent;
  final double glowAlpha;

  const _MemphisPopPainter({required this.accent, required this.glowAlpha});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final strength = (glowAlpha / 0.12).clamp(0.55, 1.9);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFFFFFBF2),
            _cream,
            const Color(0xFFFFEFD6),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..color = _ink.withValues(alpha: 0.55 * strength.clamp(0.6, 1.2));
    final unit = math.min(w, h);

    // 右上大黄圆
    final circleCenter = Offset(w * 0.84, h * 0.14);
    final circleRadius = unit * 0.28;
    canvas.drawCircle(
      circleCenter,
      circleRadius,
      Paint()..color = _yellow.withValues(alpha: 0.5 * strength.clamp(0.6, 1.4)),
    );
    canvas.drawCircle(circleCenter, circleRadius, stroke);

    // 左下半圆
    final halfCenter = Offset(w * 0.08, h * 0.78);
    final halfRadius = unit * 0.22;
    final halfRect = Rect.fromCircle(center: halfCenter, radius: halfRadius);
    canvas.drawArc(
      halfRect,
      -math.pi / 2,
      math.pi,
      true,
      Paint()..color = _pink.withValues(alpha: 0.32 * strength),
    );
    canvas.drawArc(halfRect, -math.pi / 2, math.pi, true, stroke);

    // 右下蓝色三角
    final tri = Path()
      ..moveTo(w * 0.74, h * 0.7)
      ..lineTo(w * 0.96, h * 0.92)
      ..lineTo(w * 0.62, h * 0.94)
      ..close();
    canvas.drawPath(
      tri,
      Paint()..color = _blue.withValues(alpha: 0.28 * strength),
    );
    canvas.drawPath(tri, stroke);

    // 左上波浪线
    final wave = Path()..moveTo(-w * 0.02, h * 0.3);
    final waveY = h * 0.3;
    for (var i = 1; i <= 24; i++) {
      final x = -w * 0.02 + (w * 0.42) * i / 24;
      final y = waveY + math.sin(i * 0.9) * unit * 0.035;
      wave.lineTo(x, y);
    }
    canvas.drawPath(
      wave,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = _ink.withValues(alpha: 0.3 * strength),
    );

    // 波点阵
    final dotPaint = Paint()
      ..color = _ink.withValues(alpha: 0.16 * strength);
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 5; col++) {
        final dx = w * 0.46 + col * 12.0;
        final dy = h * 0.06 + row * 12.0;
        canvas.drawCircle(Offset(dx, dy), 1.8, dotPaint);
      }
    }

    // 加号与斜纹块
    final plusPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = _pink.withValues(alpha: 0.42 * strength);
    for (final p in [
      Offset(w * 0.2, h * 0.56),
      Offset(w * 0.9, h * 0.42),
    ]) {
      canvas.drawLine(p.translate(-7, 0), p.translate(7, 0), plusPaint);
      canvas.drawLine(p.translate(0, -7), p.translate(0, 7), plusPaint);
    }

    canvas.save();
    canvas.translate(w * 0.14, h * 0.14);
    canvas.rotate(0.35);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-22, -8, 44, 16),
        const Radius.circular(4),
      ),
      Paint()..color = accent.withValues(alpha: 0.2 * strength),
    );
    canvas.restore();

    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 0.9,
          colors: [
            Colors.transparent,
            const Color(0xFFB48A5A).withValues(alpha: 0.12),
          ],
          stops: const [0.55, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _MemphisPopPainter old) =>
      old.accent != accent || old.glowAlpha != glowAlpha;
}

class MemphisPopUserCardTheme extends UserCardTheme {
  const MemphisPopUserCardTheme(super.scheme);

  Color _accent(bool isVip) => isVip ? _yellow : _pink;
  Color _deep(bool isVip) => isVip ? _pink : _blue;

  @override
  Color accent(bool isVip) => _accent(isVip);

  @override
  Color accentDeep(bool isVip) => _deep(isVip);

  @override
  Color labelColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color badgeForeground(bool isVip) => _ink;

  @override
  Color actionForeground() => _ink;

  @override
  Color renewForeground(bool isVip) => _ink;

  @override
  Color checkInForeground(bool checked) => checked ? _ink : Colors.white;

  @override
  Color messageForeground(bool hasUnread) => hasUnread ? Colors.white : _ink;

  @override
  Color valueColor(Color accent, bool isVip) => _ink;

  @override
  Color sheetAccent(bool isVip) => _accent(isVip);

  @override
  Color sheetOnAccent() => _ink;

  @override
  Color sheetTitleColor(bool isVip) => _ink;

  @override
  Color sheetBalanceColor(bool isVip) => _ink;

  @override
  Color sheetRechargeColor() => _blue;

  @override
  Color sheetOnRecharge() => Colors.white;

  @override
  Color sheetHandleColor() => _ink.withValues(alpha: 0.35);

  @override
  Color autoRenewColor(bool enabled) => enabled ? _blue : _ink;

  @override
  Color autoRenewBackground(bool enabled) =>
      enabled ? _blue.withValues(alpha: 0.14) : Colors.transparent;

  @override
  Color packPriceColor() => _pink;

  @override
  Color? dividerColor() => _ink.withValues(alpha: 0.25);

  @override
  Color? sheetBackgroundColor() => _cream;

  @override
  ShapeBorder? sheetShape() => const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: _ink, width: 2),
      );

  @override
  BorderRadius get outerRadius => BorderRadius.circular(18);
  @override
  BorderRadius get sectionRadius => BorderRadius.circular(14);
  @override
  BorderRadius get chipRadius => BorderRadius.circular(10);
  @override
  BorderRadius get badgeRadius => BorderRadius.circular(20);
  @override
  BorderRadius get actionRadius => BorderRadius.circular(12);
  @override
  BorderRadius get renewRadius => BorderRadius.circular(12);

  @override
  BoxDecoration outerDecoration(bool isVip) => BoxDecoration(
        borderRadius: outerRadius,
        color: scheme.surfaceContainerLowest,
        border: Border.all(color: _ink, width: 2),
        boxShadow: const [
          BoxShadow(
            color: _yellow,
            offset: Offset(5, 5),
            blurRadius: 0,
          ),
        ],
      );

  @override
  BoxDecoration sectionDecoration(bool isVip) => BoxDecoration(
        borderRadius: sectionRadius,
        color: isVip ? _yellow.withValues(alpha: 0.28) : Colors.white,
        border: Border.all(color: _ink, width: 1.5),
      );

  @override
  BoxDecoration chipDecoration(bool isVip) => BoxDecoration(
        color: isVip ? _yellow.withValues(alpha: 0.35) : _pink.withValues(alpha: 0.1),
        borderRadius: chipRadius,
        border: Border.all(color: _ink, width: 1.5),
      );

  @override
  BoxDecoration badgeDecoration(bool isVip) => BoxDecoration(
        color: _accent(isVip),
        borderRadius: badgeRadius,
        border: Border.all(color: _ink, width: 1.5),
        boxShadow: const [
          BoxShadow(color: _ink, offset: Offset(2, 2), blurRadius: 0),
        ],
      );

  @override
  BoxDecoration actionDecoration(Color swissColor) => BoxDecoration(
        color: Colors.white,
        borderRadius: actionRadius,
        border: Border.all(color: _ink, width: 1.5),
        boxShadow: const [
          BoxShadow(color: _ink, offset: Offset(2, 2), blurRadius: 0),
        ],
      );

  @override
  BoxDecoration checkInDecoration(bool checked) => BoxDecoration(
        color: checked ? Colors.white : _pink,
        borderRadius: actionRadius,
        border: Border.all(color: _ink, width: 1.5),
        boxShadow: checked
            ? null
            : const [BoxShadow(color: _ink, offset: Offset(2, 2), blurRadius: 0)],
      );

  @override
  BoxDecoration messageDecoration(bool hasUnread) => BoxDecoration(
        color: hasUnread ? _pink : Colors.white,
        borderRadius: actionRadius,
        border: Border.all(color: _ink, width: 1.5),
        boxShadow: const [
          BoxShadow(color: _ink, offset: Offset(2, 2), blurRadius: 0),
        ],
      );

  @override
  BoxDecoration renewDecoration(bool isVip) => BoxDecoration(
        color: _accent(isVip),
        borderRadius: renewRadius,
        border: Border.all(color: _ink, width: 1.5),
        boxShadow: const [
          BoxShadow(color: _ink, offset: Offset(2, 2), blurRadius: 0),
        ],
      );

  @override
  BoxDecoration packDecoration() => BoxDecoration(
        borderRadius: chipRadius,
        border: Border.all(color: _ink, width: 1.5),
        color: Colors.white,
      );
}
