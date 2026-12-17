import 'dart:convert';

/// ---------- JSON helpers ----------
String? asString(dynamic v) {
  if (v == null) return null;
  final s = v.toString();
  return s.isEmpty ? null : s;
}

int? asInt(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? double.tryParse(v)?.toInt();
  return null;
}

double? asDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.replaceAll(RegExp(r'[^0-9.\-]'), ''));
  return null;
}

bool asBool(dynamic v, {bool fallback = false}) {
  if (v == null) return fallback;
  if (v is bool) return v;
  if (v is num) return v != 0;
  final s = v.toString().toLowerCase();
  return s == 'true' || s == '1' || s == 'yes';
}

Map<String, dynamic> asMap(dynamic v) {
  if (v is Map) {
    return v.map((k, val) => MapEntry(k.toString(), val));
  }
  return <String, dynamic>{};
}

List<Map<String, dynamic>> asMapList(dynamic v) {
  if (v is List) return v.map(asMap).where((e) => e.isNotEmpty).toList();
  return const [];
}

DateTime? parseTime(dynamic v) {
  if (v == null) return null;
  if (v is num) {
    var n = v.toInt();
    if (n > 1000000000000) return DateTime.fromMillisecondsSinceEpoch(n);
    if (n > 1000000000) return DateTime.fromMillisecondsSinceEpoch(n * 1000);
    return null;
  }
  final s = v.toString().trim();
  if (s.isEmpty) return null;
  final n = int.tryParse(s);
  if (n != null) return parseTime(n);
  return DateTime.tryParse(s.replaceFirst(' ', 'T'));
}

dynamic _firstValue(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    final v = m[k];
    if (v != null && v.toString().isNotEmpty && v != 'null') return v;
  }
  return null;
}

/// Amount in yuan from a JSON value that is already expressed in yuan.
double _yuan(dynamic v) {
  final d = asDouble(v);
  if (d == null) return 0;
  return d;
}

String formatMoney(double yuan) => '¥${yuan.toStringAsFixed(2)}';

String moneyFromCents(num cents) => '¥${(cents / 100).toStringAsFixed(2)}';

/// ---------- Auth ----------
class AuthSession {
  final String token;
  final String mobile;
  final String? userId;
  final String? appUserId;
  final String? nickname;
  final DateTime? expiresAt;

  const AuthSession({
    required this.token,
    required this.mobile,
    this.userId,
    this.appUserId,
    this.nickname,
    this.expiresAt,
  });

  String get displayName {
    final n = nickname?.trim();
    if (n != null && n.isNotEmpty) return n;
    return maskMobile(mobile);
  }

  String get maskedMobile => maskMobile(mobile);

  static String maskMobile(String mobile) {
    if (mobile.length == 11) {
      return '${mobile.substring(0, 3)} **** ${mobile.substring(7)}';
    }
    return mobile;
  }

  Map<String, dynamic> toJson() => {
        'token': token,
        'mobile': mobile,
        'userId': userId,
        'appUserId': appUserId,
        'nickname': nickname,
        'expiresAt': expiresAt?.toIso8601String(),
      };

  factory AuthSession.fromJson(Map<String, dynamic> j) => AuthSession(
        token: asString(j['token']) ?? '',
        mobile: asString(j['mobile']) ?? '',
        userId: asString(j['userId']),
        appUserId: asString(j['appUserId']),
        nickname: asString(j['nickname']),
        expiresAt: parseTime(j['expiresAt']),
      );

  bool get isExpired =>
      expiresAt != null && expiresAt!.isBefore(DateTime.now().subtract(const Duration(seconds: 30)));
}

/// ---------- Device & programs ----------
const Map<int, String> kDeviceTypeNames = {
  1: '波轮机',
  2: '滚筒机',
  3: '烘干机',
  4: '洗鞋机',
  5: '饮水设备',
  6: '大容量烘干机',
  7: '空调插座',
  8: 'OTT 波轮机',
  9: '10kg 滚筒机',
  10: '9kg 烘干机',
  11: '6.5kg 波轮机',
  12: '新 10kg 滚筒机',
  13: '10kg 干衣护理机',
};

String deviceTypeLabel(int? id, [String? name]) {
  if (name != null && name.trim().isNotEmpty) return name.trim();
  return kDeviceTypeNames[id] ?? '洗衣机';
}

bool isDryerType(int? id) => const [3, 6, 10, 13].contains(id);

/// 1 = 蓝牙（Nordic）；4/5 = NB + BLE 双模。它们都支持在线下单与在线开机
/// （control/start），蓝牙只是近距离辅助通道，不能据此拒绝在线流程。
bool hasBleModule(int? moduleType) => const [1, 4, 5].contains(moduleType);

class LiquidOption {
  final String id;
  final String name;
  final double price;
  final double promoPrice;
  final bool isPromotion;
  final bool isDefault;
  final String? tip;

  const LiquidOption({
    required this.id,
    required this.name,
    required this.price,
    required this.promoPrice,
    required this.isPromotion,
    required this.isDefault,
    this.tip,
  });

  double get effectivePrice => isPromotion && promoPrice > 0 ? promoPrice : price;

