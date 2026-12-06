import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:fl_clash/application.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/p_token.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/database.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/widgets/user_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _user = TextEditingController();
  final _pwd = TextEditingController();
  bool _obscure = true;
  bool _loading = false;

  @override
  void dispose() {
    _user.dispose();
    _pwd.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final username = _user.text.trim();
    final password = _pwd.text;
    if (username.isEmpty || password.isEmpty) {
      _error(appLocalizations.loginEmptyFields);
      return;
    }

    setState(() => _loading = true);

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
        'https://api.immmor.com/api/login',
        data: {'username': username, 'password': password},
      );

      if (res.data['success'] == true) {
        final pToken = res.data['p_token'] as String?;
        if (pToken == null) {
          _error(appLocalizations.loginMissingToken);
          return;
        }
        final payload = decodePToken(pToken);
        if (payload == null) {
          _error(appLocalizations.loginTokenParseFailed);
          return;
        }
        final userInfo = payload['u'] as Map<String, dynamic>?;
        final username = userInfo?['username'] as String?;
        final vToken = userInfo?['v_token'] as String?;
        final vExpireDate = userInfo?['v_expire_date'] as String?;
        final balance = (userInfo?['balance'] as num?)?.toDouble();
        final monthlyQuota = userInfo?['monthly_quota'] as num?;
        final maxDevices = (res.data['max_devices'] as num?)?.toInt() ??
            (userInfo?['max_devices'] as num?)?.toInt() ??
            3;
        if (await request.isDeviceLimitExceeded(
          username: username,
          pToken: pToken,
          vToken: vToken,
          maxDevices: maxDevices,
        )) {
          _error(appLocalizations.deviceLimitReached(maxDevices));
          return;
        }
        await applyMonthlyQuota(monthlyQuota);
        await preferences.setLastLoginTime(DateTime.now());
        await preferences.setUsername(username);
        await preferences.setVToken(vToken);
        await preferences.setPToken(pToken);
        await preferences.setVExpireDate(vExpireDate);
        await syncVipStartDate(
          vExpireDate == null ? null : DateTime.tryParse(vExpireDate),
        );
        await preferences.setBalance(balance);
        await preferences.setPricePlan(
          (payload['p'] as Map<String, dynamic>?)?.cast<String, dynamic>(),
        );

        // 切换账号：加载新账号自己的签到状态与已用流量
        final container = globalState.container;
        if (container != null) {
          await reloadAccountScopedCache(container);
        }

        if (mounted) {
          runApp(
            UncontrolledProviderScope(
              container: globalState.container!,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                scrollBehavior: HiddenBarScrollBehavior(),
                home: const Application(),
              ),
            ),
          );
          
          // 延迟添加订阅，等待应用初始化完成
          Future.delayed(const Duration(seconds: 2), () {
            _addSubscriptions(vToken, vExpireDate, username);
          });
        }
      } else {
        _error(res.data['message'] ?? appLocalizations.loginFailed);
      }
    } on DioException catch (e) {
      _error('${appLocalizations.networkError}: ${e.message}');
    } catch (e) {
      _error('${appLocalizations.loginError}$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addSubscriptions(String? vToken, String? vExpireDate, String? username) async {
    final container = globalState.container;
    if (container == null) return;

    // 先删除所有已有订阅
    _clearAllProfiles(container);

    // 判断是否是有效会员
    final isVip = vToken != null &&
        vToken.isNotEmpty &&
        vExpireDate != null &&
        DateTime.tryParse(vExpireDate)?.isAfter(DateTime.now()) == true;

    // 免费节点：所有用户都保存
    final freeProfile = await _addProfile(
      container,
      'https://api.immmor.com/free/clash?username=${Uri.encodeComponent(username ?? '')}',
      appLocalizations.freeNodes,
      !isVip,
    );
    // 会员：额外保存 VIP 节点并激活
    if (isVip) {
      final vipProfile = await _addProfile(
        container,
        'https://api.immmor.com/vip/clash?v=${Uri.encodeComponent(vToken)}',
        appLocalizations.vipNodes,
        true,
      );
      // VIP 订阅下载失败时回退到免费节点
      if (vipProfile == null && freeProfile != null) {
        container.read(currentProfileIdProvider.notifier).value =
            freeProfile.id;
      }
    }
  }

  void _clearAllProfiles(ProviderContainer container) {
    try {
      final profiles = container.read(profilesProvider);
      final notifier = container.read(profilesProvider.notifier);
      for (final profile in profiles) {
        notifier.del(profile.id);
      }
      // 清除当前选中的配置
      container.read(currentProfileIdProvider.notifier).value = null;
    } catch (e) {
      debugPrint('清除订阅失败: $e');
    }
  }

  Future<Profile?> _addProfile(ProviderContainer container, String url, String label, bool autoSelect) async {
    return addProfileDirect(container, url, label, autoSelect: autoSelect);
  }

  void _error(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SvgPicture.asset('assets/images/phantom.svg', width: 80, height: 80),
                  const SizedBox(height: 24),
                  Text(appName, style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 48),
                  TextField(
                    controller: _user,
                    decoration: InputDecoration(
                      labelText: appLocalizations.usernameLabel,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _pwd,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: appLocalizations.passwordLabel,
                      suffixIcon: IconButton(
                        icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    onSubmitted: (_) => _login(),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _loading ? null : _login,
                      child: _loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(appLocalizations.login),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () => exit(0),
                      child: Text(appLocalizations.exit),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
