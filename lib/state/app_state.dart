import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/toast.dart';
import '../data/api_client.dart';
import '../data/backend.dart';
import '../data/cache_store.dart';
import '../models/models.dart';
import '../services/payment_service.dart';

enum ThemePref { system, light, dark }

class AppState extends ChangeNotifier {
  AppState({CacheStore? cache}) : cache = cache ?? CacheStore();

  final CacheStore cache;

  bool booting = true;
  AuthSession? session;
  AppBackend? backend;
  ThemePref themePref = ThemePref.system;

  List<CachedDevice> devices = [];
  List<WashOrder> running = [];
  List<WashOrder> history = [];
  bool historyHasMore = true;
  bool historyLoading = false;
  bool historyFromCache = false;
  String? historyError;
  int _historyPage = 0;

  final Map<String, WashOrder> _orderCache = {};
  String? focusOrderId;
  String? activeOrderId;

  bool _connecting = false;
  Timer? _pollTimer;
  bool _tickBusy = false;
  bool _disposed = false;

  bool get loggedIn => session != null && backend != null;
  bool get connecting => _connecting;
  int get runningCount => running.where((o) => o.isActive).length;

  /// Order shown on the home page: focused order if still active, otherwise the
  /// most recent running order.
  WashOrder? get spotlightOrder {
    final f = focusOrderId != null ? _orderCache[focusOrderId!] : null;
    if (f != null && f.isActive) return f;
    for (final o in running) {
      if (o.isActive) return o;
    }
    return null;
  }

  WashOrder? orderFor(String id) => _orderCache[id];

  CachedDevice? deviceById(String? id) {
    if (id == null) return null;
    for (final d in devices) {
      if (d.deviceId == id) return d;
    }
    return null;
  }

  int get cachedHistoryCount => history.length;

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  ThemePref _parseTheme(String? s) {
    switch (s) {
      case 'light':
        return ThemePref.light;
      case 'dark':
        return ThemePref.dark;
      default:
        return ThemePref.system;
    }
  }

  Future<void> bootstrap() async {
    await cache.init();
    themePref = _parseTheme(cache.readTheme());
    devices = cache.readDevices();
    history = cache.readHistory();
    historyFromCache = history.isNotEmpty;
    final saved = cache.readSession();
    booting = false;
    if (saved != null && saved.token.isNotEmpty && !saved.isExpired) {
      session = saved;
      backend = LiveBackend(token: saved.token);
      activeOrderId = cache.readActiveOrder();
      focusOrderId = activeOrderId;
      _startPolling();
      _notify();
      unawaited(_bootRefresh());
    } else {
      if (saved != null) unawaited(cache.writeSession(null));
      _notify();
    }
  }

  Future<void> _bootRefresh() async {
    final id = activeOrderId;
    if (id != null) {
      final o = await openOrder(id, silent: true);
      if (o == null) {
        focusOrderId = null;
        activeOrderId = null;
        await cache.writeActiveOrder(null);
      }
    }
    await refreshRunning(silent: true);
    await loadHistory(reset: true, silent: true);
    _ensureRunningFallback();
  }

  void _ensureRunningFallback() {
    if (focusOrderId == null && running.isNotEmpty) {
      final first = running.firstWhere((o) => o.isActive, orElse: () => running.first);
      if (first.isActive) {
        focusOrderId = first.orderId;
        activeOrderId = first.orderId;
        _orderCache[first.orderId] = first;
        unawaited(cache.writeActiveOrder(first.orderId));
        _notify();
      }
    }
  }

  /// ---------- Auth ----------
  Future<String> requestCaptcha(String mobile) async {
    return LiveBackend().sendCaptcha(mobile);
  }

  Future<void> login({required String mobile, required String captcha}) async {
    _connecting = true;
    _notify();
    try {
      final b = LiveBackend();
      final s = await b.login(mobile, captcha);
      backend = b;
      session = s;
      devices = [];
      running = [];
      history = [];
      historyFromCache = false;
      historyHasMore = true;
      _historyPage = 0;
      historyError = null;
      _orderCache.clear();
      focusOrderId = null;
      activeOrderId = null;
      await cache.writeSession(s);
      await cache.writeDevices([]);
      await cache.writeHistory([]);
      await cache.writeActiveOrder(null);
      _startPolling();
    } finally {
      _connecting = false;
      _notify();
    }
    unawaited(refreshRunning(silent: true).then((_) => _ensureRunningFallback()));
    unawaited(loadHistory(reset: true, silent: true));
  }

