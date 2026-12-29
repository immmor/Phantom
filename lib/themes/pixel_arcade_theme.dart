import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// 像素街机：8-Bit 像素晶格 + CRT 荧光扫描线 + 硬边方块积木。
const pixelArcadeTheme = PixelArcadeTheme();

const _green = Color(0xFF4DFF7A);
const _amber = Color(0xFFFFB000);
const _cyan = Color(0xFF59C7FF);
const _ink = Color(0xFF07080C);

const _scheme = ColorScheme.dark(
  primary: _green,
  onPrimary: Color(0xFF002A0C),
  primaryContainer: Color(0xFF0E3A1F),
  onPrimaryContainer: Color(0xFFC9FFD8),
  secondary: _amber,
  onSecondary: Color(0xFF2B1A00),
  secondaryContainer: Color(0xFF4A3100),
  onSecondaryContainer: Color(0xFFFFE4B3),
  tertiary: _cyan,
  onTertiary: Color(0xFF001E30),
  tertiaryContainer: Color(0xFF0D364D),
  onTertiaryContainer: Color(0xFFD0EEFF),
  error: Color(0xFFFF5A5F),
  onError: Color(0xFF3A0005),
  errorContainer: Color(0xFF4C1015),
  onErrorContainer: Color(0xFFFFD9DA),
  surface: _ink,
  onSurface: Color(0xFFE8F6E8),
  surfaceContainerLowest: Color(0xFF040509),
  surfaceContainerLow: Color(0xFF0A0C12),
  surfaceContainer: Color(0xFF10131C),
  surfaceContainerHigh: Color(0xFF171B27),
  surfaceContainerHighest: Color(0xFF202637),
  onSurfaceVariant: Color(0xFF9DB3A0),
  outline: Color(0xFF3E6B4A),
  outlineVariant: Color(0xFF243D2C),
  inverseSurface: Color(0xFFE8F6E8),
  onInverseSurface: Color(0xFF10131C),
  inversePrimary: Color(0xFF008A30),
  surfaceTint: _green,
  scrim: Color(0xFF020306),
);

class PixelArcadeTheme extends AppTheme {
  const PixelArcadeTheme()
      : super(
          id: 'pixel_arcade',
          label: '像素街机',
          description: '像素晶格 · CRT 荧光 · 8-Bit 方块',
          previewAccent: _green,
          previewSurface: _ink,
          fontFamily: 'JetBrainsMono',
          uiBrightness: Brightness.dark,
        );

  @override
  ColorScheme colorScheme(ColorScheme base) => _scheme;

  @override
  BorderRadiusGeometry cardRadius(BorderRadiusGeometry radius) =>
      radius == BorderRadius.zero ? radius : BorderRadius.circular(4);

  @override
  double get navBlur => 6;

  @override
  BorderSide? navTopBorder(ColorScheme scheme) =>
      BorderSide(color: _green.withValues(alpha: 0.5), width: 2);

  @override
  Widget background({required Color accent, required double glowAlpha}) =>
      PixelArcadeBackground(accent: accent, glowAlpha: glowAlpha);

  @override
  Widget buildPreview(Color accent) =>
      PixelArcadeBackground(accent: accent, glowAlpha: 0.16);

