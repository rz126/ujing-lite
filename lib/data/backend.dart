import 'dart:convert';

import '../models/models.dart';
import 'api_client.dart';

abstract class AppBackend {
  String? get token;

  Future<String> sendCaptcha(String mobile);
  Future<AuthSession> login(String mobile, String captcha);

  Future<ScanOutcome> scan(String qrCode);
  Future<ProgramInfo> fetchPrograms(String deviceId, {String? qrCode, String? serviceSubjectId});

  /// 按经纬度查询附近的洗衣房（`GET stores/near`，原版参数名为 `lont`）。
  Future<List<NearbyStore>> nearbyStores({
    required double lat,
    required double lng,
    int page = 1,
    int size = 10,
    int scope = 2000,
  });

  /// 查询某家洗衣房下有哪些设备类型以及空闲数量。
  Future<List<StoreDeviceTag>> storeDeviceTags(String storeId);

  /// 某一机型暂无空闲时的预计等待分钟数。
  Future<int> fetchWaitTime({required String storeId, required int deviceTypeId});

  /// 按门店 + 设备类型获取程序信息；下单时由服务端安排一台同机型空闲机器。
  Future<ProgramInfo> fetchProgramsByStore({required String storeId, required int deviceTypeId});
  Future<WashOrder> createOrder({
    required ProgramInfo info,
    required WashProgram program,
    required Map<String, LiquidOption> liquids,
  });

  Future<WashOrder> fetchOrder(String orderId);
  Future<List<WashOrder>> runningOrders();
  Future<List<WashOrder>> historyOrders({required int page, required int size});

  Future<List<PaymentChannel>> paymentMethods({
    required String orderId,
    String? serviceSubjectId,
    String? deviceId,
  });
  Future<PayRequest> payArguments({
    required String orderId,
    required String channel,
    String? serviceSubjectId,
    String? deviceId,
  });

  Future<void> startOrder(String orderId);
  Future<void> stopOrder(String orderId);
  Future<void> cancelOrder(String orderId);
}

class LiveBackend implements AppBackend {
  final UjingApiClient api;

  LiveBackend({String? token}) : api = UjingApiClient() {
    api.token = token;
  }

  @override
  String? get token => api.token;

  @override
  Future<String> sendCaptcha(String mobile) async {
    await api.send('GET', 'captcha', query: {'mobile': mobile}, withAuth: false);
    return '验证码已发送';
  }