  factory LiquidOption.fromJson(Map<String, dynamic> j) {
    final p = (asDouble(j['price']) ?? 0) / 100.0;
    final promo = (asDouble(j['promotionPrice']) ?? 0) / 100.0;
    return LiquidOption(
      id: asString(j['id']) ?? '',
      name: asString(j['name']) ?? '选项',
      price: p,
      promoPrice: promo,
      isPromotion: asBool(j['isPromotion']) || asInt(j['isPromotion']) == 1,
      isDefault: asBool(j['isDefaultChoose']) || asInt(j['isDefaultChoose']) == 1,
      tip: asString(j['tip']),
    );
  }
}

class LiquidFeature {
  final String key;
  final String name;
  final int status;
  final List<LiquidOption> options;
  final String? tip;

  const LiquidFeature({
    required this.key,
    required this.name,
    required this.status,
    required this.options,
    this.tip,
  });

  bool get enabled => status != 3 && status != 4 && options.isNotEmpty;

  LiquidOption? get defaultOption {
    for (final o in options) {
      if (o.isDefault) return o;
    }
    return null;
  }

  factory LiquidFeature.fromJson(String key, Map<String, dynamic> j) {
    final opts = asMapList(j['options']).map(LiquidOption.fromJson).toList();
    String name = asString(j['name']) ?? '';
    if (name.isEmpty) {
      if (key == 'wp_detergentGearId') name = '洗衣液';
      if (key == 'wp_disinfectantGearId') name = '除菌液';
      if (name.isEmpty) name = '添加项';
    }
    return LiquidFeature(
      key: key,
      name: name,
      status: asInt(j['status']) ?? 0,
      options: opts,
      tip: asString(j['tip']),
    );
  }
}

class WashProgram {
  final int workModelId;
  final String name;
  final double basePrice;
  final double promoPrice;
  final bool isPromotion;
  final bool isDefault;
  final String? durationLabel;
  final String? description;
  final List<LiquidFeature> features;

  const WashProgram({
    required this.workModelId,
    required this.name,
    required this.basePrice,
    required this.promoPrice,
    required this.isPromotion,
    required this.isDefault,
    required this.features,
    this.durationLabel,
    this.description,
  });

  double get price => isPromotion && promoPrice > 0 ? promoPrice : basePrice;
  bool get hasPromo => isPromotion && promoPrice > 0 && promoPrice < basePrice;

  factory WashProgram.fromJson(Map<String, dynamic> j) {
    final base = (asDouble(j['basePrice'] ?? j['price'] ?? j['salePrice']) ?? 0) / 100.0;
    final promo = (asDouble(j['promotionPrice'] ?? j['promoPrice']) ?? 0) / 100.0;
    final modelName = asString(j['workModelName'] ?? j['name'] ?? j['modelName']) ?? '洗涤程序';
    final addition = asMap(j['additionDevices']);
    final partner = addition['washingPartnerFeature'];
    final feats = <LiquidFeature>[];
    // 与 U净 原版一致：脱水类程序（名称含“脱水”）不提供加液投放。
    if (partner is List && !modelName.contains('脱水')) {
      for (final f in partner) {
        final fm = asMap(f);
        final key = asString(fm['key']) ?? '';
        if (key.isEmpty) continue;
        final feature = LiquidFeature.fromJson(key, fm);
        if (feature.enabled) feats.add(feature);
      }
    }
    final time = asInt(j['time'] ?? j['duration'] ?? j['washTime']);
    String? duration;
    if (time != null && time > 0) {
      duration = time >= 100 ? '${(time / 60).round()} 分钟' : '$time 分钟';
    }
    final desc = asString(j['desc'] ?? j['description'] ?? j['workModelDesc'] ?? j['remark'] ?? j['introduction']);
    return WashProgram(
      workModelId: asInt(j['workModelId'] ?? j['id'] ?? j['modelId']) ?? 0,
      name: modelName,
      basePrice: base,
      promoPrice: promo,
      isPromotion: asBool(j['isPromotion']) || asInt(j['isPromotion']) == 1,
      isDefault: asBool(j['isDefault']) || asInt(j['isDefault']) == 1,
      features: feats,
      durationLabel: asString(j['timeDesc'] ?? j['durationDesc']) ?? duration,
      description: desc,
    );
  }
}

class ProgramInfo {
  final String deviceId;
  final String deviceNo;
  final int deviceTypeId;
  final String deviceTypeName;
  final int moduleType;
  final int type;
  final String storeId;
  final String storeName;
  final String? serviceSubjectId;
  final String? storeMobile;
  final bool isForceDetergent;
  final bool isForceDisinfectant;
  final bool isWashTemperatureEnable;
  final bool isOpenDoubleExposure;
  final String? warmTip;
  final String? notice;
  final List<WashProgram> programs;
  final DateTime fetchedAt;

  const ProgramInfo({
    required this.deviceId,
    required this.deviceNo,
    required this.deviceTypeId,
    required this.deviceTypeName,
    required this.moduleType,
    required this.type,
    required this.storeId,
    required this.storeName,
    this.serviceSubjectId,
    this.storeMobile,
    this.isForceDetergent = false,
    this.isForceDisinfectant = false,
    this.isWashTemperatureEnable = false,
    this.isOpenDoubleExposure = false,
    this.warmTip,
    this.notice,
    required this.programs,
    required this.fetchedAt,
  });

  String get typeLabel => deviceTypeLabel(deviceTypeId, deviceTypeName);
  bool get supportsRemoteStart => true;

