import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// 极光冰川：极夜底色 + 流动极光带 + 冰晶折射 + 霜面玻璃。
const auroraTheme = AuroraTheme();

const _mint = Color(0xFF5CFFD6);
const _violet = Color(0xFF9D7BFF);
const _ice = Color(0xFF7FD8FF);
const _night = Color(0xFF060B1A);

const _scheme = ColorScheme.dark(
  primary: _mint,
  onPrimary: Color(0xFF00261F),
  primaryContainer: Color(0xFF0D4A42),
  onPrimaryContainer: Color(0xFFC6FFF1),
  secondary: _violet,
  onSecondary: Color(0xFF190B36),
  secondaryContainer: Color(0xFF30205A),
  onSecondaryContainer: Color(0xFFE7DCFF),
  tertiary: _ice,
  onTertiary: Color(0xFF00202E),
  tertiaryContainer: Color(0xFF0F3A4F),
  onTertiaryContainer: Color(0xFFD2F2FF),
  error: Color(0xFFFF6B81),
  onError: Color(0xFF3A0010),
  errorContainer: Color(0xFF4E1220),
  onErrorContainer: Color(0xFFFFD9DF),
  surface: Color(0xFF060B1A),
  onSurface: Color(0xFFE6F4FF),
  surfaceContainerLowest: Color(0xFF040812),
  surfaceContainerLow: Color(0xFF0A1326),
  surfaceContainer: Color(0xFF0E1A33),
  surfaceContainerHigh: Color(0xFF152442),
  surfaceContainerHighest: Color(0xFF1D3053),
  onSurfaceVariant: Color(0xFFA8C0DA),
  outline: Color(0xFF4F719A),
  outlineVariant: Color(0xFF2C4366),
  inverseSurface: Color(0xFFE6F4FF),
  onInverseSurface: Color(0xFF0E1A33),
  inversePrimary: Color(0xFF00796A),
  surfaceTint: _mint,
  scrim: Color(0xFF02050C),
);

class AuroraTheme extends AppTheme {
  const AuroraTheme()
      : super(
          id: 'aurora',
          label: '极光冰川',
          description: '极光流带 · 冰晶折射 · 霜面玻璃',
          previewAccent: _mint,
          previewSurface: _night,
          uiBrightness: Brightness.dark,
        );

  @override
  ColorScheme colorScheme(ColorScheme base) => _scheme;

  @override
  BorderRadiusGeometry cardRadius(BorderRadiusGeometry radius) =>
      radius == BorderRadius.zero ? radius : BorderRadius.circular(20);

  @override
  double get navBlur => 24;

  @override
  BorderSide? navTopBorder(ColorScheme scheme) =>
      BorderSide(color: _ice.withValues(alpha: 0.22));

  @override
  Widget background({required Color accent, required double glowAlpha}) =>
      AuroraBackground(accent: accent, glowAlpha: glowAlpha);

  @override
  Widget buildPreview(Color accent) =>
      AuroraBackground(accent: accent, glowAlpha: 0.16);

  @override
  UserCardTheme userCard(ColorScheme scheme) => AuroraUserCardTheme(scheme);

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
        color: (tint ?? scheme.surfaceContainer)
            .withOpacity(tintOpacity < 0.82 ? 0.82 : tintOpacity),
        borderRadius: radius,
        border: borderOpacity <= 0
            ? null
            : Border.all(
                color: _ice.withOpacity(0.22 * borderOpacity * 2),
                width: 1,
              ),
        boxShadow: boxShadow ??
            [
              BoxShadow(
                color: _mint.withOpacity(0.08),
                blurRadius: 20,
              ),
              BoxShadow(
                color: Colors.black.withOpacity(0.35),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
      ),
      child: child,
    );
    return clip ? ClipRRect(borderRadius: radius, child: inner) : inner;
  }
}

/// 极光背景：极夜星空 + 多层流动极光带 + 底部冰晶切面。
class AuroraBackground extends StatelessWidget {
  final Color accent;
  final double glowAlpha;

