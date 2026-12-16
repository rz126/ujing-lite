import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../app_scope.dart';
import '../core/format.dart';
import '../core/palette.dart';
import '../core/squircle.dart';
import '../models/models.dart';
import 'common.dart';
import 'devices_tab.dart';
import 'history_tab.dart';
import 'home_tab.dart';
import 'me_tab.dart';
import 'order_view.dart';
import 'scanner_page.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  void _go(int i) {
    if (i == _index) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _index = i);
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final state = AppScope.of(context);
    final active = state.spotlightOrder;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final dockBottom = bottomInset > 0 ? bottomInset * 0.35 + 6 : 12.0;
    const dockHeight = 64.0;

    return ColoredBox(
      color: pal.bg,
      child: Stack(
        children: [
          Positioned.fill(
            child: IndexedStack(
              index: _index,
              children: [
                HomeTab(onNavigate: _go),
                const DevicesTab(),
                const HistoryTab(),
                const MeTab(),
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: dockBottom + dockHeight + 10,
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              offset: active == null ? const Offset(0, 0.35) : Offset.zero,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 240),
                opacity: active == null ? 0 : 1,
                child: IgnorePointer(
                  ignoring: active == null,
                  child: active == null
                      ? const SizedBox(height: 0)
                      : Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 560),
                              child: _MiniOrderBar(
                                key: ValueKey('mini-${active.orderId}'),
                                order: active,
                                onTap: () => showOrderSheet(context, active.orderId),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: dockBottom,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: _Dock(
                    index: _index,
                    onTap: _go,
                    onScan: () => startScanFlow(context),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Dock extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onScan;

  const _Dock({required this.index, required this.onTap, required this.onScan});

  @override
  Widget build(BuildContext context) {
    return SFrostedBar(
      radius: Rd.xxl,
      padding: const EdgeInsets.all(6),
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            _DockItem(icon: LucideIcons.house, label: '首页', selected: index == 0, onTap: () => onTap(0)),
            _DockItem(icon: LucideIcons.washingMachine, label: '洗衣机', selected: index == 1, onTap: () => onTap(1)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Semantics(
                button: true,
                label: '扫码洗衣',
                child: Pressable(
                  onTap: onScan,
                  pressedScale: 0.93,
                  semanticLabel: '扫码洗衣',
                  child: SSurface(
                    width: 52,
                    height: 52,
                    radius: 18,
                    color: context.pal.primary,
                    borderColor: const Color(0x00000000),
                    elevation: 6,
                    child: Center(child: Icon(LucideIcons.scanLine, size: 22, color: context.pal.onPrimary)),
                  ),
                ),
              ),
            ),
            _DockItem(icon: LucideIcons.history, label: '历史', selected: index == 2, onTap: () => onTap(2)),
            _DockItem(icon: LucideIcons.user, label: '我的', selected: index == 3, onTap: () => onTap(3)),
          ],
        ),
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _DockItem({required this.icon, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final selectedBg = pal.isDark ? pal.surfaceMuted : const Color(0xFFEAE8E2);
    return Expanded(
      child: Pressable(
        onTap: onTap,
        pressedScale: 0.95,
        semanticLabel: label,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          height: 52,
          decoration: ShapeDecoration(
            color: selected ? selectedBg : const Color(0x00000000),
            shape: SmoothRectangleBorder(borderRadius: smoothRadius(Rd.md)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: selected ? pal.text : pal.textTertiary),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.1,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  letterSpacing: 0.2,
                  color: selected ? pal.text : pal.textTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniOrderBar extends StatelessWidget {
  final WashOrder order;
  final VoidCallback onTap;

  const _MiniOrderBar({super.key, required this.order, required this.onTap});

  String _line(DateTime now) {
    if (order.canPay) {
      final sec = order.paySecondsAt(now) ?? 0;
      return '待支付 ${money(order.displayTotal)} · ${fmtClock(sec)} 后自动关闭';
    }
    if (order.canStart) return '已支付，等待启动洗衣机';
    if (order.isRunning) {
      final remain = order.remainSecondsAt(now);
      final place = order.storeName?.trim().isNotEmpty == true ? ' · ${order.storeName}' : '';
      if (remain != null) return '剩余 ${fmtClock(remain)}$place';
      return '${order.statusLabel}$place';
    }
    return order.statusLabel;
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Pressable(
      onTap: onTap,
      semanticLabel: '当前订单 ${order.titleName}',
      pressedScale: 0.985,
      child: SSurface(
        radius: Rd.xl,
        color: pal.surface,
        borderColor: pal.border,
        elevation: 14,
        clip: true,
        padding: const EdgeInsets.fromLTRB(12, 3, 12, 3),
        child: Row(
          children: [
            WasherGlyph(deviceTypeId: order.deviceTypeId, size: 36, accent: true, flat: true),
            const SizedBox(width: 11),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${order.statusLabel} · ${order.titleName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.bodyStrong(pal.text, size: 13.5),
                    ),
                    const SizedBox(height: 2),
                    ClockBuilder(
                      builder: (_, now) => Text(
                        _line(now),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption(pal.textSecondary, size: 11.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(LucideIcons.chevronUp, size: 18, color: pal.textTertiary),
          ],
        ),
      ),
    );
  }
}
