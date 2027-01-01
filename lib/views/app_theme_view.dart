import 'package:fl_clash/common/common.dart';
import 'package:flutter/material.dart';

const _titleBarHeight = 44.0;

/// 主题选择页：列出所有已注册主题，点击卡片立即切换并持久化。
class AppThemeView extends StatefulWidget {
  const AppThemeView({super.key});

  @override
  State<AppThemeView> createState() => _AppThemeViewState();
}

class _AppThemeViewState extends State<AppThemeView> {
  final _themeKeys = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    for (final theme in appThemes) {
      _themeKeys[theme.id] = GlobalKey();
    }
  }

  /// 平滑滚动到当前生效的主题卡片。
  void _locateCurrentTheme() {
    final currentContext = _themeKeys[appThemeIdNotifier.value]?.currentContext;
    if (currentContext == null) {
      return;
    }
    Scrollable.ensureVisible(
      currentContext,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      alignment: 0.06,
    );
  }

  Widget _buildTitleBar(BuildContext context) {
    return SizedBox(
      height: _titleBarHeight,
      child: Stack(
        alignment: AlignmentDirectional.center,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 8),
              child: IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back, size: 22),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          IgnorePointer(
            child: Text(
              appLocalizations.theme,
              style: context.textTheme.titleMedium?.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: IconButton(
                onPressed: _locateCurrentTheme,
                tooltip: appLocalizations.locateCurrentTheme,
                icon: const Icon(Icons.my_location, size: 20),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.colorScheme.primary;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: SwissBackground(accent: accent, glowAlpha: 0.09),
          ),
          SafeArea(
            bottom: false,
            // 用 viewPadding 保底：padding.top 可能被消耗或被全局钳制，
            // 会导致自绘标题栏顶进刘海区域
            minimum: EdgeInsets.only(top: MediaQuery.viewPaddingOf(context).top),
            child: Column(
              children: [
                _buildTitleBar(context),
                Expanded(
                  child: ValueListenableBuilder<String>(
                    valueListenable: appThemeIdNotifier,
                    builder: (_, currentId, _) {
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Text(
                                context.appLocalizations.themePickerHint,
                                style: context.textTheme.bodySmall?.copyWith(
                                  color: context.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            for (final theme in appThemes) ...[
                              _ThemeOptionCard(
                                key: _themeKeys[theme.id],
                                theme: theme,
                                selected: theme.id == currentId,
                                onTap: () => selectAppTheme(theme),
                              ),
                              const SizedBox(height: 16),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeOptionCard extends StatelessWidget {
  final AppTheme theme;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeOptionCard({
    super.key,
    required this.theme,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = theme.previewAccent;
    final outline = context.colorScheme.outline;
    const radius = BorderRadius.all(Radius.circular(16));
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Stack(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
              color: context.colorScheme.surfaceContainer,
              borderRadius: radius,
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 132,
                  child: Stack(
                    children: [
                      Positioned.fill(child: theme.buildPreview(accent)),
                      Center(
                        child: Container(
                          width: 180,
                          height: 66,
                          decoration: BoxDecoration(
                            color: theme.previewSurface.withValues(alpha: 0.86),
                            borderRadius: theme.cardRadius(
                              BorderRadius.circular(14),
                            ),
                            border: Border.all(
                              color: selected
                                  ? accent
                                  : accent.withValues(alpha: 0.4),
                              width: 1,
                            ),
                          ),
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 26,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: accent,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                width: 110,
                                height: 3,
                                color: Colors.white.withValues(alpha: 0.3),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                width: 72,
                                height: 3,
                                color: Colors.white.withValues(alpha: 0.16),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  color: context.colorScheme.surfaceContainer,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.appLocalizations.themeLabel(theme.label),
                              style: context.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              context.appLocalizations
                                  .themeDescription(theme.description),
                              style: context.textTheme.bodySmall?.copyWith(
                                color: context.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (selected)
                        Icon(Icons.check_circle, color: accent, size: 22)
                      else
                        Icon(
                          Icons.radio_button_unchecked,
                          color:
                              context.colorScheme.onSurfaceVariant.opacity60,
                          size: 22,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: selected ? accent : outline.withValues(alpha: 0.25),
                    width: 2,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