  const AuroraBackground({
    super.key,
    required this.accent,
    this.glowAlpha = 0.12,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _AuroraPainter(accent: accent, glowAlpha: glowAlpha),
      child: const SizedBox.expand(),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  final Color accent;
  final double glowAlpha;

  const _AuroraPainter({required this.accent, required this.glowAlpha});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final strength = (glowAlpha / 0.1).clamp(0.55, 2.0);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xFF040814),
            _night,
            const Color(0xFF081427),
          ],
          stops: const [0.0, 0.52, 1.0],
        ).createShader(rect),
    );

    // 冷色天光晕
    _drawGlow(canvas, Offset(w * 0.18, h * 0.2), math.max(w, h) * 0.62,
        _violet.withValues(alpha: 0.16 * strength));
    _drawGlow(canvas, Offset(w * 0.86, h * 0.76), math.max(w, h) * 0.58,
        _ice.withValues(alpha: 0.13 * strength));

    // 星空
    final starPaint = Paint();
    for (var i = 0; i < 48; i++) {
      final rx = ((i * 97 + 13) % 1000) / 1000;
      final ry = ((i * 173 + 41) % 1000) / 1000;
      starPaint.color = (i % 4 == 0 ? _ice : Colors.white)
          .withValues(alpha: i % 3 == 0 ? 0.5 : 0.18);
      canvas.drawCircle(
        Offset(rx * w, ry * h * 0.72),
        i % 6 == 0 ? 1.5 : 0.8,
        starPaint,
      );
    }

    // 极光带：多层柔边曲线叠加，越细越亮
    _drawRibbon(
      canvas,
      size,
      baseY: h * 0.26,
      amplitude: h * 0.12,
      phase: 0.4,
      frequency: 1.8,
      colors: [
        _violet.withValues(alpha: 0.24 * strength),
        _mint.withValues(alpha: 0.3 * strength),
      ],
      layers: const [(46.0, 0.06), (26.0, 0.1), (12.0, 0.16), (4.0, 0.24)],
    );
    _drawRibbon(
      canvas,
      size,
      baseY: h * 0.38,
      amplitude: h * 0.09,
      phase: 2.1,
      frequency: 2.4,
      colors: [
        _mint.withValues(alpha: 0.22 * strength),
        _ice.withValues(alpha: 0.26 * strength),
      ],
      layers: const [(36.0, 0.05), (18.0, 0.09), (8.0, 0.14), (3.0, 0.2)],
    );
    _drawRibbon(
      canvas,
      size,
      baseY: h * 0.5,
      amplitude: h * 0.06,
      phase: 4.3,
      frequency: 1.5,
      colors: [
        accent.withValues(alpha: 0.18 * strength),
        _violet.withValues(alpha: 0.14 * strength),
      ],
      layers: const [(24.0, 0.04), (10.0, 0.08), (4.0, 0.12)],
    );

    // 底部冰晶切面
    final shardPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _ice.withValues(alpha: 0.16 * strength);
    final shardFill = Paint()
      ..color = _ice.withValues(alpha: 0.045 * strength);
    for (var i = 0; i < 5; i++) {
      final cx = w * (0.08 + i * 0.22);
      final baseY = h * (0.9 - (i % 2) * 0.05);
      final height = h * (0.24 + (i % 3) * 0.05);
      final half = w * (0.06 + (i % 2) * 0.025);
      final path = Path()
        ..moveTo(cx, baseY - height)
        ..lineTo(cx + half, baseY)
        ..lineTo(cx - half, baseY)
        ..close();
      canvas.drawPath(path, shardFill);
      canvas.drawPath(path, shardPaint);
    }

    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 0.92,
          colors: [
            Colors.transparent,
            const Color(0xFF02050C).withValues(alpha: 0.55),
          ],
          stops: const [0.5, 1.0],
        ).createShader(rect),
    );
  }

  void _drawRibbon(
    Canvas canvas,
    Size size, {
    required double baseY,
    required double amplitude,
    required double phase,
    required double frequency,
    required List<Color> colors,
    required List<(double, double)> layers,
  }) {
    final w = size.width;
    final h = size.height;
    final path = Path();
    for (var i = 0; i <= 60; i++) {
      final t = i / 60;
      final x = t * w;
      final y = baseY +
          math.sin(t * math.pi * 2 * frequency + phase) * amplitude +
          math.sin(t * math.pi * 2 * frequency * 2.3 + phase * 1.7) *
              amplitude *
              0.28;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final bounds = Rect.fromLTWH(0, baseY - amplitude * 1.4, w, h * 0.6);
    for (final layer in layers) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = layer.$1
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, layer.$1 * 0.45)
          ..shader = LinearGradient(
            colors: [
              colors.first.withValues(alpha: colors.first.a * layer.$2 / 0.16),
              colors.last.withValues(alpha: colors.last.a * layer.$2 / 0.16),
              colors.first.withValues(alpha: colors.first.a * layer.$2 / 0.16),
            ],
          ).createShader(bounds),
      );
    }
  }

  void _drawGlow(Canvas canvas, Offset center, double radius, Color color) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [color, Colors.transparent],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter old) =>
      old.accent != accent || old.glowAlpha != glowAlpha;
}

class AuroraUserCardTheme extends UserCardTheme {
  const AuroraUserCardTheme(super.scheme);

  Color _accent(bool isVip) => isVip ? _ice : _mint;
  Color _deep(bool isVip) => isVip ? _violet : _ice;

  @override
  Color accent(bool isVip) => _accent(isVip);

  @override
  Color accentDeep(bool isVip) => _deep(isVip);

  @override
  Color labelColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color badgeForeground(bool isVip) => scheme.onPrimary;

  @override
  Color actionForeground() => _mint;

