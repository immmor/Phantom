import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/controller.dart';
import 'package:fl_clash/models/common.dart';
import 'package:fl_clash/models/profile.dart';
import 'package:fl_clash/pages/support_chat.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/widgets/webview_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

final checkInBonusTraffic = ValueNotifier<double>(0.0);

/// 未取到后端配额时的兜底值（2GB）
const defaultMonthlyQuotaBytes = 2 * 1024 * 1024 * 1024.0;

/// 每月基础配额（字节），登录后由后端 monthly_quota(MB) 换算写入
final monthlyQuotaBytes = ValueNotifier<double>(defaultMonthlyQuotaBytes);

/// 把后端 monthly_quota（MB，可为空）写入本地并同步全局配额值
Future<void> applyMonthlyQuota(num? quotaMb) async {
  final mb = quotaMb?.toDouble();
  await preferences.setMonthlyQuota(mb);
  monthlyQuotaBytes.value = mb == null ? defaultMonthlyQuotaBytes : mb * 1024 * 1024;
}

/// App 启动时从本地恢复配额
Future<void> restoreMonthlyQuota() async {
  await applyMonthlyQuota(await preferences.getMonthlyQuota());
}

/// App 启动时恢复当前账号的签到奖励流量。
Future<void> restoreCheckInBonus() async {
  checkInBonusTraffic.value = await preferences.getCheckInBonusTraffic() ?? 0;
}

/// 免费节点每日流量额度：100MB，纯本地统计，不上报服务端。
const double freeDailyTrafficLimitBytes = 100 * 1024 * 1024;

/// 今日免费节点已用流量（字节）。
final freeDailyTrafficBytes = ValueNotifier<double>(0.0);

String _freeTrafficDayKey(DateTime date) =>
    '${date.year}-${date.month}-${date.day}';

String? _freeTrafficDay;

/// 记录一笔免费节点流量；跨天自动清零。
Future<void> addFreeDailyTraffic(Traffic traffic) async {
  final today = _freeTrafficDayKey(DateTime.now());
  final dayChanged = _freeTrafficDay != today;
  final used = dayChanged
      ? await _readFreeDailyTraffic(today)
      : freeDailyTrafficBytes.value;
  final total = used + traffic.up + traffic.down;
  _freeTrafficDay = today;
  freeDailyTrafficBytes.value = total;
  if (dayChanged) {
    await preferences.setFreeDailyTrafficDay(today);
  }
  await preferences.setFreeDailyTraffic(total);
}

/// App 启动 / 切换账号时恢复今日免费流量，跨天自动清零。
Future<void> restoreFreeDailyTraffic() async {
  final today = _freeTrafficDayKey(DateTime.now());
  final used = await _readFreeDailyTraffic(today);
  _freeTrafficDay = today;
  freeDailyTrafficBytes.value = used;
  if (used == 0) {
    await preferences.setFreeDailyTrafficDay(today);
    await preferences.setFreeDailyTraffic(0);
  }
}

/// 跨天后按持久化日期重新取今日用量；同日直接返回当前值。
Future<void> ensureFreeDailyTrafficDay() async {
  if (_freeTrafficDay == _freeTrafficDayKey(DateTime.now())) return;
  await restoreFreeDailyTraffic();
}

Future<double> _readFreeDailyTraffic(String today) async {
  final savedDay = await preferences.getFreeDailyTrafficDay();
  if (savedDay != today) return 0;
  return await preferences.getFreeDailyTraffic() ?? 0;
}

class _ExtraTrafficPack {
  final String id;
  final double gb;
  final double used;
  final int days;
  final DateTime? expire;

  const _ExtraTrafficPack({
    required this.id,
    required this.gb,
    required this.used,
    required this.days,
    required this.expire,
  });

  double get remainingGb {
    final value = gb - used;
    return value > 0 ? value : 0;
  }
}

/// VIP 自动续费开关，由 /api/vip-status 的 auto_renew 同步。
final autoRenewEnabled = ValueNotifier<bool>(false);

/// VIP 额外流量（字节），由 /api/vip-status 的逐包剩余量同步。
final extraTrafficBytes = ValueNotifier<double>(0.0);

/// VIP 额外流量到期时间。
final ValueNotifier<DateTime?> extraTrafficExpire = ValueNotifier<DateTime?>(null);

/// 已购 VIP 额外流量包，各自保留剩余量与到期时间。
final ValueNotifier<List<_ExtraTrafficPack>> extraTrafficPacks =
    ValueNotifier<List<_ExtraTrafficPack>>(const []);

/// 当前计费周期内已用月配额（字节），以服务端 used_quota 为准。
final syncedUsedQuotaBytes = ValueNotifier<double>(0.0);

/// 服务端下发的下次流量重置时间。
final trafficResetTime = ValueNotifier<DateTime?>(null);

/// 上次上报成功后本地新增、尚未计入服务端的流量（字节）。
/// 分上下行保存，刷新服务端快照时才能把未上报增量补回去。
final unsyncedTraffic = ValueNotifier<Traffic>(const Traffic());

double get unsyncedTrafficBytes =>
    (unsyncedTraffic.value.up + unsyncedTraffic.value.down).toDouble();

const double _gbBytes = 1024.0 * 1024.0 * 1024.0;

/// 当前周期已用流量（字节）：月配额已用 + 额外流量包已用 + 本地未上报增量。
double get cycleTrafficUsed =>
    syncedUsedQuotaBytes.value +
    unsyncedTrafficBytes +
    extraTrafficPacks.value.fold(
      0.0,
      (sum, pack) => sum + pack.used * _gbBytes,
    );

/// 当前周期总容量（字节）：月配额 + 额外流量包总量。
/// 签到奖励为纯本地数据，服务端不计入配额，故这里也不参与计算。
double get cycleTrafficLimit =>
    monthlyQuotaBytes.value +
    extraTrafficPacks.value.fold(
      0.0,
      (sum, pack) => sum + pack.gb * _gbBytes,
    );

/// 用服务端下发的周期数据刷新已用配额、上下行快照与额外流量包。
/// [valid] 为 false 时视为没有有效 VIP，额外流量包全部失效。
void syncCycleUsage(dynamic data, {required bool valid}) {
  final usedQuota = data is Map ? data['used_quota'] : null;
  if (usedQuota is num) {
    syncedUsedQuotaBytes.value = usedQuota.toDouble() * 1024 * 1024;
  }
  if (data is Map && data.containsKey('quota_reset_date')) {
    trafficResetTime.value = parseServerDate(data['quota_reset_date']?.toString());
  }
  final up = data is Map ? data['up_total'] : null;
  final down = data is Map ? data['down_total'] : null;
  if (up is num && down is num) {
    final unsynced = unsyncedTraffic.value;
    syncedTraffic.value = Traffic(
      up: up.toDouble() + unsynced.up,
      down: down.toDouble() + unsynced.down,
    );
  }
  final rawPacks = data is Map ? data['bonus_packs'] : null;
  final now = DateTime.now();
  final packs = <_ExtraTrafficPack>[];
  if (rawPacks is List) {
    for (final item in rawPacks) {
      if (item is! Map) continue;
      final expire = parseServerDate(item['expire']?.toString());
      if (expire == null || !expire.isAfter(now)) continue;
      packs.add(_ExtraTrafficPack(
        id: item['id']?.toString() ?? '',
        gb: (item['gb'] as num?)?.toDouble() ?? 0,
        used: (item['used'] as num?)?.toDouble() ?? 0,
        days: (item['days'] as num?)?.toInt() ?? 0,
        expire: expire,
      ));
    }
  }
  final activePacks = valid ? packs : <_ExtraTrafficPack>[];
  final remainingGb =
      activePacks.fold<double>(0, (sum, pack) => sum + pack.remainingGb);
  extraTrafficPacks.value = activePacks;
  extraTrafficBytes.value = remainingGb * _gbBytes;
  extraTrafficExpire.value =
      activePacks.isNotEmpty ? activePacks.first.expire : null;
}

