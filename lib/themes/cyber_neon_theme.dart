import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// 赛博霓虹：透视光网 + 荧光描边 + 等宽字形。
const cyberNeonTheme = CyberNeonTheme();

const _scheme = ColorScheme.dark(
  primary: Color(0xFFFF3D9A),
  onPrimary: Color(0xFF14051A),
  primaryContainer: Color(0xFF3D1030),
  onPrimaryContainer: Color(0xFFFFD6EC),
  secondary: Color(0xFF00E5FF),
  onSecondary: Color(0xFF001B22),
  secondaryContainer: Color(0xFF083340),
  onSecondaryContainer: Color(0xFFD0FAFF),
  tertiary: Color(0xFFB388FF),
  onTertiary: Color(0xFF1A0A2E),
  tertiaryContainer: Color(0xFF271447),
  onTertiaryContainer: Color(0xFFEBE0FF),
  error: Color(0xFFFF5A6E),
  onError: Color(0xFF2C0008),
  errorContainer: Color(0xFF43101A),
  onErrorContainer: Color(0xFFFFD9DE),
  surface: Color(0xFF0A0614),
  onSurface: Color(0xFFF3EAFF),
  surfaceContainerLowest: Color(0xFF05030C),
  surfaceContainerLow: Color(0xFF0E091C),
  surfaceContainer: Color(0xFF140D26),
  surfaceContainerHigh: Color(0xFF1B1231),
  surfaceContainerHighest: Color(0xFF23183D),
  onSurfaceVariant: Color(0xFFB9A7D6),
  outline: Color(0xFF6C518F),
  outlineVariant: Color(0xFF3B2959),
  inverseSurface: Color(0xFFF3EAFF),
  onInverseSurface: Color(0xFF1B1231),
  inversePrimary: Color(0xFFC80074),
  surfaceTint: Color(0xFFFF3D9A),
  scrim: Color(0xFF020008),
);

class CyberNeonTheme extends AppTheme {
  const CyberNeonTheme()
      : super(
          id: 'cyber_neon',
          label: '赛博霓虹',
          description: '透视光网 · 荧光描边 · 等宽字形',
          previewAccent: const Color(0xFFFF3D9A),
          previewSurface: const Color(0xFF0A0614),
          fontFamily: 'JetBrainsMono',
          uiBrightness: Brightness.dark,
        );

  @override
  ColorScheme colorScheme(ColorScheme base) => _scheme;

  @override
  BorderRadiusGeometry cardRadius(BorderRadiusGeometry radius) =>
      radius == BorderRadius.zero ? radius : BorderRadius.circular(8);

  @override
  double get navBlur => 8;

  @override
  BorderSide? navTopBorder(ColorScheme scheme) =>
      BorderSide(color: scheme.primary.withValues(alpha: 0.45));

  @override
  Widget background({required Color accent, required double glowAlpha}) =>
      CyberNeonBackground(accent: accent, glowAlpha: glowAlpha);

  @override
  Widget buildPreview(Color accent) =>
      CyberNeonBackground(accent: accent, glowAlpha: 0.14);

  @override
  UserCardTheme userCard(ColorScheme scheme) =>
      CyberNeonUserCardTheme(scheme);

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
            .withOpacity(tintOpacity < 0.86 ? 0.9 : tintOpacity),
        borderRadius: radius,
        border: borderOpacity <= 0
            ? null
            : Border.all(
                color: scheme.primary.withOpacity(0.5 * borderOpacity),
                width: 1,
              ),
        boxShadow: boxShadow ??
            [
              BoxShadow(
                color: scheme.primary.withOpacity(0.14),
                blurRadius: 18,
              ),
              BoxShadow(
                color: scheme.secondary.withOpacity(0.08),
                blurRadius: 32,
                offset: const Offset(0, 8),
              ),
            ],
      ),
      child: child,
    );
    return clip ? ClipRRect(borderRadius: radius, child: inner) : inner;
  }
}

/// 赛博霓虹背景：斜向双色光束 + 透视地平线光网 + 扫描线与星点。
class CyberNeonBackground extends StatelessWidget {
  final Color accent;
  final double glowAlpha;

  const CyberNeonBackground({
    super.key,
    required this.accent,
    this.glowAlpha = 0.12,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _CyberNeonPainter(accent: accent, glowAlpha: glowAlpha),
      child: const SizedBox.expand(),
    );
  }
}