  @override
  Color renewForeground(bool isVip) => _accent(isVip);

  @override
  Color checkInForeground(bool checked) =>
      checked ? scheme.secondary : scheme.primary;

  @override
  Color messageForeground(bool hasUnread) =>
      hasUnread ? scheme.tertiary : scheme.onSurface;

  @override
  Color valueColor(Color accent, bool isVip) => accent;

  @override
  Color sheetAccent(bool isVip) => _accent(isVip);

  @override
  Color sheetOnAccent() => scheme.onPrimary;

  @override
  Color sheetTitleColor(bool isVip) => _accent(isVip);

  @override
  Color sheetBalanceColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color sheetRechargeColor() => scheme.secondary;

  @override
  Color sheetOnRecharge() => scheme.onSecondary;

  @override
  Color sheetHandleColor() => scheme.onSurfaceVariant.withValues(alpha: 0.4);

  @override
  Color autoRenewColor(bool enabled) =>
      enabled ? scheme.tertiary : scheme.primary;

  @override
  Color autoRenewBackground(bool enabled) =>
      (enabled ? scheme.tertiary : scheme.primary)
          .withValues(alpha: enabled ? 0.12 : 0.04);

  @override
  Color packPriceColor() => scheme.primary;

  @override
  Color? dividerColor() => _ice.withValues(alpha: 0.2);

  @override
  Color? sheetBackgroundColor() => scheme.surfaceContainerLow;

  @override
  ShapeBorder? sheetShape() => RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: _ice.withValues(alpha: 0.28)),
      );

  @override
  BorderRadius get outerRadius => BorderRadius.circular(20);
  @override
  BorderRadius get sectionRadius => BorderRadius.circular(14);
  @override
  BorderRadius get chipRadius => BorderRadius.circular(10);
  @override
  BorderRadius get badgeRadius => BorderRadius.circular(20);
  @override
  BorderRadius get actionRadius => BorderRadius.circular(14);
  @override
  BorderRadius get renewRadius => BorderRadius.circular(12);

  @override
  BoxDecoration outerDecoration(bool isVip) => BoxDecoration(
        borderRadius: outerRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.surfaceContainerLow.withValues(alpha: 0.95),
            scheme.surfaceContainer.withValues(alpha: 0.95),
          ],
        ),
        border: Border.all(
          color: _accent(isVip).withValues(alpha: 0.42),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: 0.14),
            blurRadius: 24,
          ),
          const BoxShadow(
            color: Color(0x66000000),
            blurRadius: 30,
            offset: Offset(0, 10),
          ),
        ],
      );

  @override
  BoxDecoration sectionDecoration(bool isVip) => BoxDecoration(
        borderRadius: sectionRadius,
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.7),
        border: Border.all(color: _ice.withValues(alpha: 0.16)),
      );

  @override
  BoxDecoration chipDecoration(bool isVip) => BoxDecoration(
        color: _accent(isVip).withValues(alpha: 0.08),
        borderRadius: chipRadius,
        border: Border.all(color: _accent(isVip).withValues(alpha: 0.22)),
      );

  @override
  BoxDecoration badgeDecoration(bool isVip) => BoxDecoration(
        gradient: LinearGradient(
          colors: [_accent(isVip), _deep(isVip)],
        ),
        borderRadius: badgeRadius,
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      );

  @override
  BoxDecoration actionDecoration(Color swissColor) => BoxDecoration(
        borderRadius: actionRadius,
        gradient: const LinearGradient(
          colors: [Color(0xFF1D3053), Color(0xFF152442)],
        ),
        border: Border.all(color: _ice.withValues(alpha: 0.28)),
      );

  @override
  BoxDecoration checkInDecoration(bool checked) => BoxDecoration(
        borderRadius: actionRadius,
        color: checked
            ? scheme.surfaceContainerHigh
            : _accent(false).withValues(alpha: 0.18),
        border: Border.all(
          color: checkInForeground(checked).withValues(alpha: 0.45),
        ),
      );

  @override
  BoxDecoration messageDecoration(bool hasUnread) => BoxDecoration(
        borderRadius: actionRadius,
        color: hasUnread
            ? _accent(false).withValues(alpha: 0.18)
            : scheme.surfaceContainerHigh,
        border: Border.all(
          color: messageForeground(hasUnread).withValues(alpha: 0.45),
        ),
      );

  @override
  BoxDecoration renewDecoration(bool isVip) => BoxDecoration(
        borderRadius: renewRadius,
        color: isVip
            ? _accent(true).withValues(alpha: 0.14)
            : _accent(false).withValues(alpha: 0.1),
        border: Border.all(color: _accent(isVip).withValues(alpha: 0.55)),
      );

  @override
  BoxDecoration packDecoration() => BoxDecoration(
        borderRadius: chipRadius,
        border: Border.all(color: _ice.withValues(alpha: 0.2)),
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.65),
      );
}
