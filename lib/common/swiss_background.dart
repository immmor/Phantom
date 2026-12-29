import 'package:flutter/material.dart';

import '../themes/themes.dart';

/// 页面背景：外观完全由当前主题决定，新增主题无需改动此文件。
class SwissBackground extends StatelessWidget {
  final Color accent;
  final Alignment alignment;
  final double radius;
  final double glowAlpha;
  final bool showGrid;

  const SwissBackground({
    super.key,
    required this.accent,
    this.alignment = Alignment.center,
    this.radius = 0.75,
    this.glowAlpha = 0.1,
    this.showGrid = true,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appThemeIdNotifier,
      builder: (_, __, ___) {
        return activeTheme.background(accent: accent, glowAlpha: glowAlpha);
      },
    );
  }
}
