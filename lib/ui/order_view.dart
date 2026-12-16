import 'package:flutter/services.dart';
import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../app_scope.dart';
import '../core/format.dart';
import '../core/palette.dart';
import '../core/squircle.dart';
import '../core/toast.dart';
import '../data/api_client.dart';
import '../models/models.dart';
import 'cashier_sheet.dart';
import 'common.dart';
import 'program_page.dart';

Future<void> showOrderSheet(BuildContext context, String orderId) {
  return showSSheet<void>(
    context,
    (ctx) => OrderSheetBody(orderId: orderId),
  );
}

/// Bottom-sheet wrapper around [OrderDetailBody].
class OrderSheetBody extends StatelessWidget {
  final String orderId;
  const OrderSheetBody({super.key, required this.orderId});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Center(
          child: Container(
            width: 38,
            height: 4,
            decoration: ShapeDecoration(color: pal.borderStrong, shape: SmoothRectangleBorder(borderRadius: smoothRadius(99))),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 12, 4),
          child: Row(
            children: [
              Expanded(child: Text('订单详情', style: AppText.h2(pal.text, size: 19))),
              SIconButton(
                icon: LucideIcons.x,
                size: 36,
                iconSize: 18,
                background: pal.surfaceMuted,
                borderColor: const Color(0x00000000),
                semanticLabel: '关闭',
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16, 6, 16, 12 + MediaQuery.viewPaddingOf(context).bottom * 0.4),
            child: OrderDetailBody(orderId: orderId),
          ),
        ),
      ],
    );
  }
}

/// Full-screen order page (used right after creating an order).
class OrderPage extends StatelessWidget {
  final String orderId;
  final bool autoCashier;
  const OrderPage({super.key, required this.orderId, this.autoCashier = false});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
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
                  Expanded(child: Text('订单详情', style: AppText.h2(pal.text, size: 20))),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16, 8, 16, 28 + MediaQuery.viewPaddingOf(context).bottom),
                child: OrderDetailBody(orderId: orderId, autoCashier: autoCashier),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OrderDetailBody extends StatefulWidget {
  final String orderId;
  final bool autoCashier;
  const OrderDetailBody({super.key, required this.orderId, this.autoCashier = false});

  @override
  State<OrderDetailBody> createState() => _OrderDetailBodyState();
}

class _OrderDetailBodyState extends State<OrderDetailBody> {
  WashOrder? _order;
  bool _loading = true;
  String? _error;
  bool _busy = false;
  bool _rawOpen = false;
  bool _autoDone = false;