  factory ProgramInfo.fromJson(Map<String, dynamic> j) {
    final rawPrograms = j['deviceWashModel'] ?? j['deviceWashModels'] ?? j['programs'] ?? j['washModels'];
    final list = asMapList(rawPrograms).map(WashProgram.fromJson).toList();
    if (list.isNotEmpty && !list.any((e) => e.isDefault)) {
      final idx = list.indexWhere((e) => e.workModelId != 0);
      if (idx >= 0) list[idx] = list[idx].copyWithDefault();
    }
    final notif = asMap(j['notification']);
    final notice = asString(notif['content']) ?? asString(j['notice']);
    return ProgramInfo(
      deviceId: asString(j['deviceId'] ?? j['id']) ?? '',
      deviceNo: asString(j['deviceNo'] ?? j['deviceNumber']) ?? '--',
      deviceTypeId: asInt(j['deviceTypeId']) ?? 2,
      deviceTypeName: asString(j['deviceTypeName']) ?? '',
      moduleType: asInt(j['moduleType']) ?? 2,
      type: asInt(j['type']) ?? 1,
      storeId: asString(j['storeId']) ?? '',
      storeName: asString(j['storeName']) ?? '未知洗衣房',
      serviceSubjectId: asString(j['serviceSubjectId']),
      storeMobile: asString(j['storeMobile'] ?? j['storePhone']),
      isForceDetergent: asBool(j['isForceDetergent']) || asInt(j['isForceDetergent']) == 1,
      isForceDisinfectant: asBool(j['isForceDisinfectant']) || asInt(j['isForceDisinfectant']) == 1,
      isWashTemperatureEnable: asBool(j['isWashTemperatureEnable']),
      isOpenDoubleExposure: asBool(j['isOpenDoubleExposure']) || asInt(j['isOpenDoubleExposure']) == 1,
      warmTip: asString(j['warmTip']),
      notice: notice,
      programs: list,
      fetchedAt: DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'deviceNo': deviceNo,
        'deviceTypeId': deviceTypeId,
        'deviceTypeName': deviceTypeName,
        'moduleType': moduleType,
        'type': type,
        'storeId': storeId,
        'storeName': storeName,
        'serviceSubjectId': serviceSubjectId,
        'storeMobile': storeMobile,
        'isForceDetergent': isForceDetergent,
        'isForceDisinfectant': isForceDisinfectant,
        'isWashTemperatureEnable': isWashTemperatureEnable,
        'isOpenDoubleExposure': isOpenDoubleExposure,
        'warmTip': warmTip,
        'notice': notice,
        // Written in the same shape as the platform payload so that
        // [ProgramInfo.fromCache] can reuse [ProgramInfo.fromJson].
        'programs': programs
            .map((p) => {
                  'workModelId': p.workModelId,
                  'workModelName': p.name,
                  'basePrice': p.basePrice * 100,
                  'promotionPrice': p.promoPrice * 100,
                  'isPromotion': p.isPromotion,
                  'isDefault': p.isDefault,
                  'timeDesc': p.durationLabel,
                  'description': p.description,
                  'additionDevices': {
                    'washingPartnerFeature': p.features
                        .map((f) => {
                              'key': f.key,
                              'name': f.name,
                              'status': f.status,
                              'options': f.options
                                  .map((o) => {
                                        'id': o.id,
                                        'name': o.name,
                                        'price': o.price * 100,
                                        'promotionPrice': o.promoPrice * 100,
                                        'isPromotion': o.isPromotion,
                                        'isDefaultChoose': o.isDefault ? 1 : 0,
                                        'tip': o.tip,
                                      })
                                  .toList(),
                            })
                        .toList(),
                  },
                })
            .toList(),
        'fetchedAt': fetchedAt.toIso8601String(),
      };

  factory ProgramInfo.fromCache(Map<String, dynamic> j) {
    final info = ProgramInfo.fromJson(j);
    return ProgramInfo(
      deviceId: info.deviceId,
      deviceNo: info.deviceNo,
      deviceTypeId: info.deviceTypeId,
      deviceTypeName: info.deviceTypeName,
      moduleType: info.moduleType,
      type: info.type,
      storeId: info.storeId,
      storeName: info.storeName,
      serviceSubjectId: info.serviceSubjectId,
      storeMobile: info.storeMobile,
      isForceDetergent: info.isForceDetergent,
      isForceDisinfectant: info.isForceDisinfectant,
      isWashTemperatureEnable: info.isWashTemperatureEnable,
      warmTip: info.warmTip,
      notice: info.notice,
      programs: info.programs,
      fetchedAt: parseTime(j['fetchedAt']) ?? DateTime.now(),
    );
  }
}

extension WashProgramCopy on WashProgram {
  WashProgram copyWithDefault() => WashProgram(
        workModelId: workModelId,
        name: name,
        basePrice: basePrice,
        promoPrice: promoPrice,
        isPromotion: isPromotion,
        isDefault: true,
        durationLabel: durationLabel,
        description: description,
        features: features,
      );
}

/// ---------- Nearby stores ----------
class StoreBadge {
  final String name;
  final int num;
  final int access;

  const StoreBadge({required this.name, this.num = 0, this.access = 0});

  String get label {
    switch (name) {
      case '洗':
        return '洗衣';
      case '烘':
        return '烘干';
      case '鞋':
        return '洗鞋';
      default:
        return name;
    }
  }

