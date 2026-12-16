import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

class CacheStore {
  static const _kSession = 'uj.session';
  static const _kDevices = 'uj.devices';
  static const _kActiveOrder = 'uj.activeOrder';
  static const _kTheme = 'uj.theme';
  static const _kHistory = 'uj.history';

  SharedPreferences? _prefs;

  Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  SharedPreferences get _p {
    final p = _prefs;
    if (p == null) throw StateError('CacheStore not initialized');
    return p;
  }

  AuthSession? readSession() {
    final raw = _p.getString(_kSession);
    if (raw == null || raw.isEmpty) return null;
    try {
      return AuthSession.fromJson(asMap(jsonDecode(raw)));
    } catch (_) {
      return null;
    }
  }

  Future<void> writeSession(AuthSession? session) async {
    if (session == null) {
      await _p.remove(_kSession);
    } else {
      await _p.setString(_kSession, jsonEncode(session.toJson()));
    }
  }

  List<CachedDevice> readDevices() {
    final raw = _p.getString(_kDevices);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list.map((e) => CachedDevice.fromJson(asMap(e))).where((e) => e.deviceId.isNotEmpty).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> writeDevices(List<CachedDevice> devices) async {
    await _p.setString(_kDevices, jsonEncode(devices.map((e) => e.toJson()).toList()));
  }

  String? readActiveOrder() {
    final id = _p.getString(_kActiveOrder);
    return (id == null || id.isEmpty) ? null : id;
  }

  Future<void> writeActiveOrder(String? orderId) async {
    if (orderId == null || orderId.isEmpty) {
      await _p.remove(_kActiveOrder);
    } else {
      await _p.setString(_kActiveOrder, orderId);
    }
  }

  String readTheme() => _p.getString(_kTheme) ?? 'system';

  Future<void> writeTheme(String value) => _p.setString(_kTheme, value);

  List<WashOrder> readHistory() {
    final raw = _p.getString(_kHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      final out = <WashOrder>[];
      for (final e in list) {
        final m = asMap(e);
        final rawOrder = asMap(m['raw']);
        if (rawOrder.isEmpty) continue;
        final merged = Map<String, dynamic>.from(rawOrder);
        merged['status'] = m['status'];
        final parsed = WashOrder.fromJson(merged, now: parseTime(m['fetchedAt']) ?? DateTime.now());
        if (parsed.orderId.isNotEmpty) out.add(parsed);
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  Future<void> writeHistory(List<WashOrder> orders) async {
    final take = orders.take(20).map((o) {
      final raw = Map<String, dynamic>.from(o.raw);
      if (raw.isEmpty) {
        raw.addAll({
          'orderId': o.orderId,
          'orderNo': o.orderNo,
          'status': o.status,
          'deviceId': o.deviceId,
          'deviceNo': o.deviceNo,
          'deviceTypeId': o.deviceTypeId,
          'storeName': o.storeName,
          'programName': o.programName,
          'payPrice': o.payPrice,
          'createAt': o.createdAt?.toIso8601String(),
          'remainTime': o.remainSeconds,
        });
      }
      raw['status'] = o.status;
      return {'status': o.status, 'fetchedAt': o.fetchedAt.toIso8601String(), 'raw': raw};
    }).toList();
    await _p.setString(_kHistory, jsonEncode(take));
  }

  Future<void> clearUserData() async {
    await _p.remove(_kSession);
    await _p.remove(_kDevices);
    await _p.remove(_kActiveOrder);
    await _p.remove(_kHistory);
  }
}
