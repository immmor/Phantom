import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 主题契约：视觉相关的配色、背景、表面、字体、系统栏、用户卡片与弹窗
/// 全部由主题文件自己提供，业务界面只读取 activeTheme，不感知具体主题。
class AppTheme {
  const AppTheme({
    required this.id,
    required this.label,
    required this.description,
    required this.previewAccent,
    required this.previewSurface,
    this.fontFamily,
    this.uiBrightness,
  });

  final String id;
  final String label;
  final String description;
  final Color previewAccent;
  final Color previewSurface;
  final String? fontFamily;
  final ui.Brightness? uiBrightness;

  UserCardTheme userCard(ColorScheme scheme) => UserCardTheme(scheme);

  ColorScheme colorScheme(ColorScheme base) => base;

  BorderRadiusGeometry cardRadius(BorderRadiusGeometry radius) => radius;

  Widget background({required Color accent, required double glowAlpha}) =>
      _SwissBackground(accent: accent, glowAlpha: glowAlpha);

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
    final radius = borderRadius ?? BorderRadius.circular(24);
    final surface = tint ?? Theme.of(context).colorScheme.surfaceContainer;
    final outline = Theme.of(context).colorScheme.outline;
    final inner = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: surface.withOpacity(tintOpacity),
        borderRadius: radius,
        border: borderOpacity <= 0
            ? null
            : Border.all(
                color: outline.withOpacity(borderOpacity * 0.35),
                width: 1,
              ),
        boxShadow: boxShadow ??
            [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
      ),
      child: child,
    );
    final filtered = BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
      child: inner,
    );
    return clip ? ClipRRect(borderRadius: radius, child: filtered) : filtered;
  }

  double get navBlur => 22;

  BorderSide? navTopBorder(ColorScheme scheme) => null;

  Widget buildPreview(Color accent) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomRight,
          end: Alignment.topLeft,
          colors: [accent.withValues(alpha: 0.2), previewSurface],
        ),
      ),
      child: CustomPaint(painter: _SwissPreviewGridPainter(accent)),
    );
  }
}

/// 个人信息卡片与购买弹窗的主题配色/形态契约，默认实现为瑞士极简。
class UserCardTheme {
  const UserCardTheme(this.scheme);

  final ColorScheme scheme;

  Color accent(bool isVip) =>
      isVip ? const Color(0xFFD4AF37) : scheme.primary;
  Color accentDeep(bool isVip) =>
      isVip ? const Color(0xFFB8860B) : scheme.primary;
  Color labelColor(bool isVip) =>
      isVip ? const Color(0xFFB8860B) : scheme.onSurfaceVariant;
  Color badgeForeground(bool isVip) =>
      isVip ? Colors.white : scheme.onSurfaceVariant;
  /// 操作按钮（客服等）图标色，需与其 actionDecoration 背景形成对比。
  Color actionForeground() => Colors.white;

  /// 续费按钮文字色，需与其 renewDecoration 背景形成对比。
  Color renewForeground(bool isVip) =>
      isVip ? scheme.onPrimary : scheme.primary;

  Color checkInForeground(bool checked) => Colors.white;
  Color messageForeground(bool hasUnread) => Colors.white;
  Color valueColor(Color accent, bool isVip) =>
      isVip ? const Color(0xFFB8860B) : accent;

  Color sheetAccent(bool isVip) => isVip ? Colors.green : Colors.blue;
  Color sheetOnAccent() => Colors.white;
  Color sheetTitleColor(bool isVip) => isVip ? Colors.green : Colors.grey;
  Color sheetBalanceColor(bool isVip) =>
      isVip ? Colors.green.shade700 : Colors.grey.shade700;
  Color sheetRechargeColor() => Colors.amber.shade600;
  Color sheetOnRecharge() => Colors.white;
  Color sheetHandleColor() => Colors.grey[300]!;
  Color autoRenewColor(bool enabled) =>
      enabled ? Colors.green : scheme.primary;
  Color autoRenewBackground(bool enabled) =>
      enabled ? Colors.green.withValues(alpha: 0.08) : Colors.transparent;
  Color packPriceColor() => scheme.primary;
  Color? dividerColor() => null;
  Color? sheetBackgroundColor() => null;
  ShapeBorder? sheetShape() => null;

  BorderRadius get outerRadius => BorderRadius.circular(24);
  BorderRadius get sectionRadius => BorderRadius.circular(18);
  BorderRadius get chipRadius => BorderRadius.circular(12);
  BorderRadius get badgeRadius => BorderRadius.circular(20);
  BorderRadius get actionRadius => BorderRadius.circular(20);
  BorderRadius get renewRadius => BorderRadius.circular(14);