  factory StoreBadge.fromJson(Map<String, dynamic> j) => StoreBadge(
        name: asString(j['name']) ?? '',
        num: asInt(j['num']) ?? 0,
        access: asInt(j['access']) ?? 0,
      );
}

class StoreDeviceTag {
  final int deviceTypeId;
  final String deviceTypeName;
  final int totalNum;
  final int idleNum;
  final int waitTime;

  const StoreDeviceTag({
    required this.deviceTypeId,
    this.deviceTypeName = '',
    this.totalNum = 0,
    this.idleNum = 0,
    this.waitTime = 0,
  });

  String get label => deviceTypeLabel(deviceTypeId, deviceTypeName);

  StoreDeviceTag copyWith({int? waitTime}) => StoreDeviceTag(
        deviceTypeId: deviceTypeId,
        deviceTypeName: deviceTypeName,
        totalNum: totalNum,
        idleNum: idleNum,
        waitTime: waitTime ?? this.waitTime,
      );

  factory StoreDeviceTag.fromJson(Map<String, dynamic> j) => StoreDeviceTag(
        deviceTypeId: asInt(j['deviceTypeId']) ?? 2,
        deviceTypeName: asString(j['deviceTypeName']) ?? '',
        totalNum: asInt(j['totalNum']) ?? 0,
        idleNum: asInt(j['idleNum']) ?? 0,
      );
}

class NearbyStore {
  final String id;
  final String name;
  final String? serviceSubjectName;
  final String? address;
  final String? serviceSubjectId;
  final double distance;
  final int deviceNum;
  final bool reservationEnabled;
  final double? latitude;
  final double? longitude;
  final List<StoreBadge> badges;
  final List<StoreDeviceTag> tags;

  const NearbyStore({
    required this.id,
    required this.name,
    this.serviceSubjectName,
    this.address,
    this.serviceSubjectId,
    this.distance = 0,
    this.deviceNum = 0,
    this.reservationEnabled = false,
    this.latitude,
    this.longitude,
    this.badges = const [],
    this.tags = const [],
  });

  NearbyStore copyWith({List<StoreBadge>? badges, List<StoreDeviceTag>? tags}) => NearbyStore(
        id: id,
        name: name,
        serviceSubjectName: serviceSubjectName,
        address: address,
        serviceSubjectId: serviceSubjectId,
        distance: distance,
        deviceNum: deviceNum,
        reservationEnabled: reservationEnabled,
        latitude: latitude,
        longitude: longitude,
        badges: badges ?? this.badges,
        tags: tags ?? this.tags,
      );

  /// 非预约门店无法调用 `app/washer/store/info`，用 `stores/near` 返回的
  /// `storeInfo`（洗/烘/鞋 的台数与空闲数）推算出可选机型。
  List<StoreDeviceTag> get derivedTags {
    final out = <StoreDeviceTag>[];
    final seen = <int>{};
    for (final b in badges) {
      int? typeId;
      var typeName = '';
      switch (b.name) {
        case '洗':
          typeId = 1;
          typeName = '波轮机';
          break;
        case '烘':
          typeId = 6;
          typeName = '大容量烘干机';
          break;
        case '鞋':
          typeId = 4;
          typeName = '洗鞋机';
          break;
        default:
          break;
      }
      if (typeId == null || !seen.add(typeId)) continue;
      final total = b.num > 0 ? b.num : 0;
      final idle = b.access.clamp(0, total == 0 ? b.access : total);
      out.add(StoreDeviceTag(
        deviceTypeId: typeId,
        deviceTypeName: typeName,
        totalNum: total,
        idleNum: idle,
      ));
    }
    if (out.isEmpty && deviceNum > 0) {
      out.add(StoreDeviceTag(
        deviceTypeId: 1,
        deviceTypeName: '波轮机',
        totalNum: deviceNum,
        idleNum: deviceNum,
      ));
    }
    return out;
  }

  factory NearbyStore.fromJson(Map<String, dynamic> j) {
    final subject = asMap(j['serviceSubject']);
    final coordinates = j['coordinates'];
    double? lng;
    double? lat;
    if (coordinates is List && coordinates.length >= 2) {
      lng = asDouble(coordinates[0]);
      lat = asDouble(coordinates[1]);
    }
    return NearbyStore(
      id: asString(j['id'] ?? j['storeId']) ?? '',
      name: asString(j['name'] ?? j['storeName']) ?? '附近洗衣房',
      serviceSubjectName: asString(subject['name'] ?? j['serviceSubjectName']),
      address: asString(subject['address'] ?? j['address']),
      serviceSubjectId: asString(j['serviceSubjectId'] ?? subject['id']),
      distance: asDouble(j['distance']) ?? 0,
      deviceNum: asInt(j['deviceNum']) ?? 0,
      reservationEnabled: asBool(j['reservationEnabled']),
      latitude: lat,
      longitude: lng,
      badges: asMapList(j['storeInfo'])
          .map(StoreBadge.fromJson)
          .where((b) => b.name.isNotEmpty)
          .toList(growable: false),
      tags: const [],
    );
  }
}

class CachedDevice {
  final String deviceId;
  final String deviceNo;
  final String? storeId;
  final String storeName;
  final int deviceTypeId;
  final String deviceTypeName;
  final int moduleType;
  final int type;
  final String? macAddress;
  final String? qrCode;
  final String alias;
  final bool supportsRemoteStart;
  final DateTime lastSeenAt;
  final DateTime? lastUsedAt;
  final String? lastProgramName;
  final double? lastPrice;
  final ProgramInfo? lastPrograms;

