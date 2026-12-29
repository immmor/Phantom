import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// 蒸汽齿轮：皮革暗底 + 黄铜齿轮 + 铆钉铜框 + 怀表刻度。
const steampunkTheme = SteampunkTheme();

const _brass = Color(0xFFD4A24C);
const _copper = Color(0xFFB87333);
const _patina = Color(0xFF7FB7A4);
const _umber = Color(0xFF191209);

const _scheme = ColorScheme.dark(
  primary: _brass,
  onPrimary: Color(0xFF2A1B00),
  primaryContainer: Color(0xFF4A3413),
  onPrimaryContainer: Color(0xFFFFE2B0),
  secondary: _copper,
  onSecondary: Color(0xFF2A1500),
  secondaryContainer: Color(0xFF4B2A10),
  onSecondaryContainer: Color(0xFFFFDCC0),
  tertiary: _patina,
  onTertiary: Color(0xFF05271D),
  tertiaryContainer: Color(0xFF173B30),
  onTertiaryContainer: Color(0xFFCFF5E8),
  error: Color(0xFFE06C5A),
  onError: Color(0xFF350500),
  errorContainer: Color(0xFF4C1710),
  onErrorContainer: Color(0xFFFFDAD3),
  surface: _umber,
  onSurface: Color(0xFFF4E6CA),
  surfaceContainerLowest: Color(0xFF120C06),
  surfaceContainerLow: Color(0xFF1D140B),
  surfaceContainer: Color(0xFF241A10),
  surfaceContainerHigh: Color(0xFF2E2114),
  surfaceContainerHighest: Color(0xFF3A2A1A),
  onSurfaceVariant: Color(0xFFC6B18D),
  outline: Color(0xFF7A5C33),
  outlineVariant: Color(0xFF4A3720),
  inverseSurface: Color(0xFFF4E6CA),
  onInverseSurface: Color(0xFF241A10),
  inversePrimary: Color(0xFF8A621F),
  surfaceTint: _brass,
  scrim: Color(0xFF0B0703),
);

class SteampunkTheme extends AppTheme {
  const SteampunkTheme()
      : super(
          id: 'steampunk',
          label: '蒸汽齿轮',
          description: '黄铜齿轮 · 铆钉铜框 · 怀表刻度',
          previewAccent: _brass,
          previewSurface: _umber,
          uiBrightness: Brightness.dark,
        );

  @override
  ColorScheme colorScheme(ColorScheme base) => _scheme;

  @override
  BorderRadiusGeometry cardRadius(BorderRadiusGeometry radius) =>
      radius == BorderRadius.zero ? radius : BorderRadius.circular(8);

  @override
  double get navBlur => 14;

  @override
  BorderSide? navTopBorder(ColorScheme scheme) =>
      BorderSide(color: _brass.withValues(alpha: 0.5), width: 1.5);

  @override
  Widget background({required Color accent, required double glowAlpha}) =>
      SteampunkBackground(accent: accent, glowAlpha: glowAlpha);

  @override
  Widget buildPreview(Color accent) =>
      SteampunkBackground(accent: accent, glowAlpha: 0.14);

  @override
  UserCardTheme userCard(ColorScheme scheme) => SteampunkUserCardTheme(scheme);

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
            .withOpacity(tintOpacity < 0.9 ? 0.92 : tintOpacity),
        borderRadius: radius,
        border: borderOpacity <= 0
            ? null
            : Border.all(
                color: _brass.withOpacity(0.5 * borderOpacity * 1.5),
                width: 1.5,
              ),
        boxShadow: boxShadow ??
            [
              BoxShadow(
                color: Colors.black.withOpacity(0.45),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: _brass.withOpacity(0.08),
                blurRadius: 24,
              ),
            ],
      ),
      child: child,
    );
    return clip ? ClipRRect(borderRadius: radius, child: inner) : inner;
  }
}

