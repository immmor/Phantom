import 'dart:async';
import 'dart:io';

import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/plugins/app.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/widgets/dialog.dart';
import 'package:fl_clash/widgets/loading.dart';
import 'package:fl_clash/widgets/user_card.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';

import 'common/common.dart';
import 'database/database.dart';
import 'models/models.dart';
import 'providers/database.dart';

/// 更新包下载进度，null 表示当前未在下载
final updateDownloadProgress = ValueNotifier<double?>(null);

class AppController {
  late final BuildContext _context;
  late final WidgetRef _ref;
  bool isAttach = false;
  bool _trafficLimitDisconnected = false;
  bool _freeTrafficLimitDisconnected = false;
  bool _vipExpiredDisconnected = false;
  bool _isRefAttached = false;
  bool _isCheckingFreeExpiry = false;
  bool _isDownloadingUpdate = false;
  bool _isAuthorizingTun = false;
  String? _freeExpiryHandledDay;
  DateTime? _lastFreeExpiryAttemptAt;
  DateTime? _lastTrafficReportAt;
  int? _originalPrimaryColor; // 首次连接前用户设置的主题色，断开时恢复

  static AppController? _instance;

  AppController._internal();

  factory AppController() {
    _instance ??= AppController._internal();
    return _instance!;
  }

  Future<void> attach(BuildContext context, WidgetRef ref) async {
    _context = context;
    _ref = ref;
    _isRefAttached = true;
    await _init();
    isAttach = true;
    autoCheckUpdate();
  }
}

extension InitControllerExt on AppController {
  Future<void> _init() async {
    FlutterError.onError = (details) {
      // Print the full details so layout errors include the widget/file:line
      // that caused them (details.exception alone drops that information).
      commonPrint.log(
        'exception: $details',
        logLevel: LogLevel.warning,
      );
    };
    updateTray();
    unawaited(autoUpdateProfiles().then((_) => checkFreeProfileExpiry()));
    autoLaunch?.updateStatus(_ref.read(appSettingProvider).autoLaunch);
    if (!_ref.read(appSettingProvider).silentLaunch) {
      window?.show();
    } else {
      window?.hide();
    }
    await _handleFailedPreference();
    await _cleanUpdatePackages(onlyObsolete: true);
    await _connectCore();
    await _initCore();
    await _initStatus();
    // 启动时根据连接状态纠正主题色（防止持久化残留青色）
    _applyConnectionTheme(_ref.read(isStartProvider));
    _ref.read(initProvider.notifier).value = true;
    toPage(PageLabel.home);
  }

  Future<void> _handleFailedPreference() async {
    if (await preferences.isInit) {
      return;
    }
    final res = await globalState.showMessage(
      title: appLocalizations.tip,
      message: TextSpan(text: appLocalizations.cacheCorrupt),
    );
    if (res == true) {
      final file = File(await appPath.sharedPreferencesPath);
      await file.safeDelete();
    }
    await handleExit();
  }