  @override
  Future<AuthSession> login(String mobile, String captcha) async {
    final env = await api.send(
      'POST',
      'login',
      body: {'mobile': mobile, 'captcha': captcha},
      withAuth: false,
    );
    final data = env.data is Map ? asMap(env.data) : <String, dynamic>{};
    String? token = _extractToken(data);
    if (token == null) {
      final headerAuth = env.headers['authorization'] ?? env.headers['x-auth-token'] ?? env.headers['token'];
      if (headerAuth != null && headerAuth.isNotEmpty) {
        token = headerAuth.replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '');
      }
    }
    if (token == null || token.isEmpty) {
      throw ApiException('登录成功，但响应中未找到访问凭证，请稍后重试');
    }
    // 后续所有请求都要带 Authorization: Bearer <JWT>，登录成功后立即写回客户端。
    api.token = token;
    final payload = _jwtPayload(token);
    final user = asMap(data['userInfo'] ?? data['user'] ?? data['appUserInfo'] ?? const {});
    final tokenMobile = _firstNonEmpty([
      asString(payload['name']),
      asString(payload['mobile']),
      asString(payload['phone']),
      asString(user['mobile']),
      asString(user['phone']),
      mobile,
    ]);
    final exp = asInt(payload['exp']);
    return AuthSession(
      token: token,
      mobile: tokenMobile ?? mobile,
      userId: asString(payload['id'] ?? user['id'] ?? data['id']),
      appUserId: asString(payload['appUserId'] ?? user['appUserId'] ?? data['appUserId']),
      nickname: asString(user['nickName'] ?? user['nickname'] ?? user['name']),
      expiresAt: exp != null ? DateTime.fromMillisecondsSinceEpoch(exp * 1000) : null,
    );
  }

  String? _firstNonEmpty(List<String?> vals) {
    for (final v in vals) {
      if (v != null && v.trim().isNotEmpty) return v.trim();
    }
    return null;
  }

  String? _extractToken(dynamic data) {
    const keys = ['token', 'accessToken', 'access_token', 'appToken', 'authorization', 'jwt', 'idToken'];
    if (data is Map) {
      for (final k in keys) {
        final v = _extractToken(data[k]);
        if (v != null) return v;
      }
      for (final v in data.values) {
        final found = _extractToken(v);
        if (found != null) return found;
      }
    } else if (data is List) {
      for (final v in data) {
        final found = _extractToken(v);
        if (found != null) return found;
      }
    } else if (data is String) {
      final s = data.trim().replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '');
      if (s.isEmpty) return null;
      final parts = s.split('.');
      if (parts.length == 3 && s.startsWith('eyJ')) return s;
      if (s.length > 24 && !s.contains(' ')) return s;
    }
    return null;
  }

  Map<String, dynamic> _jwtPayload(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return const {};
      final normalized = base64Url.normalize(parts[1]);
      final json = utf8.decode(base64Url.decode(normalized));
      final decoded = jsonDecode(json);
      return asMap(decoded);
    } catch (_) {
      return const {};
    }
  }

  @override
  Future<ScanOutcome> scan(String qrCode) async {
    final data = asMap(await api.post('devices/scanWasherCode', body: {'qrCode': qrCode}));
    final r = asMap(data['result'] ?? data['scanResult'] ?? data);
    if (r.isEmpty) {
      return const ScanOutcome(kind: ScanKind.error, message: '未识别到设备信息，请重新扫码');
    }
    final orderId = asString(r['orderId']);
    final createEnabled = asBool(r['createOrderEnabled']);
    final needSync = asBool(r['needSync']);
    final status = asInt(r['status']);
    final deviceId = asString(r['deviceId'] ?? r['id']);
    final reason = asString(r['reason']);

    // 蓝牙 / NB+BLE 双模机型（moduleType 1/4/5）同样走在线流程：
    // 下单 → 支付 → orders/{id}/control/start 在线开机，不在这里拦截。
    if (createEnabled) {
      final dev = CachedDevice.fromScan(r, qrCode: qrCode);
      return ScanOutcome(
        kind: ScanKind.ready,
        device: dev,
        deviceId: deviceId,
        message: needSync ? '设备状态同步中，已为你继续' : '',
        raw: r,
      );
    }

    if (orderId != null && orderId.isNotEmpty) {
      final dev = deviceId != null && deviceId.isNotEmpty ? CachedDevice.fromScan(r, qrCode: qrCode) : null;
      return ScanOutcome(
        kind: ScanKind.pendingOrder,
        device: dev,
        deviceId: deviceId,
        orderId: orderId,
        raw: r,
      );
    }

    final msg = reason ?? kScanBlockedReasons[status] ?? '这台设备暂时不可用，请换一台试试';
    return ScanOutcome(
      kind: ScanKind.blocked,
      message: msg,
      device: deviceId != null && deviceId.isNotEmpty ? CachedDevice.fromScan(r, qrCode: qrCode) : null,
      raw: r,
    );
  }

  @override
  Future<ProgramInfo> fetchPrograms(String deviceId, {String? qrCode, String? serviceSubjectId}) async {
    final data = asMap(await api.get('app/washer/devices/program/info', query: {'deviceId': deviceId}));
    if (data.isEmpty) {
      throw ApiException('未获取到这台洗衣机的程序信息');
    }
    final info = ProgramInfo.fromJson(data);
    if (info.deviceId.isEmpty) {
      throw ApiException('设备信息不完整，请重新扫码');
    }
    return info;
  }

  @override
  Future<List<NearbyStore>> nearbyStores({
    required double lat,
    required double lng,
    int page = 1,
    int size = 10,
    int scope = 2000,
  }) async {
    final data = await api.get('stores/near', query: {
      'lat': lat,
      'lont': lng,
      'page': page,
      'size': size,
      'scope': scope,
      'mode': 'BA',
    });
    final raw = data is Map ? (data['storeList'] ?? data['stores'] ?? data['list']) : data;
    if (raw is! List) return const [];
    return raw.map((e) => NearbyStore.fromJson(asMap(e))).where((s) => s.id.isNotEmpty).toList();
  }

  @override
  Future<List<StoreDeviceTag>> storeDeviceTags(String storeId) async {
    final data = asMap(await api.get('app/washer/store/info', query: {'storeId': storeId}));
    final tags = asMapList(data['deviceTags']).map(StoreDeviceTag.fromJson).toList();
    if (tags.isEmpty) return tags;
    return Future.wait(tags.map((tag) async {
      if (tag.idleNum > 0) return tag;
      try {
        final wait = await fetchWaitTime(storeId: storeId, deviceTypeId: tag.deviceTypeId);
        return tag.copyWith(waitTime: wait);
      } catch (_) {
        return tag;
      }
    }));
  }

  @override
  Future<int> fetchWaitTime({required String storeId, required int deviceTypeId}) async {
    final data = asMap(await api.get('app/washer/store/waitTime', query: {
      'storeId': storeId,
      'deviceTypeId': deviceTypeId,
    }));
    return asInt(data['waitTime']) ?? 0;
  }

  @override
  Future<ProgramInfo> fetchProgramsByStore({required String storeId, required int deviceTypeId}) async {
    final data = asMap(await api.get('app/washer/devices/program/info', query: {
      'storeId': storeId,
      'deviceTypeId': deviceTypeId,
    }));
    if (data.isEmpty) {
      throw ApiException('未获取到这家洗衣房的程序信息');
    }
    final info = ProgramInfo.fromJson(data);
    if (info.storeId.isEmpty) {
      throw ApiException('设备信息不完整，请稍后重试');
    }
    return info;
  }

  @override
  Future<WashOrder> createOrder({
    required ProgramInfo info,
    required WashProgram program,
    required Map<String, LiquidOption> liquids,
  }) async {
    final body = <String, dynamic>{
      'type': info.type,
      'deviceTypeId': info.deviceTypeId,
      'deviceId': info.deviceId,
      'deviceWashModelId': program.workModelId,
      'storeId': info.storeId,
    };
    liquids.forEach((key, option) {
      if (option.id.isNotEmpty) body[key] = int.tryParse(option.id) ?? option.id;
    });
    final data = asMap(await api.post('orders/create', body: body));
    final orderId = asString(data['orderId'] ?? data['id']);
    if (orderId == null || orderId.isEmpty) {
      throw ApiException(asString(data['message']) ?? '下单失败，请稍后重试');
    }
    final now = DateTime.now();
    return WashOrder(
      orderId: orderId,
      status: 10,
      deviceId: info.deviceId,
      deviceNo: info.deviceNo,
      deviceTypeId: info.deviceTypeId,
      deviceTypeName: info.deviceTypeName,
      storeId: info.storeId,
      storeName: info.storeName,
      storeMobile: info.storeMobile,
      serviceSubjectId: info.serviceSubjectId,
      moduleType: info.moduleType,
      type: info.type,
      deviceWashModelId: program.workModelId,
      programName: program.name,
      payPrice: program.price,
      addOnPrice: liquids.values.fold(0.0, (a, b) => a + b.effectivePrice),
      totalPrice: program.price + liquids.values.fold(0.0, (a, b) => a + b.effectivePrice),
      createdAt: now,
      payEndAt: now.add(const Duration(minutes: 2)),
      fetchedAt: now,
    );
  }

  @override
  Future<WashOrder> fetchOrder(String orderId) async {
    final data = asMap(await api.get('orders/$orderId/detail', query: {'additional': 'price'}));
    if (data.isEmpty) throw ApiException('未找到该订单');
    final parsed = WashOrder.fromJson(data);
    return parsed;
  }

  List<WashOrder> _parseOrders(dynamic data) {
    dynamic list = data;
    if (data is Map) {
      list = data['list'] ?? data['orders'] ?? data['records'] ?? data['content'] ?? data['data'] ?? const [];
    }
    if (list is! List) return const [];
    return list.map((e) => WashOrder.fromJson(asMap(e))).where((o) => o.orderId.isNotEmpty).toList();
  }

  @override
  Future<List<WashOrder>> runningOrders() async {
    return _parseOrders(await api.get('orders/running'));
  }

  @override
  Future<List<WashOrder>> historyOrders({required int page, required int size}) async {
    return _parseOrders(await api.get('orders/history', query: {'page': page, 'size': size}));
  }

  /// 把服务端返回的渠道名映射为本客户端能通过系统 SDK 拉起的规范渠道。
  ///
  /// 实测 `payment/methods` 返回的是 `alipayF2F`（不是 `alipay`）；
  /// 但 `payment/arguments?channel=alipay` 才会下发 App 支付 `orderInfo`，
  /// 因此这里统一归一为 `alipay`，请求参数时也使用规范名。
  String? _canonicalChannel(String c) {
    final l = c.toLowerCase();
    if (l.contains('alipay')) return 'alipay';
    return null;
  }

  @override
  Future<List<PaymentChannel>> paymentMethods({
    required String orderId,
    String? serviceSubjectId,
    String? deviceId,
  }) async {
    try {
      final q = <String, dynamic>{
        'include': 'alipay',
        'orderId': int.tryParse(orderId) ?? orderId,
        'creativeNumber': '',
      };
      if (serviceSubjectId != null && serviceSubjectId.isNotEmpty) {
        q['serviceSubjectId'] = serviceSubjectId;
      }
      if (deviceId != null && deviceId.isNotEmpty) q['deviceId'] = deviceId;
      final data = await api.get('payment/methods', query: q);
      final raw = data is Map ? (data['channels'] ?? data['list'] ?? data['methods']) : data;
      final list = raw is List ? raw.map((e) => PaymentChannel.fromJson(asMap(e))).toList() : <PaymentChannel>[];
      final supported = <PaymentChannel>[];
      final seen = <String>{};
      for (final c in list) {
        final canonical = _canonicalChannel(c.channel);
        if (canonical == null || !seen.add(canonical)) continue;
        supported.add(PaymentChannel(
          channel: canonical,
          name: '支付宝',
          isDefault: true,
          subtitle: c.subtitle,
        ));
      }
      if (supported.isNotEmpty) return supported;
    } on UnauthorizedException {
      rethrow;
    } catch (_) {
      // The methods endpoint is an optimization in the original app; fall back to
      // the channel this client can invoke through the system payment SDK.
    }
    return const [
      PaymentChannel(channel: 'alipay', name: '支付宝', isDefault: true),
    ];
  }

  @override
  Future<PayRequest> payArguments({
    required String orderId,
    required String channel,
    String? serviceSubjectId,
    String? deviceId,
  }) async {
    // 与原版 cashier 一致：红包 id 无可用红包时为数字 0（不能传空串，
    // 服务端会按 int64 解析并报 `parsing field "redPacketId"`）。
    final q = <String, dynamic>{
      'channel': channel,
      'orderId': orderId,
      'couponId': '',
      'isUseRedPacket': false,
      'redPacketId': 0,
      'alipayF2FNoAds': false,
      'branchType': 0,
      'jumpToAliMini': false,
      'payVersion': 1,
    };
    if (serviceSubjectId != null && serviceSubjectId.isNotEmpty) {
      q['serviceSubjectId'] = serviceSubjectId;
    }
    if (deviceId != null && deviceId.isNotEmpty) q['deviceId'] = deviceId;
    final data = asMap(await api.get('payment/arguments', query: q));
    if (data.isEmpty) throw ApiException('未获取到支付参数，请稍后重试');
    final payInfo = data['payInfo'] is Map ? asMap(data['payInfo']) : asMap(data['payInfo'] ?? data);
    final orderInfo = asString(payInfo['orderInfo'] ?? data['orderInfo'] ?? data['orderStr']);
    return PayRequest(channel: channel, orderId: orderId, orderInfo: orderInfo, payInfo: payInfo);
  }

  String? _controlError(dynamic data) {
    if (data is Map) {
      final m = asMap(data);
      if (m.containsKey('errorCode')) {
        final code = asInt(m['errorCode']);
        if (code != null && code != 0) {
          return asString(m['errorMessage'] ?? m['message']) ?? '设备暂未响应，请稍后重试';
        }
      }
    }
    return null;
  }

  @override
  Future<void> startOrder(String orderId) async {
    final data = await api.get('orders/$orderId/control/start');
    final err = _controlError(data);
    if (err != null) throw ApiException(err);
  }

  @override
  Future<void> stopOrder(String orderId) async {
    final data = await api.get('orders/$orderId/control/stop');
    final err = _controlError(data);
    if (err != null) throw ApiException(err);
  }

  @override
  Future<void> cancelOrder(String orderId) async {
    final data = await api.post('orders/$orderId/cancel', body: {'orderId': orderId});
    final err = _controlError(data);
    if (err != null) throw ApiException(err);
  }
}
