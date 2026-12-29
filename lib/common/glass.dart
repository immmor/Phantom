import 'package:flutter/material.dart';

import '../themes/themes.dart';

/// 容器表面：外观完全由当前主题决定，新增主题无需改动此文件。
class GlassSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final BorderRadius? borderRadius;
  final double blur;
  final Color? tint;
  final double tintOpacity;
  final double borderOpacity;
  final List<BoxShadow>? boxShadow;
  final bool clip;

  const GlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius,
    this.blur = 20,
    this.tint,
    this.tintOpacity = 0.55,
    this.borderOpacity = 0.5,
    this.boxShadow,
    this.clip = true,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appThemeIdNotifier,
      builder: (_, __, ___) {
        return activeTheme.surface(
          context,
          child: child,
          padding: padding,
          borderRadius: borderRadius,
          blur: blur,
          tint: tint,
          tintOpacity: tintOpacity,
          borderOpacity: borderOpacity,
          boxShadow: boxShadow,
          clip: clip,
        );
      },
    );
  }
}