  Future<bool> showDisclaimer() async {
    return await globalState.showCommonDialog<bool>(
          dismissible: false,
          child: CommonDialog(
            title: appLocalizations.disclaimer,
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(_context).pop<bool>(false);
                },
                child: Text(appLocalizations.exit),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(_context).pop<bool>(true);
                },
                child: Text(appLocalizations.agree),
              ),
            ],
            child: Text(appLocalizations.disclaimerDesc),
          ),
        ) ??
        false;
  }

  Future<void> _initStatus() async {
    if (!globalState.needInitStatus) {
      commonPrint.log('init status cancel');
      return;
    }
    commonPrint.log('init status');
    if (system.isAndroid) {
      await globalState.updateStartTime();
    }
    final status = globalState.isStart == true
        ? true
        : _ref.read(appSettingProvider).autoRun;
    if (status == true) {
      await updateStatus(true, isInit: true);
    } else {
      await applyProfile(force: true);
    }
  }

  Future<void> autoCheckUpdate({bool isUser = false}) async {
    final res = await request.checkForUpdate();
    if (res != null && await preferences.getAutoDownloadUpdate()) {
      final latestVersion = res['latestVersion']?.toString() ?? '';
      final downloadUrl = res['downloadUrl']?.toString() ?? '';
      if (downloadUrl.isNotEmpty &&
          _isVersionOlder(globalState.packageInfo.version, latestVersion)) {
        unawaited(_downloadUpdate(downloadUrl));
        return;
      }
    }
    await checkUpdateResultHandle(data: res, isUser: isUser);
  }

  Future<void> _openInstaller(String path) async {
    final colorScheme = Theme.of(_context).colorScheme;
    if (Platform.isAndroid) {
      final success = await app?.installApk(path) ?? false;
      if (!success) {
        _showUpdateNotice(
          icon: Icons.error_outline,
          iconColor: colorScheme.error,
          message: appLocalizations.openInstallerFailed(path),
        );
      }
      return;
    }
    if (Platform.isMacOS) {
      await Process.run('open', [path]);
    } else if (Platform.isWindows) {
      await Process.run('start', ['', path], runInShell: true);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [path]);
    } else {
      _showUpdateNotice(
        icon: Icons.info_outline,
        iconColor: colorScheme.primary,
        message: appLocalizations.openInstallerManual(path),
      );
    }
  }

  /// 更新提示统一走根 Overlay，保证在强制更新弹窗之上且可点击。
  void _showUpdateNotice({
    required IconData icon,
    required Color iconColor,
    required String message,
    List<Widget> Function(VoidCallback close)? actionsBuilder,
    ValueListenable<bool>? keepAlive,
    Duration duration = const Duration(seconds: 8),
  }) {
    final overlay = Overlay.of(_context, rootOverlay: true);
    final theme = Theme.of(_context);
    late final OverlayEntry entry;
    Timer? timer;
    var closed = false;
    void cancelTimer() {
      timer?.cancel();
      timer = null;
    }

    void onKeepAliveChanged() {
      if (keepAlive?.value == true) cancelTimer();
    }

    void close() {
      if (closed) return;
      closed = true;
      cancelTimer();
      keepAlive?.removeListener(onKeepAliveChanged);
      if (entry.mounted) entry.remove();
    }

    entry = OverlayEntry(
      builder: (_) => Positioned(
        left: 16,
        right: 16,
        bottom: 24,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.98,
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Icon(icon, size: 20, color: iconColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                if (actionsBuilder != null) ...actionsBuilder(close),
              ],
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    keepAlive?.addListener(onKeepAliveChanged);
    if (duration > Duration.zero) {
      timer = Timer(duration, close);
    }
  }

  void _showUpdateError(Object error) {
    _showUpdateNotice(
      icon: Icons.error_outline,
      iconColor: Theme.of(_context).colorScheme.error,
      message: appLocalizations.downloadFailed(error),
    );
  }

  /// 查找真实安装位置：Dock / 启动台图标一般指向这些路径
  String? _findInstalledApp(String appName) {
    final home = Platform.environment['HOME'] ?? '';
    final candidates = [
      '/Applications/$appName',
      if (home.isNotEmpty) '$home/Applications/$appName',
      if (home.isNotEmpty) '$home/Downloads/$appName',
      if (home.isNotEmpty) '$home/Desktop/$appName',
    ];
    for (final candidate in candidates) {
      if (Directory(candidate).existsSync()) return candidate;
    }
    return null;
  }

  Future<bool> _restartFromDmg(String path) async {
    final currentApp = dirname(dirname(dirname(Platform.resolvedExecutable)));
    if (currentApp.startsWith('/Volumes/')) {
      await _openInstaller(path);
      return true;
    }
    try {
      final attach = await Process.run('hdiutil', [
        'attach',
        path,
        '-nobrowse',
        '-noautoopen',
      ]);
      final output = '${attach.stdout}\n${attach.stderr}';
      if (attach.exitCode != 0) throw output;
      final match = RegExp(r'/Volumes/[^\n]+').firstMatch(output);
      final mount = match?.group(0)?.trim() ?? '';
      if (mount.isEmpty) throw output;
      final newApp = Directory(mount).listSync().firstWhere(
        (entity) => entity.path.toLowerCase().endsWith('.app'),
        orElse: () => throw appLocalizations.dmgAppNotFound,
      ).path;
      // 从下载目录 / AppTranslocation 临时目录运行时，系统跑的是只读副本，
      // 就地替换只会更新临时副本，Dock 图标仍指向旧位置。
      // 这类情况改为更新真实安装位置（优先已存在的 App，其次 ~/Applications）。
      final home = Platform.environment['HOME'] ?? '';
      final isTempCopy = currentApp.contains('/AppTranslocation/') ||
          (home.isNotEmpty &&
              (currentApp.startsWith('$home/Downloads/') ||
                  currentApp.startsWith('$home/Desktop/')));
      final targetApp = isTempCopy
          ? _findInstalledApp(basename(currentApp)) ??
              join(home, 'Applications', basename(currentApp))
          : currentApp;
      await Directory(dirname(targetApp)).create(recursive: true);
      final backup = '$targetApp.old';
      final backupDir = Directory(backup);
      if (backupDir.existsSync()) await backupDir.delete(recursive: true);
      if (Directory(targetApp).existsSync()) {
        await Directory(targetApp).rename(backup);
      }
      final copy = await Process.run('ditto', [newApp, targetApp]);
      if (copy.exitCode != 0) {
        if (Directory(targetApp).existsSync()) {
          await Directory(targetApp).delete(recursive: true);
        }
        if (backupDir.existsSync()) {
          await Directory(backup).rename(targetApp);
        }
        throw '${copy.stdout}\n${copy.stderr}';
      }
      await Process.run('hdiutil', ['detach', mount, '-force']);
      try {
        await File(path).safeDelete();
      } catch (_) {}
      // 等旧进程完全退出后再启动，LaunchServices 才会把它当作同一个 App，
      // 复用 Dock 原有的图标位置（先 open 再退出会多出一个“新 App”图标）。
      final launcher = File(join(await appPath.tempPath, 'phantom_relaunch.sh'));
      await launcher.writeAsString([
        '#!/bin/sh',
        'i=0',
        'while kill -0 $pid 2>/dev/null; do',
        '  i=\$((i+1))',
        '  [ "\$i" -gt 100 ] && break',
        '  sleep 0.2',
        'done',
        'sleep 0.5',
        'open "${targetApp.replaceAll('"', '\\"')}"',
        'rm -f "\$0"',
      ].join('\n'));
      await Process.run('chmod', ['+x', launcher.path]);
      await Process.start(launcher.path, [], mode: ProcessStartMode.detached);
      exit(0);
    } catch (e) {
      _showUpdateError(e);
      return false;
    }
  }

  Future<bool> _restartFromExe(String path) async {
    try {
      final exe = Platform.resolvedExecutable;
      final safePath = path.replaceAll('"', '');
      final batPath = join(await appPath.tempPath, 'phantom_update.bat');
      final script = File(batPath);
      await script.writeAsString([
        '@echo off',
        'start /wait "" "$safePath" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS',
        'if not errorlevel 1 del /f /q "$safePath"',
        'timeout /t 2 /nobreak >nul',
        'start "" "${exe.replaceAll('"', '')}"',
        'del "%~f0"',
      ].join('\r\n'));
      // 通过 wscript 以隐藏窗口方式启动批处理，避免更新时弹出终端窗口
      final vbsPath = join(await appPath.tempPath, 'phantom_update.vbs');
      final safeBatPath = batPath.replaceAll('"', '');
      await File(vbsPath).writeAsBytes(
        [
          'Set sh = CreateObject("WScript.Shell")',
          'sh.Run "cmd /c ""$safeBatPath""", 0, False',
          'On Error Resume Next',
          'Set fso = CreateObject("Scripting.FileSystemObject")',
          'fso.DeleteFile WScript.ScriptFullName, True',
        ].join('\r\n').encodeUtf16LeWithBom,
        flush: true,
      );
      await Process.start(
        'wscript.exe',
        [vbsPath],
        mode: ProcessStartMode.detached,
      );
      exit(0);
    } catch (e) {
      _showUpdateError(e);
      return false;
    }
  }

  Future<bool> _restartFromDeb(String path) async {
    try {
      final exe = Platform.resolvedExecutable;
      final script = File(join(await appPath.tempPath, 'phantom_update.sh'));
      await script.writeAsString([
        '#!/bin/sh',
        'pkexec dpkg -i "${path.replaceAll('"', '\\"')}"',
        'if [ \$? -ne 0 ]; then exit 1; fi',
        'rm -f "${path.replaceAll('"', '\\"')}"',
        'sleep 2',
        'nohup "${exe.replaceAll('"', '\\"')}" >/dev/null 2>&1 &',
      ].join('\n'));
      await Process.run('chmod', ['+x', script.path]);
      await Process.start(script.path, [], mode: ProcessStartMode.detached);
      exit(0);
    } catch (e) {
      _showUpdateError(e);
      return false;
    }
  }

  Future<bool> _restartUpdate(String path) async {
    final lower = path.toLowerCase();
    if (Platform.isMacOS && lower.endsWith('.dmg')) {
      return _restartFromDmg(path);
    }
    if (Platform.isWindows && lower.endsWith('.exe')) {
      return _restartFromExe(path);
    }
    if (Platform.isLinux && lower.endsWith('.deb')) {
      return _restartFromDeb(path);
    }
    await _openInstaller(path);
    return true;
  }

  Future<void> _downloadUpdate(
    String url, {
    ValueChanged<String>? onDownloaded,
  }) async {
    if (_isDownloadingUpdate) return;
    _isDownloadingUpdate = true;
    final colorScheme = Theme.of(_context).colorScheme;
    updateDownloadProgress.value = 0;
    try {
      final fileName = Uri.parse(url).pathSegments.last;
      final savePath = join(await _getUpdatePackageDirPath(), fileName);
      await _cleanUpdatePackages(keepPath: savePath);
      final downloaded = File(savePath);
      if (!downloaded.existsSync() || downloaded.lengthSync() == 0) {
        final tempPath = '$savePath.part';
        await request.dio.download(
          url,
          tempPath,
          onReceiveProgress: (received, total) {
            if (total > 0) updateDownloadProgress.value = received / total;
          },
        );
        await File(tempPath).rename(savePath);
      }
      updateDownloadProgress.value = null;
      if (onDownloaded != null) {
        onDownloaded(savePath);
        return;
      }
      TextStyle buttonText(Color color) => TextStyle(
            color: color,
            decoration: TextDecoration.none,
          );
      ButtonStyle buttonStyle(Color color) => TextButton.styleFrom(
            foregroundColor: color,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          );
      final restarting = ValueNotifier<bool>(false);
      _showUpdateNotice(
        icon: Icons.check_circle_outline,
        iconColor: colorScheme.primary,
        message: appLocalizations.downloadComplete,
        duration: Duration.zero,
        keepAlive: restarting,
        actionsBuilder: (close) => [
          ValueListenableBuilder<bool>(
            valueListenable: restarting,
            builder: (_, loading, __) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  style: buttonStyle(colorScheme.onSurfaceVariant),
                  onPressed: loading ? null : close,
                  child: Text(
                    appLocalizations.laterShort,
                    style: buttonText(colorScheme.onSurfaceVariant),
                  ),
                ),
                TextButton(
                  style: buttonStyle(colorScheme.onSurface),
                  onPressed: loading
                      ? null
                      : () async {
                          if (restarting.value) return;
                          restarting.value = true;
                          final success = await _restartUpdate(savePath);
                          if (!success) restarting.value = false;
                        },
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Opacity(
                        opacity: loading ? 0 : 1,
                        child: Text(
                          appLocalizations.restartUpdate,
                          style: buttonText(colorScheme.onSurface),
                        ),
                      ),
                      if (loading)
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colorScheme.onSurface,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    } catch (e) {
      _showUpdateError(e);
    } finally {
      updateDownloadProgress.value = null;
      _isDownloadingUpdate = false;
    }
  }

  Future<void> checkUpdateResultHandle({
    Map<String, dynamic>? data,
    bool isUser = false,
  }) async {
    if (data != null) {
      final latestVersion = data['latestVersion'];
      final changelog = data['changelog'];
      final submits = changelog is List
          ? changelog.map((e) => e.toString()).toList()
          : <String>[];
      final downloadUrl = data['downloadUrl']?.toString() ?? '';
      final forceUpdate = data['forceUpdate'] == true;
      final textTheme = _context.textTheme;
      await globalState.showCommonDialog<bool>(
        dismissible: !forceUpdate,
        child: Builder(
          builder: (dialogContext) {
            var started = updateDownloadProgress.value != null;
            final downloadedPath = ValueNotifier<String?>(null);
            // 点击重启后保持转圈，直到程序退出；重启失败则恢复按钮
            final restarting = ValueNotifier<bool>(false);
            void handleProgressChanged() {
              if (updateDownloadProgress.value != null) {
                started = true;
                return;
              }
              if (!started) return;
              updateDownloadProgress.removeListener(handleProgressChanged);
              if (forceUpdate || !dialogContext.mounted) return;
              Navigator.of(dialogContext).pop(false);
            }

            updateDownloadProgress.addListener(handleProgressChanged);
            return CommonDialog(
              title: forceUpdate
                  ? appLocalizations.forceUpdateTitle
                  : appLocalizations.discoverNewVersion,
              actions: [
                if (!forceUpdate)
                  TextButton(
                    onPressed: () {
                      updateDownloadProgress.removeListener(
                        handleProgressChanged,
                      );
                      Navigator.of(dialogContext).pop(false);
                    },
                    child: Text(
                      isUser ? appLocalizations.cancel : appLocalizations.later,
                      style: const TextStyle(decoration: TextDecoration.none),
                    ),
                  ),
                ListenableBuilder(
                  listenable: Listenable.merge([
                    downloadedPath,
                    updateDownloadProgress,
                    restarting,
                  ]),
                  builder: (_, __) {
                    final savedPath = downloadedPath.value;
                    final progress = updateDownloadProgress.value;
                    final isRestarting = restarting.value;
                    return TextButton(
                      onPressed: savedPath != null
                          ? () async {
                              if (isRestarting) return;
                              restarting.value = true;
                              final success = await _restartUpdate(savedPath);
                              if (!success) restarting.value = false;
                            }
                          : progress != null
                          ? null
                          : () {
                              if (downloadUrl.isEmpty) return;
                              started = true;
                              _downloadUpdate(
                                downloadUrl,
                                onDownloaded: forceUpdate
                                    ? (path) {
                                        downloadedPath.value = path;
                                      }
                                    : null,
                              );
                            },
                      child: isRestarting
                          ? const SizedBox(
                              width: 48,
                              height: 24,
                              child: Center(
                                child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                            )
                          : savedPath != null
                          ? Text(
                              appLocalizations.restartUpdate,
                              style: const TextStyle(
                                decoration: TextDecoration.none,
                              ),
                            )
                          : progress != null
                          ? const SizedBox(
                              width: 48,
                              height: 24,
                              child: Center(child: UpdateDownloadProgress()),
                            )
                          : Text(
                              appLocalizations.goDownload,
                              style: const TextStyle(
                                decoration: TextDecoration.none,
                              ),
                            ),
                    );
                  },
                ),
              ],
              child: Container(
                width: 300,
                constraints: const BoxConstraints(maxHeight: 200),
                child: SingleChildScrollView(
                  child: SelectableText.rich(
                    TextSpan(
                      style: textTheme.labelLarge,
                      children: [
                        TextSpan(
                          text: '$latestVersion \n',
                          style: textTheme.headlineSmall,
                          children: [
                            TextSpan(text: '\n', style: textTheme.bodyMedium),
                            for (final submit in submits)
                              TextSpan(
                                text:
                                    '- ${appLocalizations.localizeChangelog(submit)} \n',
                                style: textTheme.bodyMedium,
                              ),
                          ],
                        ),
                      ],
                    ),
                    style: const TextStyle(overflow: TextOverflow.visible),
                  ),
                ),
              ),
            );
          },
        ),
      );
    } else if (isUser) {
      globalState.showMessage(
        title: appLocalizations.checkUpdate,
        message: TextSpan(text: appLocalizations.checkUpdateError),
      );
    }
  }
}

const _updatePackageExtensions = [
  '.apk',
  '.dmg',
  '.exe',
  '.deb',
  '.appimage',
  '.msi',
  '.pkg',
];

Future<String> _getUpdatePackageDirPath() async {
  if (Platform.isAndroid) {
    final externalDir = await getExternalStorageDirectory();
    if (externalDir != null) return externalDir.path;
  }
  return await appPath.homeDirPath;
}

bool _isUpdatePackageFile(String name) {
  final lower = name.toLowerCase();
  if (!lower.startsWith('${appName.toLowerCase()}-')) return false;
  return _updatePackageExtensions.any(lower.endsWith);
}

String? _versionFromPackageName(String name) {
  return RegExp(r'[vV]?(\d+(?:\.\d+)+)').firstMatch(name)?.group(1);
}

/// 清理更新安装包：
/// - 传入 [keepPath] 时删除除该文件外的所有安装包及下载残留；
/// - [onlyObsolete] 为 true 时只删除版本不高于当前版本的安装包
///   （已安装或旧版本），保留待安装的新包。
Future<void> _cleanUpdatePackages({
  String? keepPath,
  bool onlyObsolete = false,
}) async {
  try {
    final dir = Directory(await _getUpdatePackageDirPath());
    if (!await dir.exists()) return;
    final keepName = keepPath == null ? null : basename(keepPath);
    final currentVersion = globalState.packageInfo.version;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = basename(entity.path);
      if (keepName != null && name == keepName) continue;
      if (name.toLowerCase().endsWith('.part')) {
        try {
          await entity.safeDelete();
        } catch (_) {}
        continue;
      }
      if (!_isUpdatePackageFile(name)) continue;
      if (onlyObsolete) {
        final version = _versionFromPackageName(name);
        if (version == null) continue;
        if (_isVersionOlder(currentVersion, version)) continue;
      }
      try {
        await entity.safeDelete();
      } catch (_) {}
    }
  } catch (e) {
    commonPrint.log(
      'clean update packages failed: $e',
      logLevel: LogLevel.warning,
    );
  }
}

bool _isVersionOlder(String current, String latest) {
  List<int> parts(String version) => version
      .split(RegExp(r'\D+'))
      .where((part) => part.isNotEmpty)
      .map((part) => int.tryParse(part) ?? 0)
      .toList();
  final currentParts = parts(current);
  final latestParts = parts(latest);
  final length = currentParts.length > latestParts.length
      ? currentParts.length
      : latestParts.length;
  for (var i = 0; i < length; i++) {
    final a = i < currentParts.length ? currentParts[i] : 0;
    final b = i < latestParts.length ? latestParts[i] : 0;
    if (a != b) return a < b;
  }
  return false;
}

extension StateControllerExt on AppController {
  Config get config {
    return _ref.read(configProvider);
  }

  /// 用于持久化的配置：已连接时的青色主题色不写盘，回退为用户原主题色
  Config get savableConfig {
    final c = _ref.read(configProvider);
    final primary = c.themeProps.primaryColor;
    // 连接态青色与断网橙色都是临时状态，不写盘；其余情况原样保存（保留用户自定义色）
    if (primary != connectedPrimaryColor && primary != offlinePrimaryColor) {
      return c;
    }
    return c.copyWith(
      themeProps: c.themeProps.copyWith(
        primaryColor: _originalPrimaryColor ?? defaultPrimaryColor,
      ),
    );
  }

  bool get isMobile {
    return _ref.read(isMobileViewProvider);
  }

  bool get isStart {
    return _ref.read(isStartProvider);
  }

  List<Group> get groups {
    return _ref.read(groupsProvider);
  }

  String get ua => _ref.read(patchClashConfigProvider).globalUa.takeFirstValid([
    globalState.packageInfo.ua,
  ]);

  Profile? get currentProfile {
    return _ref.read(currentProfileProvider);
  }

  String? getSelectedProxyName(String groupName) {
    return _ref.read(getSelectedProxyNameProvider(groupName));
  }

  Future<SetupState> getSetupState(int profileId) async {
    return await _ref.read(setupStateProvider(profileId).future);
  }

  String getRealTestUrl(String? url) {
    return _ref.read(realTestUrlProvider(url));
  }

  int getProxiesColumns() {
    return _ref.read(getProxiesColumnsProvider);
  }

  SharedState get sharedState {
    return _ref.read(sharedStateProvider);
  }

  SetupParams get setupParams {
    final selectedMap = _ref.read(selectedMapProvider);
    final testUrl = _ref.read(
      appSettingProvider.select((state) => state.testUrl),
    );
    return SetupParams(selectedMap: selectedMap, testUrl: testUrl);
  }

  List<Group> getCurrentGroups() {
    return _ref.read(currentGroupsStateProvider.select((state) => state.value));
  }

  String? getCurrentGroupName() {
    final currentGroupName = _ref.read(
      currentProfileProvider.select((state) => state?.currentGroupName),
    );
    return currentGroupName;
  }
}

extension ProfilesControllerExt on AppController {
  Future<void> deleteProfile(int id) async {
    _ref.read(profilesProvider.notifier).del(id);
    clearEffect(id);
    final currentProfileId = _ref.read(currentProfileIdProvider);
    if (currentProfileId == id) {
      final profiles = _ref.read(profilesProvider);
      if (profiles.isNotEmpty) {
        final updateId = profiles.first.id;
        _ref.read(currentProfileIdProvider.notifier).value = updateId;
      } else {
        _ref.read(currentProfileIdProvider.notifier).value = null;
        updateStatus(false);
      }
    }
  }

  /// 只删除 VIP 订阅，保留免费节点。
  /// 当前选中的是 VIP 时切到免费节点；没有其它节点则断开连接。
  Future<void> removeVipProfiles() async {
    final vipProfiles = _ref
        .read(profilesProvider)
        .where((p) => p.url.contains('/vip/clash'))
        .toList();
    if (vipProfiles.isEmpty) return;
    final currentId = _ref.read(currentProfileIdProvider);
    final notifier = _ref.read(profilesProvider.notifier);
    for (final profile in vipProfiles) {
      notifier.del(profile.id);
      clearEffect(profile.id);
    }
    if (currentId == null || !vipProfiles.any((p) => p.id == currentId)) {
      return;
    }
    final remaining = _ref.read(profilesProvider);
    if (remaining.isNotEmpty) {
      _ref.read(currentProfileIdProvider.notifier).value = remaining.first.id;
    } else {
      _ref.read(currentProfileIdProvider.notifier).value = null;
      await updateStatus(false);
    }
  }

  Future<void> autoUpdateProfiles() async {
    for (final profile in _ref.read(profilesProvider)) {
      if (!profile.autoUpdate) continue;
      final isNotNeedUpdate = profile.lastUpdateDate
          ?.add(profile.autoUpdateDuration)
          .isBeforeNow;
      if (isNotNeedUpdate == false || profile.type == ProfileType.file) {
        continue;
      }
      try {
        await updateProfile(profile);
      } catch (e) {
        commonPrint.log(e.toString(), logLevel: LogLevel.warning);
      }
    }
  }

  /// 免费节点有效期按签到日自然日结束，订阅最后更新时间跨日后立即重新下载。
  /// 调用频率由每秒任务触发，内部按天和失败冷却做去重。
  Future<void> checkFreeProfileExpiry({bool force = false}) async {
    if (!_isRefAttached || _isCheckingFreeExpiry) return;
    final now = DateTime.now();
    final today = _localDayKey(now);
    if (!force && _freeExpiryHandledDay == today) return;
    if (!force &&
        _lastFreeExpiryAttemptAt != null &&
        now.difference(_lastFreeExpiryAttemptAt!) < const Duration(minutes: 5)) {
      return;
    }

    final freeProfiles = _ref.read(profilesProvider).where((profile) {
      return profile.type == ProfileType.url &&
          profile.url.contains('/free/clash');
    }).toList();
    if (freeProfiles.isEmpty) {
      _freeExpiryHandledDay = today;
      return;
    }

    final expiredProfiles = freeProfiles.where((profile) {
      final lastUpdateDate = profile.lastUpdateDate;
      return lastUpdateDate == null || _localDayKey(lastUpdateDate) != today;
    }).toList();
    if (expiredProfiles.isEmpty) {
      _freeExpiryHandledDay = today;
      return;
    }

    _isCheckingFreeExpiry = true;
    _lastFreeExpiryAttemptAt = now;
    try {
      for (final profile in expiredProfiles) {
        await updateProfile(profile);
      }
      _freeExpiryHandledDay = today;
    } catch (e) {
      commonPrint.log(e.toString(), logLevel: LogLevel.warning);
    } finally {
      _isCheckingFreeExpiry = false;
    }
  }

  String _localDayKey(DateTime dateTime) {
    return '${dateTime.year}-${dateTime.month}-${dateTime.day}';
  }

  void putProfile(Profile profile) {
    _ref.read(profilesProvider.notifier).put(profile);
    if (_ref.read(currentProfileIdProvider) != null) return;
    _ref.read(currentProfileIdProvider.notifier).value = profile.id;
  }

  Future<void> updateProfiles() async {
    for (final profile in _ref.read(profilesProvider)) {
      if (profile.type == ProfileType.file) {
        continue;
      }
      await updateProfile(profile);
    }
  }

  Future<void> updateProfile(
    Profile profile, {
    bool showLoading = false,
  }) async {
    try {
      if (showLoading) {
        _ref.read(isUpdatingProvider(profile.updatingKey).notifier).value =
            true;
      }
      final newProfile = await profile.update();
      _ref.read(profilesProvider.notifier).put(newProfile);
      if (profile.id == _ref.read(currentProfileIdProvider)) {
        applyProfileDebounce(silence: true);
      }
    } finally {
      _ref.read(isUpdatingProvider(profile.updatingKey).notifier).value = false;
    }
  }

  Future<void> addProfileFormURL(String url) async {
    if (globalState.navigatorKey.currentState?.canPop() ?? false) {
      globalState.navigatorKey.currentState?.popUntil((route) => route.isFirst);
    }
    toProfiles();
    final profile = await loadingRun(tag: LoadingTag.profiles, () async {
      return await Profile.normal(url: url).update();
    }, title: appLocalizations.addProfile);
    if (profile != null) {
      putProfile(profile);
    }
  }

  void setProfileAndAutoApply(Profile profile) {
    _ref.read(profilesProvider.notifier).put(profile);
    if (profile.id == _ref.read(currentProfileIdProvider)) {
      applyProfileDebounce();
    }
  }

  Future<void> addProfileFormFile() async {
    final platformFile = await safeRun(picker.pickerFile);
    final bytes = platformFile?.bytes;
    if (bytes == null) {
      return;
    }
    if (!_context.mounted) return;
    globalState.navigatorKey.currentState?.popUntil((route) => route.isFirst);
    toProfiles();
    final profile = await loadingRun(tag: LoadingTag.profiles, () async {
      return await Profile.normal(label: platformFile?.name).saveFile(bytes);
    }, title: appLocalizations.addProfile);
    if (profile != null) {
      putProfile(profile);
    }
  }

  Future<void> addProfileFormQrCode() async {
    final url = await safeRun(picker.pickerConfigQRCode);
    if (url == null) return;
    addProfileFormURL(url);
  }

  void reorder(List<Profile> profiles) {
    _ref.read(profilesProvider.notifier).reorder(profiles);
  }

  Future<void> clearEffect(int profileId) async {
    final profilePath = await appPath.getProfilePath(profileId.toString());
    final providersDirPath = await appPath.getProvidersDirPath(
      profileId.toString(),
    );
    final profileFile = File(profilePath);
    final isExists = await profileFile.exists();
    if (isExists) {
      await profileFile.safeDelete(recursive: true);
    }
    await coreController.deleteFile(providersDirPath);
  }
}

extension LogsControllerExt on AppController {
  void addLog(Log log) {
    _ref.read(logsProvider).add(log);
  }

  Future<bool> exportLogs() async {
    final logString = await encodeLogsTask(_ref.read(logsProvider).list);
    final tempFilePath = await appPath.tempFilePath;
    final file = File(tempFilePath);
    await file.safeWriteAsString(logString);
    bool res = false;
    res = await picker.saveFileWithPath(utils.logFile, tempFilePath) != null;
    return res;
  }
}

extension ProxiesControllerExt on AppController {
  void updateGroupsDebounce([Duration? duration]) {
    debouncer.call(FunctionTag.updateGroups, updateGroups, duration: duration);
  }

  void changeProxyDebounce(String groupName, String proxyName) {
    debouncer.call(FunctionTag.changeProxy, (
      String groupName,
      String proxyName,
    ) async {
      await changeProxy(groupName: groupName, proxyName: proxyName);
      updateGroupsDebounce();
    }, args: [groupName, proxyName]);
  }

  Future<void> updateGroups() async {
    try {
      commonPrint.log('updateGroups');
      _ref.read(groupsProvider.notifier).value = await retry(
        task: () async {
          final sortType = _ref.read(
            proxiesStyleSettingProvider.select((state) => state.sortType),
          );
          final delayMap = _ref.read(delayDataSourceProvider);
          final testUrl = _ref.read(
            appSettingProvider.select((state) => state.testUrl),
          );
          final selectedMap = _ref.read(
            currentProfileProvider.select((state) => state?.selectedMap ?? {}),
          );
          return await coreController.getProxiesGroups(
            selectedMap: selectedMap,
            sortType: sortType,
            delayMap: delayMap,
            defaultTestUrl: testUrl,
          );
        },
        retryIf: (res) => res.isEmpty,
      );
    } catch (e) {
      commonPrint.log('updateGroups error: $e');
      _ref.read(groupsProvider.notifier).value = [];
    }
  }

  void updateCurrentGroupName(String groupName) {
    final profile = _ref.read(currentProfileProvider);
    if (profile == null || profile.currentGroupName == groupName) {
      return;
    }
    _ref
        .read(profilesProvider.notifier)
        .put(profile.copyWith(currentGroupName: groupName));
  }

  void updateCurrentSelectedMap(String groupName, String proxyName) {
    final currentProfile = _ref.read(currentProfileProvider);
    if (currentProfile != null &&
        currentProfile.selectedMap[groupName] != proxyName) {
      final selectedMap = Map<String, String>.from(currentProfile.selectedMap)
        ..[groupName] = proxyName;
      _ref
          .read(profilesProvider.notifier)
          .put(currentProfile.copyWith(selectedMap: selectedMap));
    }
  }

  void updateCurrentUnfoldSet(Set<String> value) {
    final currentProfile = _ref.read(currentProfileProvider);
    if (currentProfile == null) {
      return;
    }
    _ref
        .read(profilesProvider.notifier)
        .put(currentProfile.copyWith(unfoldSet: value));
  }

  void setDelay(Delay delay) {
    _ref.read(delayDataSourceProvider.notifier).setDelay(delay);
  }

  Future<void> changeProxy({
    required String groupName,
    required String proxyName,
  }) async {
    await coreController.changeProxy(
      ChangeProxyParams(groupName: groupName, proxyName: proxyName),
    );
    if (_ref.read(appSettingProvider).closeConnections) {
      coreController.closeConnections();
    } else {
      coreController.resetConnections();
    }
    addCheckIp();
  }

  void setProvider(ExternalProvider? provider) {
    _ref.read(providersProvider.notifier).setProvider(provider);
  }

  Future<void> updateProviders() async {
    _ref.read(providersProvider.notifier).value = await coreController
        .getExternalProviders();
  }

  Future<String> updateProvider(
    ExternalProvider provider, {
    bool showLoading = false,
  }) async {
    try {
      if (showLoading) {
        _ref.read(isUpdatingProvider(provider.updatingKey).notifier).value =
            true;
      }
      final message = await coreController.updateExternalProvider(
        providerName: provider.name,
      );
      if (message.isNotEmpty) return message;
      setProvider(await coreController.getExternalProvider(provider.name));
      return '';
    } finally {
      _ref.read(isUpdatingProvider(provider.updatingKey).notifier).value =
          false;
    }
  }

  int addSortNum() {
    return _ref.read(sortNumProvider.notifier).add();
  }
}

extension SetupControllerExt on AppController {
  void fullSetup() {
    if (!_ref.read(initProvider)) {
      return;
    }
    _ref.read(delayDataSourceProvider.notifier).value = {};
    applyProfile(force: true);
    _ref.read(logsProvider.notifier).value = FixedList(500);
    _ref.read(requestsProvider.notifier).value = FixedList(500);
  }

  /// 根据连接状态切换主题色：已连接=青色，断开=恢复用户原主题色
  void _applyConnectionTheme(bool isStart) {
    final notifier = _ref.read(themeSettingProvider.notifier);
    notifier.update((state) {
      if (isStart) {
        // 记录首次连接前的主题色；从未设置过（null 跟随系统动态色）
        // 或已残留青色（旧版本误写盘）时，以默认粉米色兜底
        final current = state.primaryColor;
        _originalPrimaryColor ??=
            (current == null ||
                    current == connectedPrimaryColor ||
                    current == offlinePrimaryColor)
                ? defaultPrimaryColor
                : current;
        return state.copyWith(primaryColor: connectedPrimaryColor);
      }
      return state.copyWith(
        primaryColor: _originalPrimaryColor ?? defaultPrimaryColor,
      );
    });
  }

  Future<void> updateStatus(bool isStart, {bool isInit = false}) async {
    if (isStart) {
      // 重新连接时重置限额与 VIP 到期断开标记，保证新会话可再次触发
      _trafficLimitDisconnected = false;
      _freeTrafficLimitDisconnected = false;
      _vipExpiredDisconnected = false;
      if (!isInit) {
        final res = await tryStartCore(true);
        if (res) {
          _applyConnectionTheme(true);
          return;
        }
        if (!_ref.read(initProvider)) {
          return;
        }
        await globalState.handleStart([
          updateRunTime,
          updateTraffic,
          checkFreeProfileExpiry,
        ]);
        _applyConnectionTheme(true);
        applyProfileDebounce(force: true, silence: true);
      } else {
        globalState.needInitStatus = false;
        await applyProfile(
          force: true,
          preloadInvoke: () async {
            await globalState.handleStart([
              updateRunTime,
              updateTraffic,
              checkFreeProfileExpiry,
            ]);
          },
        );
        _applyConnectionTheme(true);
      }
    } else {
      await globalState.handleStop();
      _applyConnectionTheme(false);
      coreController.resetTraffic();
      _ref.read(trafficsProvider.notifier).clear();
      _ref.read(totalTrafficProvider.notifier).value = Traffic();
      _ref.read(runTimeProvider.notifier).value = null;
      addCheckIp();
      // 断连后再补报流量，不阻塞断开；上报失败下次仍会重试
      unawaited(reportTrafficUsage(force: true));
    }
  }

  Future<bool> needSetup() async {
    final profileId = _ref.read(currentProfileIdProvider);
    if (profileId == null) {
      return false;
    }
    final setupState = await _ref.read(setupStateProvider(profileId).future);
    return setupState.needSetup(globalState.lastSetupState) == true;
  }

  Future<void> updateConfigDebounce() async {
    debouncer.call(FunctionTag.updateConfig, () async {
      final success = await safeRun(() async {
        final updateParams = _ref.read(updateParamsProvider);
        final res = await _requestAdmin(updateParams.tun.enable);
        if (res.isError) {
          return false;
        }
        final realTunEnable = _ref.read(realTunEnableProvider);
        final message = await coreController.updateConfig(
          updateParams.copyWith.tun(enable: realTunEnable),
        );
        if (message.isNotEmpty) throw message;
        return true;
      });
      // 配置（含出站模式）已下发到内核后再检测 IP，避免国旗显示切换前的旧出口
      if (success == true) {
        addCheckIp();
      }
    });
  }

  void addCheckIp() {
    _ref.read(checkIpNumProvider.notifier).add();
  }

  void tryCheckIp() {
    final isTimeout = _ref.read(
      networkDetectionProvider.select(
        (state) => state.ipInfo == null && state.isLoading == false,
      ),
    );
    if (!isTimeout) {
      return;
    }
    _ref.read(checkIpNumProvider.notifier).add();
  }

  void applyProfileDebounce({bool silence = false, bool force = false}) {
    debouncer.call(FunctionTag.applyProfile, (silence, force) {
      applyProfile(silence: silence, force: force);
    }, args: [silence, force]);
  }

  void changeMode(Mode mode) {
    _ref
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith(mode: mode));
    if (mode == Mode.global) {
      updateCurrentGroupName(GroupName.GLOBAL.name);
    }
    // IP 检测由 updateConfigDebounce 在配置下发到内核后触发，
    // 避免此处过早检测到切换前的旧出口 IP
  }

  void autoApplyProfile() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      applyProfile();
    });
  }

  Future<void> applyProfile({
    bool silence = false,
    bool force = false,
    VoidCallback? preloadInvoke,
  }) async {
    if (!force && !await needSetup()) {
      return;
    }
    await loadingRun(
      () async {
        await _setupConfig(preloadInvoke);
        await updateGroups();
        await updateProviders();
      },
      silence: true,
      tag: !silence ? LoadingTag.proxies : null,
    );
  }

  Future<Map<String, dynamic>> getProfile({
    required SetupState setupState,
    required ClashConfig patchConfig,
  }) async {
    final profileId = setupState.profileId;
    if (profileId == null) {
      return {};
    }
    final defaultUA = globalState.packageInfo.ua;
    final networkVM2 = _ref.read(
      networkSettingProvider.select(
        (state) => VM2(state.appendSystemDns, state.routeMode),
      ),
    );
    final overrideDns = _ref.read(overrideDnsProvider);
    final appendSystemDns = networkVM2.a;
    final routeMode = networkVM2.b;
    final configMap = await coreController.getConfig(profileId);
    String? scriptContent;
    final List<Rule> addedRules = [];
    if (setupState.overwriteType == OverwriteType.script) {
      scriptContent = await setupState.script?.content;
    } else {
      addedRules.addAll(setupState.addedRules);
    }
    final realPatchConfig = patchConfig.copyWith(
      tun: patchConfig.tun.getRealTun(routeMode),
    );
    Map<String, dynamic> rawConfig = configMap;
    if (scriptContent?.isNotEmpty == true) {
      rawConfig = await globalState.handleEvaluate(scriptContent!, rawConfig);
    }
    final directory = await appPath.profilesPath;
    final res = makeRealProfileTask(
      MakeRealProfileState(
        profilesPath: directory,
        profileId: profileId,
        rawConfig: rawConfig,
        realPatchConfig: realPatchConfig,
        overrideDns: overrideDns,
        appendSystemDns: appendSystemDns,
        addedRules: addedRules,
        defaultUA: defaultUA,
      ),
    );
    return res;
  }

  Future<Map> getProfileWithId(int profileId) async {
    var res = {};
    try {
      final setupState = await _ref.read(setupStateProvider(profileId).future);
      final patchClashConfig = _ref.read(patchClashConfigProvider);
      res = await getProfile(
        setupState: setupState,
        patchConfig: patchClashConfig,
      );
    } catch (e) {
      globalState.showNotifier(e.toString());
    }
    return res;
  }

  Future<void> _setupConfig([VoidCallback? preloadInvoke]) async {
    commonPrint.log('setup ===>');
    var profile = _ref.read(currentProfileProvider);
    final nextProfile = await profile?.checkAndUpdateAndCopy();
    if (nextProfile != null) {
      profile = nextProfile;
      _ref.read(profilesProvider.notifier).put(nextProfile);
    }
    final patchConfig = _ref.read(patchClashConfigProvider);
    final res = await _requestAdmin(patchConfig.tun.enable);
    if (res.isError) {
      return;
    }
    final realTunEnable = _ref.read(realTunEnableProvider);
    final realPatchConfig = patchConfig.copyWith.tun(enable: realTunEnable);
    final setupState = await _ref.read(setupStateProvider(profile?.id).future);
    globalState.lastSetupState = setupState;
    if (system.isAndroid) {
      globalState.lastVpnState = _ref.read(vpnStateProvider);
      preferences.saveShareState(this.sharedState);
    }
    final config = await getProfile(
      setupState: setupState,
      patchConfig: realPatchConfig,
    );
    final configFilePath = await appPath.configFilePath;
    final yamlString = await encodeYamlTask(config);
    await File(configFilePath).safeWriteAsString(yamlString);
    // 订阅内核日志，TUN 启动失败等内核错误能进入日志并提示用户
    coreController.startLog();
    final message = await coreController.setupConfig(
      setupState: setupState,
      params: setupParams,
      preloadInvoke: preloadInvoke,
    );
    if (message.isNotEmpty) {
      throw message;
    }
    addCheckIp();
  }
}

