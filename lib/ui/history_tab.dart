import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../app_scope.dart';
import '../core/palette.dart';
import '../core/router.dart';
import '../core/squircle.dart';
import '../core/toast.dart';
import '../models/models.dart';
import 'common.dart';
import 'order_view.dart';
import 'program_page.dart';
import 'scanner_page.dart';

class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key});

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  Future<void> _reorder(WashOrder order) async {
    if ((order.deviceId ?? '').isEmpty) {
      showToast('订单缺少设备信息，无法再来一单', error: true);
      return;
    }
    final device = await AppScope.read(context).cacheDeviceFromOrder(order);
    if (!mounted) return;
    if (device == null) {
      showToast('订单缺少设备信息，无法再来一单', error: true);
      return;
    }
    await openProgramPage(context, device.deviceId);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final st = AppScope.read(context);
      if (!st.historyLoading) st.loadHistory(reset: true, silent: true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final state = AppScope.of(context);
    final history = state.history;
    final loading = state.historyLoading;
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 150),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: '历史订单',
              subtitle: history.isEmpty ? '完成一次洗衣后，订单会出现在这里' : '共 ${history.length} 笔订单 · 含进行中',
              trailing: [
                SIconButton(
                  icon: LucideIcons.refreshCw,
                  semanticLabel: '刷新订单',
                  onTap: loading ? null : () => state.loadHistory(reset: true),
                ),
              ],
            ),
            if (state.historyFromCache && state.historyError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: SSurface(
                  radius: Rd.md,
                  color: pal.surfaceMuted,
                  borderColor: const Color(0x00000000),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1.5),
                        child: Icon(LucideIcons.info, size: 13, color: pal.textSecondary),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          '当前显示本机缓存的订单记录，刷新失败：${state.historyError}',
                          style: AppText.caption(pal.textSecondary, size: 11.5).copyWith(height: 1.45),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (history.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 36),
                child: loading
                    ? const Center(child: Padding(padding: EdgeInsets.all(24), child: SSpinner(color: Color(0xFF8A8A90), size: 22, stroke: 2)))
                    : EmptyState(
                        icon: LucideIcons.receiptText,
                        title: state.historyError != null ? '订单记录加载失败' : '还没有订单记录',
                        message: state.historyError ?? '完成一次洗衣后，订单会按时间保存在这里，\n方便随时回看与再来一单。',
                        action: state.historyError != null
                            ? SButton(
                                label: '重新加载',
                                icon: LucideIcons.refreshCw,
                                variant: SButtonVariant.secondary,
                                size: SButtonSize.md,
                                expanded: false,
                                onPressed: () => state.loadHistory(reset: true),
                              )
                            : SButton(
                                label: '去扫码洗衣',
                                icon: LucideIcons.qrCode,
                                size: SButtonSize.md,
                                expanded: false,
                                onPressed: () => startScanFlow(context),
                              ),
                      ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    for (final o in history)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: OrderListTile(
                          order: o,
                          onTap: () => pushPage<void>(context, (_) => OrderPage(orderId: o.orderId)),
                          onReorder: () => _reorder(o),
                        ),
                      ),
                    const SizedBox(height: 10),
                    if (state.historyHasMore)
                      SButton(
                        label: '加载更多',
                        variant: SButtonVariant.secondary,
                        size: SButtonSize.md,
                        loading: loading,
                        onPressed: loading ? null : () => state.loadHistory(),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          history.isEmpty ? '' : '已显示全部订单',
                          style: AppText.caption(pal.textTertiary, size: 11.5),
                        ),
                      ),
                    if (state.historyError != null && history.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Pressable(
                          onTap: loading ? null : () => state.loadHistory(),
                          semanticLabel: '重试加载更多',
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Text(
                              '${state.historyError}，点击重试',
                              style: AppText.caption(pal.textSecondary, size: 11.5),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
