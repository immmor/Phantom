import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/controller.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/views/about.dart';
import 'package:fl_clash/views/access.dart';
import 'package:fl_clash/views/logs.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_theme_view.dart';

class SettingsView extends ConsumerWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Stack(
        children: [
          SwissBackground(
            accent: context.colorScheme.primary,
            glowAlpha: 0.09,
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 20,
                  ),
                  child: _buildPageHeader(context),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: StaggeredList(
                      padding: const EdgeInsets.only(bottom: 20),
                      gap: 10,
                      duration: const Duration(milliseconds: 500),
                      children: [
                        const UserCardWidget(),
                        const SizedBox(height: 4),
                        _buildSettingsGroup(context),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 页面品牌头：与首页一致的瑞士极简排版
  Widget _buildPageHeader(BuildContext context) {
    final outline = context.colorScheme.outline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PHANTOM',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2.6,
                      color: context.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    appLocalizations.accountBrand,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2.4,
                      color: context.colorScheme.onSurfaceVariant.opacity60,
                    ),
                  ),
                ],
              ),
            ),
            const _UpdateDownloadButton(),
            const _RefreshUserCardButton(),
          ],
        ),
        const SizedBox(height: 16),
        Container(height: 1, color: outline.withValues(alpha: 0.12)),
      ],
    );
  }

  /// 设置项：玻璃面板 + 1px 结构线，延续首页的克制排版
  Widget _buildSettingsGroup(BuildContext context) {
    final outline = context.colorScheme.outline;
    return GlassSurface(
      padding: const EdgeInsets.symmetric(vertical: 6),
      borderRadius: BorderRadius.circular(20),
      blur: 18,
      tintOpacity: 0.35,
      borderOpacity: 0.7,
      boxShadow: const [],
      child: Column(
        children: [
          const _LocaleItem(),
          _buildHairline(outline),
          const _ThemeItem(),
          _buildHairline(outline),
          const _LogsItem(),
          _buildHairline(outline),
          if (system.isAndroid) ...[
            const _AccessItem(),
            _buildHairline(outline),
          ],
          const _InfoItem(),
          _buildHairline(outline),
          const _LoginItem(),
        ],
      ),
    );
  }

  Widget _buildHairline(Color outline) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(height: 1, color: outline.withValues(alpha: 0.1)),
    );
  }
}

class _UpdateDownloadButton extends StatelessWidget {
  const _UpdateDownloadButton();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double?>(
      valueListenable: updateDownloadProgress,
      builder: (_, progress, __) {
        if (progress == null) return const SizedBox.shrink();
        return Transform.translate(
          offset: const Offset(12, 0),
          child: const SizedBox(
            width: 48,
            height: 48,
            child: Center(child: UpdateDownloadProgress()),
          ),
        );
      },
    );
  }
}

class _RefreshUserCardButton extends ConsumerStatefulWidget {
  const _RefreshUserCardButton();

  @override
  ConsumerState<_RefreshUserCardButton> createState() =>
      _RefreshUserCardButtonState();
}

class _RefreshUserCardButtonState extends ConsumerState<_RefreshUserCardButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotateController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );
  bool _isRefreshing = false;

  Future<void> _handleRefresh() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    _rotateController.repeat();
    try {
      await refreshUserCard();
    } finally {
      if (!mounted) return;
      _rotateController.stop();
      _rotateController.value = 0;
      setState(() => _isRefreshing = false);
    }
  }

  @override
  void dispose() {
    _rotateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: const Offset(12, 0),
      child: IconButton(
        onPressed: _isRefreshing ? null : _handleRefresh,
        tooltip: appLocalizations.refreshUserInfo,
        icon: RotationTransition(
          turns: _rotateController,
          child: const Icon(Icons.refresh),
        ),
      ),
    );
  }
}

class _LocaleItem extends ConsumerWidget {
  const _LocaleItem();

  String _getLocaleString(Locale? locale) => appLocalizations.localeName(
        (locale ?? const Locale('zh', 'CN')).toString(),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(
      appSettingProvider.select((state) => state.locale),
    );
    final currentLocale =
        utils.getLocaleForString(locale) ?? Localizations.localeOf(context);
    return ListItem<Locale?>.options(
      leading: const Icon(Icons.language_outlined),
      title: Text(context.appLocalizations.language),
      delegate: OptionsDelegate(
        title: context.appLocalizations.language,
        options: AppLocalizations.delegate.supportedLocales,
        onChanged: (Locale? locale) {
          if (locale == null) return;
          ref
              .read(appSettingProvider.notifier)
              .update((state) => state.copyWith(locale: locale.toString()));
        },
        textBuilder: (locale) => _getLocaleString(locale),
        value: currentLocale,
      ),
    );
  }
}

class _ThemeItem extends StatelessWidget {
  const _ThemeItem();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appThemeIdNotifier,
      builder: (_, __, ___) {
        return ListItem.open(
          leading: const Icon(Icons.palette_outlined),
          title: Text(context.appLocalizations.theme),
          delegate: OpenDelegate(widget: const AppThemeView()),
        );
      },
    );
  }
}

class _InfoItem extends StatelessWidget {
  const _InfoItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const Icon(Icons.info),
      title: Text(context.appLocalizations.about),
      delegate: OpenDelegate(widget: const AboutView()),
    );
  }
}

class _LogsItem extends StatelessWidget {
  const _LogsItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const Icon(Icons.article_outlined),
      title: Text(context.appLocalizations.logs),
      delegate: OpenDelegate(widget: const LogsView()),
    );
  }
}