extension CoreControllerExt on AppController {
  Future<void> _initCore() async {
    final isInit = await coreController.isInit;
    final version = _ref.read(versionProvider);
    if (!isInit) {
      await coreController.init(version);
    } else {
      await updateGroups();
    }
  }

  Future<void> _connectCore() async {
    _ref.read(coreStatusProvider.notifier).value = CoreStatus.connecting;
    final result = await Future.wait([
      coreController.preload(),
      Future.delayed(Duration(milliseconds: 300)),
    ]);
    final String message = result[0];
    if (message.isNotEmpty) {
      _ref.read(coreStatusProvider.notifier).value = CoreStatus.disconnected;
      if (_context.mounted) {
        _context.showNotifier(message);
      }
      return;
    }
    _ref.read(coreStatusProvider.notifier).value = CoreStatus.connected;
  }

  Future<Result<bool>> _requestAdmin(bool enableTun) async {
    final realTunEnable = _ref.read(realTunEnableProvider);
    commonPrint.log(
      'requestAdmin: enableTun=$enableTun realTunEnable=$realTunEnable',
    );
    if (enableTun != realTunEnable && realTunEnable == false) {
      if (_isAuthorizingTun) {
        return Result.error('');
      }
      _isAuthorizingTun = true;
      final AuthorizeCode code;
      try {
        code = await system.authorizeCore();
      } catch (e, s) {
        commonPrint.log(
          'requestAdmin: authorize exception=$e, $s',
          logLevel: LogLevel.warning,
        );
        _isAuthorizingTun = false;
        _handleTunAuthorizeFailed();
        return Result.error('');
      }
      _isAuthorizingTun = false;
      commonPrint.log('requestAdmin: authorize result=${code.name}');
      switch (code) {
        case AuthorizeCode.success:
          await restartCore();
          return Result.error('');
        case AuthorizeCode.none:
          break;
        case AuthorizeCode.error:
          enableTun = false;
          _handleTunAuthorizeFailed();
          break;
      }
    }
    _ref.read(realTunEnableProvider.notifier).value = enableTun;
    return Result.success(enableTun);
  }