/// 没有登录账号时清空周期用量缓存。
void _resetCycleUsage() {
  autoRenewEnabled.value = false;
  extraTrafficBytes.value = 0;
  extraTrafficExpire.value = null;
  extraTrafficPacks.value = const [];
  syncedUsedQuotaBytes.value = 0;
  trafficResetTime.value = null;
  unsyncedTraffic.value = const Traffic();
  syncedTraffic.value = null;
}

/// 同步 VIP 额外流量；无有效 VIP 或额度已过期时归零。
Future<void> refreshExtraTraffic() async {
  final username = await preferences.getUsername();
  if (username == null) {
    _resetCycleUsage();
    return;
  }
  try {
    final dio = Dio()
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient();
          client.findProxy = (uri) => 'DIRECT';
          client.badCertificateCallback = (_, host, cert) => true;
          return client;
        },
      );
    final res = await dio.get(
      'https://api.funbua.uk/api/vip-status',
      queryParameters: {'username': username},
    );
    final data = res.data['data'];
    // 服务端自动续费开关为准，VIP 弹窗里的按钮直接反映该状态
    if (data is Map && data.containsKey('auto_renew')) {
      autoRenewEnabled.value = data['auto_renew'] == true;
    }
    // 服务端签到状态为准，写回本地日期，避免换设备/清缓存后本地误显示未签到
    if (data is Map && data.containsKey('last_checkin')) {
      final rawCheckIn = data['last_checkin']?.toString();
      DateTime? serverCheckInDate;
      if (rawCheckIn != null && rawCheckIn.isNotEmpty) {
        serverCheckInDate = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(rawCheckIn)
            ? DateTime.tryParse(rawCheckIn) // 老格式本身就是本地日期
            : parseServerDate(rawCheckIn); // 新格式是 UTC 时间戳，转本地
      }
      await preferences.setLastCheckInDate(serverCheckInDate);
      globalState.container?.invalidate(lastCheckInDateProvider);
    }
    // 服务端以数据库为准下发最新到期时间，写回本地供卡片展示
    final rawExpireDate = data is Map ? data['v_expire_date']?.toString() : null;
    if (rawExpireDate != null && rawExpireDate.isNotEmpty) {
      await preferences.setVExpireDate(rawExpireDate);
    }
    final quota = data is Map ? data['monthly_quota'] : null;
    if (quota is num) {
      await applyMonthlyQuota(quota);
    }
    // 服务端在 VIP 到期时重置了设备累计基线，本地缓存同步清零，
    // 否则下次上报的差值还是从旧基线算起。
    if (data is Map && data['traffic_reset'] == true) {
      await appController.resetTrafficCounters();
    }
    final valid = data is Map && data['is_vip_valid'] == true;
    syncCycleUsage(data, valid: valid);
    debugPrint(
      '[traffic] valid=$valid packs=${extraTrafficPacks.value.length} '
      'used_quota=${syncedUsedQuotaBytes.value}',
    );
  } catch (e) {
    debugPrint('同步 VIP 额外流量失败：$e');
  }
}

/// 账号维度总流量（字节，服务端汇总所有设备）；为空时回退到本机缓存。
final syncedTraffic = ValueNotifier<Traffic?>(null);

/// 切换账号后重新加载该账号自己的本地数据（签到状态、已用流量、签到奖励）。
/// 数据不会被清空，只是换成当前账号的那一份。
Future<void> reloadAccountScopedCache(ProviderContainer container) async {
  // 旧设备级数据先归到当前账号，再读取
  await preferences.migrateLegacyAccountCache();
  await restoreCheckInBonus();
  await restoreFreeDailyTraffic();
  container.invalidate(lastCheckInDateProvider);
  // 直接在原 notifier 上重新读取，避免 invalidate 后 init() 被
  // _initialized 短路而显示成 0。
  await container.read(cachedTrafficProvider.notifier).reload();
  syncedTraffic.value = null;
  // 账号已切换，周期用量等下一次上报后由服务端重新下发
  syncedUsedQuotaBytes.value = 0;
  trafficResetTime.value = null;
  unsyncedTraffic.value = const Traffic();
  // 登录/切换账号后立即同步一次账号总用量
  await appController.reportTrafficUsage(force: true);
}

/// 退出登录时移除免费 / VIP 订阅，避免代理页继续显示旧账号节点。
void clearAccountProfiles(ProviderContainer container) {
  final profiles = container.read(profilesProvider);
  final targets = profiles
      .where(
        (profile) =>
            profile.url.contains('/free/clash') ||
            profile.url.contains('/vip/clash') ||
            profile.label == appLocalizations.freeNodes ||
            profile.label == appLocalizations.vipNodes,
      )
      .toList();
  if (targets.isEmpty) return;
  final notifier = container.read(profilesProvider.notifier);
  for (final profile in targets) {
    notifier.del(profile.id);
  }
  final currentId = container.read(currentProfileIdProvider);
  if (currentId != null && targets.any((profile) => profile.id == currentId)) {
    container.read(currentProfileIdProvider.notifier).value = null;
  }
}

/// 登录 / 切换账号时下载订阅。
/// 强制走 DIRECT：此时还没有可用的新节点，走旧核心代理会失败。
Future<Profile?> addProfileDirect(
  ProviderContainer container,
  String url,
  String label, {
  bool autoSelect = true,
}) async {
  try {
    final dio = Dio()
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient();
          client.findProxy = (uri) => 'DIRECT';
          client.badCertificateCallback = (_, host, cert) => true;
          return client;
        },
      );

    final response = await dio.get<Uint8List>(
      url,
      options: Options(responseType: ResponseType.bytes),
    );

    var profile = Profile.normal(label: label, url: url).copyWith(
      subscriptionInfo: SubscriptionInfo.formHString(
        response.headers.value('subscription-userinfo'),
      ),
    );
    profile = await profile.saveFile(response.data ?? Uint8List(0));

    container.read(profilesProvider.notifier).put(profile);
    if (autoSelect) {
      container.read(currentProfileIdProvider.notifier).value = profile.id;
    }
    return profile;
  } catch (e) {
    debugPrint('添加订阅失败：$e');
    return null;
  }
}

/// 高级感配色：VIP 采用香槟金，普通用户采用中性灰，整体在浅色主题下保持克制。
const Color _gold = Color(0xFFD4AF37);
const Color _goldDark = Color(0xFFB8860B);

class _TrafficPackOption {
  final int gb;
  final int days;
  final double price;

  const _TrafficPackOption(this.gb, this.days, this.price);
}

const _trafficPackOptions = [
  _TrafficPackOption(10, 7, 9),
  _TrafficPackOption(10, 30, 12),
  _TrafficPackOption(10, 90, 18),
  _TrafficPackOption(30, 7, 18),
  _TrafficPackOption(30, 30, 25),
  _TrafficPackOption(30, 90, 35),
  _TrafficPackOption(100, 7, 45),
  _TrafficPackOption(100, 30, 59),
  _TrafficPackOption(100, 90, 79),
];

/// 限制最大高度、超出后可滚动的弹窗内容容器。
class _ScrollableSheet extends StatelessWidget {
  final Widget child;
  final double maxHeight;

  const _ScrollableSheet({required this.child, required this.maxHeight});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(child: child),
    );
  }
}

/// 已购 VIP 额外流量，可折叠，折叠状态持久化到本地。
class _ExtraTrafficSection extends StatefulWidget {
  const _ExtraTrafficSection();

  @override
  State<_ExtraTrafficSection> createState() => _ExtraTrafficSectionState();
}

class _ExtraTrafficSectionState extends State<_ExtraTrafficSection> {
  bool _collapsed = false;

  @override
  void initState() {
    super.initState();
    preferences.getPacksCollapsed().then((value) {
      if (mounted && value) {
        setState(() => _collapsed = true);
      }
    });
  }

