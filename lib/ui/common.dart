import 'dart:async';

import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/format.dart';
import '../core/palette.dart';
import '../core/squircle.dart';
import '../models/models.dart';

/// Square brand mark: a continuous-corner tile with a washer glyph.
class BrandMark extends StatelessWidget {
  final double size;
  final bool inverted;
  const BrandMark({super.key, this.size = 44, this.inverted = false});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final bg = inverted ? pal.surface : pal.primary;
    final fg = inverted ? pal.primary : pal.onPrimary;
    return SSurface(
      width: size,
      height: size,
      radius: size * 0.32,
      color: bg,
      borderColor: const Color(0x00000000),
      child: Center(child: Icon(LucideIcons.washingMachine, size: size * 0.52, color: fg)),
    );
  }
}

/// Rebuilds its subtree on a fixed cadence, exposing "now" to the builder.
class ClockBuilder extends StatefulWidget {
  final Widget Function(BuildContext context, DateTime now) builder;
  final Duration interval;
  const ClockBuilder({super.key, required this.builder, this.interval = const Duration(seconds: 1)});

  @override
  State<ClockBuilder> createState() => _ClockBuilderState();
}

class _ClockBuilderState extends State<ClockBuilder> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.interval, (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _now);
}

/// Standard page header with a large title and optional leading/actions.
class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> trailing;
  final bool compact;

  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing = const [],
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: EdgeInsets.fromLTRB(Sp.xl, compact ? 10 : 18, Sp.lg, compact ? 10 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: Sp.md)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: compact ? AppText.h2(pal.text, size: 20) : AppText.h1(pal.text, size: 27)),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: AppText.small(pal.textSecondary), maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ],
            ),
          ),
          for (final w in trailing) ...[const SizedBox(width: Sp.sm), w],
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  const SectionHeader({super.key, required this.title, this.actionLabel, this.actionIcon, this.onAction});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.xl, Sp.xl, Sp.xl, Sp.md),
      child: Row(
        children: [
          Expanded(child: Text(title, style: AppText.title(pal.text, size: 14.5).copyWith(letterSpacing: 0.2))),
          if (actionLabel != null)
            Pressable(
              onTap: onAction,
              pressedScale: 0.96,
              semanticLabel: actionLabel,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(actionLabel!, style: AppText.small(pal.textSecondary, size: 12.5).copyWith(fontWeight: FontWeight.w600)),
                    if (actionIcon != null) ...[const SizedBox(width: 2), Icon(actionIcon, size: 14, color: pal.textSecondary)],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class SProgressBar extends StatelessWidget {
  final double value;
  final Color? color;
  final Color? trackColor;
  final double height;

  const SProgressBar({super.key, required this.value, this.color, this.trackColor, this.height = 6});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final v = value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: trackColor ?? pal.surfaceMuted,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: v,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(color: color ?? pal.primary, borderRadius: BorderRadius.circular(height)),
          ),
        ),
      ),
    );
  }
}

/// Minimal continuous-corner toggle.
class SSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  const SSwitch({super.key, required this.value, this.onChanged, this.semanticLabel});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final enabled = onChanged != null;
    final width = 50.0;
    final height = 30.0;
    return Semantics(
      toggled: value,
      label: semanticLabel,
      button: true,
      child: Pressable(
        onTap: enabled ? () => onChanged!(!value) : null,
        enabled: enabled,
        pressedScale: 0.95,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: width,
          height: height,
          padding: const EdgeInsets.all(3),
          decoration: ShapeDecoration(
            color: value ? pal.primary : (enabled ? pal.surfaceMuted : pal.surfaceMuted.withValues(alpha: 0.6)),
            shape: SmoothRectangleBorder(
              borderRadius: smoothRadius(height / 2),
              side: value ? BorderSide.none : BorderSide(color: pal.border, width: 1),
            ),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutBack,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: height - 6,
              height: height - 6,
              decoration: BoxDecoration(
                color: value ? pal.onPrimary : pal.surface,
                shape: BoxShape.circle,
                boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 4, offset: Offset(0, 1))],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PillTag extends StatelessWidget {
  final String text;
  final bool accent;
  final IconData? icon;
  final bool dense;

  const PillTag(this.text, {super.key, this.accent = false, this.icon, this.dense = false});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final fg = accent ? pal.primary : pal.textSecondary;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10, vertical: dense ? 4 : 5),
      decoration: ShapeDecoration(
        color: accent ? pal.primarySoft : pal.surfaceMuted,
        shape: SmoothRectangleBorder(borderRadius: smoothRadius(Rd.pill)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: dense ? 11 : 12, color: fg), const SizedBox(width: 4)],
          Text(
            text,
            style: TextStyle(
              fontSize: dense ? 11 : 12,
              height: 1.2,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final Widget? trailing;
  final bool mono;

  const InfoRow({super.key, required this.label, required this.value, this.trailing, this.mono = false});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 78,
            child: Text(label, style: AppText.small(pal.textSecondary, size: 13)),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppText.small(pal.text, size: 13.5).copyWith(
                fontWeight: FontWeight.w500,
                fontFeatures: mono ? const [FontFeature.tabularFigures()] : null,
              ),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 6), trailing!],
        ],
      ),
    );
  }
}

