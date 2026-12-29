import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';
import 'aurora_theme.dart';
import 'candy_bubble_theme.dart';
import 'cyber_neon_theme.dart';
import 'ink_wash_theme.dart';
import 'memphis_pop_theme.dart';
import 'neumorphism_theme.dart';
import 'paper_cut_theme.dart';
import 'pixel_arcade_theme.dart';
import 'risograph_theme.dart';
import 'steampunk_theme.dart';
import 'swiss_theme.dart';

export 'app_theme.dart';
export 'aurora_theme.dart';
export 'candy_bubble_theme.dart';
export 'cyber_neon_theme.dart';
export 'ink_wash_theme.dart';
export 'memphis_pop_theme.dart';
export 'neumorphism_theme.dart';
export 'paper_cut_theme.dart';
export 'pixel_arcade_theme.dart';
export 'risograph_theme.dart';
export 'steampunk_theme.dart';
export 'swiss_theme.dart';

const _appThemeKey = 'app_theme_style';

/// 新增主题只需两步：
/// 1. 在 lib/themes 下新建主题文件，定义一个 AppTheme 子类；
/// 2. 在此列表加一行。其余界面通过 activeTheme 自动应用。
final appThemes = <AppTheme>[
  swissTheme,
  neumorphismTheme,
  inkWashTheme,
  risographTheme,
  paperCutTheme,
  cyberNeonTheme,
  memphisPopTheme,
  auroraTheme,
  pixelArcadeTheme,
  steampunkTheme,
  candyBubbleTheme,
];

final appThemeIdNotifier = ValueNotifier<String>(swissTheme.id);

AppTheme get activeTheme {
  for (final theme in appThemes) {
    if (theme.id == appThemeIdNotifier.value) return theme;
  }
  return appThemes.first;
}

Future<void> loadAppTheme() async {
  final prefs = await SharedPreferences.getInstance();
  final id = prefs.getString(_appThemeKey);
  if (id != null && appThemes.any((theme) => theme.id == id)) {
    appThemeIdNotifier.value = id;
  }
}

Future<void> selectAppTheme(AppTheme theme) async {
  appThemeIdNotifier.value = theme.id;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_appThemeKey, theme.id);
}