  void _handleTunAuthorizeFailed() {
    final patchClashConfig = _ref.read(patchClashConfigProvider);
    if (patchClashConfig.tun.enable) {
      _ref
          .read(patchClashConfigProvider.notifier)
          .update((state) => state.copyWith.tun(enable: false));
    }
    if (!_ref.read(networkSettingProvider).systemProxy) {
      _ref
          .read(networkSettingProvider.notifier)
          .update((state) => state.copyWith(systemProxy: true));
    }
  }

  Future<void> restartCore([bool start = false]) async {
    _ref.read(coreStatusProvider.notifier).value = CoreStatus.disconnected;
    await coreController.shutdown(true);
    await _connectCore();
    await _initCore();
    if (start || _ref.read(isStartProvider)) {
      await updateStatus(true, isInit: true);
    } else {
      await applyProfile(force: true);
    }
  }

  Future<bool> tryStartCore([bool start = false]) async {
    if (coreController.isCompleted) {
      return false;
    }
    await restartCore(start);
    return true;
  }

  void handleCoreDisconnected() {
    _ref.read(coreStatusProvider.notifier).value = CoreStatus.disconnected;
  }
}

extension SystemControllerExt on AppController {
  Future<List<Package>> getPackages() async {
    if (_ref.read(isMobileViewProvider)) {
      await Future.delayed(commonDuration);
    }
    if (_ref.read(packagesProvider).isEmpty) {
      _ref.read(packagesProvider.notifier).value =
          await app?.getPackages() ?? [];
    }
    return _ref.read(packagesProvider);
  }

