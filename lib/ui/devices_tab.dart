import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../app_scope.dart';
import '../core/format.dart';
import '../core/palette.dart';
import '../core/squircle.dart';
import '../core/toast.dart';
import '../models/models.dart';
import 'common.dart';
import 'machine_page.dart';
import 'nearby_page.dart';
import 'scanner_page.dart';

class DevicesTab extends StatelessWidget {
  const DevicesTab({super.key});

  Future<void> _rename(BuildContext context, CachedDevice device) async {
    final controller = TextEditingController(text: device.alias);
    final result = await showSDialog<String>(
      context,
      builder: (ctx) {
        final pal = ctx.pal;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('重命名设备', style: AppText.h2(pal.text, size: 19)),
            const SizedBox(height: 6),
            Text(
              device.displayPlace,
              style: AppText.small(pal.textSecondary, size: 12.5),
            ),
            const SizedBox(height: 16),
            SField(
              controller: controller,
              hint: '例如：宿舍楼下 3 号机',
              icon: LucideIcons.pencil,
              autofocus: true,
              maxLength: 20,
              textInputAction: TextInputAction.done,
              height: 52,
              onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
            ),
            const SizedBox(height: 8),
            Text('留空则恢复为默认名称', style: AppText.caption(pal.textTertiary, size: 11.5)),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: SButton(
                    label: '取消',
                    variant: SButtonVariant.secondary,
                    size: SButtonSize.md,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SButton(
                    label: '保存',
                    size: SButtonSize.md,
                    onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (result == null || !context.mounted) return;
    await AppScope.read(context).renameDevice(device.deviceId, result);
    showToast(result.isEmpty ? '已恢复默认名称' : '已重命名为「$result」');
  }

  Future<void> _remove(BuildContext context, CachedDevice device) async {
    final ok = await showConfirmDialog(
      context,
      title: '移除缓存设备？',
      message: '只会删除本机保存的设备与程序缓存，不影响平台上的设备，也不会删除历史订单。之后可以随时重新扫码或扫描附近添加。',
      confirmLabel: '移除',
      destructive: true,
    );
    if (ok != true || !context.mounted) return;
    await AppScope.read(context).removeDevice(device.deviceId);
    showToast('已移除缓存设备');
  }

  Future<void> _menu(BuildContext context, CachedDevice device) async {
    final action = await showSSheet<String>(
      context,
      (ctx) {
        final pal = ctx.pal;
        return SSheetFrame(
          title: device.displayName,
          subtitle: device.displayPlace,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _MenuRow(
                icon: LucideIcons.arrowUpRight,
                label: device.isReservation ? '选择机器下单' : '立即下单',
                description: device.isReservation ? '进入该机型的机器列表，指定机器编号' : '刷新程序与价格，选择洗涤方案',
                accent: true,
                onTap: () => Navigator.of(ctx).pop('order'),
              ),
              const SizedBox(height: 8),
              _MenuRow(
                icon: LucideIcons.pencil,
                label: '重命名',
                description: '给这台洗衣机起一个容易辨认的名字',
                onTap: () => Navigator.of(ctx).pop('rename'),
              ),
              const SizedBox(height: 8),
              _MenuRow(
                icon: LucideIcons.trash2,
                label: '移除缓存',
                description: '只影响本机缓存，不影响历史订单',
                onTap: () => Navigator.of(ctx).pop('remove'),
              ),
              if (device.lastPrograms != null) ...[
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    '已缓存 ${device.lastPrograms!.programs.length} 个程序 · 更新于 ${relTime(device.lastPrograms!.fetchedAt)}',
                    style: AppText.caption(pal.textTertiary, size: 11.5),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
    if (!context.mounted) return;
    switch (action) {
      case 'order':
        await openCachedDeviceEntry(context, device, initial: device.lastPrograms);
      case 'rename':
        await _rename(context, device);
      case 'remove':
        await _remove(context, device);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final state = AppScope.of(context);
    final devices = state.devices;
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 150),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: '洗衣机',
              subtitle: devices.isEmpty ? '扫码添加常去的洗衣机' : '已在本机缓存 ${devices.length} 台设备',
              trailing: [
                SIconButton(
                  icon: LucideIcons.mapPin,
                  semanticLabel: '定位扫描附近洗衣房',
                  onTap: () => openNearbyPage(context),
                ),
                SIconButton(
                  icon: LucideIcons.qrCode,
                  semanticLabel: '扫码添加洗衣机',
                  background: pal.primary,
                  foreground: pal.onPrimary,
                  borderColor: const Color(0x00000000),
                  onTap: () => startScanFlow(context),
                ),
              ],
            ),
            if (devices.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: EmptyState(
                  icon: LucideIcons.washingMachine,
                  title: '还没有缓存的洗衣机',
                  message: '定位扫描附近洗衣房，进入洗衣机列表选择机型；\n也可以扫描机身上的二维码，设备会自动保存在本机。',
                  action: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SButton(
                        label: '定位扫描附近洗衣房',
                        icon: LucideIcons.mapPin,
                        size: SButtonSize.md,
                        expanded: false,
                        onPressed: () => openNearbyPage(context),
                      ),
                      const SizedBox(height: 10),
                      SButton(
                        label: '扫码添加',
                        icon: LucideIcons.qrCode,
                        variant: SButtonVariant.secondary,
                        size: SButtonSize.md,
                        expanded: false,
                        onPressed: () => startScanFlow(context),
                      ),
                    ],
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    for (final d in devices)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: DeviceCard(
                          device: d,
                          onTap: () => openCachedDeviceEntry(context, d, initial: d.lastPrograms),
                          onMenu: () => _menu(context, d),
                        ),
                      ),
                    const SizedBox(height: 6),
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
                            '设备与程序信息缓存在本机，每次下单前会自动向平台刷新最新价格与可用状态。',
                            style: AppText.caption(pal.textTertiary, size: 11.5).copyWith(height: 1.5),
                          ),
                        ),
                      ],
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

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String description;
  final bool accent;
  final VoidCallback onTap;

  const _MenuRow({required this.icon, required this.label, required this.description, this.accent = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      pressedScale: 0.985,
      child: SSurface(
        radius: Rd.lg,
        color: accent ? pal.primarySoft : pal.surfaceMuted,
        borderColor: const Color(0x00000000),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 18, color: accent ? pal.primary : pal.text),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: AppText.bodyStrong(accent ? pal.primary : pal.text, size: 14.5)),
                  const SizedBox(height: 2),
                  Text(description, style: AppText.caption(pal.textSecondary, size: 11.5)),
                ],
              ),
            ),
            Icon(LucideIcons.chevronRight, size: 16, color: accent ? pal.primary : pal.textTertiary),
          ],
        ),
      ),
    );
  }
}

