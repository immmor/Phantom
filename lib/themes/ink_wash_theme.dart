import 'package:flutter/material.dart';

import 'app_theme.dart';

/// 水墨宣纸：宣纸肌理 + 远山墨晕 + 朱砂点睛。
const inkWashTheme = InkWashTheme();

const _paper = Color(0xFFF3EEE3);
const _paperHigh = Color(0xFFFAF6EC);
const _ink = Color(0xFF2A2724);
const _inkSoft = Color(0xFF6B645B);
const _cinnabar = Color(0xFFB83A2E);
const _cinnabarDeep = Color(0xFF8E2A20);
const _dai = Color(0xFF39505F);
const _daiDeep = Color(0xFF263845);
const _bamboo = Color(0xFF5F7F63);

const _scheme = ColorScheme.light(
  primary: _cinnabar,
  onPrimary: Colors.white,
  primaryContainer: Color(0xFFF3DAD5),
  onPrimaryContainer: Color(0xFF5E1A12),
  secondary: _dai,
  onSecondary: Colors.white,
  secondaryContainer: Color(0xFFD8E2E9),
  onSecondaryContainer: Color(0xFF1E2F3A),
  tertiary: _bamboo,
  onTertiary: Colors.white,
  tertiaryContainer: Color(0xFFDDE8DC),
  onTertiaryContainer: Color(0xFF24382A),
  error: Color(0xFFA83226),
  onError: Colors.white,
  errorContainer: Color(0xFFF6D9D5),
  onErrorContainer: Color(0xFF4A100B),
  surface: _paper,
  onSurface: _ink,
  surfaceContainerLowest: Color(0xFFFBF8F0),
  surfaceContainerLow: _paperHigh,
  surfaceContainer: Color(0xFFEFE9DC),
  surfaceContainerHigh: Color(0xFFE7E0D1),
  surfaceContainerHighest: Color(0xFFDCD4C3),
  onSurfaceVariant: _inkSoft,
  outline: Color(0xFFB9B0A0),
  outlineVariant: Color(0xFFD5CCBB),
  inverseSurface: _ink,
  onInverseSurface: _paperHigh,
  inversePrimary: Color(0xFFE8A79E),
  surfaceTint: _cinnabar,
  scrim: Color(0xFF1A1714),
);

class InkWashTheme extends AppTheme {
  const InkWashTheme()
      : super(
          id: 'ink_wash',
          label: '水墨宣纸',
          description: '宣纸肌理 · 远山墨晕 · 朱砂点睛',
          previewAccent: _cinnabar,
          previewSurface: _paperHigh,
          uiBrightness: Brightness.light,
        );

  @override
  ColorScheme colorScheme(ColorScheme base) => _scheme;

  @override
  BorderRadiusGeometry cardRadius(BorderRadiusGeometry radius) =>
      radius == BorderRadius.zero ? radius : BorderRadius.circular(12);

  @override
  double get navBlur => 14;

  @override
  BorderSide? navTopBorder(ColorScheme scheme) =>
      BorderSide(color: _ink.withValues(alpha: 0.1));

  @override
  Widget background({required Color accent, required double glowAlpha}) =>
      InkWashBackground(accent: accent, glowAlpha: glowAlpha);

  @override
  Widget buildPreview(Color accent) =>
      InkWashBackground(accent: accent, glowAlpha: 0.2);

  @override
  UserCardTheme userCard(ColorScheme scheme) => InkWashUserCardTheme(scheme);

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
            .withValues(alpha: tintOpacity < 0.94 ? 0.94 : tintOpacity),
        borderRadius: radius,
        border: borderOpacity <= 0
            ? null
            : Border.all(
                color: _ink.withValues(alpha: 0.12 * borderOpacity * 2),
                width: 1,
              ),
        boxShadow: boxShadow ??
            [
              BoxShadow(
                color: _ink.withValues(alpha: 0.12),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
      ),
      child: child,
    );
    return clip ? ClipRRect(borderRadius: radius, child: inner) : inner;
  }
}

/// 水墨背景：宣纸底色 + 纸纤维 + 三层远山墨晕 + 淡月 + 墨点。
class InkWashBackground extends StatelessWidget {
  final Color accent;
  final double glowAlpha;

  const InkWashBackground({
    super.key,
    required this.accent,
    this.glowAlpha = 0.12,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _InkWashPainter(accent: accent, glowAlpha: glowAlpha),
      child: const SizedBox.expand(),
    );
  }
}

class _InkWashPainter extends CustomPainter {
  final Color accent;
  final double glowAlpha;

  const _InkWashPainter({required this.accent, required this.glowAlpha});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final strength = (glowAlpha / 0.12).clamp(0.6, 1.8);