  Future<void> logout() async {
    _pollTimer?.cancel();
    _pollTimer = null;
    backend = null;
    session = null;
    devices = [];
    running = [];
    history = [];
    historyFromCache = false;
    historyHasMore = true;
    historyError = null;
    _historyPage = 0;
    _orderCache.clear();
    focusOrderId = null;
    activeOrderId = null;
    await cache.clearUserData();
    _notify();
  }

  Future<void> _onUnauthorized(UnauthorizedException e) async {
    if (backend == null) return;
    await logout();
    showToast(e.message.isNotEmpty ? e.message : '登录已失效，请重新登录', error: true);
  }

  /// ---------- Polling ----------
  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) => _pollTick());
  }

  Future<void> _pollTick() async {
    final b = backend;
    if (b == null || _tickBusy || _disposed) return;
    _tickBusy = true;
    try {
      final focus = focusOrderId;
      if (focus != null) {
        try {
          final o = await b.fetchOrder(focus);
          _putOrder(o);
          final stillActive = o.isActive;
          final list = running.where((e) => e.orderId != o.orderId).toList();
          if (stillActive) {
            list.removeWhere((e) => e.orderId == o.orderId);
            list.insert(0, o);
          } else if (focusOrderId == o.orderId) {
            // The focused order reached a final state; stop polling it so the
            // next tick falls back to the running list.
            focusOrderId = null;
          }
          list.sort((a, c) => (c.createdAt ?? c.fetchedAt).compareTo(a.createdAt ?? a.fetchedAt));
          running = list;
        } on UnauthorizedException catch (e) {
          await _onUnauthorized(e);
          return;
        } catch (_) {}
      } else if (running.isNotEmpty) {
        try {
          final list = await b.runningOrders();
          running = list;
          for (final o in list) {
            _orderCache[o.orderId] = o;
          }
          if (list.isNotEmpty) {
            focusOrderId = list.first.orderId;
            activeOrderId = list.first.orderId;
            unawaited(cache.writeActiveOrder(activeOrderId));
          }
        } on UnauthorizedException catch (e) {
          await _onUnauthorized(e);
          return;
        } catch (_) {}
      }
      _notify();
    } finally {
      _tickBusy = false;
    }
  }

  void _putOrder(WashOrder o) {
    _orderCache[o.orderId] = o;
    if (o.isActive) {
      activeOrderId = o.orderId;
      unawaited(cache.writeActiveOrder(o.orderId));
    } else if (activeOrderId == o.orderId) {
      activeOrderId = null;
      unawaited(cache.writeActiveOrder(null));
    }
  }

  /// ---------- Devices ----------
  Future<ScanOutcome> scan(String rawQr) async {
    final b = backend;
    if (b == null) throw ApiException('请先登录');
    ScanOutcome out;
    try {
      out = await b.scan(rawQr);
    } on UnauthorizedException catch (e) {
      await _onUnauthorized(e);
      rethrow;
    }
    final dev = out.device;
    if (dev != null && dev.deviceId.isNotEmpty) {
      _upsertDevice(dev);
      await cache.writeDevices(devices);
      _notify();
    }
    return out;
  }

  void _upsertDevice(CachedDevice dev) {
    final idx = devices.indexWhere((d) => d.deviceId == dev.deviceId);
    if (idx >= 0) {
      final old = devices[idx];
      final merged = dev.copyWith(
        alias: old.alias.isNotEmpty ? old.alias : dev.alias,
        lastUsedAt: old.lastUsedAt ?? dev.lastUsedAt,
        lastProgramName: dev.lastProgramName ?? old.lastProgramName,
        lastPrice: dev.lastPrice ?? old.lastPrice,
        lastPrograms: dev.lastPrograms ?? old.lastPrograms,
      );
      devices = [merged, ...devices.where((d) => d.deviceId != dev.deviceId)];
    } else {
      devices = [dev, ...devices];
    }
  }

  Future<ProgramInfo> loadPrograms(String deviceId) async {
    final b = backend;
    if (b == null) throw ApiException('请先登录');
    final prev = deviceById(deviceId);
    ProgramInfo info;
    try {
      info = await b.fetchPrograms(deviceId, qrCode: prev?.qrCode, serviceSubjectId: prev?.lastPrograms?.serviceSubjectId);
    } on UnauthorizedException catch (e) {
      await _onUnauthorized(e);
      rethrow;
    }
    _upsertDevice(CachedDevice.fromProgramInfo(info, previous: prev, qrCode: prev?.qrCode));
    await cache.writeDevices(devices);
    _notify();
    return info;
  }

  Future<void> renameDevice(String deviceId, String alias) async {
    devices = devices.map((d) => d.deviceId == deviceId ? d.copyWith(alias: alias.trim()) : d).toList();
    await cache.writeDevices(devices);
    _notify();
  }

  Future<void> removeDevice(String deviceId) async {
    devices = devices.where((d) => d.deviceId != deviceId).toList();
    await cache.writeDevices(devices);
    _notify();
  }

  /// 从历史订单恢复一台洗衣机到本地缓存（“再来一单”用），并返回该设备。
  /// 若设备已在缓存中则补全缺失字段并移到列表最前，随后可进入程序页重新选类型下单。
  Future<CachedDevice?> cacheDeviceFromOrder(WashOrder order) async {
    final id = order.deviceId;
    if (id == null || id.trim().isEmpty) return null;
    final existing = deviceById(id);
    final now = DateTime.now();
    final device = CachedDevice(
      deviceId: id,
      deviceNo: order.deviceNo?.trim().isNotEmpty == true
          ? order.deviceNo!.trim()
          : (existing?.deviceNo ?? '--'),
      storeId: order.storeId ?? existing?.storeId,
      storeName: order.storeName?.trim().isNotEmpty == true
          ? order.storeName!.trim()
          : (existing?.storeName ?? '未知洗衣房'),
      deviceTypeId: order.deviceTypeId ?? existing?.deviceTypeId ?? 2,
      deviceTypeName: order.deviceTypeName ?? existing?.deviceTypeName ?? '',
      moduleType: order.moduleType ?? existing?.moduleType ?? 2,
      type: order.type ?? existing?.type ?? 1,
      macAddress: existing?.macAddress,
      qrCode: existing?.qrCode,
      alias: existing?.alias ?? '',
      supportsRemoteStart: true,
      lastSeenAt: now,
      lastUsedAt: order.createdAt ?? existing?.lastUsedAt,
      lastProgramName: order.programName ?? existing?.lastProgramName,
      lastPrice: order.displayTotal > 0 ? order.displayTotal : existing?.lastPrice,
      lastPrograms: existing?.lastPrograms,
    );
    _upsertDevice(device);
    await cache.writeDevices(devices);
    _notify();
    return deviceById(id);
  }

  /// ---------- Orders ----------
  Future<WashOrder?> openOrder(String orderId, {bool silent = false}) async {
    final b = backend;
    if (b == null) return null;
    focusOrderId = orderId;
    final cached = _orderCache[orderId];
    _notify();
    try {
      final o = await b.fetchOrder(orderId);
      _putOrder(o);
      _notify();
      return o;
    } on UnauthorizedException catch (e) {
      await _onUnauthorized(e);
      if (!silent) rethrow;
      return null;
    } catch (e) {
      if (silent) {
        if (cached == null) {
          focusOrderId = null;
          if (activeOrderId == orderId) {
            activeOrderId = null;
            await cache.writeActiveOrder(null);
          }
          _notify();
        }
        return cached;
      }
      rethrow;
    }
  }

  void closeOrder(String orderId) {
    if (focusOrderId == orderId) {
      focusOrderId = null;
      _notify();
    }
  }

  /// Fetches one order without stealing the home spotlight (used by history
  /// details and other read-only views).
  Future<WashOrder> loadOrderOnce(String orderId) async {
    final b = backend;
    if (b == null) throw ApiException('请先登录');
    final o = await b.fetchOrder(orderId);
    _orderCache[o.orderId] = o;
    if (o.isActive) {
      activeOrderId = o.orderId;
      unawaited(cache.writeActiveOrder(o.orderId));
    }
    _notify();
    return o;
  }

  Future<WashOrder> createOrder({
    required ProgramInfo info,
    required WashProgram program,
    required Map<String, LiquidOption> liquids,
  }) async {
    final b = backend;
    if (b == null) throw ApiException('请先登录');
    var order = await b.createOrder(info: info, program: program, liquids: liquids);
    try {
      final enriched = await b.fetchOrder(order.orderId);
      order = enriched.programName == null ? enriched.copyWith(programName: program.name) : enriched;
    } catch (_) {
      // Keep the locally constructed order; polling will refresh it.
    }
    _putOrder(order);
    focusOrderId = order.orderId;
    final now = DateTime.now();
    devices = devices.map((d) {
      if (d.deviceId != info.deviceId) return d;
      return d.copyWith(
        lastUsedAt: now,
        lastProgramName: program.name,
        lastPrice: order.totalPrice,
        lastPrograms: info,
        lastSeenAt: now,
      );
    }).toList();
    await cache.writeDevices(devices);
    await cache.writeActiveOrder(order.orderId);
    unawaited(refreshRunning(silent: true));
    _notify();
    return order;
  }

  Future<void> refreshRunning({bool silent = false}) async {
    final b = backend;
    if (b == null) return;
    try {
      final list = await b.runningOrders();
      running = list;
      for (final o in list) {
        _orderCache[o.orderId] = o;
      }
      if (focusOrderId == null && list.isNotEmpty) {
        final first = list.first;
        if (first.isActive) {
          focusOrderId = first.orderId;
          activeOrderId = first.orderId;
          unawaited(cache.writeActiveOrder(first.orderId));
        }
      }
      _notify();
    } on UnauthorizedException catch (e) {
      await _onUnauthorized(e);
      if (!silent) rethrow;
    } catch (e) {
      if (!silent) rethrow;
    }
  }

  Future<void> loadHistory({bool reset = false, bool silent = false}) async {
    final b = backend;
    if (b == null || historyLoading) return;
    historyLoading = true;
    historyError = null;
    _notify();
    try {
      final page = reset ? 1 : _historyPage + 1;
      final list = await b.historyOrders(page: page, size: 10);
      if (reset) {
        history = list;
        _historyPage = 1;
      } else {
        final existing = history.map((e) => e.orderId).toSet();
        history = [...history, ...list.where((e) => !existing.contains(e.orderId))];
        _historyPage = page;
      }
      historyHasMore = list.length >= 10;
      historyFromCache = false;
      if (reset) unawaited(cache.writeHistory(history));
      _notify();
    } on UnauthorizedException catch (e) {
      await _onUnauthorized(e);
      if (!silent) rethrow;
    } catch (e) {
      historyError = e is ApiException ? e.message : '订单记录加载失败';
      if (history.isEmpty) historyFromCache = history.isNotEmpty;
      if (!silent) rethrow;
    } finally {
      historyLoading = false;
      _notify();
    }
  }

  Future<WashOrder> startOrder(String orderId) async {
    final b = backend!;
    await b.startOrder(orderId);
    await Future<void>.delayed(const Duration(milliseconds: 650));
    WashOrder? o;
    try {
      o = await b.fetchOrder(orderId);
      _putOrder(o);
    } on UnauthorizedException catch (e) {
      await _onUnauthorized(e);
      rethrow;
    } catch (_) {}
    unawaited(refreshRunning(silent: true));
    _notify();
    return o ?? _orderCache[orderId]!;
  }

  Future<WashOrder?> stopOrder(String orderId) async {
    final b = backend!;
    await b.stopOrder(orderId);
    await Future<void>.delayed(const Duration(milliseconds: 450));
    WashOrder? o;
    try {
      o = await b.fetchOrder(orderId);
      _putOrder(o);
    } catch (_) {}
    unawaited(refreshRunning(silent: true));
    _notify();
    return o;
  }

  Future<WashOrder?> cancelOrder(String orderId) async {
    final b = backend!;
    await b.cancelOrder(orderId);
    await Future<void>.delayed(const Duration(milliseconds: 350));
    WashOrder? o;
    try {
      o = await b.fetchOrder(orderId);
      _putOrder(o);
    } catch (_) {}
    unawaited(refreshRunning(silent: true));
    _notify();
    return o;
  }

  Future<PayResult> payOrder({
    required String orderId,
    required String channel,
  }) async {
    final b = backend;
    if (b == null) return PayResult.failed(channel, '请先登录');
    WashOrder? order = _orderCache[orderId];
    order ??= await b.fetchOrder(orderId);
    final req = await b.payArguments(
      orderId: orderId,
      channel: channel,
      serviceSubjectId: order.serviceSubjectId,
      deviceId: order.deviceId,
    );
    final result = await PaymentService.invoke(req);
    if (result.isSuccess) {
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        try {
          final o = await b.fetchOrder(orderId);
          _putOrder(o);
          if (o.status != 10) {
            unawaited(refreshRunning(silent: true));
            _notify();
            return PayResult.success(orderId, channel);
          }
        } on UnauthorizedException catch (e) {
          await _onUnauthorized(e);
          return PayResult.failed(channel, e.message);
        } catch (_) {}
      }
      unawaited(refreshRunning(silent: true));
      _notify();
      return PayResult.success(orderId, channel, pending: true, message: '支付已完成，正在等待平台确认');
    }
    return PayResult(
      status: result.status,
      channel: channel,
      orderId: orderId,
      message: result.message,
    );
  }

  /// ---------- Preferences & cache ----------
  Future<void> setThemePref(ThemePref pref) async {
    themePref = pref;
    await cache.writeTheme(pref.name);
    _notify();
  }

  Future<void> clearCache() async {
    devices = [];
    running = [];
    history = [];
    historyFromCache = false;
    historyHasMore = true;
    _historyPage = 0;
    _orderCache.clear();
    focusOrderId = null;
    activeOrderId = null;
    await cache.writeDevices([]);
    await cache.writeHistory([]);
    await cache.writeActiveOrder(null);
    _notify();
  }
}
