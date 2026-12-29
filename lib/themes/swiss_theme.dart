import 'package:flutter/material.dart';

import 'app_theme.dart';

/// 瑞士极简：默认主题，沿用动态配色、毛玻璃与正交网格。
const swissTheme = SwissTheme();

class SwissTheme extends AppTheme {
  const SwissTheme()
      : super(
          id: 'swiss',
          label: '瑞士极简',
          description: '留白网格 · 柔和玻璃 · 低饱和青绿',
          previewAccent: const Color(0xFF86BBA4),
          previewSurface: const Color(0xFF14191B),
        );
}