  const CachedDevice({
    required this.deviceId,
    required this.deviceNo,
    required this.storeName,
    this.storeId,
    required this.deviceTypeId,
    this.deviceTypeName = '',
    this.moduleType = 2,
    this.type = 1,
    this.macAddress,
    this.qrCode,
    this.alias = '',
    this.supportsRemoteStart = true,
    required this.lastSeenAt,
    this.lastUsedAt,
    this.lastProgramName,
    this.lastPrice,
    this.lastPrograms,
  });

  /// 附近扫描添加的“门店 + 设备类型”条目没有具体机器编号：
  /// 服务端会在下单时安排一台同机型空闲机器，这里用带前缀的合成 ID 作为本地缓存键。
  static const reservationPrefix = 'store:';
  static String reservationId(String storeId, int deviceTypeId) => '$reservationPrefix$storeId:$deviceTypeId';

  bool get isReservation => deviceId.startsWith(reservationPrefix);
  String get typeLabel => deviceTypeLabel(deviceTypeId, deviceTypeName);
  String get displayPlace => isReservation ? '$storeName · $typeLabel' : '$storeName · $deviceNo 号机';
  String get defaultAlias => displayPlace;
  String get displayName => alias.trim().isNotEmpty ? alias.trim() : defaultAlias;
  bool get isDryer => isDryerType(deviceTypeId);

  CachedDevice copyWith({
    String? deviceId,
    String? deviceNo,
    String? storeId,
    String? storeName,
    int? deviceTypeId,
    String? deviceTypeName,
    int? moduleType,
    int? type,
    String? macAddress,
    String? qrCode,
    String? alias,
    bool? supportsRemoteStart,
    DateTime? lastSeenAt,
    DateTime? lastUsedAt,
    String? lastProgramName,
    double? lastPrice,
    ProgramInfo? lastPrograms,
  }) {
    return CachedDevice(
      deviceId: deviceId ?? this.deviceId,
      deviceNo: deviceNo ?? this.deviceNo,
      storeId: storeId ?? this.storeId,
      storeName: storeName ?? this.storeName,
      deviceTypeId: deviceTypeId ?? this.deviceTypeId,
      deviceTypeName: deviceTypeName ?? this.deviceTypeName,
      moduleType: moduleType ?? this.moduleType,
      type: type ?? this.type,
      macAddress: macAddress ?? this.macAddress,
      qrCode: qrCode ?? this.qrCode,
      alias: alias ?? this.alias,
      supportsRemoteStart: supportsRemoteStart ?? this.supportsRemoteStart,
      lastSeenAt: lastSeenAt ?? this.lastSeenAt,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      lastProgramName: lastProgramName ?? this.lastProgramName,
      lastPrice: lastPrice ?? this.lastPrice,
      lastPrograms: lastPrograms ?? this.lastPrograms,
    );
  }

  factory CachedDevice.fromProgramInfo(ProgramInfo info, {CachedDevice? previous, String? qrCode}) {
    // 按门店 + 类型拉取程序时服务端不返回具体 machine id，保留缓存里的合成键，
    // 这样设备列表中的“附近设备”条目不会被覆盖或丢失。
    final keepReservation = previous?.isReservation == true || info.deviceId.isEmpty;
    final key = keepReservation
        ? (previous?.isReservation == true
            ? previous!.deviceId
            : CachedDevice.reservationId(info.storeId, info.deviceTypeId))
        : info.deviceId;
    return CachedDevice(
      deviceId: key,
      deviceNo: keepReservation ? (previous?.deviceNo ?? '--') : info.deviceNo,
      storeId: info.storeId.isNotEmpty ? info.storeId : previous?.storeId,
      storeName: info.storeName.isNotEmpty ? info.storeName : (previous?.storeName ?? '未知洗衣房'),
      deviceTypeId: info.deviceTypeId,
      deviceTypeName: info.deviceTypeName.isNotEmpty ? info.deviceTypeName : (previous?.deviceTypeName ?? ''),
      moduleType: info.moduleType > 0 ? info.moduleType : (previous?.moduleType ?? 2),
      type: info.type,
      qrCode: qrCode ?? previous?.qrCode,
      macAddress: previous?.macAddress,
      alias: previous?.alias ?? '',
      supportsRemoteStart: info.supportsRemoteStart,
      lastSeenAt: DateTime.now(),
      lastUsedAt: previous?.lastUsedAt,
      lastProgramName: previous?.lastProgramName,
      lastPrice: previous?.lastPrice,
      lastPrograms: info,
    );
  }