class _CyberNeonPainter extends CustomPainter {
  final Color accent;
  final double glowAlpha;

  const _CyberNeonPainter({required this.accent, required this.glowAlpha});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final strength = (glowAlpha / 0.1).clamp(0.5, 2.2);
    const magenta = Color(0xFFFF3D9A);
    const cyan = Color(0xFF00E5FF);
    final horizon = h * 0.58;
    final vanishX = w * 0.5;
    final rect = Offset.zero & size;

    canvas.drawRect(rect, Paint()..color = const Color(0xFF080412));

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            magenta.withValues(alpha: 0.26 * strength),
            const Color(0xFF1A0B33).withValues(alpha: 0.35),
            cyan.withValues(alpha: 0.22 * strength),
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(rect),
    );

    _drawGlow(canvas, Offset(w * 0.12, h * 0.08),
        math.max(w, h) * 0.7, magenta.withValues(alpha: 0.24 * strength));
    _drawGlow(canvas, Offset(w * 0.88, h * 0.92),
        math.max(w, h) * 0.65, cyan.withValues(alpha: 0.2 * strength));
    _drawGlow(canvas, Offset(vanishX, horizon),
        math.max(w, h) * 0.45, accent.withValues(alpha: 0.14 * strength));

    final skyPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 9; i++) {
      final x = w * (0.08 + i * 0.115);
      skyPaint.color = (i.isEven ? magenta : cyan).withValues(alpha: 0.07);
      canvas.drawLine(Offset(x, 0), Offset(x - w * 0.18, horizon), skyPaint);
    }
    final starPaint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < 34; i++) {
      final rx = ((i * 73 + 19) % 1000) / 1000;
      final ry = ((i * 131 + 47) % 1000) / 1000;
      starPaint.color = (i % 3 == 0 ? cyan : Colors.white)
          .withValues(alpha: i % 4 == 0 ? 0.55 : 0.22);
      canvas.drawCircle(
        Offset(rx * w, ry * horizon * 0.92),
        i % 5 == 0 ? 1.6 : 0.9,
        starPaint,
      );
    }

    final floorHeight = h - horizon;
    final floorPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final fadeShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        cyan.withValues(alpha: 0.02),
        cyan.withValues(alpha: 0.24),
        cyan.withValues(alpha: 0.34),
      ],
    ).createShader(Rect.fromLTWH(0, horizon, w, floorHeight));

    for (var i = -8; i <= 8; i++) {
      floorPaint.shader = fadeShader;
      canvas.drawLine(Offset(vanishX, horizon),
          Offset(vanishX + i * (w / 5), h), floorPaint);
    }
    for (var i = 1; i <= 12; i++) {
      final t = math.pow(i / 12, 2.1);
      final y = horizon + floorHeight * t;
      floorPaint.shader = null;
      floorPaint.color = (i % 3 == 0 ? magenta : cyan)
          .withValues(alpha: 0.05 + 0.24 * t);
      canvas.drawLine(Offset(0, y), Offset(w, y), floorPaint);
    }

    final scanPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.018)
      ..strokeWidth = 1;
    for (double y = 0; y < h; y += 4) {
      canvas.drawLine(Offset(0, y), Offset(w, y), scanPaint);
    }

    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 0.85,
          colors: [
            Colors.transparent,
            const Color(0xFF05020C).withValues(alpha: 0.55),
          ],
          stops: const [0.45, 1.0],
        ).createShader(rect),
    );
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
  bool shouldRepaint(covariant _CyberNeonPainter old) =>
      old.accent != accent || old.glowAlpha != glowAlpha;
}

class CyberNeonUserCardTheme extends UserCardTheme {
  const CyberNeonUserCardTheme(super.scheme);

  Color _accent(bool isVip) =>
      isVip ? scheme.secondary : scheme.primary;
  Color _deep(bool isVip) =>
      isVip ? scheme.primary : scheme.secondary;

  @override
  Color accent(bool isVip) => _accent(isVip);

  @override
  Color accentDeep(bool isVip) => _deep(isVip);

  @override
  Color labelColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color badgeForeground(bool isVip) => _accent(isVip);

  @override
  Color actionForeground() => scheme.primary;

  @override
  Color renewForeground(bool isVip) => _accent(isVip);

