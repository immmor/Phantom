import 'package:flutter/material.dart';

import 'app_theme.dart';

/// 新拟物：柔光浮雕卡片 + 内外双向阴影 + 多彩粉彩点缀。
const neumorphismTheme = NeumorphismTheme();

const _base = Color(0xFFE8ECF5);
const _baseHigh = Color(0xFFF3F6FC);
const _shadowDark = Color(0xFFB8C3D8);
const _ink = Color(0xFF3A425B);
const _muted = Color(0xFF6E7893);
const _indigo = Color(0xFF6C7BFF);
const _indigoDeep = Color(0xFF4B5AE8);
const _mint = Color(0xFF3FC9AE);
const _mintDeep = Color(0xFF1E9E86);
const _violet = Color(0xFF9A7BFF);
const _violetDeep = Color(0xFF7856F0);
const _coral = Color(0xFFFF8A73);
const _coralDeep = Color(0xFFE8614A);
const _sky = Color(0xFF4FA8FF);

const _scheme = ColorScheme.light(
  primary: _indigo,
  onPrimary: Colors.white,
  primaryContainer: Color(0xFFDFE3FF),
  onPrimaryContainer: Color(0xFF222B7A),
  secondary: _mint,
  onSecondary: Colors.white,
  secondaryContainer: Color(0xFFD2F6EF),
  onSecondaryContainer: Color(0xFF0A4A40),
  tertiary: _coral,
  onTertiary: Color(0xFF4E1508),
  tertiaryContainer: Color(0xFFFFDCD4),
  onTertiaryContainer: Color(0xFF5C1A0C),
  error: Color(0xFFE05C5C),
  onError: Colors.white,
  errorContainer: Color(0xFFFFDAD6),
  onErrorContainer: Color(0xFF4A0D0A),
  surface: _base,
  onSurface: _ink,
  surfaceContainerLowest: Color(0xFFF8FAFE),
  surfaceContainerLow: _baseHigh,
  surfaceContainer: _base,
  surfaceContainerHigh: Color(0xFFDFE5F1),
  surfaceContainerHighest: Color(0xFFD6DEEC),
  onSurfaceVariant: _muted,
  outline: Color(0xFFB6C1D4),
  outlineVariant: Color(0xFFCFD7E5),
  inverseSurface: _ink,
  onInverseSurface: _baseHigh,
  inversePrimary: Color(0xFFAAB4FF),
  surfaceTint: _indigo,
  scrim: _ink,
);

class NeumorphismTheme extends AppTheme {
  const NeumorphismTheme()
      : super(
          id: 'neumorphism',
          label: '新拟物',
          description: '柔光凸起 · 内外阴影 · 多彩粉彩',
          previewAccent: _indigo,
          previewSurface: _baseHigh,
          uiBrightness: Brightness.light,
        );

  @override
  ColorScheme colorScheme(ColorScheme base) => _scheme;

  @override
  BorderRadiusGeometry cardRadius(BorderRadiusGeometry radius) =>
      radius == BorderRadius.zero ? radius : BorderRadius.circular(22);

  @override
  double get navBlur => 18;

  @override
  BorderSide? navTopBorder(ColorScheme scheme) =>
      BorderSide(color: Colors.white.withValues(alpha: 0.7));

  @override
  Widget background({required Color accent, required double glowAlpha}) =>
      NeumorphismBackground(accent: accent, glowAlpha: glowAlpha);

  @override
  Widget buildPreview(Color accent) =>
      NeumorphismBackground(accent: accent, glowAlpha: 0.3);

  @override
  UserCardTheme userCard(ColorScheme scheme) =>
      NeumorphismUserCardTheme(scheme);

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
        color: (tint ?? scheme.surface)
            .withValues(alpha: tintOpacity < 0.92 ? 0.92 : tintOpacity),
        borderRadius: radius,
        boxShadow: boxShadow ??
            [
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.9),
                blurRadius: 18,
                offset: const Offset(-6, -6),
              ),
              BoxShadow(
                color: _shadowDark.withValues(alpha: 0.6),
                blurRadius: 22,
                offset: const Offset(7, 7),
              ),
            ],
      ),
      child: child,
    );
    return clip ? ClipRRect(borderRadius: radius, child: inner) : inner;
  }
}

/// 新拟物背景：粉彩底色 + 多彩柔光 + 凸起圆盘 + 细颗粒。
class NeumorphismBackground extends StatelessWidget {
  final Color accent;
  final double glowAlpha;