  void _toggle() {
    setState(() => _collapsed = !_collapsed);
    unawaited(preferences.setPacksCollapsed(_collapsed));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<_ExtraTrafficPack>>(
      valueListenable: extraTrafficPacks,
      builder: (context, packs, _) {
        final remainingPacks = packs.where((pack) => pack.remainingGb > 0).toList();
        final hasPacks = remainingPacks.isNotEmpty;
        String fmtGb(double value) => value == value.roundToDouble()
            ? value.toStringAsFixed(0)
            : value.toStringAsFixed(2);
        String two(int value) => value.toString().padLeft(2, '0');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: hasPacks ? _toggle : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        appLocalizations.trafficPack,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (hasPacks)
                      Icon(
                        _collapsed
                            ? Icons.keyboard_arrow_down
                            : Icons.keyboard_arrow_up,
                        size: 18,
                        color: context.colorScheme.onSurfaceVariant,
                      ),
                  ],
                ),
              ),
            ),
            if (hasPacks && !_collapsed)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ...remainingPacks.map((pack) {
                      final date = pack.expire?.toLocal();
                      final expireText = date == null
                          ? ''
                          : '${date.year}-${two(date.month)}-${two(date.day)}';
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${fmtGb(pack.remainingGb)}GB / ${pack.days}天',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            if (expireText.isNotEmpty)
                              Text(
                                appLocalizations.packExpiresOnText(expireText),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.colorScheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

final phantomHomeProvider = FutureProvider<PhantomUserInfo?>((ref) async {
  final username = await preferences.getUsername();
  if (username == null) return null;

  final expireDateStr = await preferences.getVExpireDate();
  final balance = await preferences.getBalance();

  final expireDate = parseServerDate(expireDateStr);

  final startDate = await syncVipStartDate(expireDate);

  // 周期口径：服务端月配额已用 + 额外流量包已用 + 本地未上报增量
  final usedBytes = cycleTrafficUsed;
  final maxBytes = cycleTrafficLimit;
  final hasQuota = usedBytes < maxBytes;
  final isVip = expireDate != null &&
      expireDate.isAfter(DateTime.now()) &&
      hasQuota;

  // VIP 状态在后台同步，不阻塞卡片先显示本地缓存
  unawaited(refreshExtraTraffic());

  return PhantomUserInfo(
    username: username,
    balance: balance,
    expireDate: expireDate,
    startDate: startDate,
    isVip: isVip,
  );
});

final userMessagesProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final username = await preferences.getUsername();
  if (username == null) return null;

  try {
    final dio = Dio()
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient();
          client.findProxy = (uri) => 'DIRECT';
          client.badCertificateCallback = (_, host, cert) => true;
          return client;
        },
      );

    final res = await dio.get(
      'https://api.funbua.uk/api/messages',
      queryParameters: {'username': username},
    );

    if (res.data['code'] == 200) {
      return res.data['data'];
    }
    return null;
  } catch (e) {
    debugPrint('获取消息失败：$e');
    return null;
  }
});

bool _isMessageRead(dynamic isRead) => isRead == true || isRead == 1 || isRead == '1';

/// 后端通知可能是 8 语言 JSON，也可能是纯文本。
/// 解析出当前语言文案，取不到时回退中文，仍失败则原样显示。
String _displayMessageContent(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return raw;
    final locale = Intl.defaultLocale ?? '';
    final key = switch (locale.split('_').first) {
      'en' => 'en',
      'ja' => 'jp',
      'ko' => 'kr',
      'ru' => 'ru',
      'es' => 'es',
      'vi' => 'vi',
      'ar' => 'ar',
      _ => 'cn',
    };
    final current = decoded[key];
    if (current is String && current.isNotEmpty) return current;
    final fallback = decoded['cn'];
    if (fallback is String && fallback.isNotEmpty) return fallback;
  } catch (_) {}
  return raw;
}

/// 标记消息已读：传 messageId 只标记单条，否则标记该用户全部未读。
Future<bool> markUserMessagesRead(WidgetRef ref, {Object? messageId}) async {
  final username = await preferences.getUsername();
  if (username == null) return false;

  try {
    final dio = Dio()
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient();
          client.findProxy = (uri) => 'DIRECT';
          client.badCertificateCallback = (_, host, cert) => true;
          return client;
        },
      );
    final res = await dio.post(
      'https://api.funbua.uk/api/messages/read',
      data: {
        'username': username,
        if (messageId != null) 'messageId': messageId,
      },
    );
    if (res.data['code'] != 200) return false;
    ref.invalidate(userMessagesProvider);
    return true;
  } catch (e) {
    debugPrint('标记消息已读失败：$e');
    return false;
  }
}

final lastCheckInDateProvider = FutureProvider<DateTime?>((ref) async {
  return await preferences.getLastCheckInDate();
});

/// 获取指定时长的 VIP 价格（优先读取本地价格计划，失败时使用默认值）
Future<double> getVipPrice(int duration) async {
  final pricePlan = await preferences.getPricePlan();
  if (duration == 365) {
    return (pricePlan?['annual_discount'] as num?)?.toDouble() ?? 350.0;
  }
  return (pricePlan?['monthly_discount'] as num?)?.toDouble() ?? 30.0;
}

/// 同步 VIP 权益起始时间（登录 / App 启动时调用）。
/// 本地无记录时（旧版本升级、跨设备登录）以当前时间作为起点并持久化，
/// 之后到期时间因叠加续费而后移，已购总时长自然累加。
Future<DateTime?> syncVipStartDate(DateTime? expireDate) async {
  if (expireDate == null) {
    await preferences.setVipStartDate(null);
    return null;
  }
  final savedStr = await preferences.getVipStartDate();
  final saved = savedStr == null ? null : DateTime.tryParse(savedStr);
  if (saved != null && saved.isBefore(expireDate)) return saved;
  // 无记录或记录异常（不早于到期时间），以当前时间作为起点
  final now = DateTime.now();
  await preferences.setVipStartDate(now.toIso8601String());
  return now;
}

/// 续费成功后维护权益起始时间：
/// 叠加续费（原 VIP 仍有效）时保持起点不变，已购总时长随到期时间延长而累加；
/// 首次开通或过期后重新开通时，重置起点为当前时间。
Future<void> markVipRenewed(DateTime? newExpireDate, bool wasVip) async {
  if (newExpireDate == null) return;
  if (wasVip) return;
  await preferences.setVipStartDate(DateTime.now().toIso8601String());
}

/// 从本地缓存读取到期时间并同步权益起始时间
Future<void> syncVipStartDateFromLocal() async {
  final expireDateStr = await preferences.getVExpireDate();
  await syncVipStartDate(parseServerDate(expireDateStr));
}

Future<String?> renewVip(int duration) async {
  final username = await preferences.getUsername();
  if (username == null) return appLocalizations.userNotLoggedIn;
  // 记录续费前的 VIP 状态，用于区分「叠加续费」与「新开 / 过期重开」
  final oldExpireStr = await preferences.getVExpireDate();
  final oldExpire = parseServerDate(oldExpireStr);
  final wasVip = oldExpire != null && oldExpire.isAfter(DateTime.now());
  try {
    final dio = Dio()
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient();
          client.findProxy = (uri) => 'DIRECT';
          client.badCertificateCallback = (_, host, cert) => true;
          return client;
        },
      );
    final price = await getVipPrice(duration);
    final pToken = await preferences.getPToken();
    final res = await dio.put(
      'https://api.funbua.uk/api/open-vip',
      data: {
        'username': username,
        'duration': duration,
        'price': price,
        if (pToken != null) 'p_token': pToken,
      },
    );
    if (res.data['code'] == 200) {
      final data = res.data['data'];
      await preferences.setBalance((data['balance'] as num?)?.toDouble());
      await preferences.setVExpireDate(data['v_expire_date']);
      await preferences.setVToken(data['v_token']);
      await markVipRenewed(
        parseServerDate(data['v_expire_date']?.toString()),
        wasVip,
      );
      return null;
    }
    return res.data['msg'] ?? appLocalizations.renewFailed;
  } on DioException catch (e) {
    return _renewErrorMessage(e) ?? appLocalizations.networkError;
  } catch (e) {
    return appLocalizations.networkError;
  }
}

