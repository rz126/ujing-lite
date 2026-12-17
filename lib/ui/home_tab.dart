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
import 'cashier_sheet.dart';
import 'common.dart';
import 'devices_tab.dart';
import 'machine_page.dart';
import 'nearby_page.dart';
import 'order_view.dart';
import 'scanner_page.dart';

class HomeTab extends StatelessWidget {
  final ValueChanged<int> onNavigate;
  const HomeTab({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final state = AppScope.of(context);
    final active = state.spotlightOrder;
    final devices = state.devices;
    final history = state.history;
    final session = state.session;
    final initial = (session?.displayName ?? '净').characters.first;

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 170),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.xl, 16, Sp.lg, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${greetingFor(DateTime.now())}，${session?.displayName ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.small(pal.textSecondary, size: 13),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text('今天要洗点什么？', style: AppText.h1(pal.text, size: 26)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Pressable(
                    onTap: () => onNavigate(3),
                    semanticLabel: '我的',
                    pressedScale: 0.94,
                    child: SSurface(
                      width: 44,
                      height: 44,
                      radius: 15,
                      color: pal.surface,
                      borderColor: pal.border,
                      child: Center(child: Text(initial, style: AppText.bodyStrong(pal.text, size: 16))),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: active != null ? _ActiveOrderCard(order: active) : const _ScanHero(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Pressable(
                onTap: () => openNearbyPage(context),
                semanticLabel: '附近洗衣机',
                pressedScale: 0.985,
                child: SSurface(
                  radius: Rd.xl,
                  color: pal.surface,
                  borderColor: pal.border,
                  padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
                  child: Row(
                    children: [
                      SSurface(
                        width: 38,
                        height: 38,
                        radius: 13,
                        color: pal.primarySoft,
                        borderColor: const Color(0x00000000),
                        child: Center(child: Icon(LucideIcons.mapPin, size: 18, color: pal.primary)),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('附近洗衣机', style: AppText.bodyStrong(pal.text, size: 14)),
                            const SizedBox(height: 2),
                            Text(
                              '定位自动扫描附近可用机器，一键添加',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.caption(pal.textSecondary, size: 11.5),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(LucideIcons.chevronRight, size: 18, color: pal.textTertiary),
                    ],
                  ),
                ),
              ),
            ),
            SectionHeader(
              title: '我的洗衣机',
              actionLabel: devices.isNotEmpty ? '全部 ${devices.length} 台' : null,
              actionIcon: LucideIcons.chevronRight,
              onAction: devices.isNotEmpty ? () => onNavigate(1) : null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: devices.isEmpty
                  ? _EmptyDevicesCard(onTap: () => startScanFlow(context))
                  : Column(
                      children: [
                        for (final d in devices.take(3))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: DeviceCard(
                              device: d,
                              onTap: () => openCachedDeviceEntry(context, d, initial: d.lastPrograms),
                              onMenu: null,
                            ),
                          ),
                      ],
                    ),
            ),
            if (history.isNotEmpty) ...[
              SectionHeader(
                title: '最近订单',
                actionLabel: '全部记录',
                actionIcon: LucideIcons.chevronRight,
                onAction: () => onNavigate(2),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    for (final o in history.take(2))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: OrderListTile(
                          order: o,
                          onTap: () => pushPage<void>(context, (_) => OrderPage(orderId: o.orderId)),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ScanHero extends StatelessWidget {
  const _ScanHero();

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Pressable(
      onTap: () => startScanFlow(context),
      semanticLabel: '扫码洗衣',
      pressedScale: 0.985,
      child: SSurface(
        radius: Rd.xxl,
        color: pal.surfaceStrong,
        borderColor: const Color(0x00000000),
        elevation: 14,
        padding: const EdgeInsets.fromLTRB(20, 20, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('扫码洗衣', style: AppText.h2(pal.onStrong, size: 24)),
                      const SizedBox(height: 7),
                      Text(
                        '对准洗衣机机身二维码\n选好程序即可下单、支付并启动',
                        style: AppText.small(pal.onStrongMuted, size: 12.5).copyWith(height: 1.55),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SSurface(
                  width: 58,
                  height: 58,
                  radius: 20,
                  color: pal.primary,
                  borderColor: const Color(0x00000000),
                  elevation: 6,
                  child: Center(child: Icon(LucideIcons.qrCode, size: 26, color: pal.onPrimary)),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(height: 1, color: pal.onStrongMuted.withValues(alpha: 0.22)),
            const SizedBox(height: 14),
            Row(
              children: [
                _Step(icon: LucideIcons.scanLine, label: '扫码识别', color: pal.onStrong, muted: pal.onStrongMuted),
                _Arrow(color: pal.onStrongMuted),
                _Step(icon: LucideIcons.wallet, label: '在线支付', color: pal.onStrong, muted: pal.onStrongMuted),
                _Arrow(color: pal.onStrongMuted),
                _Step(icon: LucideIcons.power, label: '启动洗衣', color: pal.onStrong, muted: pal.onStrongMuted),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color muted;

  const _Step({required this.icon, required this.label, required this.color, required this.muted});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: muted),
        const SizedBox(width: 5),
        Text(label, style: AppText.caption(color, size: 11.5)),
      ],
    );
  }
}

class _Arrow extends StatelessWidget {
  final Color color;
  const _Arrow({required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Center(child: Icon(LucideIcons.chevronRight, size: 14, color: color.withValues(alpha: 0.55))),
    );
  }
}

class _EmptyDevicesCard extends StatelessWidget {
  final VoidCallback onTap;
  const _EmptyDevicesCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Pressable(
      onTap: onTap,
      semanticLabel: '扫码添加洗衣机',
      pressedScale: 0.985,
      child: SSurface(
        radius: Rd.xl,
        color: pal.surface,
        borderColor: pal.border,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const WasherGlyph(size: 44, flat: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('还没有缓存的洗衣机', style: AppText.bodyStrong(pal.text, size: 14)),
                  const SizedBox(height: 3),
                  Text('扫码后自动保存在本机，下次直接下单', style: AppText.caption(pal.textSecondary, size: 11.5)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const PillTag('去扫码', accent: true, dense: true, icon: LucideIcons.qrCode),
          ],
        ),
      ),
    );
  }
}

class _ActiveOrderCard extends StatefulWidget {
  final WashOrder order;
  const _ActiveOrderCard({required this.order});

  @override
  State<_ActiveOrderCard> createState() => _ActiveOrderCardState();
}

class _ActiveOrderCardState extends State<_ActiveOrderCard> {
  bool _busy = false;

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await AppScope.read(context).startOrder(widget.order.orderId);
      if (mounted) showToast('已发送启动指令');
    } catch (e) {
      if (mounted) showToast(e is ApiException ? e.message : '启动失败，请稍后重试', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final order = AppScope.of(context).orderFor(widget.order.orderId) ?? widget.order;
    return SSurface(
      radius: Rd.xxl,
      color: pal.surface,
      borderColor: pal.border,
      padding: const EdgeInsets.fromLTRB(18, 17, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PillTag(order.statusLabel, accent: true, icon: orderStatusIcon(order)),
              const Spacer(),
              Text(
                '${fmtShortDate(order.createdAt ?? order.fetchedAt)} ${fmtTime(order.createdAt ?? order.fetchedAt)}',
                style: AppText.caption(pal.textTertiary, size: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(order.titleName, style: AppText.h1(pal.text, size: 22)),
          const SizedBox(height: 5),
          Text(
            '${order.storeName ?? '自助洗衣房'} · ${order.deviceNo ?? '--'} 号机 · ${order.typeLabel}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.small(pal.textSecondary, size: 13),
          ),
          const SizedBox(height: 16),
          ClockBuilder(builder: (context, now) => _progressBlock(context, order, now)),
          const SizedBox(height: 16),
          if (order.canPay) ...[
            SButton(
              label: '去支付 ${money(order.displayTotal)}',
              icon: LucideIcons.creditCard,
              onPressed: () => showCashierSheet(context, order.orderId),
            ),
            const SizedBox(height: 6),
            SButton(
              label: '查看订单详情',
              variant: SButtonVariant.ghost,
              size: SButtonSize.md,
              onPressed: () => showOrderSheet(context, order.orderId),
            ),
          ] else if (order.canStart) ...[
            SButton(
              label: '启动洗衣机',
              icon: LucideIcons.power,
              loading: _busy,
              onPressed: _busy ? null : _start,
            ),
            const SizedBox(height: 6),
            SButton(
              label: '查看订单详情',
              variant: SButtonVariant.ghost,
              size: SButtonSize.md,
              onPressed: () => showOrderSheet(context, order.orderId),
            ),
          ] else
            SButton(
              label: '查看详情与运行控制',
              variant: SButtonVariant.secondary,
              size: SButtonSize.md,
              trailingIcon: LucideIcons.chevronUp,
              onPressed: () => showOrderSheet(context, order.orderId),
            ),
        ],
      ),
    );
  }

  Widget _progressBlock(BuildContext context, WashOrder order, DateTime now) {
    final pal = context.pal;
    if (order.canPay) {
      final sec = order.paySecondsAt(now) ?? 0;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: Text('请在倒计时内完成支付', style: AppText.small(pal.textSecondary, size: 13))),
              Text(fmtClock(sec), style: AppText.number(pal.primary, size: 30)),
            ],
          ),
          const SizedBox(height: 10),
          SProgressBar(value: sec / 120, height: 5),
          const SizedBox(height: 8),
          Text(
            sec <= 0 ? '已超过支付时限，正在刷新订单状态…' : '超时未支付的订单会自动关闭，需重新扫码下单',
            style: AppText.caption(pal.textTertiary, size: 11.5),
          ),
        ],
      );
    }
    if (order.canStart) {
      return SSurface(
        radius: Rd.lg,
        color: pal.primarySoft,
        borderColor: const Color(0x00000000),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(LucideIcons.badgeCheck, size: 18, color: pal.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '支付已完成，点击下方按钮启动洗衣机',
                style: AppText.small(pal.primary, size: 13).copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
    }
    final remain = order.remainSecondsAt(now);
    final start = order.washStartAt;
    final end = order.effectiveWashDeadline;
    double? progress;
    if (start != null && end != null) {
      final total = end.difference(start).inSeconds;
      if (total > 0) progress = now.difference(start).inSeconds / total;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(
                order.status == 40 ? '预计剩余时间' : order.statusLabel,
                style: AppText.small(pal.textSecondary, size: 13),
              ),
            ),
            if (remain != null)
              Text(fmtClock(remain), style: AppText.number(pal.text, size: 30))
            else
              SSpinner(color: pal.textSecondary, size: 18, stroke: 2),
          ],
        ),
        const SizedBox(height: 10),
        SProgressBar(value: progress ?? 0.12, height: 5, color: pal.text),
        const SizedBox(height: 8),
        Text(
          order.status == 40 ? '洗衣进行中，完成后请及时取出衣物' : '正在与洗衣机同步状态，请稍候…',
          style: AppText.caption(pal.textTertiary, size: 11.5),
        ),
      ],
    );
  }
}