    // 宣纸底
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF9F4E9), _paper, Color(0xFFEDE6D7)],
          stops: [0.0, 0.5, 1.0],
        ).createShader(rect),
    );

    // 纸纤维：极淡的短横纹
    final fiber = Paint()..strokeWidth = 1;
    for (var i = 0; i < 120; i++) {
      final rx = ((i * 173 + 29) % 1000) / 1000;
      final ry = ((i * 97 + 53) % 1000) / 1000;
      final len = 6.0 + (i % 5) * 5.0;
      fiber.color = i.isEven
          ? Colors.white.withValues(alpha: 0.35)
          : _ink.withValues(alpha: 0.035);
      canvas.drawLine(
        Offset(rx * w, ry * h),
        Offset(rx * w + len, ry * h + (i % 3 - 1) * 0.8),
        fiber,
      );
    }

    // 淡月
    final moonCenter = Offset(w * 0.8, h * 0.15);
    final moonRadius = w * 0.1;
    canvas.drawCircle(
      moonCenter,
      moonRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.8 * strength),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(
          Rect.fromCircle(center: moonCenter, radius: moonRadius),
        ),
    );

    // 页面主题色的淡雾，让各页强调色延续
    _drawGlow(
      canvas,
      Offset(w * 0.18, h * 0.3),
      w * 0.42,
      accent.withValues(alpha: 0.06 * strength),
    );

    // 三层远山：越近墨色越重
    _drawRidge(canvas, size, baseY: h * 0.6, amp: h * 0.1, alpha: 0.07);
    _drawRidge(canvas, size, baseY: h * 0.74, amp: h * 0.13, alpha: 0.11);
    _drawRidge(canvas, size, baseY: h * 0.9, amp: h * 0.09, alpha: 0.16);

    // 山脚云雾，把三层拉开
    _drawMist(canvas, Offset(w * 0.5, h * 0.72), w * 0.9, h * 0.06);
    _drawMist(canvas, Offset(w * 0.35, h * 0.86), w * 0.7, h * 0.04);

    // 墨点飞白
    final splash = Paint();
    for (var i = 0; i < 18; i++) {
      final rx = ((i * 211 + 61) % 1000) / 1000;
      final ry = ((i * 149 + 37) % 1000) / 1000;
      splash.color = _ink.withValues(alpha: (0.08 + (i % 4) * 0.04) * strength);
      canvas.drawCircle(
        Offset(rx * w, h * (0.78 + ry * 0.16)),
        0.8 + (i % 3) * 0.9,
        splash,
      );
    }
  }

  void _drawRidge(
    Canvas canvas,
    Size size, {
    required double baseY,
    required double amp,
    required double alpha,
  }) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0, baseY)
      ..cubicTo(w * 0.16, baseY - amp * 1.2, w * 0.26, baseY + amp * 0.5,
          w * 0.42, baseY - amp * 0.7)
      ..cubicTo(w * 0.56, baseY - amp * 1.4, w * 0.68, baseY + amp * 0.3,
          w * 0.79, baseY - amp * 0.8)
      ..cubicTo(w * 0.88, baseY - amp * 1.5, w * 0.95, baseY - amp * 0.4, w,
          baseY - amp * 0.6)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _ink.withValues(alpha: alpha),
            _ink.withValues(alpha: alpha * 0.15),
          ],
        ).createShader(Rect.fromLTWH(0, baseY - amp * 1.5, w, h)),
    );
    // 山脊线，模拟笔锋
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = _ink.withValues(alpha: alpha * 1.6),
    );
  }

  void _drawMist(Canvas canvas, Offset center, double rx, double ry) {
    canvas.drawOval(
      Rect.fromCenter(center: center, width: rx, height: ry * 2),
      Paint()
        ..shader = RadialGradient(
          colors: [
            _paperHigh.withValues(alpha: 0.75),
            _paperHigh.withValues(alpha: 0.0),
          ],
        ).createShader(
          Rect.fromCenter(center: center, width: rx, height: ry * 2),
        ),
    );
  }

  void _drawGlow(Canvas canvas, Offset center, double radius, Color color) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(covariant _InkWashPainter old) =>
      old.accent != accent || old.glowAlpha != glowAlpha;
}

class InkWashUserCardTheme extends UserCardTheme {
  const InkWashUserCardTheme(super.scheme);

  Color _accent(bool isVip) => isVip ? _cinnabar : _dai;

  Color _deep(bool isVip) => isVip ? _cinnabarDeep : _daiDeep;

  @override
  Color accent(bool isVip) => _accent(isVip);

  @override
  Color accentDeep(bool isVip) => _deep(isVip);

  @override
  Color labelColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color badgeForeground(bool isVip) => isVip ? Colors.white : _ink;

  @override
  Color actionForeground() => _ink;

  @override
  Color renewForeground(bool isVip) =>
      isVip ? Colors.white : _cinnabarDeep;

  @override
  Color checkInForeground(bool checked) =>
      checked ? scheme.onSurfaceVariant : Colors.white;

  @override
  Color messageForeground(bool hasUnread) =>
      hasUnread ? Colors.white : _dai;

  @override
  Color valueColor(Color accent, bool isVip) => _deep(isVip);

  @override
  Color sheetAccent(bool isVip) => _accent(isVip);

  @override
  Color sheetOnAccent() => Colors.white;

  @override
  Color sheetTitleColor(bool isVip) => _deep(isVip);

  @override
  Color sheetBalanceColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color sheetRechargeColor() => _cinnabar;

  @override
  Color sheetOnRecharge() => Colors.white;