  const NeumorphismBackground({
    super.key,
    required this.accent,
    this.glowAlpha = 0.12,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _NeumorphismPainter(accent: accent, glowAlpha: glowAlpha),
      child: const SizedBox.expand(),
    );
  }
}

class _NeumorphismPainter extends CustomPainter {
  final Color accent;
  final double glowAlpha;

  const _NeumorphismPainter({required this.accent, required this.glowAlpha});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final strength = (glowAlpha / 0.12).clamp(0.6, 2.0);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF7F9FE), _base, Color(0xFFE2E8F4)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    // 多彩粉彩光团
    _drawGlow(canvas, Offset(w * 0.86, h * 0.14), w * 0.42,
        accent.withValues(alpha: 0.15 * strength));
    _drawGlow(canvas, Offset(w * 0.12, h * 0.26), w * 0.36,
        _violet.withValues(alpha: 0.14 * strength));
    _drawGlow(canvas, Offset(w * 0.2, h * 0.84), w * 0.42,
        _mint.withValues(alpha: 0.16 * strength));
    _drawGlow(canvas, Offset(w * 0.9, h * 0.78), w * 0.34,
        _coral.withValues(alpha: 0.14 * strength));
    _drawGlow(canvas, Offset(w * 0.58, h * 0.5), w * 0.3,
        _sky.withValues(alpha: 0.1 * strength));

    // 拟物凸起圆盘
    _drawPuck(canvas, Offset(w * 0.82, h * 0.24), w * 0.16, strength);
    _drawPuck(canvas, Offset(w * 0.18, h * 0.62), w * 0.11, strength);

    // 细颗粒，避免大面积纯色显得死板
    final grain = Paint();
    for (var i = 0; i < 90; i++) {
      final rx = ((i * 151 + 37) % 1000) / 1000;
      final ry = ((i * 263 + 71) % 1000) / 1000;
      grain.color = i.isEven
          ? Colors.white.withValues(alpha: 0.5)
          : _shadowDark.withValues(alpha: 0.16);
      canvas.drawCircle(Offset(rx * w, ry * h), i % 3 == 0 ? 1.6 : 1.0, grain);
    }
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

  void _drawPuck(Canvas canvas, Offset center, double radius, double strength) {
    final circle = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.4),
          radius: 0.95,
          colors: [
            Colors.white.withValues(alpha: 0.55 * strength),
            Colors.white.withValues(alpha: 0.2 * strength),
            _shadowDark.withValues(alpha: 0.18 * strength),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(circle),
    );
    canvas.drawArc(
      circle,
      -2.4,
      1.6,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = radius * 0.05
        ..color = Colors.white.withValues(alpha: 0.6 * strength),
    );
  }

  @override
  bool shouldRepaint(covariant _NeumorphismPainter old) =>
      old.accent != accent || old.glowAlpha != glowAlpha;
}

class NeumorphismUserCardTheme extends UserCardTheme {
  const NeumorphismUserCardTheme(super.scheme);

  Color _accent(bool isVip) => isVip ? _coralDeep : _indigo;

  Color _deep(bool isVip) =>
      isVip ? const Color(0xFFD94E38) : _indigoDeep;

  @override
  Color accent(bool isVip) => _accent(isVip);

  @override
  Color accentDeep(bool isVip) => _deep(isVip);

  @override
  Color labelColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color badgeForeground(bool isVip) => Colors.white;

  @override
  Color actionForeground() => _indigo;

  @override
  Color renewForeground(bool isVip) => Colors.white;

  @override
  Color checkInForeground(bool checked) =>
      checked ? scheme.onSurfaceVariant : Colors.white;

  @override
  Color messageForeground(bool hasUnread) =>
      hasUnread ? Colors.white : _violet;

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
  Color sheetRechargeColor() => _mint;

  @override
  Color sheetOnRecharge() => const Color(0xFF06352C);

  @override
  Color sheetHandleColor() => scheme.onSurfaceVariant.withValues(alpha: 0.35);

  @override
  Color autoRenewColor(bool enabled) => enabled ? _mintDeep : _muted;

  @override
  Color autoRenewBackground(bool enabled) =>
      enabled ? _mint.withValues(alpha: 0.16) : Colors.transparent;

  @override
  Color packPriceColor() => _violetDeep;

  @override
  Color? dividerColor() => scheme.outline.withValues(alpha: 0.3);

  @override
  Color? sheetBackgroundColor() => _baseHigh;

