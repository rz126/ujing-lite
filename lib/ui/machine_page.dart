import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../app_scope.dart';
import '../core/format.dart';
import '../core/palette.dart';
import '../core/router.dart';
import '../core/squircle.dart';
import '../core/toast.dart';
import '../data/api_client.dart';
import '../models/models.dart';
import 'common.dart';
import 'program_page.dart';
import 'scanner_page.dart';

/// 打开某家洗衣房某个机型的具体机器列表（指定设备编号下单）。
Future<void> openMachineListPage(BuildContext context, NearbyStore store, StoreDeviceTag tag) {
  return pushPage<void>(context, (_) => MachineListPage(store: store, tag: tag));
}

/// 点击设备列表中的条目：门店机型条目进入机器列表，具体机器直接进入程序页。
Future<void> openCachedDeviceEntry(BuildContext context, CachedDevice device, {ProgramInfo? initial}) {
  if (device.isReservation) {
    final store = NearbyStore(
      id: device.storeId ?? '',
      name: device.storeName,
      reservationEnabled: true,
    );
    final tag = StoreDeviceTag(
      deviceTypeId: device.deviceTypeId,
      deviceTypeName: device.deviceTypeName,
    );
    return openMachineListPage(context, store, tag);
  }
  return openProgramPage(context, device.deviceId, initial: initial ?? device.lastPrograms);
}

class MachineListPage extends StatefulWidget {
  final NearbyStore store;
  final StoreDeviceTag tag;

  const MachineListPage({super.key, required this.store, required this.tag});

  @override
  State<MachineListPage> createState() => _MachineListPageState();
}

