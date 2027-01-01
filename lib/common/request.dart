import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/controller.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/cupertino.dart';

typedef TrafficDevice = ({
  String id,
  String name,
  double upTotal,
  double downTotal,
  String updatedAt,
});

Future<String> _currentDeviceName() async {
  final data = (await DeviceInfoPlugin().deviceInfo).data;
  for (final key in const [
    'modelName',
    'computerName',
    'hostName',
    'name',
    'model',
    'prettyName',
    'productName',
  ]) {
    final value = data[key]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return Platform.operatingSystem;
}

Future<String> _currentDeviceInfo() async {
  final data = (await DeviceInfoPlugin().deviceInfo).data;
  return json.encode(data);
}

class Request {
  static const _archMap = <Abi, String>{
    Abi.androidArm: 'armv7',
    Abi.androidArm64: 'arm64',
    Abi.androidX64: 'x64',
    Abi.macosArm64: 'arm64',
    Abi.macosX64: 'x64',
    Abi.windowsArm64: 'arm64',
    Abi.windowsX64: 'x64',
    Abi.linuxArm64: 'arm64',
    Abi.linuxX64: 'x64',
  };

  late final Dio dio;
  late final Dio _clashDio;
  late final Dio _directDio;
  String? userAgent;

  Request() {
    dio = Dio(BaseOptions(headers: {'User-Agent': browserUa}));
    _clashDio = Dio();
    _clashDio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        client.findProxy = (Uri uri) {
          client.userAgent = appController.ua;
          return FlClashHttpOverrides.handleFindProxy(uri);
        };
        return client;
      },
    );
    // 内置订阅必须直连：代理开启时旧节点可能已失效，走核心代理会拉不到最新订阅
    _directDio = Dio();
    _directDio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        client.findProxy = (_) => 'DIRECT';
        return client;
      },
    );
  }

  Future<Response<Uint8List>> getFileResponseForUrl(String url) async {
    final uri = Uri.tryParse(url);
    final isBuiltin = uri?.host == 'api.funbua.uk';
    final options = Options(
      responseType: ResponseType.bytes,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: isBuiltin ? {'Cache-Control': 'no-cache'} : null,
    );
    try {
      if (!isBuiltin) {
        return await _clashDio.get<Uint8List>(url, options: options);
      }
      // 当前节点不可用时走核心代理必定超时，直连并重试一次以应对偶发抖动
      DioException? lastError;
      for (var attempt = 0; attempt < 2; attempt++) {
        final requestUrl = uri!.replace(
          queryParameters: {
            ...uri.queryParameters,
            '_t': DateTime.now().millisecondsSinceEpoch.toString(),
          },
        ).toString();
        try {
          return await _directDio.get<Uint8List>(
            requestUrl,
            options: options,
          );
        } on DioException catch (e) {
          lastError = e;
          commonPrint.log(
            'getFileResponseForUrl direct attempt ${attempt + 1} error $e',
            logLevel: LogLevel.warning,
          );
        }
      }
      throw lastError!;
    } catch (e) {
      commonPrint.log('getFileResponseForUrl error ${e.toString()}');
      if (e is DioException) {
        if (e.type == DioExceptionType.unknown) {
          throw appLocalizations.unknownNetworkError;
        } else if (e.type == DioExceptionType.badResponse) {
          throw appLocalizations.networkException;
        }
        rethrow;
      }
      throw appLocalizations.unknownNetworkError;
    }
  }

  Future<Response<String>> getTextResponseForUrl(String url) async {
    final response = await _clashDio.get<String>(
      url,
      options: Options(responseType: ResponseType.plain),
    );
    return response;
  }

  Future<MemoryImage?> getImage(String url) async {
    if (url.isEmpty) return null;
    final response = await dio.get<Uint8List>(
      url,
      options: Options(responseType: ResponseType.bytes),
    );
    final data = response.data;
    if (data == null) return null;
    return MemoryImage(data);
  }

  Future<Map<String, dynamic>?> checkForUpdate() async {
    final version = globalState.packageInfo.version;
    final platform = Platform.operatingSystem;
    final arch = _archMap[Abi.current()] ?? '';
    try {
      final response = await dio.get(
        'https://api.funbua.uk/api/app/update',
        queryParameters: {
          'version': version,
          'platform': platform,
          'arch': arch,
        },
        options: Options(responseType: ResponseType.json),
      );
      if (response.statusCode != 200) return null;
      final data = response.data as Map<String, dynamic>;
      if (data['success'] != true || data['hasUpdate'] != true) return null;
      return data;
    } catch (e) {
      commonPrint.log('checkForUpdate failed', logLevel: LogLevel.warning);
      return null;
    }
  }

  /// 上报本机累计流量，服务端按设备差值汇总，返回账号维度用量快照。
  Future<Map<String, dynamic>?> reportTraffic({
    required double up,
    required double down,
  }) async {
    final username = await preferences.getUsername();
    final pToken = await preferences.getPToken();
    final vToken = await preferences.getVToken();
    if (username == null || username.isEmpty) return null;
    if (pToken == null && vToken == null) return null;
    try {
      final response = await dio.put(
        'https://api.funbua.uk/api/traffic/report',
        data: {
          'username': username,
          'p_token': pToken,
          'v_token': vToken,
          'device_id': await preferences.getReportDeviceId(username),
          'device_name': await _currentDeviceName(),
          'device_info': await _currentDeviceInfo(),
          'up_total': up,
          'down_total': down,
        },
        options: Options(responseType: ResponseType.json),
      );
      final data = response.data as Map<String, dynamic>;
      if (data['code'] != 200) return null;
      return data['data'] as Map<String, dynamic>?;
    } catch (e) {
      commonPrint.log('reportTraffic failed', logLevel: LogLevel.warning);
      return null;
    }
  }

  /// 读取指定账号下已上报过的设备列表；不传则使用当前登录账号
  Future<List<TrafficDevice>> getTrafficDevices({
    String? username,
    String? pToken,
    String? vToken,
  }) async {
    username ??= await preferences.getUsername();
    pToken ??= await preferences.getPToken();
    vToken ??= await preferences.getVToken();
    if (username == null || username.isEmpty) return const [];
    if (pToken == null && vToken == null) return const [];
    try {
      final response = await dio.post(
        'https://api.funbua.uk/api/traffic/devices',
        data: {
          'username': username,
          'p_token': pToken,
          'v_token': vToken,
        },
        options: Options(responseType: ResponseType.json),
      );
      final data = response.data as Map<String, dynamic>;
      if (data['code'] != 200) return const [];
      final payload = data['data'];
      final devices = payload is Map
          ? payload['devices'] as List<dynamic>? ?? const <dynamic>[]
          : const <dynamic>[];
      return devices
          .whereType<Map<String, dynamic>>()
          .map(
            (e) => (
              id: e['device_id']?.toString() ?? '',
              name: e['device_name']?.toString() ?? '',
              upTotal: (e['up_total'] as num?)?.toDouble() ?? 0,
              downTotal: (e['down_total'] as num?)?.toDouble() ?? 0,
              updatedAt: e['updated_at']?.toString() ?? '',
            ),
          )
          .where((e) => e.id.isNotEmpty)
          .toList();
    } catch (e) {
      commonPrint.log('getTrafficDevices failed', logLevel: LogLevel.warning);
      return const [];
    }
  }

  /// 当前设备未登记且账号设备数已达上限时返回 true
  Future<bool> isDeviceLimitExceeded({
    required String? username,
    required String? pToken,
    String? vToken,
    required int maxDevices,
  }) async {
    if (username == null || username.isEmpty) return false;
    // 登录校验发生在写入本地 username 之前，必须用待登录账号构造组合 ID，
    // 否则会拿旧账号的 ID 去比对新账号的设备列表。
    final deviceId = await preferences.getReportDeviceId(username);
    final devices = await getTrafficDevices(
      username: username,
      pToken: pToken,
      vToken: vToken,
    );
    return !devices.any((d) => d.id == deviceId) &&
        devices.length >= maxDevices;
  }

  final Map<String, IpInfo Function(Map<String, dynamic>)> _ipInfoSources = {
    'https://ipwho.is': IpInfo.fromIpWhoIsJson,
    'https://api.myip.com': IpInfo.fromMyIpJson,
    'https://ipapi.co/json': IpInfo.fromIpApiCoJson,
    'https://ident.me/json': IpInfo.fromIdentMeJson,
    'http://ip-api.com/json': IpInfo.fromIpAPIJson,
    'https://api.ip.sb/geoip': IpInfo.fromIpSbJson,
    'https://ipinfo.io/json': IpInfo.fromIpInfoIoJson,
  };

  Future<Result<IpInfo?>> checkIp({CancelToken? cancelToken}) async {
    var failureCount = 0;
    final token = cancelToken ?? CancelToken();
    final futures = _ipInfoSources.entries.map((source) async {
      final Completer<Result<IpInfo?>> completer = Completer();
      handleFailRes() {
        if (!completer.isCompleted && failureCount == _ipInfoSources.length) {
          completer.complete(Result.success(null));
        }
      }

      try {
        final future = dio
            .get<Map<String, dynamic>>(
              source.key,
              cancelToken: token,
              options: Options(responseType: ResponseType.json),
            )
            .timeout(const Duration(seconds: 10));
        future
            .then((res) {
              if (res.statusCode == HttpStatus.ok && res.data != null) {
                completer.complete(Result.success(source.value(res.data!)));
                return;
              }
              failureCount++;
              handleFailRes();
            })
            .catchError((e) {
              failureCount++;
              if (e is DioException && e.type == DioExceptionType.cancel) {
                completer.complete(Result.error('cancelled'));
              }
              handleFailRes();
            });
      } catch (e) {
        failureCount++;
        handleFailRes();
      }
      return completer.future;
    });
    try {
      final res = await Future.any(futures);
      token.cancel();
      return res;
    } catch (e) {
      token.cancel();
      return Result.success(null);
    }
  }

  Future<bool> pingHelper() async {
    try {
      final response = await dio
          .get(
            'http://$localhost:$helperPort/ping',
            options: Options(responseType: ResponseType.plain),
          )
          .timeout(const Duration(milliseconds: 2000));
      if (response.statusCode != HttpStatus.ok) {
        return false;
      }
      final data = response.data as String;
      final expected = globalState.coreSHA256;
      if (expected.isEmpty) {
        return data.isNotEmpty;
      }
      return data == expected;
    } catch (_) {
      return false;
    }
  }

  Future<bool> startCoreByHelper(String arg) async {
    try {
      final response = await dio
          .post(
            'http://$localhost:$helperPort/start',
            data: json.encode({'path': appPath.corePath, 'arg': arg}),
            options: Options(responseType: ResponseType.plain),
          )
          .timeout(const Duration(milliseconds: 2000));
      if (response.statusCode != HttpStatus.ok) {
        return false;
      }
      final data = response.data as String;
      if (data.isNotEmpty) {
        commonPrint.log(
          'startCoreByHelper failed: $data',
          logLevel: LogLevel.warning,
        );
      }
      return data.isEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> stopCoreByHelper() async {
    try {
      final response = await dio
          .post(
            'http://$localhost:$helperPort/stop',
            options: Options(responseType: ResponseType.plain),
          )
          .timeout(const Duration(milliseconds: 2000));
      if (response.statusCode != HttpStatus.ok) {
        return false;
      }
      final data = response.data as String;
      return data.isEmpty;
    } catch (_) {
      return false;
    }
  }
}

final request = Request();