class _ClearCacheItem extends ConsumerWidget {
  const _ClearCacheItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListItem(
      leading: const Icon(Icons.cleaning_services),
      title: Text(appLocalizations.clearCache),
      onTap: () => _showClearCacheDialog(context, ref),
    );
  }

  void _showClearCacheDialog(BuildContext context, WidgetRef ref) async {
    final cacheInfo = await _getCacheInfo(ref);
    
    if (!context.mounted) return;
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(appLocalizations.clearCache),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(appLocalizations.currentCache),
              const SizedBox(height: 12),
              ...cacheInfo.map((info) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(info['label']!, style: const TextStyle(color: Colors.grey)),
                    Text(info['value']!, style: const TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
              )),
              const SizedBox(height: 16),
              Text(
                appLocalizations.clearCacheDesc,
                style: TextStyle(fontSize: 12, color: Colors.orange),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(appLocalizations.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              _handleClearCache(context, ref);
            },
            child: Text(appLocalizations.confirmClear),
          ),
        ],
      ),
    );
  }

  Future<List<Map<String, String>>> _getCacheInfo(WidgetRef ref) async {
    final cachedUp = await preferences.getCachedTotalUpTraffic() ?? 0;
    final cachedDown = await preferences.getCachedTotalDownTraffic() ?? 0;
    final lastLoginTime = await preferences.getLastLoginTime();
    final lastCheckInDate = await preferences.getLastCheckInDate();
    
    return [
      {
        'label': appLocalizations.uploadTraffic,
        'value': (cachedUp / 1024 / 1024).toStringAsFixed(2) + ' MB',
      },
      {
        'label': appLocalizations.downloadTraffic,
        'value': (cachedDown / 1024 / 1024).toStringAsFixed(2) + ' MB',
      },
      {
        'label': appLocalizations.totalTraffic,
        'value': ((cachedUp + cachedDown) / 1024 / 1024).toStringAsFixed(2) + ' MB',
      },
      {
        'label': appLocalizations.lastLoginTime,
        'value': lastLoginTime != null 
            ? '${lastLoginTime.year}-${lastLoginTime.month.toString().padLeft(2, '0')}-${lastLoginTime.day.toString().padLeft(2, '0')}'
            : appLocalizations.none,
      },
      {
        'label': appLocalizations.lastCheckInTime,
        'value': lastCheckInDate != null
            ? '${lastCheckInDate.year}-${lastCheckInDate.month.toString().padLeft(2, '0')}-${lastCheckInDate.day.toString().padLeft(2, '0')}'
            : appLocalizations.none,
      },
    ];
  }

  void _handleClearCache(BuildContext context, WidgetRef ref) async {
    // 清除流量缓存与本机累计基线
    await appController.resetTrafficCounters();

    // 清除签到日期缓存（重置为未签到状态）
    await preferences.setLastCheckInDate(DateTime(1970));
    
    // 重置签到奖励流量
    await preferences.setCheckInBonusTraffic(null);
    checkInBonusTraffic.value = 0.0;

    // 刷新签到状态
    ref.invalidate(lastCheckInDateProvider);
    
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(appLocalizations.cacheCleared),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }
}

class _AccessItem extends StatelessWidget {
  const _AccessItem();

  @override
  Widget build(BuildContext context) {
    return ListItem.open(
      leading: const Icon(Icons.view_list),
      title: Text(context.appLocalizations.accessControl),
      delegate: OpenDelegate(widget: const AccessView()),
    );
  }
}

class _LoginItem extends ConsumerWidget {
  const _LoginItem();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phantomHomeAsync = ref.watch(phantomHomeProvider);
    final l10n = context.appLocalizations;

    return phantomHomeAsync.when(
      data: (userInfo) {
        if (userInfo == null) {
          return ListItem(
            leading: const Icon(Icons.login),
            title: Text(l10n.login),
            onTap: () => showDialog(
              context: context,
              builder: (_) => const LoginDialog(),
            ),
          );
        }
        return ListItem(
          leading: const Icon(Icons.logout),
          title: Text(l10n.logout),
          onTap: () => _handleLogout(context, ref),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (e, s) => const SizedBox.shrink(),
    );
  }

  Future<void> _handleLogout(BuildContext context, WidgetRef ref) async {
    final l10n = context.appLocalizations;
    final confirm = await globalState.showMessage(
      title: l10n.confirmLogoutTitle,
      message: TextSpan(text: l10n.confirmLogoutBody),
      confirmText: l10n.logoutButton,
      cancelText: l10n.cancel,
    );
    if (confirm == true) {
      // 退出登录时先断开当前连接
      if (ref.read(isStartProvider)) {
        await appController.updateStatus(false);
      }
      await preferences.setLastLoginTime(DateTime(2000));
      await preferences.setPToken(null);
      await preferences.setUsername(null);
      await preferences.setVToken(null);
      await preferences.setVExpireDate(null);
      await preferences.setVipStartDate(null);
      await preferences.setBalance(null);
      await preferences.setMonthlyQuota(null);
      monthlyQuotaBytes.value = defaultMonthlyQuotaBytes;
      // 切到未登录账号的数据，不会删除原账号的数据
      final container = ProviderScope.containerOf(context, listen: false);
      clearAccountProfiles(container);
      await reloadAccountScopedCache(container);
      ref.invalidate(phantomHomeProvider);
    }
  }
}