  Future<void> handleExit([bool needSave = false]) async {
    try {
      await Future.wait([
        if (needSave) preferences.saveConfig(savableConfig),
        if (macOS != null) macOS!.updateDns(true),
        if (proxy != null) proxy!.stopProxy(),
        if (tray != null) tray!.destroy(),
      ]);
      await coreController.destroy();
      commonPrint.log('exit');
    } finally {
      system.exit();
    }
  }

  Future<void> handleBackOrExit() async {
    if (_ref.read(backBlockProvider)) {
      return;
    }
    await handleExit();
  }

  Future<void> updateVisible() async {
    final visible = await window?.isVisible;
    if (visible != null && !visible) {
      window?.show();
    } else {
      window?.hide();
    }
  }

  void updateBrightness() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ref.read(systemBrightnessProvider.notifier).value =
          WidgetsBinding.instance.platformDispatcher.platformBrightness;
    });
  }

  void updateViewSize(Size size) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ref.read(viewSizeProvider.notifier).value = size;
    });
  }

  void initLink() {
    linkManager.initAppLinksListen((url) async {
      final res = await globalState.showMessage(
        title: '${appLocalizations.add}${appLocalizations.profile}',
        message: TextSpan(
          children: [
            TextSpan(text: appLocalizations.doYouWantToPass),
            TextSpan(
              text: ' $url ',
              style: TextStyle(
                color: _context.colorScheme.primary,
                decoration: TextDecoration.underline,
                decorationColor: _context.colorScheme.primary,
              ),
            ),
            TextSpan(
              text: '${appLocalizations.create}${appLocalizations.profile}',
            ),
          ],
        ),
      );

      if (res != true) {
        return;
      }
      addProfileFormURL(url);
    });
  }

  void updateTun() {
    _ref
        .read(patchClashConfigProvider.notifier)
        .update((state) => state.copyWith.tun(enable: !state.tun.enable));
  }

  /// TUN 与系统代理二选一：勾选走 TUN，取消则回到系统代理
  Future<void> changeTunMode(bool enable) async {
    final patchClashConfigNotifier = _ref.read(
      patchClashConfigProvider.notifier,
    );
    final networkSettingNotifier = _ref.read(networkSettingProvider.notifier);
    if (enable) {
      networkSettingNotifier.update(
        (state) => state.copyWith(systemProxy: false),
      );
      patchClashConfigNotifier.update(
        (state) => state.copyWith(
          tun: state.tun.copyWith(enable: true),
          // TUN 会劫持 any:53，内核 DNS 必须开启，否则开启后无法解析域名
          dns: state.dns.copyWith(enable: true),
        ),
      );
      // updateConfig 不包含 DNS 配置，需完整下发配置才能让 DNS 生效
      debouncer.cancel(FunctionTag.updateConfig);
      await applyProfile(force: true);
      // Windows 上内核若没能创建出 TUN 网卡（权限不足/创建失败），界面仍显示 TUN
      // 且系统代理已关闭，会表现为"开着 TUN 但整机没网且无报错"。这里校验网卡，
      // 不存在则回滚到系统代理并提示，避免断网。
      var device = _ref.read(patchClashConfigProvider).tun.device;
      if (system.isWindows && device.isNotEmpty) {
        for (var attempt = 0;; attempt++) {
          await Future.delayed(const Duration(milliseconds: 500));
          if (await _hasWindowsAdapter(device)) {
            break;
          }
          if (attempt >= 1) {
            commonPrint.log(
              'changeTunMode: tun adapter($device) not found, rollback to system proxy',
              logLevel: LogLevel.warning,
            );
            await _rollbackWindowsTun(patchClashConfigNotifier,
                networkSettingNotifier);
            return;
          }
          // wintun 的网卡 GUID 由设备名 md5 确定性生成，若系统残留同名僵尸设备
          // （多为之前 TUN 创建失败遗留），每次都会以相同 GUID 撞车，报
          // "The device is not ready for use"。换一个设备名即换新 GUID 绕开残留设备
          final newDevice = _nextWindowsTunDeviceName(device);
          commonPrint.log(
            'changeTunMode: tun adapter($device) not found, retry with new device name $newDevice',
            logLevel: LogLevel.warning,
          );
          patchClashConfigNotifier.update(
            (state) => state.copyWith.tun(device: newDevice),
          );
          await applyProfile(force: true);
          device = newDevice;
        }
        // 网卡已建但流量不通时（路由回环/DNS 异常等），curl 走系统路由（TUN）
        // 不受应用代理影响，探测失败则回滚到系统代理，保证用户始终有网
        var connected = await _probeWindowsTun();
        if (!connected) {
          await Future.delayed(const Duration(seconds: 1));
          connected = await _probeWindowsTun();
        }
        if (!connected) {
          commonPrint.log(
            'changeTunMode: tun connectivity check failed, rollback to system proxy',
            logLevel: LogLevel.warning,
          );
          // 记录 DNS / 纯 IP / 域名探针结果，便于从日志页定位是哪一层断了
          unawaited(_diagnoseWindowsTun());
          await _rollbackWindowsTun(patchClashConfigNotifier,
              networkSettingNotifier);
          return;
        }
      }
      return;
    }
    patchClashConfigNotifier.update(
      (state) => state.copyWith.tun(enable: false),
    );
    networkSettingNotifier.update((state) => state.copyWith(systemProxy: true));
  }

  Future<void> _rollbackWindowsTun(
    PatchClashConfig patchClashConfigNotifier,
    NetworkSetting networkSettingNotifier,
  ) async {
    patchClashConfigNotifier.update(
      (state) => state.copyWith(tun: state.tun.copyWith(enable: false)),
    );
    networkSettingNotifier.update(
      (state) => state.copyWith(systemProxy: true),
    );
    await applyProfile(force: true);
    globalState.showNotifier(appLocalizations.tunStartFailed);
  }

  /// 生成下一个 TUN 设备名：尾部 -N 递增（Phantom → Phantom-2 → Phantom-3），
  /// 新设备名对应 wintun 新的确定性 GUID，用于绕开系统残留的僵尸网卡
  String _nextWindowsTunDeviceName(String device) {
    final match = RegExp(r'-(\d+)$').firstMatch(device);
    if (match == null) {
      return '$device-2';
    }
    final next = int.parse(match.group(1)!) + 1;
    return '${device.substring(0, match.start)}-$next';
  }

  Future<bool> _hasWindowsAdapter(String device) async {
    try {
      final result = await Process.run('ipconfig', []);
      return result.stdout.toString().contains(device);
    } catch (_) {
      return true;
    }
  }

  /// curl 走系统路由（TUN 模式下即 TUN 网卡），不读取应用代理设置；
  /// 返回 false 表示 TUN 链路不通。系统没有 curl 时跳过检测视为通过。
  Future<bool> _probeWindowsTun() async {
    try {
      final result = await Process.run('curl', [
        '-sS',
        '-m',
        '8',
        '-o',
        'NUL',
        'https://www.gstatic.com/generate_204',
      ]);
      return result.exitCode == 0;
    } catch (_) {
      return true;
    }
  }

  /// Windows TUN 自检：DNS 解析、纯 IP 连通、域名连通三个探针，
  /// 结果写入应用日志页（tun diag 前缀），用于定位路由 / DNS / 出站哪一层断了
  Future<void> _diagnoseWindowsTun() async {
    Future<void> run(String name, String executable, List<String> arguments) async {
      try {
        final result = await Process.run(executable, arguments);
        commonPrint.log(
          'tun diag $name: exit=${result.exitCode} '
          'out=${result.stdout.toString().trim()} '
          'err=${result.stderr.toString().trim()}',
          logLevel: LogLevel.warning,
        );
      } catch (e) {
        commonPrint.log('tun diag $name failed: $e', logLevel: LogLevel.warning);
      }
    }

    await run('dns', 'nslookup', ['www.baidu.com']);
    await run('ip', 'curl', ['-sS', '-m', '8', '-o', 'NUL', 'http://1.1.1.1']);
    await run('domain', 'curl', ['-sS', '-m', '8', 'https://ipwho.is']);
  }

  void updateSystemProxy() {
    _ref
        .read(networkSettingProvider.notifier)
        .update((state) => state.copyWith(systemProxy: !state.systemProxy));
  }

  void updateAutoLaunch() {
    _ref
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(autoLaunch: !state.autoLaunch));
  }

  Future<void> updateTray() async {
    tray?.update(
      trayState: _ref.read(trayStateProvider),
      traffic: _ref.read(
        trafficsProvider.select((state) => state.list.safeLast(Traffic())),
      ),
    );
  }

  Future<void> updateLocalIp() async {
    _ref.read(localIpProvider.notifier).value = null;
    await Future.delayed(commonDuration);
    _ref.read(localIpProvider.notifier).value = await utils.getLocalIpAddress();
  }
}

