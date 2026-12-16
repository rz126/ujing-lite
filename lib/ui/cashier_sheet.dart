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
import '../services/payment_service.dart';

/// Opens the cashier for [orderId]. Resolves to `true` once the order has been
/// paid and confirmation was received.
Future<bool?> showCashierSheet(BuildContext context, String orderId) {
  return showSSheet<bool>(context, (ctx) => CashierSheetBody(orderId: orderId));
}

class CashierSheetBody extends StatefulWidget {
  final String orderId;
  const CashierSheetBody({super.key, required this.orderId});

  @override
  State<CashierSheetBody> createState() => _CashierSheetBodyState();
}

class _CashierSheetBodyState extends State<CashierSheetBody> {
  List<PaymentChannel>? _channels;
  String? _channelsError;
  String? _selected;
  bool _paying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadChannels());
  }

  Future<void> _loadChannels() async {
    final st = AppScope.read(context);
    try {
      WashOrder? order = st.orderFor(widget.orderId);
      order ??= await st.loadOrderOnce(widget.orderId);
      if (!mounted) return;
      final list = await st.backend!.paymentMethods(
        orderId: widget.orderId,
        serviceSubjectId: order.serviceSubjectId,
        deviceId: order.deviceId,
      );
      if (!mounted) return;
      String? sel;
      for (final c in list) {
        if (c.isDefault) sel = c.channel;
      }
      sel ??= list.isNotEmpty ? list.first.channel : null;
      setState(() {
        _channels = list;
        _selected = sel;
        _channelsError = list.isEmpty ? '当前订单暂无可用的支付方式' : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _channels = const [];
        _channelsError = e is ApiException ? e.message : '支付方式加载失败，请稍后重试';
      });
    }
  }

  Future<void> _pay(WashOrder order) async {
    if (_paying) return;
    final channel = _selected;
    if (channel == null) return;
    final st = AppScope.read(context);
    setState(() {
      _paying = true;
      _error = null;
    });
    try {
      final result = await st.payOrder(orderId: widget.orderId, channel: channel);
      if (!mounted) return;
      switch (result.status) {
        case PayStatus.success:
          showToast(result.pendingConfirmation && result.message.isNotEmpty ? result.message : '支付成功');
          Navigator.of(context).pop(true);
        case PayStatus.cancelled:
          showToast(result.message.isEmpty ? '已取消支付' : result.message);
        case PayStatus.failed:
        case PayStatus.unsupported:
          final msg = result.message.isEmpty ? '支付未完成，请重试' : result.message;
          setState(() => _error = msg);
          showToast(msg, error: true);
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException ? e.message : '支付失败，请稍后重试';
      setState(() => _error = msg);
      showToast(msg, error: true);
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final st = AppScope.of(context);
    final order = st.orderFor(widget.orderId);
    if (order == null) {
      return const SSheetFrame(
        title: '收银台',
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 40),
          child: Center(child: SSpinner(color: Color(0xFF8A8A90), size: 22, stroke: 2)),
        ),
      );
    }
    final payable = order.canPay;
    return SSheetFrame(
      title: '收银台',
      subtitle: '${order.titleName} · ${order.storeName ?? '自助洗衣房'} ${order.deviceNo ?? ''} 号机',
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          SSurface(
            radius: Rd.xl,
            color: pal.surfaceMuted,
            borderColor: const Color(0x00000000),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            child: Column(
              children: [
                Text(order.canPay ? '待支付金额' : '订单金额', style: AppText.caption(pal.textSecondary, size: 12)),
                const SizedBox(height: 8),
                Text(money(order.displayTotal), style: AppText.number(pal.text, size: 40)),
                const SizedBox(height: 6),
                Text('订单号 ${orderDisplayNo(order)}', style: AppText.caption(pal.textTertiary, size: 11.5)),
              ],
            ),
          ),
          const SizedBox(height: Sp.xl),
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 8),
            child: Text('选择支付方式', style: AppText.label(pal.textSecondary, size: 11.5)),
          ),
          if (!payable)
            _noticeCard(
              pal,
              icon: LucideIcons.hourglass,
              text: order.canStart || order.isActive ? '订单已支付，无需重复付款' : '订单已关闭或超时，无法继续支付',
              accent: false,
            )
          else if (_channels == null && _channelsError == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 22),
              child: Center(child: SSpinner(color: Color(0xFF8A8A90), size: 20, stroke: 2)),
            )
          else if (_channelsError != null && (_channels?.isEmpty ?? true))
            _noticeCard(pal, icon: LucideIcons.circleAlert, text: _channelsError!, accent: false)
          else
            for (final c in _channels!)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ChannelTile(
                  channel: c,
                  selected: _selected == c.channel,
                  enabled: !_paying,
                  onTap: () => setState(() => _selected = c.channel),
                ),
              ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _error == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(padding: const EdgeInsets.only(top: 1.5), child: Icon(LucideIcons.circleAlert, size: 14, color: pal.text)),
                        const SizedBox(width: 6),
                        Expanded(child: Text(_error!, style: AppText.small(pal.text, size: 12.5))),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: Sp.lg),
          SButton(
            label: payable ? '确认支付 ${money(order.displayTotal)}' : '无需支付',
            icon: payable ? LucideIcons.lock : null,
            loading: _paying,
            onPressed: payable && !_paying && _selected != null && _channels?.isNotEmpty == true ? () => _pay(order) : null,
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              '将跳转至支付宝完成付款，返回后自动确认结果',
              textAlign: TextAlign.center,
              style: AppText.caption(pal.textTertiary, size: 11.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _noticeCard(AppPalette pal, {required IconData icon, required String text, required bool accent}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: ShapeDecoration(
        color: accent ? pal.primarySoft : pal.surfaceMuted,
        shape: SmoothRectangleBorder(borderRadius: smoothRadius(Rd.md)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 14, color: accent ? pal.primary : pal.textSecondary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppText.small(accent ? pal.primary : pal.textSecondary, size: 12.5).copyWith(
                fontWeight: accent ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChannelTile extends StatelessWidget {
  final PaymentChannel channel;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _ChannelTile({required this.channel, required this.selected, required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    const icon = LucideIcons.wallet;
    return Pressable(
      onTap: enabled ? onTap : null,
      enabled: enabled,
      semanticLabel: channel.name,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: ShapeDecoration(
          color: selected ? pal.primarySoft : pal.surface,
          shape: SmoothRectangleBorder(
            borderRadius: smoothRadius(Rd.lg),
            side: BorderSide(color: selected ? pal.primary : pal.border, width: selected ? 1.5 : 1),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            SSurface(
              width: 40,
              height: 40,
              radius: 13,
              color: selected ? pal.primary : pal.surfaceMuted,
              borderColor: const Color(0x00000000),
              child: Center(
                child: Icon(icon, size: 19, color: selected ? pal.onPrimary : pal.text),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(channel.name, style: AppText.bodyStrong(pal.text, size: 14.5)),
                  const SizedBox(height: 2),
                  Text(
                    channel.subtitle ?? '通过支付宝 App 完成付款',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption(pal.textSecondary, size: 11.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: selected ? pal.primary : const Color(0x00000000),
                shape: BoxShape.circle,
                border: Border.all(color: selected ? pal.primary : pal.borderStrong, width: 1.5),
              ),
              child: selected ? Icon(LucideIcons.check, size: 13, color: pal.onPrimary) : null,
            ),
          ],
        ),
      ),
    );
  }
}
