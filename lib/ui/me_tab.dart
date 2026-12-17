import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../app_scope.dart';
import '../core/palette.dart';
import '../core/squircle.dart';
import '../core/toast.dart';
import '../state/app_state.dart';
import 'common.dart';

class MeTab extends StatelessWidget {
  const MeTab({super.key});

  Future<void> _clearCache(BuildContext context) async {
    final ok = await showConfirmDialog(
      context,
      title: '清除本地缓存？',
      message: '会清空本机缓存的洗衣机、历史订单与当前订单记录。登录状态与外观设置会保留，云端数据不受影响。',
      confirmLabel: '清除缓存',
      destructive: true,
    );
    if (ok != true || !context.mounted) return;
    await AppScope.read(context).clearCache();
    showToast('已清除本地缓存');
  }

  Future<void> _logout(BuildContext context) async {
    final ok = await showConfirmDialog(
      context,
      title: '退出登录？',
      message: '退出后会清除本机的登录状态、缓存设备与订单记录，下次需要重新登录。',
      confirmLabel: '退出登录',
      destructive: true,
    );
    if (ok != true || !context.mounted) return;
    await AppScope.read(context).logout();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final state = AppScope.of(context);
    final session = state.session;
    final initial = (session?.displayName ?? '净').characters.first;
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 150),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PageHeader(title: '我的'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SSurface(
                radius: Rd.xxl,
                color: pal.surface,
                borderColor: pal.border,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Row(
                  children: [
                    SSurface(
                      width: 54,
                      height: 54,
                      radius: 18,
                      color: pal.primarySoft,
                      borderColor: const Color(0x00000000),
                      child: Center(child: Text(initial, style: AppText.h2(pal.primary, size: 21))),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(session?.displayName ?? '未登录', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.h2(pal.text, size: 18)),
                          const SizedBox(height: 3),
                          Text(session?.maskedMobile ?? '', style: AppText.small(pal.textSecondary, size: 13)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SectionHeader(title: '外观'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SSurface(
                radius: Rd.xl,
                color: pal.surface,
                borderColor: pal.border,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('主题', style: AppText.bodyStrong(pal.text, size: 14)),
                        const Spacer(),
                        Text(
                          switch (state.themePref) {
                            ThemePref.system => '跟随系统外观',
                            ThemePref.light => '始终使用浅色',
                            ThemePref.dark => '始终使用深色',
                          },
                          style: AppText.caption(pal.textSecondary, size: 11.5),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SSegmented<ThemePref>(
                      value: state.themePref,
                      segments: const [
                        SSegment(value: ThemePref.system, label: '跟随系统'),
                        SSegment(value: ThemePref.light, label: '浅色'),
                        SSegment(value: ThemePref.dark, label: '深色'),
                      ],
                      onChanged: (v) => state.setThemePref(v),
                    ),
                  ],
                ),
              ),
            ),
            const SectionHeader(title: '本地数据'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SSurface(
                radius: Rd.xl,
                color: pal.surface,
                borderColor: pal.border,
                padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
                child: Column(
                  children: [
                    _DataRow(
                      icon: LucideIcons.washingMachine,
                      label: '缓存的洗衣机',
                      value: '${state.devices.length} 台',
                    ),
                    Container(height: 1, color: pal.border),
                    _DataRow(
                      icon: LucideIcons.receiptText,
                      label: '历史订单缓存',
                      value: '${state.history.length} 笔',
                    ),
                    Container(height: 1, color: pal.border),
                    Pressable(
                      onTap: () => _clearCache(context),
                      semanticLabel: '清除本地缓存',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                        child: Row(
                          children: [
                            Icon(LucideIcons.trash2, size: 17, color: pal.text),
                            const SizedBox(width: 12),
                            Expanded(child: Text('清除本地缓存', style: AppText.bodyStrong(pal.text, size: 14))),
                            Icon(LucideIcons.chevronRight, size: 16, color: pal.textTertiary),
                            const SizedBox(width: 4),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SectionHeader(title: '关于'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SSurface(
                radius: Rd.xl,
                color: pal.surface,
                borderColor: pal.border,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: const InfoRow(label: '版本号', value: '1.0.2'),
              ),
            ),
            const SizedBox(height: Sp.xl),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SButton(
                label: '退出登录',
                icon: LucideIcons.logOut,
                variant: SButtonVariant.secondary,
                onPressed: () => _logout(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DataRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _DataRow({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
      child: Row(
        children: [
          Icon(icon, size: 17, color: pal.textSecondary),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: AppText.bodyStrong(pal.text, size: 14))),
          Text(value, style: AppText.small(pal.textSecondary, size: 13)),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}
