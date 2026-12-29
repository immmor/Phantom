import 'package:flutter/material.dart';

import 'app_theme.dart';

/// 孔版印刷：专色叠印 + 半调网点 + 错版重影，像一张独立印刷海报。
const risographTheme = RisographTheme();

const _paper = Color(0xFFF4EFE0);
const _paperHigh = Color(0xFFFBF7EC);
const _ink = Color(0xFF1E2430);
const _inkSoft = Color(0xFF5B5F6E);
const _pink = Color(0xFFFF4F8B);
const _pinkDeep = Color(0xFFD62E68);
const _blue = Color(0xFF2C6BF2);
const _blueDeep = Color(0xFF1F4FD1);
const _yellow = Color(0xFFFFC53D);
const _green = Color(0xFF23C48E);
const _greenDeep = Color(0xFF12855F);

const _scheme = ColorScheme.light(
  primary: _blue,
  onPrimary: Colors.white,
  primaryContainer: Color(0xFFD8E2FF),
  onPrimaryContainer: Color(0xFF10266B),
  secondary: _pink,
  onSecondary: Color(0xFF3A0C1F),
  secondaryContainer: Color(0xFFFFD9E4),
  onSecondaryContainer: Color(0xFF4E0A24),
  tertiary: _yellow,
  onTertiary: Color(0xFF3A2A00),
  tertiaryContainer: Color(0xFFFFEEBE),
  onTertiaryContainer: Color(0xFF4A3400),
  error: Color(0xFFE23A3A),
  onError: Colors.white,
  errorContainer: Color(0xFFFFD9D6),
  onErrorContainer: Color(0xFF4C0F0D),
  surface: _paper,
  onSurface: _ink,
  surfaceContainerLowest: Color(0xFFFEFBF3),
  surfaceContainerLow: Color(0xFFF8F3E7),
  surfaceContainer: Color(0xFFF1EBDD),
  surfaceContainerHigh: Color(0xFFE9E1D0),
  surfaceContainerHighest: Color(0xFFDFD5C1),
  onSurfaceVariant: _inkSoft,
  outline: Color(0xFF2B3345),
  outlineVariant: Color(0xFFBDB39E),
  inverseSurface: _ink,
  onInverseSurface: _paperHigh,
  inversePrimary: Color(0xFF9DB4FF),
  surfaceTint: _blue,
  scrim: Color(0xFF11151F),
);

class RisographTheme extends AppTheme {
  const RisographTheme()
      : super(
          id: 'risograph',
          label: '孔版印刷',
          description: '孔版叠色 · 半调网点 · 错版重影',
          previewAccent: _pink,
          previewSurface: _paperHigh,
          uiBrightness: Brightness.light,
        );

  @override
  ColorScheme colorScheme(ColorScheme base) => _scheme;

  @override
  BorderRadiusGeometry cardRadius(BorderRadiusGeometry radius) =>
      radius == BorderRadius.zero ? radius : BorderRadius.circular(6);

  /// 印刷品不需要毛玻璃，导航栏保持实色纸面。
  @override
  double get navBlur => 0;

  @override
  BorderSide? navTopBorder(ColorScheme scheme) =>
      BorderSide(color: _ink.withValues(alpha: 0.35), width: 1.5);

  @override
  Widget background({required Color accent, required double glowAlpha}) =>
      RisographBackground(accent: accent, glowAlpha: glowAlpha);

  @override
  Widget buildPreview(Color accent) =>
      RisographBackground(accent: accent, glowAlpha: 0.2);

  @override
  UserCardTheme userCard(ColorScheme scheme) => RisographUserCardTheme(scheme);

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
        color: (tint ?? scheme.surfaceContainerLow)
            .withValues(alpha: tintOpacity < 0.96 ? 0.96 : tintOpacity),
        borderRadius: radius,
        border: borderOpacity <= 0
            ? null
            : Border.all(
                color: _ink.withValues(alpha: 0.75 * borderOpacity),
                width: 1.4,
              ),
        boxShadow: boxShadow ??
            [
              BoxShadow(
                color: _blue.withValues(alpha: 0.26),
                offset: const Offset(6, 6),
                blurRadius: 0,
              ),
              BoxShadow(
                color: _pink.withValues(alpha: 0.2),
                offset: const Offset(2, 10),
                blurRadius: 0,
              ),
            ],
      ),
      child: child,
    );
    return clip ? ClipRRect(borderRadius: radius, child: inner) : inner;
  }
}

/// 孔版印刷背景：纸底 + 多彩半调网点 + 错版圆环/三角 + 套准标记。
class RisographBackground extends StatelessWidget {
  final Color accent;
  final double glowAlpha;

  const RisographBackground({
    super.key,
    required this.accent,
    this.glowAlpha = 0.12,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _RisographPainter(accent: accent, glowAlpha: glowAlpha),
      child: const SizedBox.expand(),
    );
  }
}

class _RisographPainter extends CustomPainter {
  final Color accent;
  final double glowAlpha;

  const _RisographPainter({required this.accent, required this.glowAlpha});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final strength = (glowAlpha / 0.12).clamp(0.6, 1.8);