  @override
  Color checkInForeground(bool checked) =>
      checked ? scheme.secondary : scheme.primary;

  @override
  Color messageForeground(bool hasUnread) =>
      hasUnread ? scheme.secondary : scheme.primary;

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
  Color sheetRechargeColor() => scheme.primary;

  @override
  Color sheetOnRecharge() => scheme.onPrimary;

  @override
  Color sheetHandleColor() => scheme.primary.withValues(alpha: 0.5);

  @override
  Color autoRenewColor(bool enabled) =>
      enabled ? scheme.secondary : scheme.primary;

  @override
  Color autoRenewBackground(bool enabled) =>
      (enabled ? scheme.secondary : scheme.primary)
          .withValues(alpha: enabled ? 0.12 : 0.04);

  @override
  Color packPriceColor() => scheme.primary;

  @override
  Color? dividerColor() => scheme.primary.withValues(alpha: 0.3);

  @override
  Color? sheetBackgroundColor() => scheme.surfaceContainerLow;

  @override
  ShapeBorder? sheetShape() => RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        side: BorderSide(color: scheme.primary.withValues(alpha: 0.55)),
      );

  @override
  BorderRadius get outerRadius => BorderRadius.circular(8);
  @override
  BorderRadius get sectionRadius => BorderRadius.circular(6);
  @override
  BorderRadius get chipRadius => BorderRadius.circular(4);
  @override
  BorderRadius get badgeRadius => chipRadius;
  @override
  BorderRadius get actionRadius => chipRadius;
  @override
  BorderRadius get renewRadius => chipRadius;

  @override
  BoxDecoration outerDecoration(bool isVip) => BoxDecoration(
        borderRadius: outerRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.surfaceContainerLow.withValues(alpha: 0.96),
            scheme.surfaceContainer.withValues(alpha: 0.96),
          ],
        ),
        border: Border.all(color: _accent(isVip).withValues(alpha: 0.55), width: 1.5),
        boxShadow: [
          BoxShadow(color: _accent(isVip).withValues(alpha: 0.18), blurRadius: 22),
          BoxShadow(
            color: _deep(isVip).withValues(alpha: 0.1),
            blurRadius: 36,
            offset: const Offset(0, 8),
          ),
        ],
      );

  @override
  BoxDecoration sectionDecoration(bool isVip) => BoxDecoration(
        borderRadius: sectionRadius,
        gradient: LinearGradient(
          colors: [
            _accent(isVip).withValues(alpha: 0.12),
            _accent(isVip).withValues(alpha: 0.03),
          ],
        ),
        border: Border.all(color: _accent(isVip).withValues(alpha: 0.35)),
      );

  @override
  BoxDecoration chipDecoration(bool isVip) => BoxDecoration(
        color: _accent(isVip).withValues(alpha: 0.08),
        borderRadius: chipRadius,
        border: Border.all(color: _accent(isVip).withValues(alpha: 0.24)),
      );

  @override
  BoxDecoration badgeDecoration(bool isVip) => BoxDecoration(
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.9),
        borderRadius: badgeRadius,
        border: Border.all(color: _accent(isVip).withValues(alpha: 0.55)),
      );

  @override
  BoxDecoration actionDecoration(Color swissColor) => BoxDecoration(
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.9),
        borderRadius: actionRadius,
        border: Border.all(color: scheme.primary.withValues(alpha: 0.45)),
      );

  @override
  BoxDecoration checkInDecoration(bool checked) => BoxDecoration(
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.9),
        borderRadius: actionRadius,
        border: Border.all(
          color: checkInForeground(checked).withValues(alpha: 0.5),
        ),
      );

  @override
  BoxDecoration messageDecoration(bool hasUnread) => BoxDecoration(
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.9),
        borderRadius: actionRadius,
        border: Border.all(
          color: messageForeground(hasUnread).withValues(alpha: 0.5),
        ),
      );

  @override
  BoxDecoration renewDecoration(bool isVip) => BoxDecoration(
        color: _accent(isVip).withValues(alpha: 0.12),
        borderRadius: renewRadius,
        border: Border.all(color: _accent(isVip).withValues(alpha: 0.6)),
      );

  @override
  BoxDecoration packDecoration() => BoxDecoration(
        borderRadius: chipRadius,
        border: Border.all(color: scheme.primary.withValues(alpha: 0.4)),
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.9),
      );
}
