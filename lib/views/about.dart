import 'dart:async';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/glass.dart';
import 'package:fl_clash/controller.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/widgets/loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _titleBarHeight = 44.0;

class AboutView extends ConsumerStatefulWidget {
  const AboutView({super.key});

  @override
  ConsumerState<AboutView> createState() => _AboutViewState();
}

class _AboutViewState extends ConsumerState<AboutView>
    with SingleTickerProviderStateMixin {
  bool _isCheckingUpdate = false;
  bool _autoDownloadUpdate = false;
  late final AnimationController _rotateController;

  @override
  void initState() {
    super.initState();
    _rotateController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );
    _loadAutoDownloadUpdate();
  }

  @override
  void dispose() {
    _rotateController.dispose();
    super.dispose();
  }

  Future<void> _loadAutoDownloadUpdate() async {
    final value = await preferences.getAutoDownloadUpdate();
    if (!mounted) return;
    setState(() => _autoDownloadUpdate = value);
  }

  Future<void> _setAutoDownloadUpdate(bool value) async {
    setState(() => _autoDownloadUpdate = value);
    await preferences.setAutoDownloadUpdate(value);
    if (value) _checkUpdate();
  }

  Future<void> _checkUpdate() async {
    if (_isCheckingUpdate) return;
    setState(() => _isCheckingUpdate = true);
    _rotateController.repeat();
    try {
      await appController.autoCheckUpdate(isUser: true);
    } finally {
      if (!mounted) return;
      _rotateController.stop();
      setState(() => _isCheckingUpdate = false);
    }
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
              appLocalizations.about,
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
              child: SizedBox(
                width: 40,
                height: 40,
                child: Center(child: UpdateDownloadProgress()),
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
    final outline = context.colorScheme.outline;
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
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildBrandCard(),
                        const SizedBox(height: 12),
                        _buildDescCard(),
                        const SizedBox(height: 12),
                        _buildUpdateCard(outline),
                        const SizedBox(height: 12),
                        _buildConnectedDevicesCard(outline),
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

  Widget _buildBrandCard() {
    return GlassSurface(
      padding: const EdgeInsets.symmetric(vertical: 28),
      borderRadius: BorderRadius.circular(20),
      blur: 18,
      tintOpacity: 0.35,
      borderOpacity: 0.7,
      boxShadow: const [],
      child: _DeveloperModeDetector(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SvgPicture.asset(
              'assets/images/phantom.svg',
              width: 44,
              height: 44,
              colorFilter: ColorFilter.mode(
                context.colorScheme.onSurfaceVariant.opacity60,
                BlendMode.srcIn,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              appName,
              style: context.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        onEnterDeveloperMode: () {
          ref
              .read(appSettingProvider.notifier)
              .update((state) => state.copyWith(developerMode: true));
          context.showNotifier(appLocalizations.developerModeEnableTip);
        },
      ),
    );
  }

  Widget _buildUpdateCard(Color outline) {
    return GlassSurface(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      borderRadius: BorderRadius.circular(16),
      blur: 18,
      tintOpacity: 0.3,
      borderOpacity: 0.6,
      boxShadow: const [],
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                Icons.system_update_alt,
                size: 16,
                color: context.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${appLocalizations.currentVersion}: ${globalState.packageInfo.version}',
                  style: context.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              GestureDetector(
                onTap: _isCheckingUpdate ? null : _checkUpdate,
                child: RotationTransition(
                  turns: _rotateController,
                  child: Icon(
                    Icons.refresh,
                    size: 18,
                    color: context.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(height: 1, color: outline.withValues(alpha: 0.1)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        appLocalizations.autoUpdate,
                        style: context.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        appLocalizations.autoDownloadUpdateDesc,
                        style: context.textTheme.bodySmall?.copyWith(
                          color: context.colorScheme.onSurfaceVariant.opacity80,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 42,
                  height: 26,
                  child: Transform.scale(
                    scale: 0.8,
                    child: Switch(
                      value: _autoDownloadUpdate,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onChanged: _setAutoDownloadUpdate,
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

  Widget _buildDescCard() {
    return GlassSurface(
      padding: const EdgeInsets.all(16),
      borderRadius: BorderRadius.circular(16),
      blur: 18,
      tintOpacity: 0.3,
      borderOpacity: 0.6,
      boxShadow: const [],
      child: Text(
        appLocalizations.desc,
        style: context.textTheme.bodyMedium?.copyWith(
          color: context.colorScheme.onSurfaceVariant.opacity80,
          height: 1.5,
        ),
      ),
    );
  }

  Widget _buildConnectedDevicesCard(Color outline) {
    return GlassSurface(
      padding: const EdgeInsets.all(16),
      borderRadius: BorderRadius.circular(16),
      blur: 18,
      tintOpacity: 0.3,
      borderOpacity: 0.6,
      boxShadow: const [],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.router,
                size: 16,
                color: context.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                appLocalizations.connectedDevices,
                style: context.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(height: 1, color: outline.withValues(alpha: 0.1)),
          const SizedBox(height: 12),
          const ConnectedDevicesView(),
        ],
      ),
    );
  }

  Widget _buildDeviceCard(Color outline) {
    return GlassSurface(
      padding: const EdgeInsets.all(16),
      borderRadius: BorderRadius.circular(16),
      blur: 18,
      tintOpacity: 0.3,
      borderOpacity: 0.6,
      boxShadow: const [],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.devices_other,
                size: 16,
                color: context.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                appLocalizations.deviceInfo,
                style: context.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(height: 1, color: outline.withValues(alpha: 0.1)),
          const SizedBox(height: 12),
          const DeviceInfoView(showHeader: false),
        ],
      ),
    );
  }
}

class ConnectedDevicesView extends StatefulWidget {
  const ConnectedDevicesView({super.key});

  @override
  State<ConnectedDevicesView> createState() => _ConnectedDevicesViewState();
}

class _ConnectedDevicesViewState extends State<ConnectedDevicesView> {
  List<TrafficDevice> _devices = const [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final devices = await request.getTrafficDevices();
    if (!mounted) return;
    setState(() {
      _devices = devices;
      _loaded = true;
    });
  }

  String _formatUpdatedAt(String raw) {
    final date = parseServerDate(raw);
    if (date == null) return raw;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)} '
        '${two(date.hour)}:${two(date.minute)}:${two(date.second)}';
  }

  Widget _buildDeviceTile(TrafficDevice device) {
    final name = device.name.isEmpty
        ? appLocalizations.unknownDevice
        : device.name;
    final updatedAt = _formatUpdatedAt(device.updatedAt);
    final totalTraffic = _formatBytes(
      (device.upTotal + device.downTotal).round(),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: context.colorScheme.outline.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: context.colorScheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.devices_other,
              size: 16,
              color: context.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (updatedAt.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    updatedAt,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.bodySmall?.copyWith(
                      color: context.colorScheme.onSurfaceVariant.opacity80,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            totalTraffic,
            style: context.textTheme.labelMedium?.copyWith(
              color: context.colorScheme.onSurfaceVariant.opacity80,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_devices.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Column(
            children: [
              Icon(
                Icons.devices_other,
                size: 24,
                color: context.colorScheme.onSurfaceVariant.opacity60,
              ),
              const SizedBox(height: 8),
              Text(
                appLocalizations.noConnectedDevices,
                style: context.textTheme.bodyMedium?.copyWith(
                  color: context.colorScheme.onSurfaceVariant.opacity80,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      children: _devices
          .map<Widget>(_buildDeviceTile)
          .separated(const SizedBox(height: 8))
          .toList(),
    );
  }
}

class DeviceInfoView extends StatelessWidget {
  final bool showHeader;

  const DeviceInfoView({super.key, this.showHeader = true});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showHeader) ...[
          Row(
            children: [
              Icon(
                Icons.devices_other,
                size: 18,
                color: context.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                appLocalizations.deviceInfo,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        FutureBuilder<BaseDeviceInfo>(
          future: DeviceInfoPlugin().deviceInfo,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Text(
                '${appLocalizations.deviceInfoFailed}${snapshot.error}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.colorScheme.error,
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }
            final entries = _collectDeviceInfo(snapshot.data!);
            return Column(
              children: [
                for (final (label, value) in entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 90,
                          child: Text(
                            label,
                            style:
                                Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: context
                                      .colorScheme.onSurfaceVariant
                                      .opacity80,
                                ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            value,
                            textAlign: TextAlign.right,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

List<(String, String)> _collectDeviceInfo(BaseDeviceInfo deviceInfo) {
  final entries = <(String, String)>[];
  void add(String label, Object? value) {
    if (value == null) return;
    final text = value.toString().trim();
    if (text.isEmpty || text == 'null' || text == '[]') return;
    entries.add((appLocalizations.trLabel(label), text));
  }

  switch (deviceInfo) {
    case AndroidDeviceInfo info:
      add('系统', 'Android');
      add('SDK', info.version.sdkInt);
      add('系统版本', info.version.release);
      add('安全补丁', info.version.securityPatch);
      add('Codename', info.version.codename);
      add('Incremental', info.version.incremental);
      add('BaseOS', info.version.baseOS);
      add('设备型号', info.model);
      add('品牌', info.brand);
      add('制造商', info.manufacturer);
      add('硬件', info.hardware);
      add('产品', info.product);
      add('设备', info.device);
      add('设备名称', info.name);
      add('主板', info.board);
      add('Bootloader', info.bootloader);
      add('Android ID', info.id);
      add('指纹', info.fingerprint);
      add('支持的ABI', info.supportedAbis.join(', '));
      add('32位ABI', info.supported32BitAbis.join(', '));
      add('64位ABI', info.supported64BitAbis.join(', '));
      add('物理设备', info.isPhysicalDevice);
      add('低内存设备', info.isLowRamDevice);
      add('Type', info.type);
      add('主机', info.host);
      add('显示', info.display);
      add('标签', info.tags);
      add('总磁盘', _formatBytes(info.totalDiskSize));
      add('可用磁盘', _formatBytes(info.freeDiskSize));
      add('物理内存', _formatMB(info.physicalRamSize));
      add('可用内存', _formatMB(info.availableRamSize));
    case IosDeviceInfo info:
      add('系统', 'iOS');
      add('系统名称', info.systemName);
      add('系统版本', info.systemVersion);
      add('设备名称', info.name);
      add('设备型号', info.model);
      add('标识符', info.identifierForVendor);
      add('物理设备', info.isPhysicalDevice);
      add('机器标识', info.utsname.machine);
      add('节点', info.utsname.nodename);
      add('发布版本', info.utsname.release);
      add('系统类型', info.utsname.sysname);
      add('版本号', info.utsname.version);
    case MacOsDeviceInfo info:
      add('系统', 'macOS');
      add('系统版本', '${info.majorVersion}.${info.minorVersion}.${info.patchVersion}');
      add('系统发布', info.osRelease);
      add('内核版本', info.kernelVersion);
      add('电脑名称', info.computerName);
      add('主机名', info.hostName);
      add('架构', info.arch);
      add('型号', info.model);
      add('型号名称', info.modelName);
      add('活动CPU', info.activeCPUs);
      add('CPU频率', _formatHz(info.cpuFrequency));
      add('内存', _formatBytes(info.memorySize));
      add('系统GUID', info.systemGUID);
    case WindowsDeviceInfo info:
      add('系统', 'Windows');
      add('系统版本', '${info.majorVersion}.${info.minorVersion}.${info.buildNumber}');
      add('显示版本', info.displayVersion);
      add('发布ID', info.releaseId);
      add('产品名称', info.productName);
      add('版本ID', info.editionId);
      add('CSD', info.csdVersion);
      add('平台ID', info.platformId);
      add('产品类型', info.productType);
      add('BuildLab', info.buildLab);
      add('BuildLabEx', info.buildLabEx);
      add('电脑名称', info.computerName);
      add('用户名', info.userName);
      add('设备ID', info.deviceId);
      add('产品ID', info.productId);
      add('CPU核数', info.numberOfCores);
      add('系统内存', _formatMB(info.systemMemoryInMegabytes));
      add('服务包主版本', info.servicePackMajor);
      add('服务包次版本', info.servicePackMinor);
      add('套件掩码', info.suitMask);
      add('注册所有者', info.registeredOwner);
      add('安装日期', info.installDate.toLocal().toString());
    case LinuxDeviceInfo info:
      add('系统', 'Linux');
      add('发行版名称', info.name);
      add('发行版版本', info.version);
      add('ID', info.id);
      add('ID Like', info.idLike);
      add('版本ID', info.versionId);
      add('变体', info.variant);
      add('变体ID', info.variantId);
      add('美化名称', info.prettyName);
      add('机器ID', info.machineId);
    default:
      add('系统', Platform.operatingSystem);
  }
  return entries;
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '$bytes B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var index = 0;
  while (value >= 1024 && index < units.length - 1) {
    value /= 1024;
    index++;
  }
  return '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[index]}';
}

String _formatMB(int mb) {
  if (mb <= 0) return '$mb MB';
  return '$mb MB';
}

String _formatHz(int hz) {
  if (hz <= 0) return '$hz Hz';
  const units = ['Hz', 'KHz', 'MHz', 'GHz'];
  var value = hz.toDouble();
  var index = 0;
  while (value >= 1000 && index < units.length - 1) {
    value /= 1000;
    index++;
  }
  return '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[index]}';
}

class _DeveloperModeDetector extends StatefulWidget {
  final Widget child;
  final VoidCallback onEnterDeveloperMode;

  const _DeveloperModeDetector({
    required this.child,
    required this.onEnterDeveloperMode,
  });

  @override
  State<_DeveloperModeDetector> createState() => _DeveloperModeDetectorState();
}

class _DeveloperModeDetectorState extends State<_DeveloperModeDetector> {
  static const _enabled = false;

  int _counter = 0;
  Timer? _timer;

  void _handleTap() {
    if (!_enabled) return;
    _counter++;
    if (_counter >= 3) {
      widget.onEnterDeveloperMode();
      _resetCounter();
    } else {
      _timer?.cancel();
      _timer = Timer(Duration(seconds: 1), _resetCounter);
    }
  }

  void _resetCounter() {
    _counter = 0;
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(onTap: _handleTap, child: widget.child);
  }
}