    // 纸张底色
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFBF7EC), _paper, Color(0xFFEDE6D5)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    // 错版重影：同一图形用两种专色偏移叠印
    _ring(canvas, Offset(w * 0.82, h * 0.2), w * 0.12, _pink);
    _ring(canvas, Offset(w * 0.82 + 5, h * 0.2 + 4), w * 0.12, _blue);
    _triangle(canvas, Offset(w * 0.2, h * 0.76), w * 0.14, _yellow);
    _triangle(canvas, Offset(w * 0.2 + 6, h * 0.76 + 5), w * 0.14, _pink);

    // 半调网点色域
    _halftone(canvas, size, Offset(w * 0.84, h * 0.18), w * 0.34, _pink,
        5.2, 0.55 * strength);
    _halftone(canvas, size, Offset(w * 0.16, h * 0.8), w * 0.3, _blue,
        4.8, 0.5 * strength);
    _halftone(canvas, size, Offset(w * 0.52, h * 0.5), w * 0.2, _yellow,
        4.0, 0.32 * strength);
    _halftone(canvas, size, Offset(w * 0.92, h * 0.82), w * 0.18, _green,
        3.6, 0.28 * strength);
    _halftone(canvas, size, Offset(w * 0.1, h * 0.16), w * 0.16, accent,
        3.4, 0.2 * strength);

    // 套准标记
    _regMark(canvas, Offset(w - 28, h - 28));
    _regMark(canvas, Offset(28, h - 28));

    // 纸面颗粒
    final grain = Paint();
    for (var i = 0; i < 110; i++) {
      final rx = ((i * 197 + 53) % 1000) / 1000;
      final ry = ((i * 271 + 89) % 1000) / 1000;
      grain.color = _ink.withValues(alpha: 0.035 + (i % 3) * 0.01);
      canvas.drawCircle(Offset(rx * w, ry * h), i % 4 == 0 ? 1.4 : 0.9, grain);
    }
  }

  void _halftone(
    Canvas canvas,
    Size size,
    Offset center,
    double radius,
    Color color,
    double maxDot,
    double opacity,
  ) {
    const step = 16.0;
    final paint = Paint()..blendMode = BlendMode.multiply;
    final startX = (center.dx - radius).clamp(0.0, size.width);
    final endX = (center.dx + radius).clamp(0.0, size.width);
    final startY = (center.dy - radius).clamp(0.0, size.height);
    final endY = (center.dy + radius).clamp(0.0, size.height);
    for (double y = startY; y < endY; y += step) {
      for (double x = startX; x < endX; x += step) {
        final d = (Offset(x, y) - center).distance;
        if (d > radius) continue;
        final t = 1 - d / radius;
        paint.color = color.withValues(alpha: opacity * (0.35 + 0.65 * t));
        canvas.drawCircle(
          Offset(x, y),
          maxDot * (0.2 + 0.8 * t),
          paint,
        );
      }
    }
  }

  void _ring(Canvas canvas, Offset center, double radius, Color color) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.16
        ..blendMode = BlendMode.multiply
        ..color = color.withValues(alpha: 0.5),
    );
  }

  void _triangle(Canvas canvas, Offset center, double radius, Color color) {
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..lineTo(center.dx + radius * 0.92, center.dy + radius * 0.7)
      ..lineTo(center.dx - radius * 0.92, center.dy + radius * 0.7)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..blendMode = BlendMode.multiply
        ..color = color.withValues(alpha: 0.42),
    );
  }

  void _regMark(Canvas canvas, Offset center) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _ink.withValues(alpha: 0.25);
    canvas.drawCircle(center, 8, paint);
    canvas.drawLine(center.translate(-14, 0), center.translate(14, 0), paint);
    canvas.drawLine(center.translate(0, -14), center.translate(0, 14), paint);
  }

  @override
  bool shouldRepaint(covariant _RisographPainter old) =>
      old.accent != accent || old.glowAlpha != glowAlpha;
}

class RisographUserCardTheme extends UserCardTheme {
  const RisographUserCardTheme(super.scheme);

  Color _accent(bool isVip) => isVip ? _pinkDeep : _blue;

  Color _deep(bool isVip) => isVip ? _pinkDeep : _blueDeep;

  @override
  Color accent(bool isVip) => _accent(isVip);

  @override
  Color accentDeep(bool isVip) => _deep(isVip);

  @override
  Color labelColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color badgeForeground(bool isVip) => isVip ? Colors.white : _ink;

  @override
  Color actionForeground() => _blue;

  @override
  Color renewForeground(bool isVip) => isVip ? Colors.white : _blue;

  @override
  Color checkInForeground(bool checked) => checked ? _ink : Colors.white;

  @override
  Color messageForeground(bool hasUnread) => hasUnread ? _ink : _blue;

  @override
  Color valueColor(Color accent, bool isVip) => _deep(isVip);

  @override
  Color sheetAccent(bool isVip) => _accent(isVip);

  @override
  Color sheetOnAccent() => Colors.white;

  @override
  Color sheetTitleColor(bool isVip) => _deep(isVip);

