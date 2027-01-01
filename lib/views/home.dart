import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/controller.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// 首页：瑞士极简排版 + 毛玻璃质感。
/// 严格网格、大留白、克制的单色点缀，功能保持与原版一致。
class PhantomHomeView extends ConsumerStatefulWidget {
  const PhantomHomeView({super.key});

  @override
  ConsumerState<PhantomHomeView> createState() => _PhantomHomeViewState();
}

class _PhantomHomeViewState extends ConsumerState<PhantomHomeView>
    with TickerProviderStateMixin {
  late AnimationController _enterController;
  late AnimationController _pageRippleController;
  late final AnimationController _ambientController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  )..repeat();
  late Animation<Offset> _slideAnimation;
  late Animation<double> _fadeAnimation;
  Color? _lastAccent;
  Color? _rippleFrom;
  Color? _rippleTo;
  bool? _lastRunning;
  bool? _rippleFromRunning;
  bool? _rippleToRunning;
  bool _rippleOutward = true;
  int _noticeIndex = 0;

  @override
  void initState() {
    super.initState();
    _enterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _enterController, curve: Curves.easeOutCubic),
    );
    _fadeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _enterController, curve: Curves.easeOut),
    );
    _enterController.forward();
    _pageRippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // 旧版本的设备级数据一次性归到当前账号
      await preferences.migrateLegacyAccountCache();
      if (!mounted) return;
      await ref.read(cachedTrafficProvider.notifier).init();
      // 补全 VIP 周期起始时间后刷新用户信息，使进度条按真实周期显示
      syncVipStartDateFromLocal().then((_) {
        if (mounted) ref.invalidate(phantomHomeProvider);
      });
      // 恢复登录后保存的每月流量配额
      await restoreMonthlyQuota();
      // 恢复当前账号的签到奖励流量
      await restoreCheckInBonus();
      // 恢复今日免费节点流量（跨天自动清零）
      await restoreFreeDailyTraffic();
      // 启动时同步一次账号维度总用量
      await appController.reportTrafficUsage(force: true);
      // 启动时刷新当前用户信息卡片
      await refreshUserCard();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final primary = Theme.of(context).colorScheme.primary;
    if (_lastAccent == null) {
      _lastAccent = primary;
      _lastRunning = ref.read(isStartProvider);
      return;
    }
    if (primary != _lastAccent) {
      _rippleFrom = _lastAccent;
      _rippleTo = primary;
      _rippleFromRunning = _lastRunning;
      _rippleToRunning = ref.read(isStartProvider);
      _rippleOutward = _rippleToRunning!;
      _lastAccent = primary;
      _lastRunning = _rippleToRunning;
      _pageRippleController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _enterController.dispose();
    _pageRippleController.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  Widget _buildPageContent({
    required bool isRunning,
    required Color accent,
    required Color outline,
  }) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(isRunning, accent),
                const SizedBox(height: 16),
                _buildNoticeMarquee(accent, outline),
                _hairline(outline),
                Expanded(
                  child: Center(
                    child: _buildConnectionControl(accent),
                  ),
                ),
                _hairline(outline),
                const SizedBox(height: 18),
                _buildModeSelector(accent, outline),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 背景颜色揭示：上线由中心向外扩散，下线由外侧向中心收回
  Widget _buildBackgroundReveal({
    required Color fromAccent,
    required bool fromRunning,
    required Color toAccent,
    required bool toRunning,
  }) {
    return Stack(
      children: [
        SwissBackground(
          accent: fromAccent,
          glowAlpha: fromRunning ? 0.13 : 0.07,
        ),
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _pageRippleController,
            builder: (context, _) {
              final t = _pageRippleController.value;
              if (t <= 0) return const SizedBox.shrink();
              final newBackground = SwissBackground(
                accent: toAccent,
                glowAlpha: toRunning ? 0.13 : 0.07,
              );
              if (t >= 1) return newBackground;
              final progress = _rippleOutward ? t : 1 - t;
              return ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) {
                  final maxRadius = Offset(
                        bounds.width,
                        bounds.height,
                      ).distance /
                      2;
                  final reach =
                      (progress * maxRadius).clamp(0.0, maxRadius);
                  final feather = (maxRadius * 0.22).clamp(28.0, 120.0);
                  final outer = (reach / maxRadius).clamp(0.001, 1.0);
                  final inner =
                      ((reach - feather) / maxRadius).clamp(0.0, outer);
                  return RadialGradient(
                    center: Alignment.center,
                    radius: maxRadius / (bounds.shortestSide / 2),
                    colors: _rippleOutward
                        ? const [
                            Colors.white,
                            Colors.white,
                            Colors.transparent,
                          ]
                        : const [
                            Colors.transparent,
                            Colors.transparent,
                            Colors.white,
                          ],
                    stops: [0.0, inner, outer],
                  ).createShader(bounds);
                },
                child: newBackground,
              );
            },
          ),
        ),
      ],
    );
  }

  /// 缓慢漂移的氛围光晕，给极简界面注入呼吸感
  Widget _buildAtmosphere(Color accent) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ambientController,
        builder: (_, __) {
          final phase = _ambientController.value * math.pi * 2;
          return Stack(
            children: [
              Positioned(
                left: -140 + math.sin(phase) * 26,
                top: -180 + math.cos(phase) * 20,
                child: _buildAura(380, accent.withValues(alpha: 0.06)),
              ),
              Positioned(
                right: -150 + math.cos(phase + 1.1) * 30,
                bottom: -190 + math.sin(phase + 1.1) * 24,
                child: _buildAura(440, accent.withValues(alpha: 0.045)),
              ),
              Center(
                child: _buildAura(340, accent.withValues(alpha: 0.035)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAura(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, Colors.transparent],
        ),
      ),
    );
  }

  void _handleConnection() async {
    final username = await preferences.getUsername();
    if (username == null) {
      if (mounted) {
        final res = await globalState.showMessage(
          title: appLocalizations.tip,
          message: TextSpan(text: appLocalizations.needLogin),
          confirmText: appLocalizations.goLogin,
        );
        if (res == true && mounted) {
          showDialog(
            context: context,
            builder: (_) => const LoginDialog(),
          );
        }
      }
      return;
    }

    final isStart = ref.read(isStartProvider);
    debouncer.call(FunctionTag.updateStatus, () {
      appController.updateStatus(!isStart, isInit: !ref.read(initProvider));
    }, duration: commonDuration);
  }

  @override
  Widget build(BuildContext context) {
    final isRunning = ref.watch(isStartProvider);
    final primary = context.colorScheme.primary;
    // 连接态：主色向青绿色偏移，暗示在线状态 
    final targetAccent = isRunning
        ? Color.lerp(primary, const Color(0xFF2DD4BF), 0.35) ?? primary
        : primary;
    // 连接/断开切换也触发背景涟漪
    if (_lastRunning != null && _lastRunning != isRunning) {
      _rippleFrom = _lastAccent;
      _rippleTo = targetAccent;
      _rippleFromRunning = _lastRunning;
      _rippleToRunning = isRunning;
      _rippleOutward = isRunning;
      _pageRippleController.forward(from: 0);
    }
    _lastAccent = targetAccent;
    _lastRunning = isRunning;
    final fromAccent = _rippleFrom ?? _lastAccent!;
    final toAccent = _rippleTo ?? targetAccent;
    final fromRunning = _rippleFromRunning ?? _lastRunning ?? isRunning;
    final toRunning = _rippleToRunning ?? isRunning;
    final outline = context.colorScheme.outline;

    return Scaffold(
      body: AnimatedBuilder(
        animation: _pageRippleController,
        builder: (_, __) {
          final t = _pageRippleController.value;
          final accent = Color.lerp(fromAccent, toAccent, t) ?? targetAccent;
          return Stack(
            children: [
              _buildBackgroundReveal(
                fromAccent: fromAccent,
                fromRunning: fromRunning,
                toAccent: toAccent,
                toRunning: toRunning,
              ),
              _buildAtmosphere(accent),
              _buildPageContent(
                isRunning: toRunning,
                accent: accent,
                outline: outline,
              ),
            ],
          );
        },
      ),
    );
  }

  /// 1px 分割线：瑞士风格的结构线
  Widget _hairline(Color outline) => Container(
        height: 1,
        color: outline.withValues(alpha: 0.12),
      );

  /// 顶部：编辑式品牌排版与状态徽章
  Widget _buildHeader(bool isRunning, Color accent) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Column(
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
              appLocalizations.secureNetwork,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 2.4,
                color: context.colorScheme.onSurfaceVariant.opacity60,
              ),
            ),
          ],
        ),
        Consumer(
          builder: (_, ref, _) {
            final isStart = ref.watch(isStartProvider);
            final coreStatus = ref.watch(coreStatusProvider);
            final isConnecting = coreStatus == CoreStatus.connecting;
            final label = isConnecting
                ? appLocalizations.connecting
                : (isStart
                    ? appLocalizations.connected
                    : appLocalizations.notConnected);
            final dot = isConnecting
                ? context.colorScheme.onSurfaceVariant
                : (isStart ? accent : context.colorScheme.outline);
            return GlassSurface(
              borderRadius: BorderRadius.circular(100),
              blur: 18,
              tintOpacity: 0.24,
              borderOpacity: 0.45,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              boxShadow: isStart
                  ? [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.12),
                        blurRadius: 14,
                      ),
                    ]
                  : const [],
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 400),
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dot,
                      boxShadow: isStart
                          ? [
                              BoxShadow(
                                color: accent.withValues(alpha: 0.4),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 1,
                      color: context.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  /// 主连接控件：玻璃圆盘 + 中心扩散切换动画
  Widget _buildConnectionControl(Color accent) {
    return _ConnectionControl(accent: accent, onTap: _handleConnection);
  }

  /// 模式切换：带编辑式标签的轻量分段控件
  Widget _buildModeSelector(Color accent, Color outline) {
    final mode = ref.watch(patchClashConfigProvider.select((s) => s.mode));
    final tunEnable = ref.watch(
      patchClashConfigProvider.select((s) => s.tun.enable),
    );
    final networkDetection = ref.watch(networkDetectionProvider);
    final ipInfo = networkDetection.ipInfo;
    final traffics = ref.watch(trafficsProvider).list;
    final lastTraffic = traffics.isEmpty ? null : traffics.last;
    final up = (lastTraffic?.up ?? 0).traffic;
    final down = (lastTraffic?.down ?? 0).traffic;
    final speedText =
        '↑ ${up.value}${up.unit}/s   ↓ ${down.value}${down.unit}/s';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            speedText,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              letterSpacing: 0.2,
              color:
                  context.colorScheme.onSurfaceVariant.withValues(alpha: 0.78),
            ),
          ),
        ),
        GlassSurface(
          borderRadius: BorderRadius.circular(18),
          blur: 18,
          tintOpacity: 0.24,
          borderOpacity: 0.45,
          boxShadow: const [],
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              if (system.isDesktop) ...[
                _tunModeChip(tunEnable, accent, outline),
                Container(
                  width: 1,
                  height: 22,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: outline.withValues(alpha: 0.12),
                ),
              ],
              Expanded(
                child: _modeChip(
                  appLocalizations.direct,
                  Mode.direct,
                  mode == Mode.direct,
                  accent,
                  outline,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _modeChip(
                  appLocalizations.rule,
                  Mode.rule,
                  mode == Mode.rule,
                  accent,
                  outline,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _modeChip(
                  appLocalizations.global,
                  Mode.global,
                  mode == Mode.global,
                  accent,
                  outline,
                ),
              ),
              Container(
                width: 1,
                height: 22,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                color: outline.withValues(alpha: 0.12),
              ),
              SizedBox(
                width: 34,
                height: 34,
                child: Center(
                  child: ipInfo != null
                      ? Text(
                          _countryCodeToEmoji(ipInfo.countryCode),
                          style: TextStyle(
                            fontSize: 22,
                            fontFamily: FontFamily.twEmoji.value,
                          ),
                        )
                      : SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: outline,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// TUN 胶囊样式与右侧直连/规则/全局保持一致
  Widget _tunModeChip(bool selected, Color accent, Color outline) {
    return Tooltip(
      message: appLocalizations.tunModeHint,
      child: GestureDetector(
        onTap: () => appController.changeTunMode(!selected),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.1)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.35)
                  : outline.withValues(alpha: 0.1),
              width: 1,
            ),
          ),
          child: Text(
            'TUN',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? accent : context.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _modeChip(
    String label,
    Mode mode,
    bool selected,
    Color accent,
    Color outline,
  ) {
    return GestureDetector(
      onTap: () => appController.changeMode(mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? accent.withValues(alpha: 0.35)
                : outline.withValues(alpha: 0.1),
            width: 1,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? accent : context.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildNoticeMarquee(Color accent, Color outline) {
    return Consumer(
      builder: (context, ref, _) {
        final messagesAsync = ref.watch(userMessagesProvider);
        final messages = messagesAsync.value?['messages'] as List<dynamic>? ?? [];
        final index = messages.isEmpty
            ? 0
            : _noticeIndex.clamp(0, messages.length - 1);
        final noticeText = messages.isEmpty
            ? ''
            : displayMessageContent(
                messages[index]['content'] as String? ?? '',
              ).replaceAll(RegExp(r'[\r\n]+'), ' ');
        final unread = messages.isNotEmpty &&
            !isMessageRead(messages[index]['is_read']);
        void switchTo(int nextIndex) {
          setState(() => _noticeIndex = nextIndex);
          final next = messages[nextIndex];
          if (!isMessageRead(next['is_read'])) {
            markUserMessagesRead(ref, messageId: next['id']);
          }
        }
        return SizedBox(
          height: 32,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: unread ? Colors.red : accent.withValues(alpha: 0.65),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SingleChildScrollView(
                  key: ValueKey(index),
                  scrollDirection: Axis.horizontal,
                  child: Text(
                    noticeText,
                    style: TextStyle(
                      color: context.colorScheme.onSurfaceVariant
                          .withValues(alpha: 0.78),
                      fontSize: 11.5,
                      letterSpacing: 0.2,
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                onPressed: messages.length > 1
                    ? () => switchTo(
                        (index - 1 + messages.length) % messages.length,
                      )
                    : null,
                icon: const Icon(Icons.chevron_left, size: 18),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 24,
                  height: 32,
                ),
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                onPressed: messages.length > 1
                    ? () => switchTo((index + 1) % messages.length)
                    : null,
                icon: const Icon(Icons.chevron_right, size: 18),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 24,
                  height: 32,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        );
      },
    );
  }

  String _countryCodeToEmoji(String countryCode) {
    final String code = countryCode.toUpperCase();
    if (code.length != 2) return countryCode;
    final int firstLetter = code.codeUnitAt(0) - 0x41 + 0x1F1E6;
    final int secondLetter = code.codeUnitAt(1) - 0x41 + 0x1F1E6;
    return String.fromCharCode(firstLetter) + String.fromCharCode(secondLetter);
  }
}

class _NudgePulse {
  const _NudgePulse({
    required this.start,
    required this.end,
    required this.tilt,
    required this.lift,
    required this.scale,
  });

  final double start;
  final double end;
  final double tilt;
  final double lift;
  final double scale;
}

const _connectedNudgeVariants = <List<_NudgePulse>>[
  [
    _NudgePulse(start: 0, end: 0.09, tilt: 0.035, lift: 2, scale: 0.012),
    _NudgePulse(start: 0.14, end: 0.25, tilt: -0.022, lift: 1, scale: 0.007),
  ],
  [
    _NudgePulse(start: 0, end: 0.07, tilt: -0.026, lift: 1, scale: 0.006),
    _NudgePulse(start: 0.12, end: 0.20, tilt: 0.030, lift: 2, scale: 0.010),
  ],
  [
    _NudgePulse(start: 0, end: 0.16, tilt: 0.018, lift: 1.5, scale: 0.018),
    _NudgePulse(start: 0.22, end: 0.30, tilt: -0.012, lift: 0.8, scale: 0.006),
  ],
  [
    _NudgePulse(start: 0, end: 0.06, tilt: 0.022, lift: 1, scale: 0.006),
    _NudgePulse(start: 0.10, end: 0.16, tilt: 0.018, lift: 1.5, scale: 0.008),
    _NudgePulse(start: 0.24, end: 0.31, tilt: -0.014, lift: 0.6, scale: 0.005),
  ],
];

class _ConnectionControl extends ConsumerStatefulWidget {
  final Color accent;
  final VoidCallback onTap;

  const _ConnectionControl({
    required this.accent,
    required this.onTap,
  });

  @override
  ConsumerState<_ConnectionControl> createState() => _ConnectionControlState();
}

class _ConnectionControlState extends ConsumerState<_ConnectionControl>
    with TickerProviderStateMixin {
  late final AnimationController _rippleController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  late final AnimationController _offlineNodController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );
  late final AnimationController _offlineGlowController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  late final AnimationController _connectedNudgeController = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );
  final _nudgeRandom = math.Random();
  List<_NudgePulse> _nudgePulses = _connectedNudgeVariants.first;
  double _nudgeStrength = 1;
  int _nudgeVariant = 0;
  double _lastNudgeValue = 0;

  @override
  void initState() {
    super.initState();
    networkOffline.addListener(_handleNetworkOfflineChanged);
    _connectedNudgeController.addListener(_handleConnectedNudgeTick);
  }

  void _handleNetworkOfflineChanged() => setState(() {});

  void _randomizeConnectedNudge() {
    final next = _nudgeRandom.nextInt(_connectedNudgeVariants.length - 1);
    _nudgeVariant = next >= _nudgeVariant ? next + 1 : next;
    _nudgePulses = _connectedNudgeVariants[_nudgeVariant];
    _nudgeStrength = 0.85 + _nudgeRandom.nextDouble() * 0.3;
  }

  void _handleConnectedNudgeTick() {
    final value = _connectedNudgeController.value;
    if (value < _lastNudgeValue) {
      _randomizeConnectedNudge();
    }
    _lastNudgeValue = value;
  }

  @override
  void dispose() {
    networkOffline.removeListener(_handleNetworkOfflineChanged);
    _connectedNudgeController.removeListener(_handleConnectedNudgeTick);
    _offlineNodController.dispose();
    _offlineGlowController.dispose();
    _connectedNudgeController.dispose();
    _rippleController.dispose();
    super.dispose();
  }

  void _playRipple() {
    if (mounted) _rippleController.forward(from: 0);
  }

  Widget _buildRipple() {
    return AnimatedBuilder(
      animation: _rippleController,
      builder: (_, __) {
        final t = _rippleController.value;
        if (t <= 0 || t >= 1) return const SizedBox.shrink();
        return Container(
          width: 208 * t,
          height: 208 * t,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                widget.accent.withValues(alpha: 0.22 * (1 - t)),
                widget.accent.withValues(alpha: 0.08 * (1 - t)),
                Colors.transparent,
              ],
              stops: const [0.0, 0.55, 1.0],
            ),
          ),
        );
      },
    );
  }

  Widget _buildOfflineEffect() {
    const orange = Color(offlinePrimaryColor);
    return AnimatedBuilder(
      animation: _offlineGlowController,
      builder: (_, __) {
        final t = _offlineGlowController.value;
        return Container(
          width: 148,
          height: 148,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                orange.withValues(alpha: 0.12 + 0.24 * t),
                orange.withValues(alpha: 0.04 + 0.08 * t),
                Colors.transparent,
              ],
              stops: const [0.0, 0.55, 1.0],
            ),
          ),
        );
      },
    );
  }

  Widget _buildOfflineQuestion() {
    return AnimatedBuilder(
      animation: _offlineNodController,
      builder: (_, __) {
        final t = _offlineNodController.value;
        return Opacity(
          opacity: 0.35 + 0.65 * math.sin(t * math.pi),
          child: Transform.translate(
            offset: Offset(0, -5 * math.sin(t * math.pi)),
            child: Container(
              width: 24,
              height: 24,
              decoration: const BoxDecoration(
                color: Color(offlinePrimaryColor),
                shape: BoxShape.circle,
              ),
              child: const Center(
                child: Text(
                  '?',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  double _pulse(double t, double start, double end, double amplitude) {
    if (t < start || t > end) return 0;
    return amplitude * math.sin((t - start) / (end - start) * math.pi);
  }

  Widget _buildConnectedNudge(Widget child) {
    return AnimatedBuilder(
      animation: _connectedNudgeController,
      builder: (_, child) {
        final t = _connectedNudgeController.value;
        final tilt = _nudgePulses.fold<double>(
              0,
              (sum, pulse) =>
                  sum + _pulse(t, pulse.start, pulse.end, pulse.tilt),
            ) *
            _nudgeStrength;
        final lift = _nudgePulses.fold<double>(
              0,
              (sum, pulse) =>
                  sum + _pulse(t, pulse.start, pulse.end, pulse.lift),
            ) *
            _nudgeStrength;
        final scale = 1 +
            _nudgePulses.fold<double>(
              0,
              (sum, pulse) =>
                  sum + _pulse(t, pulse.start, pulse.end, pulse.scale),
            ) *
                _nudgeStrength;
        return Transform.translate(
          offset: Offset(0, -lift),
          child: Transform.rotate(
            angle: tilt,
            child: Transform.scale(
              scale: scale,
              child: child,
            ),
          ),
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(isStartProvider, (_, __) => _playRipple());
    ref.listen(coreStatusProvider, (_, __) => _playRipple());
    final isStart = ref.watch(isStartProvider);
    final coreStatus = ref.watch(coreStatusProvider);
    final isConnecting = coreStatus == CoreStatus.connecting;
    final isOffline = isStart && networkOffline.value;
    final isConnected = isStart && !isConnecting && !isOffline;
    final accent = widget.accent;

    if (isConnected) {
      if (!_connectedNudgeController.isAnimating) {
        _randomizeConnectedNudge();
        _lastNudgeValue = 0;
        _connectedNudgeController.value = 0;
        _connectedNudgeController.repeat();
      }
    } else if (_connectedNudgeController.isAnimating ||
        _connectedNudgeController.value != 0) {
      _connectedNudgeController.stop();
      _lastNudgeValue = 0;
      _connectedNudgeController.value = 0;
    }

    if (isOffline) {
      if (!_offlineNodController.isAnimating) {
        _offlineNodController.repeat(reverse: true);
      }
      if (!_offlineGlowController.isAnimating) {
        _offlineGlowController.repeat(reverse: true);
      }
    } else {
      if (_offlineNodController.isAnimating ||
          _offlineNodController.value != 0) {
        _offlineNodController.stop();
        _offlineNodController.value = 0;
      }
      if (_offlineGlowController.isAnimating ||
          _offlineGlowController.value != 0) {
        _offlineGlowController.stop();
        _offlineGlowController.value = 0;
      }
    }

    return GestureDetector(
      onTap: isConnecting ? null : widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedScale(
        scale: isStart ? 1.01 : (isConnecting ? 1.005 : 1),
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutBack,
        child: SizedBox(
          width: 208,
          height: 208,
          child: Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                _buildRipple(),
                if (isOffline) _buildOfflineEffect(),
                KeyedSubtree(
                  key: globalState.homeLogoKey,
                  child: const SizedBox(width: 108, height: 108),
                ),
                if (isOffline)
                  Positioned(
                    right: 50,
                    top: 50,
                    child: _buildOfflineQuestion(),
                  ),
                AnimatedBuilder(
                  animation: _offlineNodController,
                  builder: (context, child) {
                    final t = _offlineNodController.value;
                    final swing = math.sin(t * math.pi * 2);
                    final perspective = Matrix4.identity()
                      ..setEntry(3, 2, 0.0018)
                      ..rotateY(0.55 * swing)
                      ..rotateX(0.12 * math.sin(t * math.pi));
                    return Transform.translate(
                      offset: Offset(0, -5 * math.sin(t * math.pi)),
                      child: Transform(
                        alignment: Alignment.center,
                        transform: perspective,
                        child: Transform.rotate(
                          angle: 0.14 * swing,
                          child: child,
                        ),
                      ),
                    );
                  },
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 600),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    layoutBuilder: (currentChild, previousChildren) {
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          ...previousChildren,
                          if (currentChild != null) currentChild,
                        ],
                      );
                    },
                    transitionBuilder: (child, animation) {
                      return FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.92, end: 1).animate(
                            animation,
                          ),
                          child: child,
                        ),
                      );
                    },
                    child: isConnecting
                        ? SizedBox(
                            key: const ValueKey('connecting'),
                            width: 108,
                            height: 108,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.6,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                accent,
                              ),
                            ),
                          )
                        : isStart
                        ? _buildConnectedNudge(
                            SvgPicture.asset(
                              key: const ValueKey('connected'),
                              'assets/images/phantom_mono.svg',
                              width: 108,
                              height: 108,
                              colorFilter: isOffline
                                  ? ColorFilter.mode(
                                      Color(offlinePrimaryColor),
                                      BlendMode.srcIn,
                                    )
                                  : null,
                            ),
                          )
                        : SvgPicture.asset(
                            key: const ValueKey('idle'),
                            'assets/images/phantom.svg',
                            width: 108,
                            height: 108,
                            colorFilter: ColorFilter.mode(
                              context.colorScheme.onSurfaceVariant.opacity60,
                              BlendMode.srcIn,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