extension BackupControllerExt on AppController {
  Future<void> shakingStore() async {
    final profileIds = _ref.read(
      profilesProvider.select((state) => state.map((item) => item.id)),
    );
    final scriptIds = await _ref.read(
      scriptsProvider.future.select(
        (state) async => (await state).map((item) => item.id),
      ),
    );
    final pathsToDelete = await shakingProfileTask(VM2(profileIds, scriptIds));
    if (pathsToDelete.isNotEmpty) {
      final deleteFutures = pathsToDelete.map((path) async {
        try {
          final res = await coreController.deleteFile(path);
          if (res.isNotEmpty) {
            throw res;
          }
        } catch (e) {
          rethrow;
        }
      });

      await Future.wait(deleteFutures);
    }
  }

  Future<String> backup() async {
    final profileFileNames = _ref.read(
      profilesProvider.select((state) => state.map((item) => item.fileName)),
    );
    final scriptFileNames = await _ref.read(
      scriptsProvider.future.select(
        (state) async => (await state).map((item) => item.fileName),
      ),
    );
    final configMap = _ref.read(configProvider).toJson();
    configMap['version'] = await preferences.getVersion();
    return await backupTask(configMap, [
      ...profileFileNames,
      ...scriptFileNames,
    ]);
  }

  Future<void> restore(RestoreOption option) async {
    final restoreDirPath = await appPath.restoreDirPath;
    final restoreDir = Directory(restoreDirPath);
    final restoreStrategy = _ref.read(
      appSettingProvider.select((state) => state.restoreStrategy),
    );
    final isOverride = restoreStrategy == RestoreStrategy.override;
    try {
      final migrationData = await restoreTask();
      if (!await restoreDir.exists()) {
        throw appLocalizations.restoreException;
      }
      await database.restore(
        migrationData.profiles,
        migrationData.scripts,
        migrationData.rules,
        migrationData.links,
        isOverride: isOverride,
      );
      final configMap = migrationData.configMap;
      if (option == RestoreOption.onlyProfiles || configMap == null) {
        return;
      }
      final config = Config.fromJson(configMap);
      _ref.read(patchClashConfigProvider.notifier).value =
          config.patchClashConfig;
      _ref.read(appSettingProvider.notifier).value = config.appSettingProps;
      _ref.read(currentProfileIdProvider.notifier).value =
          config.currentProfileId;
      _ref.read(davSettingProvider.notifier).value = config.davProps;
      _ref.read(themeSettingProvider.notifier).value = config.themeProps;
      _ref.read(windowSettingProvider.notifier).value = config.windowProps;
      _ref.read(vpnSettingProvider.notifier).value = config.vpnProps;
      _ref.read(proxiesStyleSettingProvider.notifier).value =
          config.proxiesStyleProps;
      _ref.read(overrideDnsProvider.notifier).value = config.overrideDns;
      _ref.read(networkSettingProvider.notifier).value = config.networkProps;
      _ref.read(hotKeyActionsProvider.notifier).value = config.hotKeyActions;
      return;
    } finally {
      await restoreDir.safeDelete(recursive: true);
    }
  }
}