  @override
  ShapeBorder? sheetShape() => const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        side: BorderSide(color: Colors.white, width: 2),
      );

  @override
  BorderRadius get outerRadius => BorderRadius.circular(26);
  @override
  BorderRadius get sectionRadius => BorderRadius.circular(20);
  @override
  BorderRadius get chipRadius => BorderRadius.circular(14);
  @override
  BorderRadius get badgeRadius => BorderRadius.circular(18);
  @override
  BorderRadius get actionRadius => BorderRadius.circular(14);
  @override
  BorderRadius get renewRadius => BorderRadius.circular(14);

  @override
  BoxDecoration outerDecoration(bool isVip) => BoxDecoration(
        borderRadius: outerRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isVip
              ? const [Color(0xFFFEF4F1), Color(0xFFF8FAFE), Color(0xFFFFF2EA)]
              : const [Color(0xFFF7F9FE), _base, Color(0xFFE4E9F4)],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.85),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.9),
            blurRadius: 20,
            offset: const Offset(-8, -8),
          ),
          BoxShadow(
            color: _shadowDark.withValues(alpha: 0.55),
            blurRadius: 24,
            offset: const Offset(8, 8),
          ),
          if (isVip)
            BoxShadow(
              color: _coral.withValues(alpha: 0.16),
              blurRadius: 30,
              offset: const Offset(0, 12),
            ),
        ],
      );

  @override
  BoxDecoration sectionDecoration(bool isVip) => BoxDecoration(
        borderRadius: sectionRadius,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDFE5F1), Color(0xFFF2F5FB)],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.75)),
      );

  @override
  BoxDecoration chipDecoration(bool isVip) => BoxDecoration(
        color: _baseHigh,
        borderRadius: chipRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.9),
            blurRadius: 8,
            offset: const Offset(-3, -3),
          ),
          BoxShadow(
            color: _shadowDark.withValues(alpha: 0.4),
            blurRadius: 10,
            offset: const Offset(3, 3),
          ),
        ],
      );

  @override
  BoxDecoration badgeDecoration(bool isVip) => BoxDecoration(
        gradient: LinearGradient(colors: [_accent(isVip), _deep(isVip)]),
        borderRadius: badgeRadius,
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      );

  @override
  BoxDecoration actionDecoration(Color swissColor) => BoxDecoration(
        color: _baseHigh,
        borderRadius: actionRadius,
        boxShadow: [
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.95),
            blurRadius: 8,
            offset: const Offset(-3, -3),
          ),
          BoxShadow(
            color: _shadowDark.withValues(alpha: 0.55),
            blurRadius: 10,
            offset: const Offset(3, 3),
          ),
        ],
      );

  @override
  BoxDecoration checkInDecoration(bool checked) => BoxDecoration(
        gradient: checked
            ? null
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_mintDeep, Color(0xFF2E7BE8)],
              ),
        color: checked ? _baseHigh : null,
        borderRadius: actionRadius,
        boxShadow: checked
            ? [
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.9),
                  blurRadius: 8,
                  offset: const Offset(-3, -3),
                ),
                BoxShadow(
                  color: _shadowDark.withValues(alpha: 0.4),
                  blurRadius: 10,
                  offset: const Offset(3, 3),
                ),
              ]
            : [
                BoxShadow(
                  color: _mint.withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      );

  @override
  BoxDecoration messageDecoration(bool hasUnread) => BoxDecoration(
        gradient: hasUnread
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_violetDeep, _indigoDeep],
              )
            : null,
        color: hasUnread ? null : _baseHigh,
        borderRadius: actionRadius,
        boxShadow: hasUnread
            ? [
                BoxShadow(
                  color: _violet.withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : [
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.95),
                  blurRadius: 8,
                  offset: const Offset(-3, -3),
                ),
                BoxShadow(
                  color: _shadowDark.withValues(alpha: 0.55),
                  blurRadius: 10,
                  offset: const Offset(3, 3),
                ),
              ],
      );

  @override
  BoxDecoration renewDecoration(bool isVip) => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_accent(isVip), _deep(isVip)],
        ),
        borderRadius: renewRadius,
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: 0.4),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      );

  @override
  BoxDecoration packDecoration() => BoxDecoration(
        borderRadius: chipRadius,
        color: _baseHigh,
        border: Border.all(color: _violet.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.85),
            blurRadius: 8,
            offset: const Offset(-3, -3),
          ),
          BoxShadow(
            color: _shadowDark.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(3, 3),
          ),
        ],
      );
}