  @override
  UserCardTheme userCard(ColorScheme scheme) => PixelArcadeUserCardTheme(scheme);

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
            .withOpacity(tintOpacity < 0.9 ? 0.94 : tintOpacity),
        borderRadius: radius,
        border: borderOpacity <= 0
            ? null
            : Border.all(
                color: _green.withOpacity(0.45 * borderOpacity * 1.6),
                width: 2,
              ),
        boxShadow: boxShadow ??
            [
              BoxShadow(
                color: _green.withValues(alpha: 0.16),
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

/// 像素街机背景：像素星空 + 晶格 + 像素爱心/星星 + CRT 扫描线。
class PixelArcadeBackground extends StatelessWidget {
  final Color accent;
  final double glowAlpha;

  const PixelArcadeBackground({
    super.key,
    required this.accent,
    this.glowAlpha = 0.12,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _PixelArcadePainter(accent: accent, glowAlpha: glowAlpha),
      child: const SizedBox.expand(),
    );
  }
}

class _PixelArcadePainter extends CustomPainter {
  final Color accent;
  final double glowAlpha;

  const _PixelArcadePainter({required this.accent, required this.glowAlpha});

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
            const Color(0xFF05060B),
            _ink,
            const Color(0xFF0A1210),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    // 像素晶格
    final gridPaint = Paint()
      ..color = _green.withValues(alpha: 0.05 * strength)
      ..strokeWidth = 1;
    const step = 16.0;
    for (double x = step; x < w; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, h), gridPaint);
    }
    for (double y = step; y < h; y += step) {
      canvas.drawLine(Offset(0, y), Offset(w, y), gridPaint);
    }

    // 像素星点（方块而非圆点）
    final starPaint = Paint();
    for (var i = 0; i < 42; i++) {
      final rx = ((i * 89 + 17) % 1000) / 1000;
      final ry = ((i * 167 + 53) % 1000) / 1000;
      final s = i % 7 == 0 ? 3.0 : 2.0;
      starPaint.color = (i % 4 == 0 ? _cyan : (i % 5 == 0 ? _amber : _green))
          .withValues(alpha: i % 3 == 0 ? 0.5 : 0.2);
      canvas.drawRect(
        Rect.fromLTWH((rx * w / 2).floorToDouble() * 2,
            (ry * h / 2).floorToDouble() * 2, s, s),
        starPaint,
      );
    }

    // 像素爱心
    _drawPixelHeart(
      canvas,
      Offset(w * 0.84, h * 0.14),
      4,
      _green.withValues(alpha: 0.24 * strength),
    );
    // 像素星
    _drawPixelStar(
      canvas,
      Offset(w * 0.14, h * 0.76),
      4,
      _amber.withValues(alpha: 0.22 * strength),
    );

    // 零散像素块
    final blockPaint = Paint();
    for (var i = 0; i < 12; i++) {
      final rx = ((i * 211 + 37) % 1000) / 1000;
      final ry = ((i * 149 + 83) % 1000) / 1000;
      final s = 4 + (i % 3) * 2.0;
      blockPaint.color = [
        _green,
        _amber,
        _cyan,
        accent,
      ][i % 4].withValues(alpha: 0.14 * strength);
      canvas.drawRect(
        Rect.fromLTWH(
          (rx * w / 4).floorToDouble() * 4,
          (ry * h / 4).floorToDouble() * 4,
          s,
          s,
        ),
        blockPaint,
      );
    }

    // CRT 扫描线
    final scanPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.016)
      ..strokeWidth = 1;
    for (double y = 0; y < h; y += 3) {
      canvas.drawLine(Offset(0, y), Offset(w, y), scanPaint);
    }