/// 切换 VIP 自动续费开关，成功后以服务端返回值为准更新本地状态。
Future<String?> toggleAutoRenew({required bool enabled}) async {
  final username = await preferences.getUsername();
  if (username == null) return appLocalizations.userNotLoggedIn;
  try {
    final dio = Dio()
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient();
          client.findProxy = (uri) => 'DIRECT';
          client.badCertificateCallback = (_, host, cert) => true;
          return client;
        },
      );
    final res = await dio.put(
      'https://api.funbua.uk/api/toggle-auto-renew',
      data: {'username': username, 'enabled': enabled},
    );
    if (res.data['code'] == 200) {
      final data = res.data['data'];
      autoRenewEnabled.value =
          data is Map && data.containsKey('auto_renew')
              ? data['auto_renew'] == true
              : enabled;
      return null;
    }
    return res.data['msg'] ?? appLocalizations.renewFailed;
  } on DioException catch (e) {
    return _renewErrorMessage(e) ?? appLocalizations.networkError;
  } catch (e) {
    return appLocalizations.networkError;
  }
}

/// 增加 VIP 额外流量：扣余额、写入独立流量包，成功后同步余额与额度。
Future<String?> buyAddTraffic({
  required double gb,
  required int days,
  required double price,
}) async {
  final username = await preferences.getUsername();
  if (username == null) return appLocalizations.userNotLoggedIn;
  final expireDate = parseServerDate(await preferences.getVExpireDate());
  final duration = expireDate != null &&
          expireDate.difference(DateTime.now()).inDays > 180
      ? 365
      : 30;
  try {
    final dio = Dio()
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient();
          client.findProxy = (uri) => 'DIRECT';
          client.badCertificateCallback = (_, host, cert) => true;
          return client;
        },
      );
    final pToken = await preferences.getPToken();
    debugPrint(
      '[traffic] buy add: username=$username gb=$gb days=$days '
      'price=$price duration=$duration hasToken=${pToken != null}',
    );
    final res = await dio.put(
      'https://api.funbua.uk/api/add-traffic',
      data: {
        'username': username,
        'gb': gb,
        'days': days,
        'price': price,
        'duration': duration,
        if (pToken != null) 'p_token': pToken,
      },
    );
    debugPrint('[traffic] buy add resp: ${res.data}');
    if (res.data['code'] == 200) {
      await preferences.setBalance(
        (res.data['data']?['balance'] as num?)?.toDouble(),
      );
      await refreshExtraTraffic();
      return null;
    }
    return res.data['msg'] ?? appLocalizations.buyFailed;
  } on DioException catch (e) {
    debugPrint(
      '[traffic] buy add DioException: ${e.type} ${e.message} '
      'status=${e.response?.statusCode} data=${e.response?.data}',
    );
    return _renewErrorMessage(e) ?? appLocalizations.networkError;
  } catch (e) {
    debugPrint('[traffic] buy add error: $e');
    return appLocalizations.networkError;
  }
}

String? _renewErrorMessage(DioException e) {  final data = e.response?.data;
  if (data is Map) {
    final msg = data['msg'] ?? data['message'];
    if (msg != null) return msg.toString();
  }
  return null;
}

/// 从服务器静默刷新余额（失败时保留本地缓存值）
Future<void> refreshUserBalance() async {
  final username = await preferences.getUsername();
  if (username == null) return;
  try {
    final dio = Dio()
      ..httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient();
          client.findProxy = (uri) => 'DIRECT';
          client.badCertificateCallback = (_, host, cert) => true;
          return client;
        },
      );
    final res = await dio.get(
      'https://api.funbua.uk/api/balance',
      queryParameters: {'username': username},
    );
    if (res.data['code'] == 200) {
      final balance = (res.data['balance'] as num?)?.toDouble();
      await preferences.setBalance(balance);
      globalState.container?.invalidate(phantomHomeProvider);
    }
  } catch (e) {
    debugPrint('刷新余额失败：$e');
  }
}

/// 刷新用户卡片里的全部信息：余额与 VIP 状态重新请求服务器，其余数据失效后重新读取缓存
Future<void> refreshUserCard() async {
  await refreshUserBalance();
  await refreshExtraTraffic();
  globalState.container?.invalidate(phantomHomeProvider);
  globalState.container?.invalidate(userMessagesProvider);
  globalState.container?.invalidate(lastCheckInDateProvider);
}

/// 打开充值页面：先生成一次性免密授权码，让充值页自动登录，
/// Android / iOS / macOS 使用应用内 WebView，其余平台回退外部浏览器。
Future<void> openPayPage(BuildContext context) async {
  const basePayUrl = 'https://funbua.uk/vpay';
  var payUrl = basePayUrl;
  final username = await preferences.getUsername();
  if (username != null) {
    try {
      final dio = Dio()
        ..httpClientAdapter = IOHttpClientAdapter(
          createHttpClient: () {
            final client = HttpClient();
            client.findProxy = (uri) => 'DIRECT';
            client.badCertificateCallback = (_, host, cert) => true;
            return client;
          },
        );
      final res = await dio.post(
        'https://api.funbua.uk/api/quick-login-ticket',
        data: {'username': username},
        options: Options(headers: {'Origin': 'https://phantom.immmor.com'}),
      );
      if (res.data['success'] == true && res.data['ticket'] != null) {
        payUrl =
            '$basePayUrl?ticket=${Uri.encodeComponent(res.data['ticket'] as String)}';
      }
    } catch (e) {
      debugPrint('获取充值授权码失败：$e');
    }
  }
  if (!context.mounted) return;
  if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InAppWebViewPage(url: payUrl, title: appLocalizations.recharge),
      ),
    );
    return;
  }
  launchUrl(Uri.parse(payUrl));
}

class _AutoRenewButton extends StatefulWidget {
  const _AutoRenewButton();

  @override
  State<_AutoRenewButton> createState() => _AutoRenewButtonState();
}

class _AutoRenewButtonState extends State<_AutoRenewButton> {
  bool _loading = false;

  Future<void> _toggle(bool enabled) async {
    if (_loading) return;
    setState(() => _loading = true);
    final error = await toggleAutoRenew(enabled: enabled);
    if (!mounted) return;
    setState(() => _loading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error ??
              '${appLocalizations.autoRenew}: ${enabled ? appLocalizations.autoRenewEnabled : appLocalizations.autoRenewDisabled}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: autoRenewEnabled,
      builder: (context, enabled, _) {
        final primary = context.colorScheme.primary;
        return OutlinedButton.icon(
          onPressed: _loading ? null : () => _toggle(!enabled),
          icon: _loading
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  enabled ? Icons.autorenew : Icons.autorenew_outlined,
                  size: 16,
                ),
          label: Text(
            '${appLocalizations.autoRenew}: ${enabled ? appLocalizations.autoRenewEnabled : appLocalizations.autoRenewDisabled}',
            style: const TextStyle(fontSize: 12),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: enabled ? Colors.green : primary,
            side: BorderSide(
              color: enabled ? Colors.green : primary.withValues(alpha: 0.35),
            ),
            backgroundColor: enabled
                ? Colors.green.withValues(alpha: 0.08)
                : null,
            minimumSize: const Size(0, 44),
          ),
        );
      },
    );
  }
}

class RenewButton extends ConsumerWidget {
  final int duration;
  final bool isVip;