  factory CachedDevice.fromScan(Map<String, dynamic> r, {CachedDevice? previous, String? qrCode}) {
    final deviceId = asString(r['deviceId'] ?? r['id']) ?? previous?.deviceId ?? '';
    final storeName = asString(r['storeName']) ?? previous?.storeName ?? '未知洗衣房';
    final deviceNo = asString(r['deviceNo'] ?? r['deviceNumber']) ?? previous?.deviceNo ?? '--';
    final typeId = asInt(r['deviceTypeId']) ?? previous?.deviceTypeId ?? 2;
    final moduleType = asInt(r['moduleType']) ?? previous?.moduleType ?? 2;
    return CachedDevice(
      deviceId: deviceId,
      deviceNo: deviceNo,
      storeId: asString(r['storeId']) ?? previous?.storeId,
      storeName: storeName,
      deviceTypeId: typeId,
      deviceTypeName: asString(r['deviceTypeName']) ?? previous?.deviceTypeName ?? '',
      moduleType: moduleType,
      type: asInt(r['type']) ?? previous?.type ?? 1,
      macAddress: asString(r['macAddress']) ?? previous?.macAddress,
      qrCode: qrCode ?? previous?.qrCode,
      alias: previous?.alias ?? '',
      supportsRemoteStart: true,
      lastSeenAt: DateTime.now(),
      lastUsedAt: previous?.lastUsedAt,
      lastProgramName: previous?.lastProgramName,
      lastPrice: previous?.lastPrice,
      lastPrograms: previous?.lastPrograms,
    );
  }

  Map<String, dynamic> toJson() => {
        'deviceId': deviceId,
        'deviceNo': deviceNo,
        'storeId': storeId,
        'storeName': storeName,
        'deviceTypeId': deviceTypeId,
        'deviceTypeName': deviceTypeName,
        'moduleType': moduleType,
        'type': type,
        'macAddress': macAddress,
        'qrCode': qrCode,
        'alias': alias,
        'supportsRemoteStart': supportsRemoteStart,
        'lastSeenAt': lastSeenAt.toIso8601String(),
        'lastUsedAt': lastUsedAt?.toIso8601String(),
        'lastProgramName': lastProgramName,
        'lastPrice': lastPrice,
        'lastPrograms': lastPrograms?.toJson(),
      };

  factory CachedDevice.fromJson(Map<String, dynamic> j) {
    final lp = j['lastPrograms'];
    return CachedDevice(
      deviceId: asString(j['deviceId']) ?? '',
      deviceNo: asString(j['deviceNo']) ?? '--',
      storeId: asString(j['storeId']),
      storeName: asString(j['storeName']) ?? '未知洗衣房',
      deviceTypeId: asInt(j['deviceTypeId']) ?? 2,
      deviceTypeName: asString(j['deviceTypeName']) ?? '',
      moduleType: asInt(j['moduleType']) ?? 2,
      type: asInt(j['type']) ?? 1,
      macAddress: asString(j['macAddress']),
      qrCode: asString(j['qrCode']),
      alias: asString(j['alias']) ?? '',
      supportsRemoteStart: asBool(j['supportsRemoteStart'], fallback: true),
      lastSeenAt: parseTime(j['lastSeenAt']) ?? DateTime.now(),
      lastUsedAt: parseTime(j['lastUsedAt']),
      lastProgramName: asString(j['lastProgramName']),
      lastPrice: asDouble(j['lastPrice']),
      lastPrograms: lp is Map ? ProgramInfo.fromCache(asMap(lp)) : null,
    );
  }
}

/// 已知的某一台具体机器（来自历史订单或扫码缓存），用于指定机器下单。
class KnownMachine {
  final String deviceId;
  final String deviceNo;
  final String storeId;
  final String storeName;
  final int deviceTypeId;
  final String deviceTypeName;
  final int moduleType;
  final int type;
  final DateTime? lastUsedAt;
  final bool cached;

  const KnownMachine({
    required this.deviceId,
    required this.deviceNo,
    required this.storeId,
    required this.storeName,
    required this.deviceTypeId,
    this.deviceTypeName = '',
    this.moduleType = 0,
    this.type = 1,
    this.lastUsedAt,
    this.cached = false,
  });

  String get typeLabel => deviceTypeLabel(deviceTypeId, deviceTypeName);
  String get displayNo => deviceNo.trim().isEmpty ? '--' : deviceNo.trim();
}

/// ---------- Scan ----------
enum ScanKind { ready, pendingOrder, blocked, bleUnsupported, error }

class ScanOutcome {
  final ScanKind kind;
  final String message;
  final String? deviceId;
  final String? orderId;
  final CachedDevice? device;
  final Map<String, dynamic> raw;

  const ScanOutcome({
    required this.kind,
    this.message = '',
    this.deviceId,
    this.orderId,
    this.device,
    this.raw = const {},
  });
}

const Map<int, String> kScanBlockedReasons = {
  1: '这台设备正在运行中，请换一台试试',
  11: '这台设备刚被其他人预约了，稍后再试或换一台',
  2: '设备故障中，请联系洗衣房管理员',
  8: '设备已离线，请换一台设备',
  7: '设备尚未开通服务，请联系管理员',
  9: '商家已停用这台设备',
};

/// ---------- Payment ----------
class PaymentChannel {
  final String channel;
  final String name;
  final bool isDefault;
  final String? subtitle;

  const PaymentChannel({required this.channel, required this.name, this.isDefault = false, this.subtitle});

  bool get isAlipay => channel.toLowerCase().contains('alipay');

  factory PaymentChannel.fromJson(Map<String, dynamic> j) {
    final c = asString(j['channel']) ?? '';
    var name = asString(j['name']) ?? '';
    if (name.isEmpty) {
      if (c.contains('alipay')) name = '支付宝';
    }
    return PaymentChannel(
      channel: c,
      name: name.isEmpty ? c : name,
      isDefault: asBool(j['isDefault']),
      subtitle: asString(j['desc'] ?? j['description'] ?? j['tips']),
    );
  }
}

class PayRequest {
  final String channel;
  final String orderId;
  final String? orderInfo;
  final Map<String, dynamic> payInfo;