class _MachineListPageState extends State<MachineListPage> {
  List<KnownMachine>? _machines;
  bool _loading = true;
  String? _error;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final st = AppScope.read(context);
      final all = await st.machinesForStore(
        storeId: widget.store.id,
        storeName: widget.store.name,
      );
      final wantDryer = isDryerType(widget.tag.deviceTypeId);
      final list = all.where((m) {
        if (m.deviceTypeId == widget.tag.deviceTypeId) return true;
        // 门店徽标只能区分“洗/烘/鞋”，烘干类机型按大类归并，避免漏掉已知机器。
        return wantDryer && isDryerType(m.deviceTypeId);
      }).toList();
      if (!mounted) return;
      setState(() {
        _machines = list;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      if (e is UnauthorizedException) {
        setState(() => _loading = false);
        return;
      }
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.message : '获取机器列表失败，请稍后重试';
      });
    }
  }

  Future<void> _pick(KnownMachine machine) async {
    if (_busyId != null) return;
    setState(() => _busyId = machine.deviceId);
    try {
      final st = AppScope.read(context);
      final device = await st.cacheKnownMachine(machine, store: widget.store, tag: widget.tag);
      if (!mounted) return;
      setState(() => _busyId = null);
      await openProgramPage(context, device.deviceId);
      if (mounted) await _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyId = null);
      showToast(e is ApiException ? e.message : '操作失败，请稍后重试', error: true);
    }
  }

  Future<void> _scanAdd() async {
    final outcome = await pushPage<ScanOutcome>(context, (_) => const ScannerPage());
    if (!mounted || outcome == null) return;
    if (outcome.kind != ScanKind.ready) {
      await handleScanOutcome(context, outcome);
      return;
    }
    final device = outcome.device;
    final deviceId = outcome.deviceId ?? device?.deviceId ?? '';
    if (device == null || deviceId.isEmpty) {
      showToast('未识别到设备信息，请重新扫码', error: true);
      return;
    }
    final sid = widget.store.id;
    final devStoreId = device.storeId ?? '';
    if (sid.isNotEmpty && devStoreId.isNotEmpty && sid != devStoreId) {
      showToast('这台机器不属于「${widget.store.name}」，请重新扫码', error: true);
      return;
    }
    final typeOk = device.deviceTypeId == widget.tag.deviceTypeId ||
        (isDryerType(device.deviceTypeId) && isDryerType(widget.tag.deviceTypeId));
    if (!typeOk) {
      await _load(silent: true);
      if (!mounted) return;
      showToast('已添加 ${device.deviceNo} 号机，但它不属于当前机型', error: true);
      return;
    }
    await _load(silent: true);
    if (!mounted) return;
    showToast('已添加 ${device.deviceNo} 号机');
    await openProgramPage(context, deviceId, initial: null);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final store = widget.store;
    final tag = widget.tag;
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
                        Text(
                          store.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.h2(pal.text, size: 18),
                        ),
                        Text(
                          '${tag.label} · 选择机器编号',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption(pal.textSecondary, size: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Sp.sm),
                  SIconButton(
                    icon: LucideIcons.qrCode,
                    semanticLabel: '扫码添加这台机器',
                    onTap: _scanAdd,
                  ),
                  const SizedBox(width: 4),
                  SIconButton(
                    icon: LucideIcons.refreshCw,
                    semanticLabel: '刷新机器列表',
                    onTap: _loading ? null : () => _load(),
                  ),
                ],
              ),
            ),
            Expanded(child: _body(context, pal, store, tag)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AppPalette pal, NearbyStore store, StoreDeviceTag tag) {
    final machines = _machines;
    final total = tag.totalNum > 0 ? tag.totalNum : store.deviceNum;
    final idle = tag.idleNum;
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SSurface(
            radius: Rd.xxl,
            color: pal.surface,
            borderColor: pal.border,
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 15),
            child: Row(
              children: [
                WasherGlyph(deviceTypeId: tag.deviceTypeId, size: 50, accent: true),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tag.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.h2(pal.text, size: 17)),
                      const SizedBox(height: 4),
                      Text(
                        total > 0
                            ? '空闲 $idle / 共 $total 台${tag.waitTime > 0 && idle <= 0 ? ' · 预计等待 ${tag.waitTime} 分钟' : ''}'
                            : '选择具体的机器编号下单',
                        style: AppText.small(pal.textSecondary, size: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (total > 0) ...[
            const SizedBox(height: 12),
            _DeviceOverview(total: total, idle: idle),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Text('已识别编号的机器', style: AppText.h3(pal.text, size: 16)),
              const Spacer(),
              if (machines != null && !_loading)
                Text('${machines.length} 台', style: AppText.caption(pal.textTertiary, size: 12)),
            ],
          ),
          const SizedBox(height: 10),
          if (_loading && machines == null)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Column(
                children: [
                  SSpinner(color: pal.textTertiary, size: 22, stroke: 2),
                  const SizedBox(height: 14),
                  Text('正在查找已知机器…', style: AppText.small(pal.textSecondary, size: 13.5)),
                ],
              ),
            )
          else ...[
            if (_error != null) ...[
              SSurface(
                radius: Rd.md,
                color: pal.surfaceMuted,
                borderColor: const Color(0x00000000),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1.5),
                      child: Icon(LucideIcons.circleAlert, size: 14, color: pal.textSecondary),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_error!, style: AppText.small(pal.textSecondary, size: 12.5).copyWith(height: 1.5)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (machines == null || machines.isEmpty)
              EmptyState(
                icon: LucideIcons.washingMachine,
                title: total > 0 ? '本店共 $total 台${tag.label}，尚未识别具体编号' : '还没有这台机器的编号',
                message: '上方已按门店汇总显示设备数量；具体机器编号需要扫描机身二维码（或从相册选图）添加，也可以在历史订单中自动带入。',
                action: SButton(
                  label: '扫码 / 选图添加这台机器',
                  icon: LucideIcons.qrCode,
                  size: SButtonSize.md,
                  expanded: false,
                  onPressed: _scanAdd,
                ),
              )
            else
              for (final m in machines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _MachineTile(
                    machine: m,
                    busy: _busyId == m.deviceId,
                    enabled: _busyId == null,
                    onTap: () => _pick(m),
                  ),
                ),
            const SizedBox(height: 2),
            SButton(
              label: '扫码添加其他机器',
              icon: LucideIcons.qrCode,
              variant: SButtonVariant.tile,
              size: SButtonSize.md,
              onPressed: _busyId == null ? _scanAdd : null,
            ),
            const SizedBox(height: 12),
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
                    '选中具体机器后会按该机器的编号直接下单，不会随机换成其他机器。',
                    style: AppText.caption(pal.textTertiary, size: 11.5).copyWith(height: 1.5),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DeviceOverview extends StatelessWidget {
  final int total;
  final int idle;

  const _DeviceOverview({required this.total, required this.idle});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final idleCount = idle.clamp(0, total);
    final shown = total > 48 ? 48 : total;
    final extra = total - shown;
    return SSurface(
      radius: Rd.xl,
      color: pal.surface,
      borderColor: pal.border,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('设备总览', style: AppText.bodyStrong(pal.text, size: 14)),
              const Spacer(),
              Icon(LucideIcons.circle, size: 8, color: pal.primary),
              const SizedBox(width: 4),
              Text('空闲 $idleCount', style: AppText.caption(pal.textSecondary, size: 11.5)),
              const SizedBox(width: 10),
              Icon(LucideIcons.circle, size: 8, color: pal.borderStrong),
              const SizedBox(width: 4),
              Text('使用中 ${total - idleCount}', style: AppText.caption(pal.textSecondary, size: 11.5)),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < shown; i++) _OverviewDot(idle: i < idleCount),
              if (extra > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 2),
                  child: Text('+$extra', style: AppText.caption(pal.textTertiary, size: 12)),
                ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            '按门店机型汇总显示每台机器的空闲情况，未识别编号的机器不会随机替代下单。',
            style: AppText.caption(pal.textTertiary, size: 11).copyWith(height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _OverviewDot extends StatelessWidget {
  final bool idle;

  const _OverviewDot({required this.idle});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      width: 24,
      height: 24,
      decoration: ShapeDecoration(
        color: idle ? pal.primarySoftStrong : pal.surfaceMuted,
        shape: SmoothRectangleBorder(
          borderRadius: smoothRadius(8),
          side: BorderSide(color: idle ? pal.primary.withValues(alpha: 0.35) : pal.border, width: 1),
        ),
      ),
      child: Icon(
        LucideIcons.washingMachine,
        size: 13,
        color: idle ? pal.primary : pal.textTertiary,
      ),
    );
  }
}

class _MachineTile extends StatelessWidget {
  final KnownMachine machine;
  final bool busy;
  final bool enabled;
  final VoidCallback onTap;

  const _MachineTile({
    required this.machine,
    required this.busy,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final m = machine;
    final meta = m.lastUsedAt != null
        ? '最近下单 ${relTime(m.lastUsedAt!)}'
        : (m.cached ? '已扫码添加' : '历史订单');
    return Pressable(
      onTap: enabled && !busy ? onTap : null,
      semanticLabel: '${m.displayNo} 号机 ${m.typeLabel}',
      pressedScale: 0.985,
      child: SSurface(
        radius: Rd.xl,
        color: pal.surface,
        borderColor: pal.border,
        padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
        child: Row(
          children: [
            WasherGlyph(deviceTypeId: m.deviceTypeId, size: 46, accent: true, flat: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          m.displayNo == '--' ? '未编号机器' : '${m.displayNo} 号机',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.bodyStrong(pal.text, size: 15.5),
                        ),
                      ),
                      if (m.cached) ...[
                        const SizedBox(width: 6),
                        const PillTag('已添加', accent: true, dense: true, icon: LucideIcons.check),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(m.typeLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.small(pal.textSecondary, size: 12.5)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(LucideIcons.clock, size: 12, color: pal.textTertiary),
                      const SizedBox(width: 4),
                      Text(meta, style: AppText.caption(pal.textTertiary, size: 11.5)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (busy)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: SSpinner(color: pal.textTertiary, size: 16, stroke: 1.8),
              )
            else
              SButton(
                label: '选择',
                trailingIcon: LucideIcons.chevronRight,
                size: SButtonSize.sm,
                expanded: false,
                onPressed: enabled ? onTap : null,
              ),
          ],
        ),
      ),
    );
  }
}