  const RenewButton({super.key, required this.duration, required this.isVip});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<double>(
      future: getVipPrice(duration),
      builder: (context, snapshot) {
        final price = snapshot.data ?? (duration == 365 ? 350.0 : 30.0);
        return ElevatedButton(
          onPressed: () async {
            final confirm = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: Text(appLocalizations.confirmRenew),
                content: Text(
                  '${appLocalizations.renewConfirmText(isVip: isVip, annual: duration == 365)}'
                  '\n${appLocalizations.vipLabel} ¥$price',
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context, false), child: Text(appLocalizations.cancel)),
                  TextButton(onPressed: () => Navigator.pop(context, true), child: Text(appLocalizations.confirm)),
                ],
              ),
            );
            if (confirm == true && context.mounted) {
              final msg = await renewVip(duration);
              if (context.mounted) {
                final messenger = ScaffoldMessenger.of(context);
                if (msg == null) {
                  ref.invalidate(phantomHomeProvider);
                }
                Navigator.of(context).pop();
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      msg == null
                          ? (isVip
                              ? appLocalizations.renewSuccess
                              : appLocalizations.activateSuccess)
                          : (msg ?? appLocalizations.renewFailed),
                    ),
                  ),
                );
              }
            }
          },
          style: ElevatedButton.styleFrom(backgroundColor: isVip ? Colors.green : Colors.blue, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14), minimumSize: const Size(0, 44)),
          child: Text('${duration == 365 ? appLocalizations.annualPlan : appLocalizations.monthlyPlan} ¥$price', style: const TextStyle(fontSize: 12)),
        );
      },
    );
  }
}

class CachedTraffic {
  double up;
  double down;

  CachedTraffic({this.up = 0, this.down = 0});
}

final cachedTrafficProvider =
    NotifierProvider<CachedTrafficNotifier, CachedTraffic>(
  CachedTrafficNotifier.new,
);

class CachedTrafficNotifier extends Notifier<CachedTraffic> {
  bool _initialized = false;

  @override
  CachedTraffic build() {
    return CachedTraffic();
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    final cachedUp = await preferences.getCachedTotalUpTraffic() ?? 0;
    final cachedDown = await preferences.getCachedTotalDownTraffic() ?? 0;
    debugPrint(
      'cached traffic loaded: user=${await preferences.getUsername()} '
      'up=$cachedUp down=$cachedDown',
    );
    state = CachedTraffic(up: cachedUp, down: cachedDown);
  }

  /// 账号切换后强制重新读取当前账号的流量缓存。
  Future<void> reload() async {
    _initialized = false;
    await init();
  }

  Future<void> addTraffic(Traffic traffic) async {
    await init();
    final newUp = state.up + traffic.up;
    final newDown = state.down + traffic.down;
    await preferences.setCachedTotalUpTraffic(newUp);
    await preferences.setCachedTotalDownTraffic(newDown);
    state = CachedTraffic(up: newUp, down: newDown);
  }
}

class PhantomUserInfo {
  final String username;
  final double? balance;
  final DateTime? expireDate;
  final DateTime? startDate;
  // 创建时定格的 VIP 状态：倒计时归零不翻转，续费后 provider 重建才更新
  final bool isVip;

  PhantomUserInfo({
    required this.username,
    this.balance,
    this.expireDate,
    this.startDate,
    bool? isVip,
  }) : isVip = isVip ?? (expireDate != null && expireDate.isAfter(DateTime.now()));

  String get expireDateShow => expireDate?.show ?? appLocalizations.infiniteTime;

  Duration get remainingDuration {
    if (expireDate == null) return Duration.zero;
    final diff = expireDate!.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  /// 已购 VIP 总时长 = 到期时间 − 权益起始时间。
  /// 多次叠加续费时，到期时间后移，总时长自然累加。
  Duration get totalDuration {
    final start = startDate;
    final expire = expireDate;
    if (start == null || expire == null) return remainingDuration;
    final diff = expire.difference(start);
    return diff.isNegative ? remainingDuration : diff;
  }

  double get expireProgress {
    if (!isVip) return 0.0;
    final totalSeconds = totalDuration.inSeconds;
    if (totalSeconds <= 0) return 0.0;
    final remainingSeconds = remainingDuration.inSeconds;
    return (remainingSeconds / totalSeconds).clamp(0.0, 1.0);
  }
}

/// 打开 VIP 购买 / 续费弹窗，供其他页面（如代理页）跳转后直接唤起。
void showVipPurchaseSheet(BuildContext context, WidgetRef ref) {
  final userInfo = ref.read(phantomHomeProvider).value ??
      PhantomUserInfo(username: '');
  UserCardWidget._showVipBottomSheet(context, userInfo);
}

class _RefreshMessagesButton extends ConsumerStatefulWidget {
  const _RefreshMessagesButton();

  @override
  ConsumerState<_RefreshMessagesButton> createState() =>
      _RefreshMessagesButtonState();
}

class _RefreshMessagesButtonState extends ConsumerState<_RefreshMessagesButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );
  bool _refreshing = false;
  bool _requestDone = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _spin() async {
    do {
      try {
        await _controller.forward(from: 0);
      } catch (_) {
        return;
      }
    } while (!_requestDone && mounted);
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() {
      _refreshing = true;
      _requestDone = false;
    });
    final spin = _spin();
    try {
      await ref.refresh(userMessagesProvider);
    } finally {
      if (mounted) {
        _requestDone = true;
        await spin;
        if (!mounted) return;
        _controller.reset();
        setState(() => _refreshing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: appLocalizations.refreshMessages,
      onPressed: _refreshing ? null : _refresh,
      icon: RotationTransition(
        turns: _controller,
        child: const Icon(Icons.refresh),
      ),
    );
  }
}

/// 单行文本：宽度不足时不压缩换行，超出后可左右拖动查看完整内容。
class _ScrollableLine extends StatelessWidget {
  const _ScrollableLine({
    required this.child,
    this.alignment = TextAlign.left,
  });

  final Widget child;
  final TextAlign alignment;