  const PayRequest({required this.channel, required this.orderId, this.orderInfo, this.payInfo = const {}});

  bool get isAlipay => channel.toLowerCase().contains('alipay');
}

/// ---------- Order ----------
class WpProgram {
  final int type;
  final String name;
  final bool isSelected;
  final double amountYuan;
  final int status;

  const WpProgram({
    required this.type,
    required this.name,
    required this.isSelected,
    required this.amountYuan,
    required this.status,
  });

  factory WpProgram.fromJson(Map<String, dynamic> j) {
    return WpProgram(
      type: asInt(j['type']) ?? 0,
      name: asString(j['name'] ?? j['programName'] ?? j['workModelName']) ?? '',
      isSelected: asBool(j['isSelected']),
      amountYuan: ((asDouble(j['price'] ?? j['totalPrice']) ?? 0) / 100.0),
      status: asInt(j['status']) ?? 0,
    );
  }
}

class WashOrder {
  final String orderId;
  final String? orderNo;
  final int status;
  final int? moduleType;
  final int? type;
  final String? deviceId;
  final String? deviceNo;
  final int? deviceTypeId;
  final String? deviceTypeName;
  final String? storeId;
  final String? storeName;
  final String? storeMobile;
  final String? serviceSubjectId;
  final int? deviceWashModelId;
  final String? programName;
  final double payPrice;
  final double addOnPrice;
  final double totalPrice;
  final DateTime? createdAt;
  final DateTime? payEndAt;
  final DateTime? washStartAt;
  final DateTime? washEndAt;
  final int? remainSeconds;
  final String? errorCode;
  final String? errorMessage;
  final List<WpProgram> addOns;
  final Map<String, dynamic> raw;
  final DateTime fetchedAt;

  const WashOrder({
    required this.orderId,
    this.orderNo,
    required this.status,
    this.moduleType,
    this.type,
    this.deviceId,
    this.deviceNo,
    this.deviceTypeId,
    this.deviceTypeName,
    this.storeId,
    this.storeName,
    this.storeMobile,
    this.serviceSubjectId,
    this.deviceWashModelId,
    this.programName,
    this.payPrice = 0,
    this.addOnPrice = 0,
    required this.totalPrice,
    this.createdAt,
    this.payEndAt,
    this.washStartAt,
    this.washEndAt,
    this.remainSeconds,
    this.errorCode,
    this.errorMessage,
    this.addOns = const [],
    this.raw = const {},
    required this.fetchedAt,
  });

  static const Map<int, String> statusText = {
    10: '已预约',
    20: '已支付',
    21: '启动中',
    22: '自洁启动中',
    24: '正在投放洗衣液',
    29: '退单保护',
    30: '自洁中',
    35: '自洁完成',
    40: '运行中',
    50: '订单完成',
    51: '超时未支付',
    52: '启动失败',
    53: '订单已取消',
    54: '超时未启动',
    60: '故障中',
    61: '故障中',
  };

  String get statusLabel => statusText[status] ?? '处理中';
  bool get canPay => status == 10;
  bool get canStart => status == 20;
  bool get canCancel => status == 10 || status == 20;
  bool get isRunning => const [21, 22, 24, 29, 30, 35, 40].contains(status);
  bool get isActive => status == 10 || status == 20 || isRunning;
  bool get isFinal => !isActive;
  bool get isSuccess => status == 50;
  bool get isBleDevice => hasBleModule(moduleType);
  String get typeLabel => deviceTypeLabel(deviceTypeId, deviceTypeName);

  String get titleName {
    if (programName != null && programName!.trim().isNotEmpty) return programName!.trim();
    return '洗衣订单';
  }

  double get displayTotal => totalPrice > 0 ? totalPrice : payPrice + addOnPrice;

  DateTime? get effectivePayDeadline {
    if (status != 10) return null;
    if (payEndAt != null) return payEndAt;
    if (createdAt != null) return createdAt!.add(const Duration(minutes: 2));
    return fetchedAt.add(const Duration(minutes: 2));
  }

  DateTime? get effectiveWashDeadline {
    if (!isRunning) return null;
    if (washEndAt != null) return washEndAt;
    if (remainSeconds != null) return fetchedAt.add(Duration(seconds: remainSeconds!));
    return null;
  }

  int? remainSecondsAt(DateTime now) {
    final end = effectiveWashDeadline;
    if (end == null) return null;
    final s = end.difference(now).inSeconds;
    return s < 0 ? 0 : s;
  }

  int? paySecondsAt(DateTime now) {
    final end = effectivePayDeadline;
    if (end == null) return null;
    final s = end.difference(now).inSeconds;
    return s < 0 ? 0 : s;
  }

