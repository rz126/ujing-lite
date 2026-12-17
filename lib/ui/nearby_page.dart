import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../app_scope.dart';
import '../core/palette.dart';
import '../core/router.dart';
import '../core/squircle.dart';
import '../data/api_client.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'store_page.dart';

Future<void> openNearbyPage(BuildContext context) => pushPage<void>(context, (_) => const NearbyPage());

class NearbyPage extends StatefulWidget {
  const NearbyPage({super.key});

  @override
  State<NearbyPage> createState() => _NearbyPageState();
}

class _NearbyPageState extends State<NearbyPage> {
  static const _scopes = [2000, 10000, 50000];

  bool _busy = false;
  bool _scanned = false;
  String _stage = '正在获取定位…';
  String? _error;
  bool _serviceDisabled = false;
  bool _permissionDeniedForever = false;
  int _scope = 2000;
  List<NearbyStore> _stores = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  String _scopeLabel(int meters) {
    final km = meters / 1000;
    return km >= 1 && km == km.roundToDouble() ? '${km.round()} 公里' : '${km.toStringAsFixed(1)} 公里';
  }

  int? get _nextScope {
    final idx = _scopes.indexOf(_scope);
    if (idx < 0 || idx + 1 >= _scopes.length) return null;
    return _scopes[idx + 1];
  }

