import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/material.dart';

/// 主题选择页：列出所有已注册主题，点击卡片立即切换并持久化。
class AppThemeView extends StatelessWidget {
  const AppThemeView({super.key});

  @override
  Widget build(BuildContext context) {
    return BaseScaffold(
      title: context.appLocalizations.theme,
      body: ValueListenableBuilder<String>(
        valueListenable: appThemeIdNotifier,
        builder: (_, currentId, _) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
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
                  theme: theme,
                  selected: theme.id == currentId,
                  onTap: () => selectAppTheme(theme),
                ),
                const SizedBox(height: 16),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ThemeOptionCard extends StatelessWidget {
  final AppTheme theme;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeOptionCard({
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
