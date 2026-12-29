import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// 纸雕花园：层叠剪纸 + 柔和投影 + 花草剪影，像一张手工纸雕贺卡。
const paperCutTheme = PaperCutTheme();

const _paper = Color(0xFFF6F1E5);
const _paperHigh = Color(0xFFFCF9F0);
const _ink = Color(0xFF2E2A33);
const _inkSoft = Color(0xFF6D6675);
const _teal = Color(0xFF2FA39A);
const _tealDeep = Color(0xFF1C7C75);
const _coral = Color(0xFFEC6A4C);
const _coralDeep = Color(0xFFC94E33);
const _mustard = Color(0xFFE8B23A);
const _plum = Color(0xFF8A5FA8);
const _plumDeep = Color(0xFF6B4189);
const _leafGreen = Color(0xFF6FA96B);

const _scheme = ColorScheme.light(
  primary: _teal,
  onPrimary: Colors.white,
  primaryContainer: Color(0xFFD6F0EC),
  onPrimaryContainer: Color(0xFF093B37),
  secondary: _coral,
  onSecondary: Color(0xFF3E130A),
  secondaryContainer: Color(0xFFFFDCD3),
  onSecondaryContainer: Color(0xFF4C150A),
  tertiary: _mustard,
  onTertiary: Color(0xFF3A2A00),
  tertiaryContainer: Color(0xFFFFEFC9),
  onTertiaryContainer: Color(0xFF453200),
  error: Color(0xFFD9534F),
  onError: Colors.white,
  errorContainer: Color(0xFFFFDAD6),
  onErrorContainer: Color(0xFF4A0F0C),
  surface: _paper,
  onSurface: _ink,
  surfaceContainerLowest: Color(0xFFFEFBF4),
  surfaceContainerLow: _paperHigh,
  surfaceContainer: Color(0xFFF1EBDE),
  surfaceContainerHigh: Color(0xFFE9E2D2),
  surfaceContainerHighest: Color(0xFFDED6C4),
  onSurfaceVariant: _inkSoft,
  outline: Color(0xFFC4BAA5),
  outlineVariant: Color(0xFFD9D0BE),
  inverseSurface: _ink,
  onInverseSurface: _paperHigh,
  inversePrimary: Color(0xFF7FD8CF),
  surfaceTint: _teal,
  scrim: Color(0xFF1C1A20),
);

class PaperCutTheme extends AppTheme {
  const PaperCutTheme()
      : super(
          id: 'paper_cut',
          label: '纸雕花园',
          description: '层叠剪纸 · 柔和投影 · 花草剪影',
          previewAccent: _teal,
          previewSurface: _paperHigh,
          uiBrightness: Brightness.light,
        );

  @override
  ColorScheme colorScheme(ColorScheme base) => _scheme;

  @override
  BorderRadiusGeometry cardRadius(BorderRadiusGeometry radius) =>
      radius == BorderRadius.zero ? radius : BorderRadius.circular(16);

  /// 剪纸卡片不需要毛玻璃，导航栏保持实色纸面。
  @override
  double get navBlur => 0;

  @override
  BorderSide? navTopBorder(ColorScheme scheme) =>
      BorderSide(color: _ink.withValues(alpha: 0.12));

  @override
  Widget background({required Color accent, required double glowAlpha}) =>
      PaperCutBackground(accent: accent, glowAlpha: glowAlpha);

  @override
  Widget buildPreview(Color accent) =>
      PaperCutBackground(accent: accent, glowAlpha: 0.2);

  @override
  UserCardTheme userCard(ColorScheme scheme) => PaperCutUserCardTheme(scheme);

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
            .withValues(alpha: tintOpacity < 0.95 ? 0.95 : tintOpacity),
        borderRadius: radius,
        boxShadow: boxShadow ??
            [
              BoxShadow(
                color: _ink.withValues(alpha: 0.12),
                blurRadius: 20,
                offset: const Offset(0, 9),
              ),
              BoxShadow(
                color: _leafGreen.withValues(alpha: 0.1),
                blurRadius: 26,
                offset: const Offset(0, 3),
              ),
            ],
      ),
      child: child,
    );
    return clip ? ClipRRect(borderRadius: radius, child: inner) : inner;
  }
}

