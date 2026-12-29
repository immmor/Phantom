import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/controller.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/models/state.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/views/proxies/list.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'tab.dart';

class ProxiesView extends ConsumerStatefulWidget {
  const ProxiesView({super.key});

  @override
  ConsumerState<ProxiesView> createState() => _ProxiesViewState();
}

class _ProxiesViewState extends ConsumerState<ProxiesView>
    with SingleTickerProviderStateMixin {
  final GlobalKey<ProxiesTabViewState> _proxiesTabKey = GlobalKey();
  final TextEditingController _searchController = TextEditingController();
  late final AnimationController _refreshRotateController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );
  bool _isTab = false;
  bool _isSearching = false;
  bool _switchingProfile = false;
  bool _isManualRefreshing = false;
  final Set<bool> _attemptedLoad = {};

  void _setManualRefreshing(bool value) {
    if (_isManualRefreshing == value) return;
    setState(() => _isManualRefreshing = value);
    if (value) {
      _refreshRotateController.repeat();
    } else {
      _refreshRotateController
        ..stop()
        ..value = 0;
    }
  }

  List<Widget> _buildActions() {
    return [
      Transform.translate(
        offset: const Offset(12, 0),
        child: IconButton(
          onPressed: () async {
            if (_isManualRefreshing) return;
            final profiles = ref.read(profilesProvider);
            _setManualRefreshing(true);
            try {
              await appController.loadingRun(() async {
                // 手动刷新：免费 / VIP 订阅都重新拉取一次
                for (final p in profiles) {
                  if (p.type == ProfileType.url &&
                      (_isFreeProfile(p) || _isVipProfile(p))) {
                    await appController.updateProfile(p);
                  }
                }
                // 立即重载内核配置，避免 debounce 延迟导致刷新后仍显示旧节点
                await appController.applyProfile(force: true, silence: true);
              }, tag: LoadingTag.proxies);
            } finally {
              if (mounted) _setManualRefreshing(false);
            }
          },
          icon: RotationTransition(
            turns: _refreshRotateController,
            child: const Icon(Icons.refresh),
          ),
        ),
      ),
    ];
  }

  Widget? _buildFAB() {
    if (!_isTab) return null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        FloatingActionButton.small(
          heroTag: null,
          backgroundColor: Color.alphaBlend(
            context.colorScheme.primary.withValues(alpha: 0.1),
            context.colorScheme.surface,
          ),
          foregroundColor: context.colorScheme.primary,
          onPressed: () {
            _proxiesTabKey.currentState?.scrollToGroupSelected();
          },
          child: const Icon(Icons.adjust, weight: 1),
        ),
        const SizedBox(height: 12),
        DelayTestButton(
          onClick: () async {
            await _proxiesTabKey.currentState?.delayTestCurrentGroup();
          },
        ),
      ],
    );
  }

  void _onSearch(String value) {
    ref.read(queryProvider(QueryTag.proxies).notifier).value = value;
  }

  void _exitSearch() {
    _searchController.clear();
    _onSearch('');
    if (_isSearching) {
      setState(() => _isSearching = false);
    }
  }

  @override
  void dispose() {
    _refreshRotateController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Widget _buildBrand() {
    return Column(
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
          appLocalizations.proxiesBrand,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            letterSpacing: 2.4,
            color: context.colorScheme.onSurfaceVariant.opacity60,
          ),
        ),
      ],
    );
  }

  bool _isFreeProfile(Profile profile) =>
      profile.url.contains('/free/clash') ||
      profile.label == appLocalizations.freeNodes;

  bool _isVipProfile(Profile profile) =>
      profile.url.contains('/vip/clash') ||
      profile.label == appLocalizations.vipNodes;

  Profile? _findProfile({required bool vip}) {
    for (final profile in ref.read(profilesProvider)) {
      if (vip ? _isVipProfile(profile) : _isFreeProfile(profile)) {
        return profile;
      }
    }
    return null;
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _showVipUpgrade() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(appLocalizations.vipNodes),
        content: Text(appLocalizations.vipRequiredTip),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(appLocalizations.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(appLocalizations.goSubscribe),
          ),
        ],
      ),
    );
    if (go == true && mounted) {
      // 跳转到「我的」页，并直接唤起 VIP 购买弹窗
      ref.read(currentPageLabelProvider.notifier).value = PageLabel.mine;
      showVipPurchaseSheet(context, ref);
    }
  }

  /// 切换到免费 / VIP 订阅；订阅不存在时按需下载。
  Future<void> _switchNodeProfile({required bool vip}) async {
    if (_switchingProfile) return;

    final vToken = await preferences.getVToken();
    final vExpireDate = await preferences.getVExpireDate();
    final isVip = vToken != null &&
        vToken.isNotEmpty &&
        vExpireDate != null &&
        (parseServerDate(vExpireDate)?.isAfter(DateTime.now()) ?? false);

    // 点 VIP Tab 时先校验身份，过期一律提示开通，不受残留订阅影响
    if (vip && !isVip) {
      _showVipUpgrade();
      return;
    }

    final existing = _findProfile(vip: vip);
    if (existing != null) {
      if (ref.read(currentProfileIdProvider) != existing.id) {
        ref.read(currentProfileIdProvider.notifier).value = existing.id;
      }
      return;
    }

    final username = await preferences.getUsername();
    if (username == null || username.isEmpty) {
      _showSnack(appLocalizations.needLogin);
      return;
    }

    // 订阅链接只在首次需要时拉取，之后失败也不再重复请求
    if (!_attemptedLoad.add(vip)) {
      _showSnack(appLocalizations.networkError);
      return;
    }

    if (!mounted) return;
    setState(() => _switchingProfile = true);
    try {
      final profile = await addProfileDirect(
        ProviderScope.containerOf(context),
        vip
            ? 'https://api.funbua.uk/vip/clash?v=${Uri.encodeComponent(vToken ?? '')}'
            : 'https://api.funbua.uk/free/clash?username=${Uri.encodeComponent(username)}',
        vip ? appLocalizations.vipNodes : appLocalizations.freeNodes,
        autoSelect: false,
      );
      if (profile != null) {
        ref.read(currentProfileIdProvider.notifier).value = profile.id;
      } else {
        _showSnack(appLocalizations.networkError);
      }
    } finally {
      if (mounted) setState(() => _switchingProfile = false);
    }
  }

  Widget _buildNodeTab(
    String label, {
    required bool selected,
    required VoidCallback onTap,
  }) {
    final colorScheme = context.colorScheme;
    final accent = colorScheme.primary;
    return GestureDetector(
      onTap: _switchingProfile ? null : onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.1) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.35)
                : colorScheme.outline.withValues(alpha: 0.12),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? accent : colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildNodeTabs() {
    final profiles = ref.watch(profilesProvider);
    final currentId = ref.watch(currentProfileIdProvider);
    if (profiles.isEmpty) return const SizedBox.shrink();
    Profile? vipProfile;
    for (final profile in profiles) {
      if (_isVipProfile(profile)) {
        vipProfile = profile;
        break;
      }
    }
    final isVipSelected = vipProfile != null && currentId == vipProfile.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: _buildNodeTab(
              appLocalizations.freeNodes,
              selected: !isVipSelected,
              onTap: () => _switchNodeProfile(vip: false),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _buildNodeTab(
              appLocalizations.vipNodes,
              selected: isVipSelected,
              onTap: () => _switchNodeProfile(vip: true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Row(
      children: [
        IconButton(
          onPressed: _exitSearch,
          icon: const Icon(Icons.arrow_back),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Transform.translate(
            offset: const Offset(0, -3),
            child: TextField(
              autofocus: true,
              controller: _searchController,
              onChanged: _onSearch,
              style: context.textTheme.titleMedium,
              textAlignVertical: TextAlignVertical.center,
              decoration: InputDecoration(
                hintText: appLocalizations.search,
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(bool isLoading) {
    final outline = context.colorScheme.outline;
    return Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _isSearching ? _buildSearchField() : _buildBrand(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  flex: 0,
                  child: SizedBox(
                    height: 52,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        children: [
                          if (!_isSearching)
                            Transform.translate(
                              offset: const Offset(12, 0),
                              child: IconButton(
                                onPressed: () =>
                                    setState(() => _isSearching = true),
                                icon: const Icon(Icons.search),
                              ),
                            ),
                          ..._buildActions(),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildNodeTabs(),
            Container(height: 1, color: outline.withValues(alpha: 0.12)),
          ],
        ),
        // 叠加在分隔线上，避免刷新时占位把下面的节点列表顶下去
        if (isLoading)
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SizedBox(height: 2, child: LinearProgressIndicator()),
          ),
      ],
    );
  }

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      proxiesStyleSettingProvider.select(
        (state) => state.type == ProxiesType.tab,
      ),
      (prev, next) {
        if (prev != next) {
          setState(() {
            _isTab = next;
          });
        }
      },
      fireImmediately: true,
    );
    ref.listenManual(
      currentPageLabelProvider.select((state) => state == PageLabel.proxies),
      (prev, next) {
        if (prev != next && next == false) {
          _exitSearch();
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final proxiesType = ref.watch(
      proxiesStyleSettingProvider.select((state) => state.type),
    );
    final isLoading = ref.watch(loadingProvider(LoadingTag.proxies));
    final body = switch (proxiesType) {
      ProxiesType.tab => ProxiesTabView(key: _proxiesTabKey),
      ProxiesType.list => const ProxiesListView(),
    };
    return Scaffold(
      resizeToAvoidBottomInset: false,
      floatingActionButton: _buildFAB(),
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
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                  child: _buildHeader(isLoading),
                ),
                Expanded(child: body),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
