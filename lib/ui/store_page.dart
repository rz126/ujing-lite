import 'package:figma_squircle/figma_squircle.dart';
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../app_scope.dart';
import '../core/palette.dart';
import '../core/router.dart';
import '../core/squircle.dart';
import '../data/api_client.dart';
import '../models/models.dart';
import 'common.dart';
import 'machine_page.dart';

Future<void> openStorePage(BuildContext context, NearbyStore store) {
  return pushPage<void>(context, (_) => StorePage(store: store));
}

class StorePage extends StatefulWidget {
  final NearbyStore store;

  const StorePage({super.key, required this.store});

  @override
  State<StorePage> createState() => _StorePageState();
}

class _StorePageState extends State<StorePage> {
  List<StoreDeviceTag>? _tags;
  List<KnownMachine> _known = const [];
  bool _loading = true;
  bool _derived = false;
  String? _error;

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
    final store = widget.store;
    final st = AppScope.read(context);
    List<StoreDeviceTag>? tags;
    var derived = false;
    try {
      final remote = await st.loadStoreTags(store.id);
      if (remote.isNotEmpty) tags = remote;
    } on UnauthorizedException {
      if (!mounted) return;
      setState(() => _loading = false);
      return;
    } catch (_) {
      // 非预约门店的 store/info 会返回“暂不支持预约”，改用门店徽标推算机型。
    }
    if (tags == null || tags.isEmpty) {
      final fallback = store.derivedTags;
      if (fallback.isNotEmpty) {
        tags = fallback;
        derived = true;
      }
    }
    if (!mounted) return;
    if (tags == null || tags.isEmpty) {
      setState(() {
        _tags = [];
        _loading = false;
        _derived = false;
        _error = '没有获取到这家洗衣房的机型信息，可以尝试刷新或扫码添加机器。';
      });
      return;
    }
    final loaded = tags;
    setState(() {
      _tags = loaded;
      _loading = false;
      _derived = derived;
      _error = null;
    });
    unawaited(_loadKnown());
    try {
      // 点击洗衣房即把该门店的所有机型保存到设备列表，方便下次直接进入。
      await st.saveStoreDevices(store, loaded);
    } catch (_) {}
  }

  Future<void> _loadKnown() async {
    try {
      final list = await AppScope.read(context).machinesForStore(
        storeId: widget.store.id,
        storeName: widget.store.name,
      );
      if (!mounted) return;
      setState(() => _known = list);
    } catch (_) {}
  }

  List<KnownMachine> _knownFor(StoreDeviceTag tag) {
    final wantDryer = isDryerType(tag.deviceTypeId);
    return _known.where((m) {
      if (m.deviceTypeId == tag.deviceTypeId) return true;
      return wantDryer && isDryerType(m.deviceTypeId);
    }).toList();
  }

  Future<void> _select(StoreDeviceTag tag) async {
    await openMachineListPage(context, widget.store, tag);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final store = widget.store;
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
                        Text(store.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.h2(pal.text, size: 18)),
                        Text(
                          '选择机型',
                          style: AppText.caption(pal.textSecondary, size: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Sp.sm),
                  SIconButton(
                    icon: LucideIcons.refreshCw,
                    semanticLabel: '刷新机型列表',
                    onTap: _loading ? null : () => _load(),
                  ),
                ],
              ),
            ),
            Expanded(child: _body(context, pal)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AppPalette pal) {
    final store = widget.store;
    final tags = _tags;
    final idle = tags?.fold<int>(0, (a, t) => a + t.idleNum) ?? 0;
    final total = tags?.fold<int>(0, (a, t) => a + t.totalNum) ?? 0;
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StoreHero(store: store),
          const SizedBox(height: 10),
          _Notice(
            icon: LucideIcons.bookmarkCheck,
            text: '已把这家洗衣房的机型保存到设备列表，下次可从「洗衣机」直接进入。',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text('选择机型', style: AppText.h3(pal.text, size: 16)),
              const Spacer(),
              if (tags != null && tags.isNotEmpty && !_loading)
                Text(
                  '空闲 $idle / 共 $total 台',
                  style: AppText.caption(pal.textTertiary, size: 12),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loading && tags == null)
            Padding(
              padding: const EdgeInsets.only(top: 48),
              child: Column(
                children: [
                  SSpinner(color: pal.textTertiary, size: 22, stroke: 2),
                  const SizedBox(height: 14),
                  Text('正在获取门店机型…', style: AppText.small(pal.textSecondary, size: 13.5)),
                ],
              ),
            )
          else if (_error != null && (tags == null || tags.isEmpty))
            EmptyState(
              icon: LucideIcons.washingMachine,
              title: '机型列表加载失败',
              message: _error!,
              action: SButton(
                label: '重新加载',
                icon: LucideIcons.refreshCw,
                size: SButtonSize.md,
                expanded: false,
                onPressed: () => _load(),
              ),
            )
          else ...[
            if (_error != null) ...[
              _Notice(icon: LucideIcons.circleAlert, text: _error!),
              const SizedBox(height: 10),
            ],
            for (final tag in tags!)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _MachineCard(
                  tag: tag,
                  derived: _derived,
                  known: _knownFor(tag),
                  onTap: () => _select(tag),
                ),
              ),
            const SizedBox(height: 4),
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
                    '选择机型后进入机器列表，指定具体机器编号下单；付款完成即可在订单中在线启动。',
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

class _StoreHero extends StatelessWidget {
  final NearbyStore store;

  const _StoreHero({required this.store});

  String? get _distanceText {
    final d = store.distance;
    if (d <= 0) return null;
    if (d < 1) return '${(d * 1000).round()} m';
    return '${d.toStringAsFixed(1)} km';
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final subParts = <String>[
      if (store.serviceSubjectName != null && store.serviceSubjectName!.trim().isNotEmpty)
        store.serviceSubjectName!.trim(),
      ?_distanceText,
    ];
    final address = store.address?.trim();
    return SSurface(
      radius: Rd.xxl,
      color: pal.surface,
      borderColor: pal.border,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              WasherGlyph(deviceTypeId: 2, size: 54, accent: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(store.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.h2(pal.text, size: 19)),
                    if (subParts.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(subParts.join(' · '), style: AppText.small(pal.textSecondary, size: 13)),
                    ],
                    if (address != null && address.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(address, style: AppText.caption(pal.textTertiary, size: 11.5)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (store.badges.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final b in store.badges)
                  PillTag(b.num > 0 ? '${b.label} ${b.num} 台' : b.label, accent: true, dense: true),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Notice({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return SSurface(
      radius: Rd.md,
      color: pal.surfaceMuted,
      borderColor: const Color(0x00000000),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 1.5), child: Icon(icon, size: 14, color: pal.textSecondary)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: AppText.small(pal.textSecondary, size: 12.5).copyWith(height: 1.5))),
        ],
      ),
    );
  }
}

class _MachineCard extends StatelessWidget {
  final StoreDeviceTag tag;
  final bool derived;
  final List<KnownMachine> known;
  final VoidCallback onTap;

  const _MachineCard({required this.tag, required this.derived, required this.known, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final available = tag.idleNum > 0;
    final statusText = !available
        ? (tag.waitTime > 0 ? '暂无空闲 · 等待约 ${tag.waitTime} 分钟' : '暂无空闲')
        : '空闲 ${tag.idleNum} / 共 ${tag.totalNum} 台';
    return Pressable(
      onTap: onTap,
      semanticLabel: '${tag.label} $statusText',
      pressedScale: 0.985,
      child: SSurface(
        radius: Rd.xl,
        color: pal.surface,
        borderColor: pal.border,
        padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
        child: Row(
          children: [
            WasherGlyph(deviceTypeId: tag.deviceTypeId, size: 46, accent: available, flat: !available),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          tag.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.bodyStrong(pal.text, size: 15),
                        ),
                      ),
                      if (derived) ...[
                        const SizedBox(width: 6),
                        const PillTag('按门店类型', dense: true),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(statusText, style: AppText.small(pal.textSecondary, size: 12.5)),
                  if (known.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      '已识别 ${known.take(4).map((m) => '${m.displayNo} 号机').join('、')}${known.length > 4 ? ' 等 ${known.length} 台' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption(pal.primary, size: 11.5),
                    ),
                  ],
                  if (tag.totalNum > 0 && tag.totalNum <= 12) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < tag.totalNum; i++) _MachineDot(idle: i < tag.idleNum),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            SButton(
              label: '选择',
              trailingIcon: LucideIcons.chevronRight,
              size: SButtonSize.sm,
              expanded: false,
              onPressed: onTap,
            ),
          ],
        ),
      ),
    );
  }
}

class _MachineDot extends StatelessWidget {
  final bool idle;

  const _MachineDot({required this.idle});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      width: 26,
      height: 26,
      decoration: ShapeDecoration(
        color: idle ? pal.primarySoftStrong : pal.surfaceMuted,
        shape: SmoothRectangleBorder(
          borderRadius: smoothRadius(9),
          side: BorderSide(color: idle ? pal.primary.withValues(alpha: 0.35) : pal.border, width: 1),
        ),
      ),
      child: Icon(
        LucideIcons.washingMachine,
        size: 14,
        color: idle ? pal.primary : pal.textTertiary,
      ),
    );
  }
}