  @override
  void initState() {
    super.initState();
    final existing = AppScope.read(context).orderFor(widget.orderId);
    _order = existing;
    _loading = existing == null;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final st = AppScope.read(context);
    if (!mounted) return;
    if (_order == null) setState(() => _loading = true);
    if (_error != null) setState(() => _error = null);
    try {
      final existing = st.orderFor(widget.orderId);
      WashOrder o;
      if (existing != null && existing.isActive) {
        o = await st.openOrder(widget.orderId) ?? existing;
      } else {
        o = await st.loadOrderOnce(widget.orderId);
      }
      if (!mounted) return;
      setState(() {
        _order = o;
        _loading = false;
      });
      if (widget.autoCashier && !_autoDone && o.canPay) {
        _autoDone = true;
        _openCashier();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.message : '订单加载失败，请稍后重试';
      });
    }
  }

  Future<void> _refresh() async {
    final st = AppScope.read(context);
    try {
      final o = await st.loadOrderOnce(widget.orderId);
      if (mounted) setState(() => _order = o);
    } catch (e) {
      if (mounted) showToast(e is ApiException ? e.message : '刷新失败，请稍后重试', error: true);
    }
  }

  Future<void> _openCashier() async {
    final paid = await showCashierSheet(context, widget.orderId);
    if (!mounted) return;
    if (paid == true) {
      await _refresh();
    }
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final o = await AppScope.read(context).startOrder(widget.orderId);
      if (mounted) setState(() => _order = o);
    } catch (e) {
      if (mounted) showToast(e is ApiException ? e.message : '启动失败，请稍后重试', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    if (_busy) return;
    final ok = await showConfirmDialog(
      context,
      title: '取消订单？',
      message: '取消后需要重新下单。若已支付，款项将按平台规则原路退回。',
      confirmLabel: '确认取消',
      cancelLabel: '再想想',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final o = await AppScope.read(context).cancelOrder(widget.orderId);
      if (mounted) {
        if (o != null) setState(() => _order = o);
        showToast('订单已取消');
      }
    } catch (e) {
      if (mounted) showToast(e is ApiException ? e.message : '取消失败，请稍后重试', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    if (_busy) return;
    final ok = await showConfirmDialog(
      context,
      title: '停止运行？',
      message: '停止后本次洗衣会立即结束，剩余程序不会继续执行，费用不予退还。',
      confirmLabel: '停止运行',
      cancelLabel: '继续洗衣',
      destructive: true,
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final o = await AppScope.read(context).stopOrder(widget.orderId);
      if (mounted) {
        if (o != null) setState(() => _order = o);
        showToast('已发送停止指令');
      }
    } catch (e) {
      if (mounted) showToast(e is ApiException ? e.message : '停止失败，请稍后重试', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reorder(WashOrder order) async {
    final deviceId = order.deviceId;
    if (deviceId == null || deviceId.isEmpty) {
      showToast('未找到对应的设备信息', error: true);
      return;
    }
    final device = await AppScope.read(context).cacheDeviceFromOrder(order);
    if (!mounted) return;
    if (device == null) {
      showToast('未找到对应的设备信息', error: true);
      return;
    }
    await openProgramPage(context, device.deviceId);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final state = AppScope.of(context);
    final order = state.orderFor(widget.orderId) ?? _order;

    if (order == null) {
      if (_loading) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 56),
          child: Center(child: SSpinner(color: Color(0xFF8A8A90), size: 22, stroke: 2)),
        );
      }
      return EmptyState(
        icon: LucideIcons.receiptText,
        title: '订单暂时看不到',
        message: _error ?? '请检查网络后重试',
        action: SButton(
          label: '重新加载',
          icon: LucideIcons.refreshCw,
          size: SButtonSize.md,
          variant: SButtonVariant.secondary,
          expanded: false,
          onPressed: _load,
        ),
      );
    }

    final device = state.deviceById(order.deviceId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StatusHero(order: order),
        const SizedBox(height: Sp.lg),
        _deviceCard(order),
        const SizedBox(height: Sp.md),
        _priceCard(order),
        const SizedBox(height: Sp.lg),
        ..._actions(order, device),
        const SizedBox(height: Sp.xxl),
        Text('订单信息', style: AppText.title(pal.text, size: 14.5).copyWith(letterSpacing: 0.2)),
        const SizedBox(height: Sp.sm),
        SSurface(
          radius: Rd.lg,
          color: pal.surface,
          borderColor: pal.border,
          padding: const EdgeInsets.fromLTRB(16, 6, 10, 8),
          child: Column(
            children: [
              InfoRow(
                label: '订单编号',
                value: orderDisplayNo(order),
                mono: true,
                trailing: Pressable(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: orderDisplayNo(order)));
                    showToast('已复制订单编号');
                  },
                  semanticLabel: '复制订单编号',
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(LucideIcons.copy, size: 14, color: pal.textTertiary),
                  ),
                ),
              ),
              InfoRow(label: '订单状态', value: order.statusLabel),
              InfoRow(label: '下单时间', value: fmtDateTime(order.createdAt), mono: true),
              if (order.washStartAt != null) InfoRow(label: '启动时间', value: fmtDateTime(order.washStartAt), mono: true),
              if (order.washEndAt != null) InfoRow(label: '完成时间', value: fmtDateTime(order.washEndAt), mono: true),
              if (order.storeName != null && order.storeName!.isNotEmpty)
                InfoRow(label: '洗衣房', value: order.storeName!),
              if (order.deviceNo != null && order.deviceNo!.isNotEmpty)
                InfoRow(label: '设备编号', value: '${order.deviceNo} 号机'),
              if (order.storeMobile != null && order.storeMobile!.isNotEmpty)
                InfoRow(label: '服务电话', value: order.storeMobile!, mono: true),
            ],
          ),
        ),
        const SizedBox(height: Sp.md),
        _rawSection(order),
      ],
    );
  }

  Widget _deviceCard(WashOrder order) {
    final pal = context.pal;
    return SSurface(
      radius: Rd.lg,
      color: pal.surface,
      borderColor: pal.border,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          WasherGlyph(deviceTypeId: order.deviceTypeId, size: 46, flat: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  order.storeName?.trim().isNotEmpty == true ? order.storeName!.trim() : '自助洗衣房',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyStrong(pal.text, size: 14.5),
                ),
                const SizedBox(height: 3),
                Text(
                  '${order.deviceNo ?? '--'} 号机 · ${order.typeLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.small(pal.textSecondary, size: 12.5),
                ),
              ],
            ),
          ),
          if (order.isBleDevice) const PillTag('蓝牙机型', dense: true),
        ],
      ),
    );
  }

  Widget _priceCard(WashOrder order) {
    final pal = context.pal;
    final showBreakdown = order.payPrice > 0 || order.addOns.isNotEmpty;
    return SSurface(
      radius: Rd.lg,
      color: pal.surface,
      borderColor: pal.border,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        children: [
          if (showBreakdown) ...[
            _priceRow(pal, order.titleName, money(order.payPrice)),
            for (final a in order.addOns) _priceRow(pal, '· ${a.name}', money(a.amountYuan), muted: true),
            Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Container(height: 1, color: pal.border)),
          ],
          Row(
            children: [
              Expanded(child: Text('合计', style: AppText.bodyStrong(pal.text, size: 14))),
              Text(money(order.displayTotal), style: AppText.number(pal.text, size: 19)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _priceRow(AppPalette pal, String label, String value, {bool muted = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.small(muted ? pal.textSecondary : pal.text, size: 13.5),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: AppText.small(muted ? pal.textSecondary : pal.text, size: 13.5).copyWith(
              fontWeight: FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _actions(WashOrder order, CachedDevice? device) {
    final pal = context.pal;
    if (order.canPay) {
      return [
        SButton(
          label: '去支付 ${money(order.displayTotal)}',
          icon: LucideIcons.creditCard,
          loading: _busy,
          onPressed: _busy ? null : _openCashier,
        ),
        const SizedBox(height: Sp.sm),
        SButton(
          label: '取消订单',
          variant: SButtonVariant.ghost,
          size: SButtonSize.md,
          onPressed: _busy ? null : _cancel,
        ),
      ];
    }
    if (order.canStart) {
      return [
        Row(
          children: [
            if (order.canCancel)
              Expanded(
                child: SButton(
                  label: '取消',
                  variant: SButtonVariant.secondary,
                  loading: _busy && !order.isRunning && false,
                  onPressed: _busy ? null : _cancel,
                ),
              ),
            if (order.canCancel) const SizedBox(width: Sp.sm),
            Expanded(
              flex: 2,
              child: SButton(
                label: '启动洗衣机',
                icon: LucideIcons.power,
                loading: _busy,
                onPressed: _busy ? null : _start,
              ),
            ),
          ],
        ),
        const SizedBox(height: Sp.sm),
        Center(
          child: Text(
            order.isBleDevice ? '蓝牙 + 在线机型：优先在线启动，若未响应请靠近洗衣机重试' : '点击后洗衣机会在数秒内启动，请确认筒内衣物已放好',
            textAlign: TextAlign.center,
            style: AppText.caption(pal.textTertiary, size: 11.5),
          ),
        ),
      ];
    }
    if (order.isRunning) {
      final canStop = order.status == 21 || order.status == 40 || order.status == 24 || order.status == 29;
      final hint = switch (order.status) {
        21 => '正在通知洗衣机启动，请稍候…',
        22 => '筒自洁启动中，请稍候…',
        24 => '正在投放洗涤剂，请稍候…',
        29 => '退单保护中，请稍候…',
        30 => '洗衣机正在自洁，请稍候…',
        35 => '自洁完成，即将开始洗涤…',
        _ => '洗衣进行中，完成后请及时取出衣物',
      };
      return [
        Row(
          children: [
            Padding(padding: const EdgeInsets.only(top: 1), child: SSpinner(color: pal.textSecondary, size: 14, stroke: 1.8)),
            const SizedBox(width: 8),
            Expanded(child: Text(hint, style: AppText.small(pal.textSecondary, size: 13))),
          ],
        ),
        if (canStop) ...[
          const SizedBox(height: Sp.md),
          SButton(
            label: '停止运行',
            icon: LucideIcons.square,
            variant: SButtonVariant.secondary,
            loading: _busy,
            onPressed: _busy ? null : _stop,
          ),
        ],
      ];
    }
    // Final states
    final children = <Widget>[];
    if (device != null) {
      children.add(
        SButton(
          label: '再来一单',
          icon: LucideIcons.rotateCcw,
          onPressed: () => _reorder(order),
        ),
      );
      children.add(const SizedBox(height: Sp.sm));
    }
    children.add(
      SButton(
        label: '重新查询状态',
        icon: LucideIcons.refreshCw,
        variant: SButtonVariant.secondary,
        onPressed: _refresh,
      ),
    );
    return children;
  }

  Widget _rawSection(WashOrder order) {
    final pal = context.pal;
    if (order.raw.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Pressable(
          onTap: () => setState(() => _rawOpen = !_rawOpen),
          semanticLabel: '原始订单数据',
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Icon(LucideIcons.clipboardList, size: 14, color: pal.textTertiary),
                const SizedBox(width: 6),
                Text('原始订单数据', style: AppText.caption(pal.textTertiary, size: 12)),
                const Spacer(),
                Icon(_rawOpen ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 15, color: pal.textTertiary),
              ],
            ),
          ),
        ),
        if (_rawOpen)
          SSurface(
            radius: Rd.md,
            color: pal.surfaceMuted,
            borderColor: const Color(0x00000000),
            padding: const EdgeInsets.all(12),
            child: Text(
              prettyJson(order.raw),
              style: AppText.micro(pal.textSecondary, size: 10.5).copyWith(height: 1.5, fontFamily: 'monospace'),
            ),
          ),
      ],
    );
  }
}

class _StatusHero extends StatelessWidget {
  final WashOrder order;
  const _StatusHero({required this.order});

  IconData get _icon {
    if (order.canPay) return LucideIcons.timer;
    if (order.canStart) return LucideIcons.circleCheck;
    if (order.isRunning) return LucideIcons.play;
    return switch (order.status) {
      50 => LucideIcons.circleCheck,
      51 => LucideIcons.hourglass,
      52 => LucideIcons.circleX,
      53 => LucideIcons.circleSlash,
      54 => LucideIcons.alarmClock,
      60 || 61 => LucideIcons.circleAlert,
      _ => LucideIcons.receiptText,
    };
  }

  bool get _accent => order.isActive;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return SSurface(
      radius: Rd.xxl,
      color: pal.surface,
      borderColor: pal.border,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PillTag(order.statusLabel, accent: _accent, icon: _icon),
              const Spacer(),
              Text(
                '${fmtShortDate(order.createdAt ?? order.fetchedAt)} ${fmtTime(order.createdAt)}',
                style: AppText.caption(pal.textTertiary, size: 11.5),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(order.titleName, style: AppText.h1(pal.text, size: 23)),
          const SizedBox(height: 5),
          Text(
            '${order.storeName ?? '自助洗衣房'} · ${order.deviceNo ?? '--'} 号机 · ${order.typeLabel}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.small(pal.textSecondary, size: 13),
          ),
          const SizedBox(height: 16),
          ClockBuilder(builder: (context, now) => _countdownBlock(context, now)),
        ],
      ),
    );
  }

  Widget _countdownBlock(BuildContext context, DateTime now) {
    final pal = context.pal;
    if (order.canPay) {
      final sec = order.paySecondsAt(now) ?? 120;
      final total = 120.0;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: Text('请在倒计时内完成支付', style: AppText.small(pal.textSecondary, size: 13))),
              Text(fmtClock(sec), style: AppText.number(pal.primary, size: 32)),
            ],
          ),
          const SizedBox(height: 10),
          SProgressBar(value: sec / total, height: 5),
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
                '支付已完成，点击下方「启动洗衣机」开始洗涤',
                style: AppText.small(pal.primary, size: 13).copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
    }
    if (order.isRunning) {
      final remain = order.remainSecondsAt(now);
      final start = order.washStartAt;
      final end = order.effectiveWashDeadline;
      double? progress;
      if (start != null && end != null) {
        final total = end.difference(start).inSeconds;
        if (total > 0) {
          progress = now.difference(start).inSeconds / total;
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: Text(order.status == 40 ? '预计剩余时间' : order.statusLabel, style: AppText.small(pal.textSecondary, size: 13))),
              if (remain != null)
                Text(fmtClock(remain), style: AppText.number(pal.text, size: 32))
              else
                SSpinner(color: pal.textSecondary, size: 18, stroke: 2),
            ],
          ),
          const SizedBox(height: 10),
          SProgressBar(value: progress ?? 0.12, height: 5, color: pal.text),
          if (order.washStartAt != null || end != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (order.washStartAt != null) Text('开始 ${fmtTime(order.washStartAt)}', style: AppText.caption(pal.textTertiary, size: 11.5)),
                const Spacer(),
                if (order.washEndAt != null) Text('预计完成 ${fmtTime(order.washEndAt)}', style: AppText.caption(pal.textTertiary, size: 11.5)),
              ],
            ),
          ],
        ],
      );
    }
    // Final states
    final (title, desc) = switch (order.status) {
      50 => ('洗衣已完成', '完成于 ${fmtDateTime(order.washEndAt ?? order.fetchedAt)}，请记得取出衣物'),
      51 => ('超时未支付，订单已关闭', '超过支付时限后订单会自动关闭'),
      52 => ('启动失败', order.errorMessage ?? '洗衣机未能启动，请重新扫码或联系管理员'),
      53 => ('订单已取消', '本次订单已取消，可重新下单'),
      54 => ('超时未启动，订单已关闭', '支付后长时间未启动，订单已自动关闭'),
      60 || 61 => ('设备故障', order.errorMessage ?? '洗衣机报告故障，请换一台设备或联系管理员'),
      _ => (order.statusLabel, order.errorMessage ?? '订单已结束'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(LucideIcons.info, size: 16, color: pal.textSecondary),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: AppText.bodyStrong(pal.text, size: 14.5))),
          ],
        ),
        const SizedBox(height: 6),
        Text(desc, style: AppText.small(pal.textSecondary, size: 13)),
      ],
    );
  }
}