  @override
  Color sheetBalanceColor(bool isVip) => _ink;

  @override
  Color sheetRechargeColor() => _yellow;

  @override
  Color sheetOnRecharge() => _ink;

  @override
  Color sheetHandleColor() => _ink.withValues(alpha: 0.3);

  @override
  Color autoRenewColor(bool enabled) => enabled ? _greenDeep : _inkSoft;

  @override
  Color autoRenewBackground(bool enabled) =>
      enabled ? _green.withValues(alpha: 0.16) : Colors.transparent;

  @override
  Color packPriceColor() => _pinkDeep;

  @override
  Color? dividerColor() => _ink.withValues(alpha: 0.14);

  @override
  Color? sheetBackgroundColor() => _paperHigh;

  @override
  ShapeBorder? sheetShape() => RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        side: BorderSide(color: _ink, width: 1.5),
      );

  @override
  BorderRadius get outerRadius => BorderRadius.circular(8);
  @override
  BorderRadius get sectionRadius => BorderRadius.circular(6);
  @override
  BorderRadius get chipRadius => BorderRadius.circular(4);
  @override
  BorderRadius get badgeRadius => BorderRadius.circular(4);
  @override
  BorderRadius get actionRadius => BorderRadius.circular(4);
  @override
  BorderRadius get renewRadius => BorderRadius.circular(4);

  @override
  BoxDecoration outerDecoration(bool isVip) => BoxDecoration(
        borderRadius: outerRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isVip
              ? const [Color(0xFFFFF6F9), Color(0xFFFAF4E8), Color(0xFFFFF0F5)]
              : const [Color(0xFFFDFAF2), _paperHigh, Color(0xFFF6F0E1)],
        ),
        border: Border.all(color: _ink, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: 0.32),
            offset: const Offset(6, 6),
            blurRadius: 0,
          ),
          BoxShadow(
            color: _blue.withValues(alpha: 0.18),
            offset: const Offset(2, 11),
            blurRadius: 0,
          ),
        ],
      );

  @override
  BoxDecoration sectionDecoration(bool isVip) => BoxDecoration(
        borderRadius: sectionRadius,
        color: _paperHigh,
        border: Border.all(color: _ink.withValues(alpha: 0.35), width: 1.2),
      );

  @override
  BoxDecoration chipDecoration(bool isVip) => BoxDecoration(
        color: _paperHigh,
        borderRadius: chipRadius,
        border: Border.all(color: _ink.withValues(alpha: 0.55), width: 1.2),
      );

  @override
  BoxDecoration badgeDecoration(bool isVip) => BoxDecoration(
        gradient: isVip
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_pinkDeep, _blueDeep],
              )
            : null,
        color: isVip ? null : _paperHigh,
        borderRadius: badgeRadius,
        border: isVip ? null : Border.all(color: _ink, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: 0.35),
            offset: const Offset(3, 3),
            blurRadius: 0,
          ),
        ],
      );

  @override
  BoxDecoration actionDecoration(Color swissColor) => BoxDecoration(
        color: _paperHigh,
        borderRadius: actionRadius,
        border: Border.all(color: _ink, width: 1.2),
        boxShadow: const [
          BoxShadow(color: _ink, offset: Offset(2, 2), blurRadius: 0),
        ],
      );

  @override
  BoxDecoration checkInDecoration(bool checked) => BoxDecoration(
        gradient: checked
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_pinkDeep, _pink],
              ),
        color: checked ? _paperHigh : null,
        borderRadius: actionRadius,
        border: Border.all(color: _ink, width: 1.2),
        boxShadow: checked
            ? const [BoxShadow(color: _ink, offset: Offset(2, 2), blurRadius: 0)]
            : [
                BoxShadow(
                  color: _pink.withValues(alpha: 0.45),
                  offset: const Offset(3, 3),
                  blurRadius: 0,
                ),
              ],
      );

  @override
  BoxDecoration messageDecoration(bool hasUnread) => BoxDecoration(
        color: hasUnread ? _yellow : _paperHigh,
        borderRadius: actionRadius,
        border: Border.all(color: _ink, width: 1.2),
        boxShadow: const [
          BoxShadow(color: _ink, offset: Offset(2, 2), blurRadius: 0),
        ],
      );

  @override
  BoxDecoration renewDecoration(bool isVip) => BoxDecoration(
        gradient: isVip
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_pinkDeep, _blueDeep],
              )
            : null,
        color: isVip ? null : _blue.withValues(alpha: 0.1),
        borderRadius: renewRadius,
        border: Border.all(
          color: isVip ? _ink : _blue.withValues(alpha: 0.6),
          width: 1.2,
        ),
        boxShadow: isVip
            ? [
                BoxShadow(
                  color: _pinkDeep.withValues(alpha: 0.4),
                  offset: const Offset(3, 3),
                  blurRadius: 0,
                ),
              ]
            : null,
      );

  @override
  BoxDecoration packDecoration() => BoxDecoration(
        borderRadius: chipRadius,
        color: _paperHigh,
        border: Border.all(color: _ink.withValues(alpha: 0.45), width: 1.2),
      );
}