/// Confirmation dialog returning true when the primary action is chosen.
Future<bool?> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '确认',
  String cancelLabel = '取消',
  bool destructive = false,
}) {
  return showSDialog<bool>(
    context,
    builder: (ctx) {
      final pal = ctx.pal;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: AppText.h2(pal.text, size: 19)),
          const SizedBox(height: 8),
          Text(message, style: AppText.body(pal.textSecondary, size: 14).copyWith(height: 1.55)),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: SButton(
                  label: cancelLabel,
                  variant: SButtonVariant.secondary,
                  size: SButtonSize.md,
                  onPressed: () => Navigator.of(ctx).pop(false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SButton(
                  label: confirmLabel,
                  variant: destructive ? SButtonVariant.strong : SButtonVariant.primary,
                  size: SButtonSize.md,
                  onPressed: () => Navigator.of(ctx).pop(true),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Sp.xxl, vertical: Sp.huge),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SSurface(
            width: 64,
            height: 64,
            radius: 22,
            color: pal.surfaceMuted,
            borderColor: const Color(0x00000000),
            child: Center(child: Icon(icon, size: 28, color: pal.textSecondary)),
          ),
          const SizedBox(height: Sp.lg),
          Text(title, style: AppText.h3(pal.text, size: 16.5)),
          const SizedBox(height: 6),
          Text(message, textAlign: TextAlign.center, style: AppText.small(pal.textSecondary, size: 13.5)),
          if (action != null) ...[const SizedBox(height: Sp.xl), action!],
        ],
      ),
    );
  }
}

IconData orderStatusIcon(WashOrder order) {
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

/// Compact order row used by the home tab and the history tab.
class OrderListTile extends StatelessWidget {
  final WashOrder order;
  final VoidCallback onTap;
  final VoidCallback? onReorder;

  const OrderListTile({super.key, required this.order, required this.onTap, this.onReorder});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final title = order.titleName;
    final store = order.storeName?.trim() ?? '';
    final device = order.deviceNo != null ? '${order.deviceNo} 号机' : '';
    final where = [if (store.isNotEmpty) store, if (device.isNotEmpty) device].join(' · ');
    final when = '${fmtShortDate(order.createdAt ?? order.fetchedAt)} ${fmtTime(order.createdAt ?? order.fetchedAt)}';
    return Pressable(
      onTap: onTap,
      semanticLabel: title,
      pressedScale: 0.985,
      child: SSurface(
        radius: Rd.lg,
        color: pal.surface,
        borderColor: pal.border,
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
        child: Row(
          children: [
            SSurface(
              width: 40,
              height: 40,
              radius: 13,
              color: order.isActive ? pal.primarySoft : pal.surfaceMuted,
              borderColor: const Color(0x00000000),
              child: Center(
                child: Icon(orderStatusIcon(order), size: 18, color: order.isActive ? pal.primary : pal.textSecondary),
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong(pal.text, size: 14.5)),
                  const SizedBox(height: 3),
                  Text(
                    where.isEmpty ? when : '$where · $when',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.small(pal.textSecondary, size: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  money(order.displayTotal),
                  style: AppText.small(pal.text, size: 13).copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  order.statusLabel,
                  style: AppText.caption(order.isActive ? pal.primary : pal.textTertiary, size: 11).copyWith(
                    fontWeight: order.isActive ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ],
            ),
            if (onReorder != null && (order.deviceId ?? '').isNotEmpty) ...[
              const SizedBox(width: 6),
              Pressable(
                onTap: onReorder,
                semanticLabel: '再来一单',
                pressedScale: 0.94,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: ShapeDecoration(
                    color: pal.primarySoft,
                    shape: SmoothRectangleBorder(borderRadius: smoothRadius(Rd.pill)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.rotateCcw, size: 12, color: pal.primary),
                      const SizedBox(width: 3),
                      Text(
                        '再来一单',
                        style: AppText.caption(pal.primary, size: 11).copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Full-width list row wrapped in a squircle surface.
class SListTile extends StatelessWidget {
  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry padding;

  const SListTile({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
  });

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final row = Padding(
      padding: padding,
      child: Row(
        children: [
          leading,
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.bodyStrong(pal.text, size: 15)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.small(pal.textSecondary, size: 12.5)),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 10), trailing!],
        ],
      ),
    );
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      child: SSurface(
        radius: Rd.lg,
        color: pal.surface,
        borderColor: pal.border,
        clip: true,
        child: row,
      ),
    );
  }
}