  BoxDecoration outerDecoration(bool isVip) => BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isVip
              ? [
                  const Color(0xFFFFF8E6),
                  const Color(0xFFFFFFFF),
                  const Color(0xFFF6EFDA),
                ]
              : [scheme.surfaceContainerHighest, scheme.surfaceContainer],
        ),
        borderRadius: outerRadius,
        border: Border.all(
          color: isVip
              ? const Color(0xFFD4AF37).withOpacity(0.38)
              : scheme.outline.withOpacity(0.18),
          width: 1.5,
        ),
      );

  /// 返回 null 时由界面沿用原有装饰。
  BoxDecoration? sectionDecoration(bool isVip) => null;

  BoxDecoration chipDecoration(bool isVip) => BoxDecoration(
        color: isVip
            ? const Color(0xFFD4AF37).withOpacity(0.08)
            : scheme.surface.withOpacity(0.55),
        borderRadius: chipRadius,
        border: Border.all(
          color: isVip
              ? const Color(0xFFD4AF37).withOpacity(0.20)
              : scheme.outline.withOpacity(0.12),
        ),
      );

  BoxDecoration badgeDecoration(bool isVip) => BoxDecoration(
        gradient: isVip
            ? const LinearGradient(
                colors: [Color(0xFFD4AF37), Color(0xFFB8860B)],
              )
            : null,
        color: isVip ? null : scheme.surfaceContainer,
        borderRadius: badgeRadius,
        border: isVip
            ? null
            : Border.all(color: scheme.outline.withOpacity(0.3)),
        boxShadow: isVip
            ? [
                BoxShadow(
                  color: const Color(0xFFD4AF37).withOpacity(0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      );

  BoxDecoration actionDecoration(Color swissColor) => BoxDecoration(
        color: swissColor,
        borderRadius: actionRadius,
      );

  BoxDecoration checkInDecoration(bool checked) => BoxDecoration(
        color: checked ? Colors.grey : Colors.orange,
        borderRadius: actionRadius,
      );

  BoxDecoration messageDecoration(bool hasUnread) => BoxDecoration(
        color: hasUnread ? Colors.orange : Colors.blue,
        shape: BoxShape.circle,
      );

  BoxDecoration renewDecoration(bool isVip) => BoxDecoration(
        gradient: isVip
            ? const LinearGradient(
                colors: [Color(0xFFB8860B), Color(0xFFD4AF37)],
              )
            : null,
        color: isVip ? null : scheme.primary.withValues(alpha: 0.12),
        borderRadius: renewRadius,
        border: isVip
            ? null
            : Border.all(color: scheme.primary.withValues(alpha: 0.35)),
      );

  BoxDecoration packDecoration() => BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
      );
}

class _SwissBackground extends StatelessWidget {
  final Color accent;
  final double glowAlpha;

  const _SwissBackground({
    required this.accent,
    required this.glowAlpha,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final surface = scheme.surface;
    final outline = scheme.outline;
    return Stack(
      children: [
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomRight,
              end: Alignment.topLeft,
              colors: [
                accent.withValues(alpha: glowAlpha * 0.42),
                accent.withValues(alpha: glowAlpha * 0.12),
                surface,
              ],
              stops: const [0.0, 0.38, 1.0],
            ),
          ),
        ),
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final glowSize = constraints.biggest.shortestSide * 0.75;
              return Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment.center,
                          radius: 0.8,
                          colors: [
                            accent.withValues(alpha: glowAlpha * 0.28),
                            Colors.transparent,
                          ],
                          stops: const [0.35, 1.0],
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.center,
                    child: IgnorePointer(
                      child: Container(
                        width: glowSize,
                        height: glowSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            radius: 0.5,
                            colors: [
                              accent.withValues(alpha: glowAlpha),
                              accent.withValues(alpha: glowAlpha * 0.55),
                              accent.withValues(alpha: glowAlpha * 0.16),
                              Colors.transparent,
                            ],
                            stops: const [0.0, 0.32, 0.65, 1.0],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.5, -0.4),
                radius: 0.6,
                colors: [
                  accent.withValues(alpha: glowAlpha * 0.4),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(child: CustomPaint(painter: _SwissGridPainter(outline))),
      ],
    );
  }
}

class _SwissGridPainter extends CustomPainter {
  final Color color;

  const _SwissGridPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    const step = 36.0;
    final paint = Paint()
      ..color = color.withValues(alpha: 0.045)
      ..strokeWidth = 1;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SwissGridPainter old) => old.color != color;
}

class _SwissPreviewGridPainter extends CustomPainter {
  final Color color;

  const _SwissPreviewGridPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.12)
      ..strokeWidth = 1;
    for (double x = 18; x < size.width; x += 18) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 18; y < size.height; y += 18) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SwissPreviewGridPainter old) =>
      old.color != color;
}