extension BackBlockControllExt on AppController {
  void backBlock() {
    _ref.read(backBlockProvider.notifier).value = true;
  }

  void unBackBlock() {
    _ref.read(backBlockProvider.notifier).value = false;
  }
}

extension StoreControllerExt on AppController {
  void savePreferencesDebounce() {
    debouncer.call(FunctionTag.savePreferences, () async {
      await preferences.saveConfig(savableConfig);
    });
  }

  Future handleClear() async {
    await preferences.clearPreferences();
    commonPrint.log('clear preferences');
    await database.close();
    await File(await appPath.databasePath).safeDelete(recursive: true);
    final homeDir = Directory(await appPath.profilesPath);
    await for (final file in homeDir.list(recursive: true)) {
      await coreController.deleteFile(file.path);
    }
    await preferences.clearPreferences();
    handleExit(false);
  }
}

extension CommonControllerExt on AppController {
  void toPage(PageLabel pageLabel) {
    _ref.read(currentPageLabelProvider.notifier).value = pageLabel;
  }

  void toProfiles() {
    toPage(PageLabel.profiles);
  }

  void updateStart() {
    updateStatus(!_ref.read(isStartProvider));
  }

  void updateSpeedStatistics() {
    _ref
        .read(appSettingProvider.notifier)
        .update((state) => state.copyWith(showTrayTitle: !state.showTrayTitle));
  }

  void updateMode() {
    _ref.read(patchClashConfigProvider.notifier).update((state) {
      final index = Mode.values.indexWhere((item) => item == state.mode);
      if (index == -1) {
        return null;
      }
      final nextIndex = index + 1 > Mode.values.length - 1 ? 0 : index + 1;
      return state.copyWith(mode: Mode.values[nextIndex]);
    });
  }

  void updateRunTime() {
    final startTime = globalState.startTime;
    if (startTime != null) {
      final startTimeStamp = startTime.millisecondsSinceEpoch;
      final nowTimeStamp = DateTime.now().millisecondsSinceEpoch;
      _ref.read(runTimeProvider.notifier).value = nowTimeStamp - startTimeStamp;
    } else {
      _ref.read(runTimeProvider.notifier).value = null;
    }
  }

  /// 统一重置本地流量计数：内核累计、服务端快照、历史缓存与未上报增量。
  Future<void> resetTrafficCounters() async {
    coreController.resetTraffic();
    _ref.read(trafficsProvider.notifier).clear();
    _ref.read(totalTrafficProvider.notifier).value = Traffic();
    syncedTraffic.value = null;
    unsyncedTraffic.value = const Traffic();
    await preferences.setCachedTotalUpTraffic(null);
    await preferences.setCachedTotalDownTraffic(null);
    await _ref.read(cachedTrafficProvider.notifier).reload();
  }