/// 纸雕背景：纸底 + 剪纸太阳 + 层叠纸带 + 花草剪影 + 纸屑。
class PaperCutBackground extends StatelessWidget {
  final Color accent;
  final double glowAlpha;

  const PaperCutBackground({
    super.key,
    required this.accent,
    this.glowAlpha = 0.12,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _PaperCutPainter(accent: accent, glowAlpha: glowAlpha),
      child: const SizedBox.expand(),
    );
  }
}

class _PaperCutPainter extends CustomPainter {
  final Color accent;
  final double glowAlpha;

  const _PaperCutPainter({required this.accent, required this.glowAlpha});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final strength = (glowAlpha / 0.12).clamp(0.6, 1.6);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFDFAF1), _paper, Color(0xFFF0EADA)],
          stops: [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    // 剪纸太阳：三层同心圆
    final sun = Offset(w * 0.82, h * 0.16);
    _cutCircle(canvas, sun, w * 0.11, _mustard.withValues(alpha: 0.5), strength);
    _cutCircle(canvas, sun, w * 0.075, _coral.withValues(alpha: 0.55), strength);
    _cutCircle(canvas, sun, w * 0.045, _paperHigh, strength);

    // 层叠纸带：越靠下颜色越深
    _band(canvas, size, h * 0.58, h * 0.05, _leafGreen.withValues(alpha: 0.32),
        strength);
    _band(canvas, size, h * 0.71, h * 0.06, _teal.withValues(alpha: 0.34),
        strength);
    _band(canvas, size, h * 0.85, h * 0.05, _plum.withValues(alpha: 0.28),
        strength);

    // 花草剪影
    _leaf(canvas, Offset(w * 0.1, h * 0.52), w * 0.085, -0.5,
        _leafGreen.withValues(alpha: 0.45), strength);
    _leaf(canvas, Offset(w * 0.26, h * 0.63), w * 0.065, 0.45,
        _teal.withValues(alpha: 0.4), strength);
    _leaf(canvas, Offset(w * 0.68, h * 0.88), w * 0.08, -0.2,
        _leafGreen.withValues(alpha: 0.5), strength);
    _flower(canvas, Offset(w * 0.9, h * 0.6), w * 0.042, _coral, strength);
    _flower(canvas, Offset(w * 0.06, h * 0.86), w * 0.032, _mustard, strength);

    // 页面强调色的纸片，让各页色彩延续
    _cutCircle(canvas, Offset(w * 0.5, h * 0.4), w * 0.05,
        accent.withValues(alpha: 0.16 * strength), strength);

    // 散落纸屑
    final confetti = Paint();
    for (var i = 0; i < 14; i++) {
      final rx = ((i * 167 + 41) % 1000) / 1000;
      final ry = ((i * 233 + 83) % 1000) / 1000;
      confetti.color = [_coral, _teal, _mustard, _plum][i % 4]
          .withValues(alpha: 0.3 * strength);
      final center = Offset(rx * w, ry * h * 0.55);
      if (i.isEven) {
        canvas.drawCircle(center, 3.0 + (i % 3) * 1.4, confetti);
      } else {
        canvas.drawRect(
          Rect.fromCenter(
            center: center,
            width: 5.0 + (i % 4),
            height: 5.0 + (i % 4),
          ),
          confetti,
        );
      }
    }

    // 纸面颗粒
    final grain = Paint();
    for (var i = 0; i < 80; i++) {
      final rx = ((i * 149 + 61) % 1000) / 1000;
      final ry = ((i * 281 + 97) % 1000) / 1000;
      grain.color = _ink.withValues(alpha: 0.03);
      canvas.drawCircle(Offset(rx * w, ry * h), 0.9, grain);
    }
  }

  /// 带柔和投影的剪纸圆片。
  void _cutCircle(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
    double strength,
  ) {
    final shadow = Paint()
      ..color = _ink.withValues(alpha: 0.1 * strength)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(center.translate(0, 5), radius, shadow);
    canvas.drawCircle(center, radius, Paint()..color = color);
  }

  /// 波浪边缘的层叠纸带。
  void _band(
    Canvas canvas,
    Size size,
    double top,
    double amp,
    Color color,
    double strength,
  ) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(0, top)
      ..quadraticBezierTo(w * 0.15, top - amp, w * 0.3, top)
      ..quadraticBezierTo(w * 0.45, top + amp, w * 0.6, top)
      ..quadraticBezierTo(w * 0.75, top - amp, w * 0.9, top)
      ..quadraticBezierTo(w * 0.97, top + amp * 0.6, w, top)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    final shadow = Paint()
      ..color = _ink.withValues(alpha: 0.09 * strength)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.save();
    canvas.translate(0, 7);
    canvas.drawPath(path, shadow);
    canvas.restore();
    canvas.drawPath(path, Paint()..color = color);
  }

  /// 剪纸叶片：两段贝塞尔 + 叶脉。
  void _leaf(
    Canvas canvas,
    Offset center,
    double radius,
    double angle,
    Color color,
    double strength,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final path = Path()
      ..moveTo(0, -radius)
      ..quadraticBezierTo(radius * 0.9, -radius * 0.15, 0, radius)
      ..quadraticBezierTo(-radius * 0.9, -radius * 0.15, 0, -radius)
      ..close();
    final shadow = Paint()
      ..color = _ink.withValues(alpha: 0.1 * strength)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.save();
    canvas.translate(2, 5);
    canvas.drawPath(path, shadow);
    canvas.restore();
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawLine(
      Offset(0, -radius * 0.7),
      Offset(0, radius * 0.85),
      Paint()
        ..color = _ink.withValues(alpha: 0.12)
        ..strokeWidth = 1,
    );
    canvas.restore();
  }

  /// 五瓣剪纸花。
  void _flower(
    Canvas canvas,
    Offset center,
    double radius,
    Color petal,
    double strength,
  ) {
    final shadow = Paint()
      ..color = _ink.withValues(alpha: 0.08 * strength)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final petalPaint = Paint()..color = petal.withValues(alpha: 0.6);
    for (var i = 0; i < 5; i++) {
      final angle = i * math.pi * 2 / 5;
      final offset = Offset(
        math.cos(angle) * radius,
        math.sin(angle) * radius,
      );
      canvas.drawCircle(center + offset + const Offset(1, 4), radius * 0.62,
          shadow);
      canvas.drawCircle(center + offset, radius * 0.62, petalPaint);
    }
    canvas.drawCircle(
      center + const Offset(1, 4),
      radius * 0.45,
      shadow,
    );
    canvas.drawCircle(
      center,
      radius * 0.45,
      Paint()..color = _mustard.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(covariant _PaperCutPainter old) =>
      old.accent != accent || old.glowAlpha != glowAlpha;
}

class PaperCutUserCardTheme extends UserCardTheme {
  const PaperCutUserCardTheme(super.scheme);

  Color _accent(bool isVip) => isVip ? _plum : _teal;

  Color _deep(bool isVip) => isVip ? _plumDeep : _tealDeep;

  @override
  Color accent(bool isVip) => _accent(isVip);

  @override
  Color accentDeep(bool isVip) => _deep(isVip);

  @override
  Color labelColor(bool isVip) => scheme.onSurfaceVariant;

  @override
  Color badgeForeground(bool isVip) => Colors.white;

  @override
  Color actionForeground() => _tealDeep;

  @override
  Color renewForeground(bool isVip) => isVip ? Colors.white : _tealDeep;

  @override
  Color checkInForeground(bool checked) =>
      checked ? scheme.onSurfaceVariant : Colors.white;

  @override
  Color messageForeground(bool hasUnread) =>
      hasUnread ? Colors.white : _plumDeep;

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
  Color sheetRechargeColor() => _mustard;

  @override
  Color sheetOnRecharge() => _ink;

  @override
  Color sheetHandleColor() => _inkSoft.withValues(alpha: 0.3);

  @override
  Color autoRenewColor(bool enabled) => enabled ? _tealDeep : _inkSoft;

  @override
  Color autoRenewBackground(bool enabled) =>
      enabled ? _teal.withValues(alpha: 0.14) : Colors.transparent;

  @override
  Color packPriceColor() => _plumDeep;

  @override
  Color? dividerColor() => _ink.withValues(alpha: 0.1);

  @override
  Color? sheetBackgroundColor() => _paperHigh;

  @override
  ShapeBorder? sheetShape() => const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      );

  @override
  BorderRadius get outerRadius => BorderRadius.circular(18);
  @override
  BorderRadius get sectionRadius => BorderRadius.circular(14);
  @override
  BorderRadius get chipRadius => BorderRadius.circular(10);
  @override
  BorderRadius get badgeRadius => BorderRadius.circular(12);
  @override
  BorderRadius get actionRadius => BorderRadius.circular(10);
  @override
  BorderRadius get renewRadius => BorderRadius.circular(10);

  @override
  BoxDecoration outerDecoration(bool isVip) => BoxDecoration(
        borderRadius: outerRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isVip
              ? const [Color(0xFFF4EEF9), Color(0xFFFDF9F0), Color(0xFFF3EAF7)]
              : const [Color(0xFFFEFBF4), _paperHigh, Color(0xFFF4EEE0)],
        ),
        border: Border.all(color: _ink.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
            color: _ink.withValues(alpha: 0.14),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: _accent(isVip).withValues(alpha: 0.14),
            blurRadius: 30,
            offset: const Offset(0, 4),
          ),
        ],
      );

  @override
  BoxDecoration sectionDecoration(bool isVip) => BoxDecoration(
        borderRadius: sectionRadius,
        color: _leafGreen.withValues(alpha: 0.07),
        border: Border.all(color: _ink.withValues(alpha: 0.08)),
      );

  @override
  BoxDecoration chipDecoration(bool isVip) => BoxDecoration(
        color: _paperHigh,
        borderRadius: chipRadius,
        boxShadow: [
          BoxShadow(
            color: _ink.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      );

  @override
  BoxDecoration badgeDecoration(bool isVip) => BoxDecoration(
        gradient: LinearGradient(colors: [_accent(isVip), _deep(isVip)]),
        borderRadius: badgeRadius,
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      );

  @override
  BoxDecoration actionDecoration(Color swissColor) => BoxDecoration(
        color: _paperHigh,
        borderRadius: actionRadius,
        border: Border.all(color: _ink.withValues(alpha: 0.12)),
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
            : const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_coralDeep, Color(0xFFAA4430)],
              ),
        color: checked ? _paperHigh : null,
        borderRadius: actionRadius,
        border: Border.all(color: _ink.withValues(alpha: 0.12)),
        boxShadow: [
          BoxShadow(
            color: (checked ? _ink : _coral).withValues(alpha: 0.18),
            blurRadius: 10,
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
                colors: [_plum, _plumDeep],
              )
            : null,
        color: hasUnread ? null : _paperHigh,
        borderRadius: actionRadius,
        border: Border.all(color: _ink.withValues(alpha: 0.12)),
        boxShadow: [
          BoxShadow(
            color: (hasUnread ? _plum : _ink).withValues(alpha: 0.18),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      );

  @override
  BoxDecoration renewDecoration(bool isVip) => BoxDecoration(
        gradient: isVip
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_plum, _plumDeep],
              )
            : null,
        color: isVip ? null : _teal.withValues(alpha: 0.1),
        borderRadius: renewRadius,
        border: Border.all(
          color: isVip ? _ink.withValues(alpha: 0.12) : _teal.withValues(alpha: 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: _accent(isVip).withValues(alpha: isVip ? 0.3 : 0.12),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      );

  @override
  BoxDecoration packDecoration() => BoxDecoration(
        borderRadius: chipRadius,
        color: _paperHigh,
        border: Border.all(color: _ink.withValues(alpha: 0.1)),
      );
}