  void _fail(String message, {bool serviceDisabled = false, bool deniedForever = false}) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _scanned = true;
      _error = message;
      _serviceDisabled = serviceDisabled;
      _permissionDeniedForever = deniedForever;
    });
  }

  Future<void> _scan({int? scope}) async {
    if (_busy) return;
    final targetScope = scope ?? _scope;
    setState(() {
      _busy = true;
      _stage = '正在获取定位…';
      _error = null;
      _serviceDisabled = false;
      _permissionDeniedForever = false;
      _scope = targetScope;
    });
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _fail('系统定位服务未开启，请打开定位后重试', serviceDisabled: true);
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        final forever = permission == LocationPermission.deniedForever;
        _fail(
          forever ? '定位权限已被永久拒绝，请前往系统设置开启定位权限' : '需要定位权限才能扫描附近的洗衣机',
          deniedForever: forever,
        );
        return;
      }
      Position? pos;
      try {
        // 国内不少机型没有 Google 定位服务，强制走系统 LocationManager 更稳。
        pos = await Geolocator.getCurrentPosition(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.medium,
            forceLocationManager: true,
            timeLimit: const Duration(seconds: 12),
          ),
        );
      } catch (_) {
        pos = await Geolocator.getLastKnownPosition();
      }
      if (pos == null) {
        _fail('定位失败，请移动到开阔处或检查定位服务后重试');
        return;
      }
      if (!mounted) return;
      final lat = pos.latitude;
      final lng = pos.longitude;
      setState(() => _stage = '正在扫描附近洗衣房…');
      final stores = await AppScope.read(context).nearbyStores(
        lat: lat,
        lng: lng,
        scope: targetScope,
        onProgress: (found) {
          if (!mounted) return;
          setState(() => _stage = '正在扫描附近洗衣房… 已找到 $found 家');
        },
      );
      if (!mounted) return;
      setState(() {
        _stores = stores;
        _busy = false;
        _scanned = true;
      });
    } catch (e) {
      _fail(e is ApiException ? e.message : '扫描失败，请检查网络后重试');
    }
  }

  Future<void> _openStore(NearbyStore store) async {
    if (_busy) return;
    await openStorePage(context, store);
  }

  Future<void> _openSystemSettings() async {
    if (_serviceDisabled) {
      await Geolocator.openLocationSettings();
    } else {
      await Geolocator.openAppSettings();
    }
    if (mounted) await _scan();
  }

  bool _hasCached(AppState st, NearbyStore store) {
    return st.devices.any((d) => d.storeId == store.id);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final st = AppScope.of(context);
    return ColoredBox(
      color: pal.bg,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.lg, 10, Sp.lg, 6),
              child: Row(
                children: [
                  SIconButton(
                    icon: LucideIcons.chevronLeft,
                    semanticLabel: '返回',
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: Sp.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('附近洗衣房', style: AppText.h2(pal.text, size: 18)),
                        Text(
                          '定位后自动扫描附近所有洗衣房',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption(pal.textSecondary, size: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Sp.sm),
                  SIconButton(
                    icon: LucideIcons.refreshCw,
                    semanticLabel: '重新扫描附近洗衣房',
                    onTap: _busy ? null : () => _scan(),
                  ),
                ],
              ),
            ),
            Expanded(child: _body(context, pal, st)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AppPalette pal, AppState st) {
    if (_stores.isEmpty && (_busy || !_scanned)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SSpinner(color: pal.textTertiary, size: 22, stroke: 2),
              const SizedBox(height: 14),
              Text(_stage, style: AppText.small(pal.textSecondary, size: 13.5)),
            ],
          ),
        ),
      );
    }

    if (_stores.isEmpty && _error != null) {
      final canOpenSettings = _serviceDisabled || _permissionDeniedForever;
      return SingleChildScrollView(
        padding: const EdgeInsets.only(top: 48),
        child: EmptyState(
          icon: _serviceDisabled || _permissionDeniedForever ? LucideIcons.mapPinOff : LucideIcons.locateOff,
          title: _serviceDisabled ? '定位服务未开启' : (_permissionDeniedForever ? '需要定位权限' : '扫描失败'),
          message: '$_error\n\n仅用于查找附近的洗衣房，不会上传或保存你的位置。',
          action: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (canOpenSettings) ...[
                SButton(
                  label: _serviceDisabled ? '打开系统定位' : '前往应用设置',
                  icon: LucideIcons.settings,
                  size: SButtonSize.md,
                  expanded: false,
                  onPressed: _openSystemSettings,
                ),
                const SizedBox(height: 10),
              ],
              SButton(
                label: '重新扫描',
                icon: LucideIcons.refreshCw,
                variant: canOpenSettings ? SButtonVariant.secondary : SButtonVariant.primary,
                size: SButtonSize.md,
                expanded: false,
                onPressed: () => _scan(),
              ),
            ],
          ),
        ),
      );
    }

    if (_stores.isEmpty && _scanned) {
      final next = _nextScope;
      return SingleChildScrollView(
        padding: const EdgeInsets.only(top: 48),
        child: EmptyState(
          icon: LucideIcons.radar,
          title: '${_scopeLabel(_scope)}没有可用洗衣房',
          message: '可以扩大搜索范围再试试，或者直接用机身二维码扫码添加。',
          action: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (next != null) ...[
                SButton(
                  label: '扩大到 ${_scopeLabel(next)}',
                  icon: LucideIcons.radar,
                  size: SButtonSize.md,
                  expanded: false,
                  onPressed: () => _scan(scope: next),
                ),
                const SizedBox(height: 10),
              ],
              SButton(
                label: '重新扫描',
                icon: LucideIcons.refreshCw,
                variant: next != null ? SButtonVariant.secondary : SButtonVariant.primary,
                size: SButtonSize.md,
                expanded: false,
                onPressed: () => _scan(),
              ),
            ],
          ),
        ),
      );
    }

    final next = _nextScope;
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PillTag('已定位 · ${_scopeLabel(_scope)}', icon: LucideIcons.mapPin, accent: true, dense: true),
              const Spacer(),
              if (_busy) ...[
                SSpinner(color: pal.textTertiary, size: 13, stroke: 1.8),
                const SizedBox(width: 6),
                Text(_stage, style: AppText.caption(pal.textTertiary, size: 11.5)),
              ] else
                Text('找到 ${_stores.length} 家洗衣房', style: AppText.caption(pal.textTertiary, size: 11.5)),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            SSurface(
              radius: Rd.md,
              color: pal.surfaceMuted,
              borderColor: const Color(0x00000000),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(LucideIcons.circleAlert, size: 14, color: pal.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_error!, style: AppText.small(pal.textSecondary, size: 12.5)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          for (final store in _stores)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _StoreCard(
                store: store,
                cached: _hasCached(st, store),
                busy: _busy,
                onTap: () => _openStore(store),
              ),
            ),
          if (next != null) ...[
            const SizedBox(height: 2),
            SButton(
              label: '扩大到 ${_scopeLabel(next)}搜索',
              icon: LucideIcons.radar,
              variant: SButtonVariant.tile,
              size: SButtonSize.md,
              onPressed: _busy ? null : () => _scan(scope: next),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1.5),
                child: Icon(LucideIcons.info, size: 13, color: pal.textTertiary),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '点击洗衣房会保存到设备列表，先选机型，再选具体机器编号下单；付款后可在订单里在线启动。',
                  style: AppText.caption(pal.textTertiary, size: 11.5).copyWith(height: 1.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StoreCard extends StatelessWidget {
  final NearbyStore store;
  final bool cached;
  final bool busy;
  final VoidCallback onTap;

  const _StoreCard({
    required this.store,
    required this.cached,
    required this.busy,
    required this.onTap,
  });

  String? get _distanceText {
    final d = store.distance;
    if (d <= 0) return null;
    if (d < 1) return '${(d * 1000).round()} m';
    return '${d.toStringAsFixed(1)} km';
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final s = store;
    final subParts = <String>[
      if (s.serviceSubjectName != null && s.serviceSubjectName!.trim().isNotEmpty) s.serviceSubjectName!.trim(),
      ?_distanceText,
    ];
    final address = s.address?.trim();
    final badges = s.badges;
    return Pressable(
      onTap: busy ? null : onTap,
      semanticLabel: '${s.name} 选择机型',
      pressedScale: 0.985,
      child: SSurface(
        radius: Rd.xl,
        color: pal.surface,
        borderColor: cached ? pal.primary.withValues(alpha: 0.45) : pal.border,
        padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
        child: Row(
          children: [
            WasherGlyph(deviceTypeId: 2, size: 46, accent: true, flat: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong(pal.text, size: 15)),
                  if (subParts.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.small(pal.textSecondary, size: 12.5),
                    ),
                  ],
                  if (address != null && address.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption(pal.textTertiary, size: 11.5),
                    ),
                  ],
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (badges.isNotEmpty)
                        for (final b in badges)
                          PillTag(b.num > 0 ? '${b.label} ${b.num} 台' : b.label, accent: true, dense: true)
                      else
                        PillTag('共 ${s.deviceNum} 台', icon: LucideIcons.washingMachine, dense: true),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (cached)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const PillTag('已添加', accent: true, dense: true, icon: LucideIcons.check),
                  const SizedBox(height: 6),
                  Icon(LucideIcons.chevronRight, size: 18, color: pal.textTertiary),
                ],
              )
            else
              SButton(
                label: '查看',
                trailingIcon: LucideIcons.chevronRight,
                size: SButtonSize.sm,
                expanded: false,
                onPressed: busy ? null : onTap,
              ),
          ],
        ),
      ),
    );
  }
}