    // 冷色荧光边角光
    _drawGlow(canvas, Offset(w * 0.1, h * 0.12), math.max(w, h) * 0.55,
        _green.withValues(alpha: 0.12 * strength));
    _drawGlow(canvas, Offset(w * 0.9, h * 0.9), math.max(w, h) * 0.5,
        _amber.withValues(alpha: 0.08 * strength));

    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: Alignment.center,
          radius: 0.92,
          colors: [
            Colors.transparent,
            const Color(0xFF020306).withValues(alpha: 0.6),
          ],
          stops: const [0.45, 1.0],
        ).createShader(rect),
    );
  }

  void _drawPixelHeart(
    Canvas canvas,
    Offset topLeft,
    double unit,
    Color color,
  ) {
    const pattern = [
      '.XX.XX.',
      'XXXXXXX',
      'XXXXXXX',
      '.XXXXX.',
      '..XXX..',
      '...X...',
    ];
    final paint = Paint()..color = color;
    for (var row = 0; row < pattern.length; row++) {
      final line = pattern[row];
      for (var col = 0; col < line.length; col++) {
        if (line[col] == 'X') {
          canvas.drawRect(
            Rect.fromLTWH(
              topLeft.dx + col * unit,
              topLeft.dy + row * unit,
              unit - 0.6,
              unit - 0.6,
            ),
            paint,
          );
        }
      }
    }
  }

  void _drawPixelStar(
    Canvas canvas,
    Offset topLeft,
    double unit,
    Color color,
  ) {
    const pattern = [
      '..X..',
      '..X..',
      'XXXXX',
      '.XXX.',
      '.X.X.',
    ];
    final paint = Paint()..color = color;
    for (var row = 0; row < pattern.length; row++) {
      final line = pattern[row];
      for (var col = 0; col < line.length; col++) {
        if (line[col] == 'X') {
          canvas.drawRect(
            Rect.fromLTWH(
              topLeft.dx + col * unit,
              topLeft.dy + row * unit,
              unit - 0.6,
              unit - 0.6,
            ),
            paint,
          );
        }
      }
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
  bool shouldRepaint(covariant _PixelArcadePainter old) =>
      old.accent != accent || old.glowAlpha != glowAlpha;
}

class PixelArcadeUserCardTheme extends UserCardTheme {
  const PixelArcadeUserCardTheme(super.scheme);

  Color _accent(bool isVip) => isVip ? _amber : _green;
  Color _deep(bool isVip) => isVip ? _green : _amber;

  @override
  Color accent(bool isVip) => _accent(isVip);

  @override
  Color accentDeep(bool isVip) => _deep(isVip);

  @override
  Color labelColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color badgeForeground(bool isVip) => scheme.surface;

  @override
  Color actionForeground() => _green;

  @override
  Color renewForeground(bool isVip) => _accent(isVip);

  @override
  Color checkInForeground(bool checked) =>
      checked ? scheme.onSurfaceVariant : scheme.surface;

  @override
  Color messageForeground(bool hasUnread) =>
      hasUnread ? scheme.surface : scheme.onSurface;

  @override
  Color valueColor(Color accent, bool isVip) => accent;

  @override
  Color sheetAccent(bool isVip) => _accent(isVip);

  @override
  Color sheetOnAccent() => scheme.surface;

  @override
  Color sheetTitleColor(bool isVip) => _accent(isVip);

  @override
  Color sheetBalanceColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color sheetRechargeColor() => _amber;

  @override
  Color sheetOnRecharge() => scheme.surface;

  @override
  Color sheetHandleColor() => scheme.onSurfaceVariant.withValues(alpha: 0.4);

  @override
  Color autoRenewColor(bool enabled) => enabled ? _green : _amber;

  @override
  Color autoRenewBackground(bool enabled) =>
      (enabled ? _green : _amber).withValues(alpha: enabled ? 0.12 : 0.04);

  @override
  Color packPriceColor() => _amber;

  @override
  Color? dividerColor() => _green.withValues(alpha: 0.3);

  @override
  Color? sheetBackgroundColor() => scheme.surfaceContainerLow;

  @override
  ShapeBorder? sheetShape() => RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
        side: BorderSide(color: _green.withValues(alpha: 0.6), width: 2),
      );

  @override
  BorderRadius get outerRadius => BorderRadius.circular(4);
  @override
  BorderRadius get sectionRadius => BorderRadius.circular(4);
  @override
  BorderRadius get chipRadius => BorderRadius.circular(2);
  @override
  BorderRadius get badgeRadius => BorderRadius.circular(2);
  @override
  BorderRadius get actionRadius => BorderRadius.circular(2);
  @override
  BorderRadius get renewRadius => BorderRadius.circular(2);

  @override
  BoxDecoration outerDecoration(bool isVip) => BoxDecoration(
        borderRadius: outerRadius,
        color: scheme.surfaceContainer,
        border: Border.all(color: _accent(isVip), width: 2),
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: 0.45),
            offset: const Offset(4, 4),
            blurRadius: 0,
          ),
          BoxShadow(
            color: _deep(isVip).withValues(alpha: 0.2),
            offset: const Offset(8, 8),
            blurRadius: 0,
          ),
        ],
      );

  @override
  BoxDecoration sectionDecoration(bool isVip) => BoxDecoration(
        borderRadius: sectionRadius,
        color: scheme.surfaceContainerLow,
        border: Border.all(color: _accent(isVip).withValues(alpha: 0.5), width: 1.5),
      );

  @override
  BoxDecoration chipDecoration(bool isVip) => BoxDecoration(
        color: _accent(isVip).withValues(alpha: 0.1),
        borderRadius: chipRadius,
        border: Border.all(color: _accent(isVip).withValues(alpha: 0.5), width: 1.5),
      );

  @override
  BoxDecoration badgeDecoration(bool isVip) => BoxDecoration(
        color: _accent(isVip),
        borderRadius: badgeRadius,
        boxShadow: [
          BoxShadow(
            color: _deep(isVip).withValues(alpha: 0.6),
            offset: const Offset(2, 2),
            blurRadius: 0,
          ),
        ],
      );

  @override
  BoxDecoration actionDecoration(Color swissColor) => BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: actionRadius,
        border: Border.all(color: _green.withValues(alpha: 0.5), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: _green.withValues(alpha: 0.25),
            offset: const Offset(2, 2),
            blurRadius: 0,
          ),
        ],
      );

  @override
  BoxDecoration checkInDecoration(bool checked) => BoxDecoration(
        color: checked
            ? scheme.surfaceContainerHigh
            : _green.withValues(alpha: 0.16),
        borderRadius: actionRadius,
        border: Border.all(
          color: checkInForeground(checked).withValues(alpha: 0.6),
          width: 1.5,
        ),
      );

  @override
  BoxDecoration messageDecoration(bool hasUnread) => BoxDecoration(
        color: hasUnread
            ? _amber.withValues(alpha: 0.16)
            : scheme.surfaceContainerHigh,
        borderRadius: actionRadius,
        border: Border.all(
          color: messageForeground(hasUnread).withValues(alpha: 0.6),
          width: 1.5,
        ),
      );

  @override
  BoxDecoration renewDecoration(bool isVip) => BoxDecoration(
        color: _accent(isVip).withValues(alpha: 0.14),
        borderRadius: renewRadius,
        border: Border.all(color: _accent(isVip).withValues(alpha: 0.7), width: 1.5),
      );

  @override
  BoxDecoration packDecoration() => BoxDecoration(
        borderRadius: chipRadius,
        border: Border.all(color: _green.withValues(alpha: 0.4), width: 1.5),
        color: scheme.surfaceContainerHigh,
      );
}