/// 蒸汽齿轮背景：皮革底纹 + 黄铜齿轮组 + 怀表刻度圈 + 铆钉。
class SteampunkBackground extends StatelessWidget {
  final Color accent;
  final double glowAlpha;

  const SteampunkBackground({
    super.key,
    required this.accent,
    this.glowAlpha = 0.12,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SteampunkPainter(accent: accent, glowAlpha: glowAlpha),
      child: const SizedBox.expand(),
    );
  }
}

class _SteampunkPainter extends CustomPainter {
  final Color accent;
  final double glowAlpha;

  const _SteampunkPainter({required this.accent, required this.glowAlpha});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final unit = math.min(w, h);
    final strength = (glowAlpha / 0.12).clamp(0.55, 1.9);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF1E150C),
            _umber,
            const Color(0xFF120C06),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(rect),
    );

    // 皮革斜向纹理
    final hatch = Paint()
      ..strokeWidth = 1
      ..color = _brass.withValues(alpha: 0.035 * strength);
    for (double x = -h; x < w; x += 14) {
      canvas.drawLine(Offset(x, 0), Offset(x + h, h), hatch);
    }

    // 暖色黄铜光晕
    _drawGlow(canvas, Offset(w * 0.82, h * 0.16), unit * 0.7,
        _brass.withValues(alpha: 0.13 * strength));
    _drawGlow(canvas, Offset(w * 0.12, h * 0.84), unit * 0.62,
        accent.withValues(alpha: 0.1 * strength));

    // 怀表刻度圈
    final dialCenter = Offset(w * 0.5, h * 0.44);
    final dialRadius = unit * 0.52;
    final dialPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _brass.withValues(alpha: 0.1 * strength);
    canvas.drawCircle(dialCenter, dialRadius, dialPaint);
    canvas.drawCircle(dialCenter, dialRadius * 0.92, dialPaint);
    for (var i = 0; i < 60; i++) {
      final angle = i / 60 * math.pi * 2;
      final isMajor = i % 5 == 0;
      final outer = dialRadius * 0.92;
      final inner = dialRadius * (isMajor ? 0.84 : 0.88);
      canvas.drawLine(
        dialCenter + Offset(math.cos(angle), math.sin(angle)) * inner,
        dialCenter + Offset(math.cos(angle), math.sin(angle)) * outer,
        Paint()
          ..strokeWidth = isMajor ? 1.6 : 0.8
          ..color = _brass.withValues(alpha: (isMajor ? 0.2 : 0.12) * strength),
      );
    }

    // 黄铜齿轮组
    _drawGear(
      canvas,
      center: Offset(w * 0.88, h * 0.2),
      radius: unit * 0.34,
      teeth: 14,
      color: _brass.withValues(alpha: 0.16 * strength),
      fill: _brass.withValues(alpha: 0.045 * strength),
      rotation: 0.12,
    );
    _drawGear(
      canvas,
      center: Offset(w * 0.08, h * 0.62),
      radius: unit * 0.24,
      teeth: 10,
      color: _copper.withValues(alpha: 0.16 * strength),
      fill: _copper.withValues(alpha: 0.045 * strength),
      rotation: 0.4,
    );
    _drawGear(
      canvas,
      center: Offset(w * 0.78, h * 0.86),
      radius: unit * 0.16,
      teeth: 8,
      color: _brass.withValues(alpha: 0.13 * strength),
      fill: _brass.withValues(alpha: 0.03 * strength),
      rotation: 0.7,
    );

    // 四角铆钉
    const inset = 18.0;
    for (final p in [
      Offset(inset, inset),
      Offset(w - inset, inset),
      Offset(inset, h - inset),
      Offset(w - inset, h - inset),
    ]) {
      canvas.drawCircle(
        p,
        4.5,
        Paint()..color = _brass.withValues(alpha: 0.22 * strength),
      );
      canvas.drawCircle(
        p.translate(-1.2, -1.2),
        1.6,
        Paint()..color = Colors.white.withValues(alpha: 0.16 * strength),
      );
    }

    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 0.95,
          colors: [
            Colors.transparent,
            const Color(0xFF0B0703).withValues(alpha: 0.62),
          ],
          stops: const [0.5, 1.0],
        ).createShader(rect),
    );
  }

  void _drawGear(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required int teeth,
    required Color color,
    required Color fill,
    required double rotation,
  }) {
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = color;
    final body = Paint()..color = fill;

    final path = Path();
    final toothDepth = radius * 0.12;
    for (var i = 0; i < teeth; i++) {
      final a0 = rotation + i / teeth * math.pi * 2;
      final a1 = a0 + math.pi * 2 / teeth * 0.32;
      final a2 = a0 + math.pi * 2 / teeth * 0.5;
      final a3 = a2 + math.pi * 2 / teeth * 0.32;
      final outer = radius;
      final inner = radius - toothDepth;
      void addPoint(double a, double r, ) {
        final p = center + Offset(math.cos(a), math.sin(a)) * r;
        if (i == 0 && a == a0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }

      addPoint(a0, inner);
      addPoint(a1, inner);
      addPoint(a1 + (a2 - a1) * 0.2, outer);
      addPoint(a3, outer);
      addPoint(a3 + (math.pi * 2 / teeth) * 0.18, inner);
    }
    path.close();
    canvas.drawPath(path, body);
    canvas.drawPath(path, outline);

    // 轮毂与辐条
    final hub = radius * 0.2;
    canvas.drawCircle(center, radius * 0.62, outline);
    canvas.drawCircle(center, hub, body);
    canvas.drawCircle(center, hub, outline);
    for (var i = 0; i < 4; i++) {
      final a = rotation + i * math.pi / 4;
      canvas.drawLine(
        center + Offset(math.cos(a), math.sin(a)) * hub,
        center + Offset(math.cos(a), math.sin(a)) * radius * 0.62,
        Paint()
          ..strokeWidth = radius * 0.08
          ..strokeCap = StrokeCap.round
          ..color = fill
          ..style = PaintingStyle.stroke,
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
  bool shouldRepaint(covariant _SteampunkPainter old) =>
      old.accent != accent || old.glowAlpha != glowAlpha;
}

class SteampunkUserCardTheme extends UserCardTheme {
  const SteampunkUserCardTheme(super.scheme);

  Color _accent(bool isVip) => isVip ? _brass : _copper;
  Color _deep(bool isVip) => isVip ? _copper : _brass;

  @override
  Color accent(bool isVip) => _accent(isVip);

  @override
  Color accentDeep(bool isVip) => _deep(isVip);

  @override
  Color labelColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color badgeForeground(bool isVip) => scheme.surface;

  @override
  Color actionForeground() => _brass;

  @override
  Color renewForeground(bool isVip) => isVip ? scheme.onPrimary : _copper;

  @override
  Color checkInForeground(bool checked) =>
      checked ? scheme.onSurfaceVariant : scheme.surface;

  @override
  Color messageForeground(bool hasUnread) =>
      hasUnread ? scheme.surface : scheme.onSurface;

  @override
  Color valueColor(Color accent, bool isVip) => _accent(isVip);

  @override
  Color sheetAccent(bool isVip) => _accent(isVip);

  @override
  Color sheetOnAccent() => scheme.surface;

  @override
  Color sheetTitleColor(bool isVip) => _accent(isVip);

  @override
  Color sheetBalanceColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color sheetRechargeColor() => _copper;

  @override
  Color sheetOnRecharge() => scheme.surface;

  @override
  Color sheetHandleColor() => _brass.withValues(alpha: 0.45);

  @override
  Color autoRenewColor(bool enabled) => enabled ? _patina : _copper;

  @override
  Color autoRenewBackground(bool enabled) =>
      (enabled ? _patina : _copper).withValues(alpha: enabled ? 0.12 : 0.04);

  @override
  Color packPriceColor() => _brass;

  @override
  Color? dividerColor() => _brass.withValues(alpha: 0.3);

  @override
  Color? sheetBackgroundColor() => scheme.surfaceContainerLow;

  @override
  ShapeBorder? sheetShape() => RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        side: BorderSide(color: _brass.withValues(alpha: 0.6), width: 1.5),
      );

  @override
  BorderRadius get outerRadius => BorderRadius.circular(8);
  @override
  BorderRadius get sectionRadius => BorderRadius.circular(6);
  @override
  BorderRadius get chipRadius => BorderRadius.circular(4);
  @override
  BorderRadius get badgeRadius => BorderRadius.circular(6);
  @override
  BorderRadius get actionRadius => BorderRadius.circular(6);
  @override
  BorderRadius get renewRadius => BorderRadius.circular(6);

  @override
  BoxDecoration outerDecoration(bool isVip) => BoxDecoration(
        borderRadius: outerRadius,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2E2114), Color(0xFF1D140B)],
        ),
        border: Border.all(
          color: _accent(isVip).withValues(alpha: 0.62),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: 0.16),
            blurRadius: 18,
          ),
          const BoxShadow(
            color: Color(0x88000000),
            blurRadius: 22,
            offset: Offset(0, 8),
          ),
        ],
      );

  @override
  BoxDecoration sectionDecoration(bool isVip) => BoxDecoration(
        borderRadius: sectionRadius,
        color: scheme.surfaceContainerLow.withValues(alpha: 0.85),
        border: Border.all(color: _brass.withValues(alpha: 0.28)),
      );

  @override
  BoxDecoration chipDecoration(bool isVip) => BoxDecoration(
        color: _accent(isVip).withValues(alpha: 0.1),
        borderRadius: chipRadius,
        border: Border.all(color: _accent(isVip).withValues(alpha: 0.35)),
      );

  @override
  BoxDecoration badgeDecoration(bool isVip) => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_accent(isVip), _deep(isVip)],
        ),
        borderRadius: badgeRadius,
        border: Border.all(color: _deep(isVip).withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: 0.3),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      );

  @override
  BoxDecoration actionDecoration(Color swissColor) => BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: actionRadius,
        border: Border.all(color: _brass.withValues(alpha: 0.4), width: 1.2),
      );

  @override
  BoxDecoration checkInDecoration(bool checked) => BoxDecoration(
        color: checked
            ? scheme.surfaceContainerHigh
            : _copper.withValues(alpha: 0.16),
        borderRadius: actionRadius,
        border: Border.all(
          color: checkInForeground(checked).withValues(alpha: 0.5),
          width: 1.2,
        ),
      );

  @override
  BoxDecoration messageDecoration(bool hasUnread) => BoxDecoration(
        color: hasUnread
            ? _brass.withValues(alpha: 0.18)
            : scheme.surfaceContainerHigh,
        borderRadius: actionRadius,
        border: Border.all(
          color: messageForeground(hasUnread).withValues(alpha: 0.5),
          width: 1.2,
        ),
      );

  @override
  BoxDecoration renewDecoration(bool isVip) => BoxDecoration(
        gradient: isVip
            ? const LinearGradient(
                colors: [Color(0xFF8A621F), Color(0xFFD4A24C)],
              )
            : null,
        color: isVip ? null : _copper.withValues(alpha: 0.14),
        borderRadius: renewRadius,
        border: isVip
            ? null
            : Border.all(color: _copper.withValues(alpha: 0.6), width: 1.2),
      );

  @override
  BoxDecoration packDecoration() => BoxDecoration(
        borderRadius: chipRadius,
        border: Border.all(color: _brass.withValues(alpha: 0.32), width: 1.2),
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.75),
      );
}