/// Cached washing-machine card shared by the devices tab and the home tab.
class DeviceCard extends StatelessWidget {
  final CachedDevice device;
  final VoidCallback onTap;
  final VoidCallback? onMenu;

  const DeviceCard({super.key, required this.device, required this.onTap, this.onMenu});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final hasAlias = device.alias.trim().isNotEmpty;
    final title = hasAlias
        ? device.alias.trim()
        : (device.isReservation ? device.storeName : device.displayPlace);
    final sub = hasAlias
        ? device.displayPlace
        : (device.isReservation ? '${device.typeLabel} · 点击选择具体机器' : device.typeLabel);
    final meta = device.lastUsedAt != null
        ? '最近使用 ${relTime(device.lastUsedAt)}${device.lastProgramName != null ? ' · ${device.lastProgramName}' : ''}'
        : (device.isReservation ? '附近洗衣房 · 保存于 ${relTime(device.lastSeenAt)}' : '缓存于 ${relTime(device.lastSeenAt)}');
    return Pressable(
      onTap: onTap,
      onLongPress: onMenu,
      semanticLabel: title,
      pressedScale: 0.985,
      child: SSurface(
        radius: Rd.xl,
        color: pal.surface,
        borderColor: pal.border,
        padding: const EdgeInsets.fromLTRB(14, 13, 8, 13),
        child: Row(
          children: [
            WasherGlyph(deviceTypeId: device.deviceTypeId, size: 48, accent: true, flat: true),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong(pal.text, size: 15)),
                  const SizedBox(height: 3),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.small(pal.textSecondary, size: 12.5)),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(
                        device.lastUsedAt != null ? LucideIcons.clock : LucideIcons.clock,
                        size: 12,
                        color: pal.textTertiary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          meta + (device.lastPrice != null && device.lastUsedAt != null ? ' · ${money(device.lastPrice!)}' : ''),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption(pal.textTertiary, size: 11.5),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (onMenu != null)
              Pressable(
                onTap: onMenu,
                semanticLabel: '设备操作',
                child: Padding(
                  padding: const EdgeInsets.all(9),
                  child: Icon(LucideIcons.ellipsis, size: 18, color: pal.textSecondary),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(LucideIcons.chevronRight, size: 18, color: pal.textTertiary),
              ),
          ],
        ),
      ),
    );
  }
}