  Future<void> updateTraffic() async {
    // 已断开连接时不再采集流量，防止定时任务残留导致状态反复刷新
    if (_ref.read(runTimeProvider) == null) return;
    // 规则模式下命中 DIRECT 的流量不算作代理流量，只统计走代理节点的部分；
    // 全局模式下所有流量都走代理，统计全部；direct 模式保持用户设置。
    final mode = _ref.read(patchClashConfigProvider.select((state) => state.mode));
    final onlyStatisticsProxy = switch (mode) {
      Mode.rule => true,
      Mode.global => false,
      Mode.direct => _ref.read(
          appSettingProvider.select((state) => state.onlyStatisticsProxy),
        ),
    };
    final traffic = await coreController.getTraffic(onlyStatisticsProxy);
    _ref.read(trafficsProvider.notifier).addTraffic(traffic);
    final current = await coreController.getTotalTraffic(onlyStatisticsProxy);
    final previous = _ref.read(totalTrafficProvider);
    var trafficReset = false;
    // 只把本次核心运行的增量并入历史流量缓存（跨重启累计），避免重复计数
    if (previous.up > 0 || previous.down > 0) {
      final deltaUp = (current.up - previous.up)
          .clamp(0, double.infinity)
          .toDouble();
      final deltaDown = (current.down - previous.down)
          .clamp(0, double.infinity)
          .toDouble();
      if (deltaUp > 0 || deltaDown > 0) {
        final delta = Traffic(up: deltaUp, down: deltaDown);
        if (_isFreeProfileActive) {
          // 免费节点流量只做本地每日统计，不上报、不计入 VIP 月流量
          await addFreeDailyTraffic(delta);
        } else {
          await _ref.read(cachedTrafficProvider.notifier).addTraffic(delta);
          // 本地新增但尚未上报的流量，参与周期限额的实时判断
          final unsynced = unsyncedTraffic.value;
          unsyncedTraffic.value = Traffic(
            up: unsynced.up + deltaUp,
            down: unsynced.down + deltaDown,
          );
          // 服务端快照 + 本次尚未上报的增量，保证卡片实时
          final synced = syncedTraffic.value;
          if (synced != null) {
            syncedTraffic.value = Traffic(
              up: synced.up + deltaUp,
              down: synced.down + deltaDown,
            );
          }
        }
        trafficReset = await reportTrafficUsage();
      }
    }
    if (!trafficReset) {
      _ref.read(totalTrafficProvider.notifier).value = current;
    }
    await _handleTrafficLimit();
    await _handleFreeTrafficLimit();
    await _handleVipExpiry();
  }

  bool get _isFreeProfileActive {
    final profileId = _ref.read(currentProfileIdProvider);
    final freeLabel = appLocalizations.freeNodes;
    return _ref.read(profilesProvider).any(
          (profile) =>
              profile.id == profileId &&
              (profile.url.contains('/free/clash') ||
                  profile.label == freeLabel),
        );
  }

  /// 免费节点每日 100MB 用完后：VIP 未过期且仍有流量则切到 VIP 节点，否则断开。
  Future<void> _handleFreeTrafficLimit() async {
    if (_freeTrafficLimitDisconnected) return;
    if (_ref.read(runTimeProvider) == null) return;
    if (!_isFreeProfileActive) return;
    await ensureFreeDailyTrafficDay();
    if (freeDailyTrafficBytes.value < freeDailyTrafficLimitBytes) return;
    if (await _hasValidVipQuota()) {
      final vipLabel = appLocalizations.vipNodes;
      final vipProfile = _ref
          .read(profilesProvider)
          .where(
            (profile) =>
                profile.url.contains('/vip/clash') ||
                profile.label == vipLabel,
          )
          .firstOrNull;
      if (vipProfile != null) {
        _ref.read(currentProfileIdProvider.notifier).value = vipProfile.id;
        globalState.showMessage(
          title: appLocalizations.tip,
          message: TextSpan(
            text: appLocalizations.freeTrafficSwitchedToVip,
          ),
        );
        return;
      }
    }
    _freeTrafficLimitDisconnected = true;
    commonPrint.log(
      'free daily traffic limit reached, disconnect',
      logLevel: LogLevel.warning,
    );
    await updateStatus(false);
    globalState.showMessage(
      title: appLocalizations.tip,
      message: TextSpan(text: appLocalizations.freeTrafficLimitReached),
    );
  }

  Future<bool> _hasValidVipQuota() async {
    final expireDate = parseServerDate(await preferences.getVExpireDate());
    if (expireDate == null || !expireDate.isAfter(DateTime.now())) {
      return false;
    }
    return cycleTrafficUsed < cycleTrafficLimit;
  }

  /// VIP 到期后自动断开连接（只触发一次，重新连接时重置）
  Future<void> _handleVipExpiry() async {
    if (_vipExpiredDisconnected) return;
    if (_ref.read(runTimeProvider) == null) return;
    final expireStr = await preferences.getVExpireDate();
    if (expireStr == null || expireStr.isEmpty) return;
    final expireDate = parseServerDate(expireStr);
    if (expireDate == null || !expireDate.isBeforeNow) return;
    // 只在当前使用 VIP 订阅时断开，切回免费节点后不受 VIP 到期影响
    final profileId = _ref.read(currentProfileIdProvider);
    final currentProfile = _ref
        .read(profilesProvider)
        .where((p) => p.id == profileId)
        .firstOrNull;
    if (currentProfile == null ||
        !currentProfile.url.contains('/vip/clash')) {
      return;
    }
    _vipExpiredDisconnected = true;
    commonPrint.log('vip expired, disconnect', logLevel: LogLevel.warning);
    await updateStatus(false);
    await removeVipProfiles();
    _ref.invalidate(phantomHomeProvider);
    globalState.showMessage(
      title: appLocalizations.tip,
      message: TextSpan(text: appLocalizations.vipExpiredAutoDisconnect),
    );
  }

  /// 上报本机累计流量（服务端按设备差值汇总），默认 3 小时一次
  Future<bool> reportTrafficUsage({bool force = false}) async {
    final now = DateTime.now();
    if (!force &&
        _lastTrafficReportAt != null &&
        now.difference(_lastTrafficReportAt!) < const Duration(hours: 3)) {
      return false;
    }
    final cached = _ref.read(cachedTrafficProvider);
    final data = await request.reportTraffic(up: cached.up, down: cached.down);
    // 失败也记录时间，避免网络异常时每秒重试；下次 force 时会立即重试
    _lastTrafficReportAt = now;
    if (data == null) return false;
    // 服务端已计入本次上报，本地未上报增量清零，并以服务端周期用量为基准
    unsyncedTraffic.value = const Traffic();
    final expireDate = parseServerDate(await preferences.getVExpireDate());
    syncCycleUsage(
      data,
      valid: expireDate?.isAfter(DateTime.now()) ?? false,
    );
    final quota = data['monthly_quota'];
    if (quota is num) {
      await applyMonthlyQuota(quota);
    }
    // 月周期重置时服务端同时清零设备累计，客户端也要重置内核基线，
    // 否则下一次上报会把旧累计当成新流量重复计入。
    if (data['traffic_reset'] == true) {
      await resetTrafficCounters();
      return true;
    }
    final up = (data['up_total'] as num?)?.toDouble();
    final down = (data['down_total'] as num?)?.toDouble();
    if (up != null && down != null) {
      syncedTraffic.value = Traffic(up: up, down: down);
    }
    return false;
  }

  /// 流量达到限额时自动断开连接
  Future<void> _handleTrafficLimit() async {
    if (_trafficLimitDisconnected) return;
    if (_ref.read(runTimeProvider) == null) return;
    // 周期口径：服务端月配额已用 + 额外流量包已用 + 本地未上报增量
    final usedBytes = cycleTrafficUsed;
    final maxBytes = cycleTrafficLimit;
    if (maxBytes <= 0 || usedBytes < maxBytes) return;
    // 断开前先与服务端对一次数，避免周期边界或缓存偏差导致误断
    await reportTrafficUsage(force: true);
    if (cycleTrafficUsed < cycleTrafficLimit) return;
    _trafficLimitDisconnected = true;
    commonPrint.log(
      'traffic limit reached, disconnect',
      logLevel: LogLevel.warning,
    );
    await updateStatus(false);
    await removeVipProfiles();
    _ref.invalidate(phantomHomeProvider);
    globalState.showMessage(
      title: appLocalizations.tip,
      message: TextSpan(text: appLocalizations.trafficLimitAutoDisconnect),
    );
  }

  Future<T?> loadingRun<T>(
    FutureOr<T> Function() futureFunction, {
    String? title,
    required LoadingTag? tag,
    bool silence = false,
  }) async {
    return safeRun(
      futureFunction,
      silence: silence,
      title: title,
      onStart: () {
        if (tag == null) {
          return;
        }
        _ref.read(loadingProvider(tag).notifier).start();
      },
      onEnd: () {
        if (tag == null) {
          return;
        }
        _ref.read(loadingProvider(tag).notifier).stop();
      },
    );
  }

  Future<T?> safeRun<T>(
    FutureOr<T> Function() futureFunction, {
    String? title,
    VoidCallback? onStart,
    VoidCallback? onEnd,
    bool silence = true,
  }) async {
    try {
      if (onStart != null) {
        onStart();
      }
      final res = await futureFunction();
      return res;
    } catch (e, s) {
      commonPrint.log('$title ===> $e, $s', logLevel: LogLevel.warning);
      if (silence) {
        globalState.showNotifier(e.toString());
      } else {
        globalState.showMessage(
          title: title ?? appLocalizations.tip,
          message: TextSpan(text: e.toString()),
        );
      }
      return null;
    } finally {
      if (onEnd != null) {
        onEnd();
      }
    }
  }
}

final appController = AppController();