  @override
  Color sheetHandleColor() => _inkSoft.withValues(alpha: 0.35);

  @override
  Color autoRenewColor(bool enabled) => enabled ? _bamboo : _inkSoft;

  @override
  Color autoRenewBackground(bool enabled) =>
      enabled ? _bamboo.withValues(alpha: 0.14) : Colors.transparent;

  @override
  Color packPriceColor() => _cinnabarDeep;

  @override
  Color? dividerColor() => _ink.withValues(alpha: 0.12);

  @override
  Color? sheetBackgroundColor() => _paperHigh;

  @override
  ShapeBorder? sheetShape() => RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        side: BorderSide(color: _ink.withValues(alpha: 0.18)),
      );

  @override
  BorderRadius get outerRadius => BorderRadius.circular(14);
  @override
  BorderRadius get sectionRadius => BorderRadius.circular(10);
  @override
  BorderRadius get chipRadius => BorderRadius.circular(8);
  @override
  BorderRadius get badgeRadius => BorderRadius.circular(8);
  @override
  BorderRadius get actionRadius => BorderRadius.circular(8);
  @override
  BorderRadius get renewRadius => BorderRadius.circular(10);

  @override
  BoxDecoration outerDecoration(bool isVip) => BoxDecoration(
        borderRadius: outerRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isVip
              ? const [Color(0xFFFBF4E9), Color(0xFFF6E9E2), Color(0xFFF3E3D8)]
              : const [Color(0xFFFBF7EE), Color(0xFFF4EEE2)],
        ),
        border: Border.all(
          color: isVip
              ? _cinnabar.withValues(alpha: 0.35)
              : _ink.withValues(alpha: 0.14),
        ),
        boxShadow: [
          BoxShadow(
            color: _ink.withValues(alpha: 0.14),
            blurRadius: 20,
            offset: const Offset(0, 9),
          ),
          if (isVip)
            BoxShadow(
              color: _cinnabar.withValues(alpha: 0.12),
              blurRadius: 26,
              offset: const Offset(0, 12),
            ),
        ],
      );

  @override
  BoxDecoration sectionDecoration(bool isVip) => BoxDecoration(
        borderRadius: sectionRadius,
        color: const Color(0xFFF7F2E6),
        border: Border.all(color: _ink.withValues(alpha: 0.08)),
      );

  @override
  BoxDecoration chipDecoration(bool isVip) => BoxDecoration(
        color: _paperHigh,
        borderRadius: chipRadius,
        border: Border.all(color: _ink.withValues(alpha: 0.14)),
      );

  @override
  BoxDecoration badgeDecoration(bool isVip) => BoxDecoration(
        gradient: isVip
            ? const LinearGradient(colors: [_cinnabar, _cinnabarDeep])
            : null,
        color: isVip ? null : _paperHigh,
        borderRadius: badgeRadius,
        border: isVip ? null : Border.all(color: _ink.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: isVip ? 0.3 : 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      );

  @override
  BoxDecoration actionDecoration(Color swissColor) => BoxDecoration(
        color: _paperHigh,
        borderRadius: actionRadius,
        border: Border.all(color: _ink.withValues(alpha: 0.16)),
        boxShadow: [
          BoxShadow(
            color: _ink.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      );

  @override
  BoxDecoration checkInDecoration(bool checked) => BoxDecoration(
        gradient: checked
            ? null
            : const LinearGradient(colors: [_cinnabar, _cinnabarDeep]),
        color: checked ? _paperHigh : null,
        borderRadius: actionRadius,
        border: Border.all(
          color: checked
              ? _ink.withValues(alpha: 0.16)
              : _cinnabarDeep.withValues(alpha: 0.5),
        ),
        boxShadow: checked
            ? null
            : [
                BoxShadow(
                  color: _cinnabar.withValues(alpha: 0.28),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
      );

  @override
  BoxDecoration messageDecoration(bool hasUnread) => BoxDecoration(
        gradient: hasUnread
            ? const LinearGradient(colors: [_dai, _daiDeep])
            : null,
        color: hasUnread ? null : _paperHigh,
        borderRadius: actionRadius,
        border: Border.all(
          color: hasUnread
              ? _daiDeep.withValues(alpha: 0.6)
              : _ink.withValues(alpha: 0.16),
        ),
        boxShadow: hasUnread
            ? [
                BoxShadow(
                  color: _dai.withValues(alpha: 0.3),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      );

  @override
  BoxDecoration renewDecoration(bool isVip) => BoxDecoration(
        gradient: isVip
            ? const LinearGradient(colors: [_cinnabar, _cinnabarDeep])
            : null,
        color: isVip ? null : _cinnabar.withValues(alpha: 0.1),
        borderRadius: renewRadius,
        border: isVip
            ? null
            : Border.all(color: _cinnabar.withValues(alpha: 0.45)),
        boxShadow: isVip
            ? [
                BoxShadow(
                  color: _cinnabar.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      );

  @override
  BoxDecoration packDecoration() => BoxDecoration(
        borderRadius: chipRadius,
        color: _paperHigh,
        border: Border.all(color: _ink.withValues(alpha: 0.12)),
      );
}