  WashOrder copyWith({
    int? status,
    String? programName,
    int? remainSeconds,
    DateTime? fetchedAt,
    String? deviceNo,
    int? deviceTypeId,
    String? storeName,
  }) {
    return WashOrder(
      orderId: orderId,
      orderNo: orderNo,
      status: status ?? this.status,
      moduleType: moduleType,
      type: type,
      deviceId: deviceId,
      deviceNo: deviceNo ?? this.deviceNo,
      deviceTypeId: deviceTypeId ?? this.deviceTypeId,
      deviceTypeName: deviceTypeName,
      storeId: storeId,
      storeName: storeName ?? this.storeName,
      storeMobile: storeMobile,
      serviceSubjectId: serviceSubjectId,
      deviceWashModelId: deviceWashModelId,
      programName: programName ?? this.programName,
      payPrice: payPrice,
      addOnPrice: addOnPrice,
      totalPrice: totalPrice,
      createdAt: createdAt,
      payEndAt: payEndAt,
      washStartAt: washStartAt,
      washEndAt: washEndAt,
      remainSeconds: remainSeconds ?? this.remainSeconds,
      errorCode: errorCode,
      errorMessage: errorMessage,
      addOns: addOns,
      raw: raw,
      fetchedAt: fetchedAt ?? this.fetchedAt,
    );
  }

  factory WashOrder.fromJson(Map<String, dynamic> j, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final wp = asMap(j['wp_order']);
    final wpPrograms = asMapList(wp['programs']).map(WpProgram.fromJson).toList();
    final addOns = wpPrograms.where((p) => p.isSelected && p.amountYuan > 0).toList();

    double addOn = 0;
    for (final a in addOns) {
      addOn += a.amountYuan;
    }
    // wp_order.totalPrice is in cents (verified from the original cashier logic).
    if (addOn == 0) {
      final wpTotal = asDouble(wp['totalPrice']);
      if (wpTotal != null && wpTotal > 0) addOn = wpTotal / 100.0;
    }

    double pay = 0;
    final payRaw = _firstValue(j, ['payPrice', 'payAmount', 'realPay', 'totalPrice', 'price', 'totalAmount', 'orderAmount']);
    if (payRaw != null) pay = _yuan(payRaw);
    if (pay == 0 && wp['payment'] != null) {
      pay = asDouble(wp['payment']) ?? 0;
      if (pay > 100) pay = pay / 100.0;
    }

    String? programName = asString(
      j['workModelName'] ??
          j['deviceWashModelName'] ??
          j['washModelName'] ??
          j['programName'] ??
          j['modelName'] ??
          wp['workModelName'] ??
          wp['programName'] ??
          j['name'],
    );
    if (programName == null) {
      for (final p in wpPrograms) {
        if (p.type == 1 && p.isSelected && p.name.isNotEmpty) {
          programName = p.name;
          break;
        }
      }
    }
    if (programName == null && j['remark'] != null) {
      final r = j['remark'].toString();
      if (r.isNotEmpty && r.length < 20) programName = r;
    }

    final remain = asInt(j['remainTime'] ?? j['remainingTime'] ?? j['surplusTime'] ?? j['leftTime']);
    final status = asInt(j['status'] ?? j['orderStatus']) ?? 0;

    return WashOrder(
      orderId: asString(j['orderId'] ?? j['id']) ?? '',
      orderNo: asString(j['orderNo'] ?? j['orderNumber'] ?? j['tradeNo']),
      status: status,
      moduleType: asInt(j['moduleType']),
      type: asInt(j['type'] ?? j['orderType']),
      deviceId: asString(j['deviceId']),
      deviceNo: asString(j['deviceNo'] ?? j['deviceNumber']),
      deviceTypeId: asInt(j['deviceTypeId']),
      deviceTypeName: asString(j['deviceTypeName']),
      storeId: asString(j['storeId']),
      storeName: asString(j['storeName']),
      storeMobile: asString(j['storeMobile'] ?? j['storePhone']),
      serviceSubjectId: asString(j['serviceSubjectId']),
      deviceWashModelId: asInt(j['deviceWashModelId'] ?? j['workModelId']),
      programName: programName,
      payPrice: pay,
      addOnPrice: addOn,
      totalPrice: pay + addOn,
      createdAt: parseTime(j['createAt'] ?? j['createdAt'] ?? j['createTime'] ?? j['orderTime'] ?? j['gmtCreate']),
      payEndAt: parseTime(j['payEndTime'] ?? j['payExpireTime'] ?? j['expireTime'] ?? j['lastPayTime']),
      washStartAt: parseTime(j['washStartTime'] ?? j['startTime'] ?? j['beginTime']),
      washEndAt: parseTime(j['washEndTime'] ?? j['endTime'] ?? j['finishTime']),
      remainSeconds: remain,
      errorCode: asString(j['errorCode'] ?? wp['errorCode']),
      errorMessage: asString(j['errorMessage'] ?? wp['errorMessage'] ?? j['reason']),
      addOns: addOns,
      raw: j,
      fetchedAt: t,
    );
  }

  Map<String, dynamic> toCacheJson() => {
        'orderId': orderId,
        'status': status,
        'fetchedAt': fetchedAt.toIso8601String(),
        'raw': raw,
      };
}

class RunningSnapshot {
  final List<WashOrder> orders;
  final DateTime fetchedAt;
  const RunningSnapshot(this.orders, this.fetchedAt);
}

Map<String, dynamic> mergeOrderRaw(Map<String, dynamic> a, Map<String, dynamic> b) {
  final out = Map<String, dynamic>.from(a);
  b.forEach((k, v) {
    if (v != null) out[k] = v;
  });
  return out;
}

String prettyJson(Object? v) => const JsonEncoder.withIndent('  ').convert(v);