  static const _minWidth = 60.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        final width = available.isFinite && available > _minWidth
            ? available
            : _minWidth;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: width),
            child: Align(
              alignment: alignment == TextAlign.right
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// 免费节点每日 100MB 额度卡片：默认折叠，只显示标题行，点击展开明细。
class _FreeTrafficCard extends StatefulWidget {
  const _FreeTrafficCard();

  @override
  State<_FreeTrafficCard> createState() => _FreeTrafficCardState();
}

class _FreeTrafficCardState extends State<_FreeTrafficCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: freeDailyTrafficBytes,
      builder: (context, used, child) {
        final limit = freeDailyTrafficLimitBytes;
        final progress = (used / limit).clamp(0.0, 1.0);
        final exhausted = used >= limit;
        final accent =
            exhausted ? context.colorScheme.error : context.colorScheme.primary;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: context.colorScheme.surfaceContainer.withOpacity(0.6),
            border: Border.all(color: accent.withOpacity(0.18)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _expanded = !_expanded),
                child: Row(
                  children: [
                    Icon(
                      Icons.local_fire_department,
                      size: 18,
                      color: accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _ScrollableLine(
                        child: Text(
                          appLocalizations.freeDailyTraffic,
                          maxLines: 1,
                          softWrap: false,
                          style:
                              Theme.of(context).textTheme.labelLarge?.copyWith(
                                    color: accent,
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${(progress * 100).toStringAsFixed(1)}%',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.expand_more,
                        size: 18,
                        color: context.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedCrossFade(
                firstChild: const SizedBox.shrink(),
                secondChild: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 10),
                    Text(
                      '${used.traffic.show} / ${limit.traffic.show}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: accent,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 8,
                        backgroundColor: accent.withOpacity(0.12),
                        valueColor: AlwaysStoppedAnimation<Color>(accent),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      appLocalizations.freeTrafficResetHint,
                      textAlign: TextAlign.right,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: context.colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
                crossFadeState: _expanded
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
                duration: const Duration(milliseconds: 200),
                sizeCurve: Curves.easeInOut,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// VIP 月流量卡片：默认折叠，点击标题行可展开。
class _VipTrafficCard extends StatefulWidget {
  final PhantomUserInfo userInfo;

  const _VipTrafficCard({required this.userInfo});

  @override
  State<_VipTrafficCard> createState() => _VipTrafficCardState();
}

class _VipTrafficCardState extends State<_VipTrafficCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final userInfo = widget.userInfo;
    return AnimatedBuilder(
      animation: Listenable.merge([
        monthlyQuotaBytes,
        syncedTraffic,
        syncedUsedQuotaBytes,
        trafficResetTime,
        unsyncedTraffic,
        extraTrafficPacks,
      ]),
      builder: (context, child) => Consumer(
        builder: (context, ref, child) {
          final cachedTraffic = ref.watch(cachedTrafficProvider);
          final synced = syncedTraffic.value;
          final up = synced?.up ?? cachedTraffic.up;
          final down = synced?.down ?? cachedTraffic.down;
          final usedBytes = up + down;
          final maxBytes = cycleTrafficLimit;
          final progress =
              maxBytes > 0 ? (usedBytes / maxBytes).clamp(0.0, 1.0) : 0.0;
          final percent = (progress * 100).toStringAsFixed(1);
          final accent =
              userInfo.isVip ? _goldDark : context.colorScheme.primary;
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                colors: userInfo.isVip
                    ? [
                        _gold.withOpacity(0.12),
                        _gold.withOpacity(0.04),
                      ]
                    : [
                        context.colorScheme.primary.withOpacity(0.10),
                        Colors.indigo.withOpacity(0.05),
                      ],
              ),
              border: Border.all(
                color: userInfo.isVip
                    ? _gold.withOpacity(0.30)
                    : context.colorScheme.primary.withOpacity(0.12),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: Row(
                    children: [
                      Icon(
                        Icons.data_saver_off,
                        size: 18,
                        color: accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _ScrollableLine(
                          child: Text(
                            appLocalizations.vipTraffic,
                            maxLines: 1,
                            softWrap: false,
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  color: accent,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$percent%',
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: accent,
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      AnimatedRotation(
                        turns: _expanded ? 0.5 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(
                          Icons.expand_more,
                          size: 18,
                          color: context.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedCrossFade(
                  firstChild: const SizedBox.shrink(),
                  secondChild: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 10),
                      Text(
                        '${usedBytes.traffic.show} / ${maxBytes.traffic.show}',
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: accent,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.2,
                                ),
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          backgroundColor: accent.withOpacity(0.12),
                          valueColor: AlwaysStoppedAnimation<Color>(accent),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: UserCardWidget._buildTrafficChip(
                              context,
                              Icons.arrow_upward,
                              appLocalizations.uploadTraffic,
                              up.traffic.show,
                              accent,
                              vip: userInfo.isVip,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: UserCardWidget._buildTrafficChip(
                              context,
                              Icons.arrow_downward,
                              appLocalizations.downloadTraffic,
                              down.traffic.show,
                              accent,
                              vip: userInfo.isVip,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ValueListenableBuilder<DateTime?>(
                        valueListenable: trafficResetTime,
                        builder: (context, resetAt, _) {
                          final resetText = resetAt == null
                              ? '--'
                              : '${resetAt.year}-${resetAt.month.toString().padLeft(2, '0')}-${resetAt.day.toString().padLeft(2, '0')} '
                                  '${resetAt.hour.toString().padLeft(2, '0')}:${resetAt.minute.toString().padLeft(2, '0')}';
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: userInfo.isVip
                                  ? _gold.withOpacity(0.08)
                                  : context.colorScheme.surface
                                      .withOpacity(0.55),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: userInfo.isVip
                                    ? _gold.withOpacity(0.20)
                                    : context.colorScheme.outline
                                        .withOpacity(0.12),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.autorenew,
                                  size: 14,
                                  color: accent,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  appLocalizations.trafficResetTime,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(
                                        color: userInfo.isVip
                                            ? _goldDark
                                            : context.colorScheme
                                                .onSurfaceVariant,
                                      ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _ScrollableLine(
                                    alignment: TextAlign.right,
                                    child: Text(
                                      resetText,
                                      maxLines: 1,
                                      softWrap: false,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: accent,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  crossFadeState: _expanded
                      ? CrossFadeState.showSecond
                      : CrossFadeState.showFirst,
                  duration: const Duration(milliseconds: 200),
                  sizeCurve: Curves.easeInOut,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class UserCardWidget extends ConsumerWidget {
  const UserCardWidget({super.key});

  static final ValueNotifier<bool> _checkInLoading = ValueNotifier(false);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userInfoAsync = ref.watch(phantomHomeProvider);

    return userInfoAsync.when(
      data: (userInfo) {
        if (userInfo == null) return _buildNotLoggedIn(context);
        return _buildUserInfo(context, ref, userInfo);
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => _buildNotLoggedIn(context),
      skipLoadingOnRefresh: true,
    );
  }

  static Widget _buildNotLoggedIn(BuildContext context) {
    return Container(
      height: 200,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: context.colorScheme.surfaceContainerHighest.withOpacity(0.5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: context.colorScheme.outline.withOpacity(0.2),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.account_circle_outlined,
            size: 64,
            color: context.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 16),
          Text(
            appLocalizations.notLoggedIn,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: context.colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }

  static Widget _buildUserInfo(BuildContext context, WidgetRef ref, PhantomUserInfo userInfo) {
    return ValueListenableBuilder<double>(
      valueListenable: checkInBonusTraffic,
      builder: (context, bonus, child) {
        final lastCheckInDateAsync = ref.watch(lastCheckInDateProvider);
        final DateTime? lastCheckInDate = lastCheckInDateAsync.value;
        final isTodayChecked = lastCheckInDate != null && _isToday(lastCheckInDate);

        return Column(
          children: [
            SizedBox(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeInOut,
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: userInfo.isVip
                        ? [
                            const Color(0xFFFFF8E6),
                            const Color(0xFFFFFFFF),
                            const Color(0xFFF6EFDA),
                          ]
                        : [
                            context.colorScheme.surfaceContainerHighest,
                            context.colorScheme.surfaceContainer,
                          ],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: userInfo.isVip
                        ? _gold.withOpacity(0.38)
                        : context.colorScheme.outline.withOpacity(0.18),
                    width: 1.5,
                  ),
                ),
                child: StaggeredCard(
                  mainAxisAlignment: MainAxisAlignment.center,
                  gap: 14,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      userInfo.username,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.3,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  TapScale(
                                    onTap: () =>
                                        _showVipBottomSheet(context, userInfo),
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 450),
                                      curve: Curves.easeInOut,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        gradient: userInfo.isVip
                                            ? const LinearGradient(
                                                colors: [_gold, _goldDark],
                                              )
                                            : null,
                                        color: userInfo.isVip
                                            ? null
                                            : context
                                                .colorScheme.surfaceContainer,
                                        borderRadius: BorderRadius.circular(20),
                                        border: userInfo.isVip
                                            ? null
                                            : Border.all(
                                                color: context
                                                    .colorScheme.outline
                                                    .withOpacity(0.3),
                                              ),
                                        boxShadow: userInfo.isVip
                                            ? [
                                                BoxShadow(
                                                  color: _gold.withOpacity(0.35),
                                                  blurRadius: 12,
                                                  offset: const Offset(0, 3),
                                                ),
                                              ]
                                            : null,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.diamond,
                                            color: userInfo.isVip
                                                ? Colors.white
                                                : context.colorScheme
                                                    .onSurfaceVariant,
                                            size: 14,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            userInfo.isVip
                                                ? appLocalizations.vipLabel
                                                : appLocalizations.normal,
                                            style: TextStyle(
                                              color: userInfo.isVip
                                                  ? Colors.white
                                                  : context.colorScheme
                                                      .onSurfaceVariant,
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  _buildSupportButton(
                                    context,
                                    userInfo.username,
                                  ),
                                  const SizedBox(width: 8),
                                  _buildMessageButton(context, ref),
                                  const SizedBox(width: 8),
                                  _buildCheckInButton(context, ref, isTodayChecked),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    _buildVipCountdownRow(context, ref, userInfo),
                    if (userInfo.isVip) _VipTrafficCard(userInfo: userInfo),
                    const _FreeTrafficCard(),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static bool _isToday(DateTime date) {
    final now = DateTime.now();
    return date.year == now.year && date.month == now.month && date.day == now.day;
  }

  static Widget _buildCheckInButton(BuildContext context, WidgetRef ref, bool isTodayChecked) {
    return ValueListenableBuilder<bool>(
      valueListenable: _checkInLoading,
      builder: (_, loading, __) {
        // 始终允许点击：本地日期可能被旧版本写入但服务端并未签到，
        // 让服务端判定是否重复，同时可顺带刷新已过期的免费节点。
        return TapScale(
          onTap: loading ? null : () => _handleCheckIn(context, ref),
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: isTodayChecked ? Colors.grey : Colors.orange,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                else
                  Icon(
                    isTodayChecked ? Icons.check_circle : Icons.calendar_today,
                    color: Colors.white,
                    size: 16,
                  ),
                const SizedBox(width: 4),
                Text(
                  loading
                      ? appLocalizations.checkingIn
                      : isTodayChecked
                          ? appLocalizations.checkedIn
                          : appLocalizations.checkIn,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Future<void> _handleCheckIn(BuildContext context, WidgetRef ref) async {
    if (_checkInLoading.value) return;
    _checkInLoading.value = true;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final username = await preferences.getUsername();
      if (username == null || username.isEmpty) return;

      final dio = Dio()
        ..httpClientAdapter = IOHttpClientAdapter(
          createHttpClient: () {
            final client = HttpClient();
            client.findProxy = (uri) => 'DIRECT';
            client.badCertificateCallback = (_, host, cert) => true;
            return client;
          },
        );

      final res = await dio.post(
        'https://api.funbua.uk/api/checkin',
        data: {
          'username': username,
          // 与 JS Date#getTimezoneOffset 一致：UTC - 本地（东八区为 -480）
          'timezoneOffset': -DateTime.now().timeZoneOffset.inMinutes,
        },
      );

      final data = res.data;
      final code = data is Map ? data['code'] : null;
      if (code != 200) {
        final msg =
            (data is Map ? data['msg'] : null)?.toString() ??
            appLocalizations.checkInLaterFailed;
        messenger.showSnackBar(SnackBar(content: Text(msg)));
        return;
      }

      final msg =
          (data is Map ? data['msg'] : null)?.toString() ??
          appLocalizations.checkInSuccess;

      await preferences.setLastCheckInDate(DateTime.now());
      ref.invalidate(lastCheckInDateProvider);

      // 服务端返回「今日已签到」时不重复发放本地奖励
      if (!msg.contains('已签到')) {
        checkInBonusTraffic.value += 50 * 1024 * 1024;
        await preferences.setCheckInBonusTraffic(checkInBonusTraffic.value);
      }

      // 免费节点有效期由后端签到结果决定，签到后需重新下载订阅才会生效
      await _refreshFreeProfile(ref);

      messenger.showSnackBar(
        SnackBar(
          content: Text(msg),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      debugPrint('签到失败：$e');
      messenger.showSnackBar(
        SnackBar(content: Text(appLocalizations.checkInNetworkFailed)),
      );
    } finally {
      _checkInLoading.value = false;
    }
  }

  /// 重新下载并应用免费节点订阅，让签到后的节点立即生效。
  static Future<void> _refreshFreeProfile(WidgetRef ref) async {
    final freeProfiles = ref
        .read(profilesProvider)
        .where((p) => p.url.contains('/free/clash') || p.label.contains('免费'))
        .toList();
    for (final profile in freeProfiles) {
      try {
        await appController.updateProfile(profile);
      } catch (e) {
        debugPrint('刷新免费节点失败：$e');
      }
    }
  }

  static Widget _buildSupportButton(
    BuildContext context,
    String username,
  ) {
    return TapScale(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SupportChatPage(username: username),
          ),
        );
      },
      child: Tooltip(
        message: appLocalizations.customerSupport,
        child: Container(
          height: 28,
          width: 28,
          decoration: BoxDecoration(
            color: Colors.teal,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(
            Icons.support_agent,
            color: Colors.white,
            size: 16,
          ),
        ),
      ),
    );
  }

  static Widget _buildMessageButton(BuildContext context, WidgetRef ref) {
    final unreadCount =
        ref.watch(userMessagesProvider).value?['unreadCount'] ?? 0;
    final hasUnread = unreadCount > 0;

    return TapScale(
      onTap: () => _showMessagesBottomSheet(context, ref),
      child: Tooltip(
        message: appLocalizations.messageNotice,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: hasUnread ? Colors.orange : Colors.blue,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.message_outlined,
                color: Colors.white,
                size: 16,
              ),
            ),
            if (hasUnread)
              Positioned(
                right: -4,
                top: -4,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 14, minHeight: 14),
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: Colors.red,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    '$unreadCount',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      height: 1.4,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static void _showMessagesBottomSheet(BuildContext context, WidgetRef ref) {
    final markingAllRead = ValueNotifier<bool>(false);
    showModalBottomSheet(
      context: context,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final messagesAsync = ref.watch(userMessagesProvider);
          if (messagesAsync.isLoading && messagesAsync.value == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (messagesAsync.hasError && messagesAsync.value == null) {
            return Center(
              child: Text(
                '${appLocalizations.loadFailed}${messagesAsync.error}',
              ),
            );
          }
          final messages = messagesAsync.value?['messages'] as List<dynamic>? ?? [];

          Future<bool> markRead({Object? messageId}) async {
            final success = await markUserMessagesRead(ref, messageId: messageId);
            if (!success && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(appLocalizations.markReadFailed)),
              );
            }
            return success;
          }

          return Container(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    const _RefreshMessagesButton(),
                    Expanded(
                      child: Center(
                        child: Text(
                          appLocalizations.messageNotice,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: markingAllRead,
                      builder: (context, marking, _) => IconButton(
                        tooltip: appLocalizations.markAllRead,
                        icon: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          transitionBuilder: (child, animation) => ScaleTransition(
                            scale: animation,
                            child: child,
                          ),
                          child: Icon(
                            marking ? Icons.check : Icons.done_all,
                            key: ValueKey(marking),
                          ),
                        ),
                        onPressed: marking
                            ? null
                            : () async {
                                markingAllRead.value = true;
                                final success = await markRead();
                                if (!success) {
                                  markingAllRead.value = false;
                                  return;
                                }
                                ref.invalidate(userMessagesProvider);
                                final data = await ref.read(userMessagesProvider.future);
                                final latest = data?['messages'] as List<dynamic>? ?? [];
                                if (latest.every((m) => _isMessageRead(m['is_read']))) {
                                  markingAllRead.value = false;
                                }
                              },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (messages.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(appLocalizations.noMessages),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: messages.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (_, index) {
                        final msg = messages[index];
                        final content = _displayMessageContent(msg['content'] as String? ?? '');
                        final createdAt = msg['created_at'] as String? ?? '';
                        final unread = !_isMessageRead(msg['is_read']);

                        // 转换为北京时间 (UTC+8)
                        String displayTime = createdAt;
                        if (createdAt.isNotEmpty) {
                          try {
                            final utcTime = DateTime.parse(createdAt);
                            final beijingTime = utcTime.add(const Duration(hours: 8));
                            displayTime = beijingTime.toString().substring(0, 19);
                          } catch (e) {
                            // 解析失败时显示原始时间
                          }
                        }

                        return ListTile(
                          title: Text(content),
                          subtitle: Text(displayTime),
                          trailing: unread
                              ? Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Colors.red,
                                    shape: BoxShape.circle,
                                  ),
                                )
                              : null,
                          onTap: unread
                              ? () => markRead(messageId: msg['id'])
                              : null,
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  static Widget _buildTrafficChip(
    BuildContext context,
    IconData icon,
    String label,
    String value,
    Color accent, {
    required bool vip,
  }) {
    final labelStyle =
        Theme.of(context).textTheme.bodySmall?.copyWith(
              color: vip ? _goldDark : context.colorScheme.onSurfaceVariant,
            ) ??
        const TextStyle();
    final valueStyle =
        Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: vip ? _goldDark : null,
              fontWeight: FontWeight.w700,
            ) ??
        const TextStyle(fontWeight: FontWeight.w700);
    const iconSize = 14.0;
    const gap = 8.0;
    const horizontalPadding = 20.0;

    double measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        maxLines: 1,
        textDirection: Directionality.of(context),
      )..layout();
      return painter.width;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final requiredWidth = horizontalPadding +
            iconSize +
            gap +
            measure(label, labelStyle) +
            gap +
            measure(value, valueStyle) +
            8;
        final showLabel = constraints.maxWidth >= requiredWidth;
        return Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: vip
                ? _gold.withOpacity(0.08)
                : context.colorScheme.surface.withOpacity(0.55),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: vip
                  ? _gold.withOpacity(0.20)
                  : context.colorScheme.outline.withOpacity(0.12),
            ),
          ),
          child: Row(
            children: [
              Icon(icon, size: iconSize, color: accent),
              const SizedBox(width: gap),
              if (showLabel) ...[
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: labelStyle,
                  ),
                ),
                const SizedBox(width: gap),
              ],
              if (showLabel)
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: valueStyle,
                )
              else
                Expanded(
                  child: Text(
                    value,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: valueStyle,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  static Widget _buildRenewalButton(
    BuildContext context,
    WidgetRef ref,
    PhantomUserInfo userInfo,
  ) {
    final vip = userInfo.isVip;
    final primary = context.colorScheme.primary;
    return TapScale(
      onTap: () => _showVipBottomSheet(context, userInfo),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          gradient: vip ? const LinearGradient(colors: [_goldDark, _gold]) : null,
          color: vip ? null : primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: vip
              ? null
              : Border.all(color: primary.withValues(alpha: 0.35), width: 1),
        ),
        child: Text(
          context.appLocalizations.renew,
          style: TextStyle(
            color: vip ? Colors.white : primary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  static Future<void> _buyTrafficPack(
    BuildContext context,
    _TrafficPackOption pack,
  ) async {
    final name = '${pack.gb}GB · ${pack.days}${appLocalizations.days}';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(appLocalizations.trafficPack),
        content: Text(
          '${appLocalizations.buyTrafficConfirmText(name, pack.price.toStringAsFixed(0))}\n${appLocalizations.trafficPackExpiryNote}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(appLocalizations.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(appLocalizations.confirm),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    debugPrint('[traffic] confirm pack: ${pack.gb}GB ${pack.days}d ¥${pack.price}');
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    final msg = await buyAddTraffic(
      gb: pack.gb.toDouble(),
      days: pack.days,
      price: pack.price,
    );
    debugPrint('[traffic] buy result: ${msg ?? 'success'}');
    container.invalidate(phantomHomeProvider);
    if (!messenger.mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(msg ?? appLocalizations.buyTrafficSuccess),
      ),
    );
  }

  static void _showVipBottomSheet(BuildContext context, PhantomUserInfo userInfo) {
    // 打开弹窗时静默刷新余额和自动续费状态，成功后弹窗内会自动显示新值
    refreshUserBalance();
    refreshExtraTraffic();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final userInfoAsync = ref.watch(phantomHomeProvider);
          return userInfoAsync.when(
            data: (updatedUserInfo) {
              final info = updatedUserInfo ?? userInfo;
              return SafeArea(
                child: _ScrollableSheet(
                  maxHeight: MediaQuery.sizeOf(context).height / 2,
                  child: Container(
                    key: ValueKey(info.isVip),
                    padding: const EdgeInsets.all(24),
                    child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          info.isVip ? Icons.diamond : Icons.diamond_outlined,
                          color: info.isVip ? Colors.green : Colors.grey,
                          size: 24,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          info.isVip
                              ? appLocalizations.vipMember
                              : appLocalizations.normalUser,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: info.isVip ? Colors.green : Colors.grey,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (info.balance != null)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '${appLocalizations.balanceText}: ¥${info.balance!.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontSize: 16,
                              color: info.isVip ? Colors.green.shade700 : Colors.grey.shade700,
                            ),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            onTap: () => openPayPage(context),
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade600,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.flash_on, size: 14, color: Colors.white),
                                  const SizedBox(width: 2),
                                  Text(
                                    appLocalizations.recharge,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: RenewButton(duration: 30, isVip: info.isVip),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: RenewButton(duration: 365, isVip: info.isVip),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const _AutoRenewButton(),
                    if (info.isVip) ...[
                      const SizedBox(height: 16),
                      const Divider(height: 1),
                      const SizedBox(height: 12),
                      const _ExtraTrafficSection(),
                      const SizedBox(height: 8),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _trafficPackOptions.length,
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          mainAxisExtent: 84,
                        ),
                        itemBuilder: (context, index) {
                          final pack = _trafficPackOptions[index];
                          final primary = context.colorScheme.primary;
                          return InkWell(
                            onTap: () => _buyTrafficPack(context, pack),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 4,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: primary.withValues(alpha: 0.25),
                                ),
                                color: context
                                    .colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.45),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '${pack.gb}GB',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${pack.days}${appLocalizations.days}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color:
                                          context.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '¥${pack.price.toStringAsFixed(0)}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
          },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => const SizedBox.shrink(),
          );
        },
      ),
    );
  }

  static Widget _buildVipCountdownRow(BuildContext context, WidgetRef ref, PhantomUserInfo userInfo) {
    return _VipCountdown(userInfo: userInfo);
  }
}

/// VIP 倒计时：stream 只在 initState 创建一次，避免每次重建都新建
/// Stream.periodic 导致同一流被重复 listen（"Stream has already been listened to"）。
class _VipCountdown extends ConsumerStatefulWidget {
  final PhantomUserInfo userInfo;

  const _VipCountdown({required this.userInfo});

  @override
  ConsumerState<_VipCountdown> createState() => _VipCountdownState();
}

class _VipCountdownState extends ConsumerState<_VipCountdown> {
  late final Stream<void> _tick =
      Stream.periodic(const Duration(seconds: 1)).asBroadcastStream();

  @override
  Widget build(BuildContext context) {
    final userInfo = widget.userInfo;
    return StreamBuilder<void>(
      stream: _tick,
      builder: (context, snapshot) {
        final remaining = userInfo.remainingDuration;
        final days = remaining.inDays;
        final hours = remaining.inHours % 24;
        final minutes = remaining.inMinutes % 60;
        final seconds = remaining.inSeconds % 60;
        final accent = userInfo.isVip ? _gold : context.colorScheme.primary;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              colors: [
                accent.withOpacity(0.14),
                accent.withOpacity(0.04),
              ],
            ),
            border: Border.all(color: accent.withOpacity(0.24)),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      accent.withOpacity(0.32),
                      accent.withOpacity(0.16),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.timer, color: accent, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appLocalizations.vipRemaining,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: userInfo.isVip
                                ? _goldDark
                                : context.colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 4),
                    _ScrollableLine(
                      child: Text(
                        '$days${appLocalizations.days} ${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}',
                        maxLines: 1,
                        softWrap: false,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              UserCardWidget._buildRenewalButton(context, ref, userInfo),
            ],
          ),
        );
      },
    );
  }
}




