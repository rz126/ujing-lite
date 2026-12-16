import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../models/models.dart';
import 'palette.dart';

const double kSquircleSmoothing = 0.6;

SmoothBorderRadius smoothRadius(double r) =>
    SmoothBorderRadius(cornerRadius: r, cornerSmoothing: kSquircleSmoothing);

Path squirclePath(Rect rect, double radius) {
  return SmoothRectangleBorder(borderRadius: smoothRadius(radius)).getOuterPath(rect);
}

class _SquircleClipper extends CustomClipper<Path> {
  final double radius;
  const _SquircleClipper(this.radius);

  @override
  Path getClip(Size size) => squirclePath(Offset.zero & size, radius);

  @override
  bool shouldReclip(covariant _SquircleClipper oldClipper) => oldClipper.radius != radius;
}

class _SSurfacePainter extends CustomPainter {
  final Color color;
  final Color? borderColor;
  final double borderWidth;
  final double radius;
  final double elevation;

  const _SSurfacePainter({
    required this.color,
    required this.borderColor,
    required this.borderWidth,
    required this.radius,
    required this.elevation,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final path = squirclePath(rect, radius);
    if (elevation > 0) {
      canvas.drawShadow(path, const Color(0x2E000000), elevation, false);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
    if (borderColor != null && borderWidth > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = borderColor!
          ..style = PaintingStyle.stroke
          ..strokeWidth = borderWidth
          ..isAntiAlias = true,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SSurfacePainter old) =>
      old.color != color ||
      old.borderColor != borderColor ||
      old.borderWidth != borderWidth ||
      old.radius != radius ||
      old.elevation != elevation;
}

/// A surface with continuous-curvature corners. This is the base building block
/// for cards, buttons, inputs, sheets and the dock — every rounded shape in the
/// app runs through the same squircle geometry.
class SSurface extends StatelessWidget {
  final Widget? child;
  final double radius;
  final Color? color;
  final Color? borderColor;
  final double borderWidth;
  final double elevation;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final bool clip;

  const SSurface({
    super.key,
    this.child,
    this.radius = Rd.lg,
    this.color,
    this.borderColor,
    this.borderWidth = 1,
    this.elevation = 0,
    this.padding,
    this.width,
    this.height,
    this.clip = false,
  });

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    Widget content = child ?? const SizedBox.shrink();
    if (clip) {
      content = ClipPath(clipper: _SquircleClipper(radius), child: content);
    }
    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    }
    Widget painted = CustomPaint(
      painter: _SSurfacePainter(
        color: color ?? pal.surface,
        borderColor: borderColor ?? pal.border,
        borderWidth: borderWidth,
        radius: radius,
        elevation: elevation,
      ),
      child: content,
    );
    if (width != null || height != null) {
      painted = SizedBox(width: width, height: height, child: painted);
    }
    return painted;
  }
}

class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;
  final bool enabled;
  final String? semanticLabel;

  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.97,
    this.enabled = true,
    this.semanticLabel,
  });

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && widget.onTap != null;
    return Semantics(
      button: true,
      enabled: active,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: active ? (_) => _set(true) : null,
        onTapUp: active ? (_) => _set(false) : null,
        onTapCancel: active ? () => _set(false) : null,
        onTap: active ? widget.onTap : null,
        onLongPress: widget.enabled ? widget.onLongPress : null,
        child: AnimatedScale(
          scale: _down ? widget.pressedScale : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          child: widget.child,
        ),
      ),
    );
  }
}

enum SButtonVariant { primary, secondary, strong, ghost, tile }
enum SButtonSize { sm, md, lg }

class SButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailingIcon;
  final SButtonVariant variant;
  final SButtonSize size;
  final bool loading;
  final bool expanded;
  final String? semanticLabel;

  const SButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.trailingIcon,
    this.variant = SButtonVariant.primary,
    this.size = SButtonSize.lg,
    this.loading = false,
    this.expanded = true,
    this.semanticLabel,
  });

  double get _height => switch (size) { SButtonSize.sm => 40, SButtonSize.md => 48, SButtonSize.lg => 54 };

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final enabled = onPressed != null && !loading;
    late Color bg;
    late Color fg;
    Color? border;
    switch (variant) {
      case SButtonVariant.primary:
        bg = enabled ? pal.primary : pal.surfaceMuted;
        fg = enabled ? pal.onPrimary : pal.textTertiary;
        border = const Color(0x00000000);
      case SButtonVariant.secondary:
        bg = pal.surface;
        fg = enabled ? pal.text : pal.textTertiary;
        border = pal.border;
      case SButtonVariant.strong:
        bg = enabled ? pal.surfaceStrong : pal.surfaceMuted;
        fg = enabled ? pal.onStrong : pal.textTertiary;
        border = const Color(0x00000000);
      case SButtonVariant.ghost:
        bg = const Color(0x00000000);
        fg = enabled ? pal.textSecondary : pal.textTertiary;
        border = const Color(0x00000000);
      case SButtonVariant.tile:
        bg = pal.surfaceMuted;
        fg = enabled ? pal.text : pal.textTertiary;
        border = const Color(0x00000000);
    }
    final fs = size == SButtonSize.sm ? 13.0 : (size == SButtonSize.md ? 14.5 : 16.0);
    final iconSize = size == SButtonSize.sm ? 16.0 : 18.0;
    final radius = size == SButtonSize.sm ? Rd.sm : Rd.lg;

    final content = Row(
      mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          SizedBox(
            width: iconSize,
            height: iconSize,
            child: SSpinner(color: fg, trackColor: fg.withValues(alpha: 0.22), stroke: 2),
          )
        else if (icon != null)
          Icon(icon, size: iconSize, color: fg),
        if (loading || icon != null) const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: fs, height: 1.2, fontWeight: FontWeight.w600, letterSpacing: 0.1, color: fg),
          ),
        ),
        if (trailingIcon != null) ...[
          const SizedBox(width: 6),
          Icon(trailingIcon, size: iconSize, color: fg),
        ],
      ],
    );

    final button = SSurface(
      radius: radius,
      color: bg,
      borderColor: border,
      elevation: variant == SButtonVariant.primary && enabled ? 8 : 0,
      height: _height,
      clip: true,
      child: Center(child: content),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel ?? label,
      child: Pressable(
        onTap: enabled ? onPressed : null,
        enabled: enabled,
        child: expanded ? SizedBox(width: double.infinity, child: button) : button,
      ),
    );
  }
}

class SIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final double size;
  final double iconSize;
  final Color? background;
  final Color? foreground;
  final Color? borderColor;
  final bool surface;

  const SIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.semanticLabel,
    this.size = 44,
    this.iconSize = 20,
    this.background,
    this.foreground,
    this.borderColor,
    this.surface = true,
  });

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final fg = foreground ?? pal.text;
    final box = SSurface(
      width: size,
      height: size,
      radius: size * 0.36,
      color: surface ? (background ?? pal.surface) : (background ?? const Color(0x00000000)),
      borderColor: surface ? (borderColor ?? pal.border) : (borderColor ?? const Color(0x00000000)),
      child: Center(child: Icon(icon, size: iconSize, color: fg)),
    );
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Pressable(onTap: onTap, enabled: onTap != null, pressedScale: 0.92, child: box),
    );
  }
}

class SSpinner extends StatefulWidget {
  final Color color;
  final Color? trackColor;
  final double size;
  final double stroke;

  const SSpinner({super.key, required this.color, this.trackColor, this.size = 20, this.stroke = 2.2});

  @override
  State<SSpinner> createState() => _SSpinnerState();
}

class _SSpinnerState extends State<SSpinner> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: RotationTransition(
        turns: _controller,
        child: CustomPaint(
          painter: _SpinnerPainter(color: widget.color, trackColor: widget.trackColor, stroke: widget.stroke),
        ),
      ),
    );
  }
}

class _SpinnerPainter extends CustomPainter {
  final Color color;
  final Color? trackColor;
  final double stroke;
  const _SpinnerPainter({required this.color, this.trackColor, required this.stroke});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = (math.min(size.width, size.height) - stroke) / 2;
    if (trackColor != null) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = trackColor!
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
    }
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      math.pi * 1.35,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SpinnerPainter old) =>
      old.color != color || old.trackColor != trackColor || old.stroke != stroke;
}

class SSegment<T> {
  final T value;
  final String label;
  final int? badge;
  const SSegment({required this.value, required this.label, this.badge});
}

class SSegmented<T> extends StatelessWidget {
  final List<SSegment<T>> segments;
  final T value;
  final ValueChanged<T> onChanged;
  final double height;

  const SSegmented({super.key, required this.segments, required this.value, required this.onChanged, this.height = 44});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return SSurface(
      color: pal.surfaceMuted,
      borderColor: const Color(0x00000000),
      radius: Rd.md,
      padding: const EdgeInsets.all(4),
      child: Row(
        children: segments.map((s) {
          final selected = s.value == value;
          return Expanded(
            child: Pressable(
              onTap: () => onChanged(s.value),
              pressedScale: 0.98,
              semanticLabel: s.label,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                height: height - 8,
                decoration: ShapeDecoration(
                  color: selected ? pal.surface : const Color(0x00000000),
                  shape: SmoothRectangleBorder(
                    borderRadius: smoothRadius(Rd.sm),
                    side: selected ? BorderSide(color: pal.border, width: 1) : BorderSide.none,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      s.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                        color: selected ? pal.text : pal.textSecondary,
                      ),
                    ),
                    if (s.badge != null && s.badge! > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: ShapeDecoration(
                          color: selected ? pal.primarySoftStrong : pal.border,
                          shape: SmoothRectangleBorder(borderRadius: smoothRadius(999)),
                        ),
                        child: Text(
                          '${s.badge}',
                          style: AppText.micro(selected ? pal.primary : pal.textSecondary, size: 10.5),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class SField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final IconData? icon;
  final Widget? trailing;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final bool enabled;
  final bool obscureText;
  final String? prefixText;
  final double height;

  const SField({
    super.key,
    required this.controller,
    required this.hint,
    this.icon,
    this.trailing,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.next,
    this.maxLength,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.enabled = true,
    this.obscureText = false,
    this.prefixText,
    this.height = 56,
  });

  @override
  State<SField> createState() => _SFieldState();
}

class _SFieldState extends State<SField> {
  late final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final focused = _focus.hasFocus;
    final border = focused ? pal.primary : pal.border;
    return SSurface(
      radius: Rd.md,
      color: pal.surface,
      borderColor: border,
      borderWidth: focused ? 1.5 : 1,
      height: widget.height,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          if (widget.icon != null) ...[
            Icon(widget.icon, size: 19, color: focused ? pal.primary : pal.textTertiary),
            const SizedBox(width: 10),
          ],
          if (widget.prefixText != null) ...[
            Text(widget.prefixText!, style: AppText.bodyStrong(pal.text, size: 15)),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: EditableText(
              controller: widget.controller,
              focusNode: _focus,
              autofocus: widget.autofocus,
              readOnly: !widget.enabled,
              obscureText: widget.obscureText,
              enableSuggestions: false,
              autocorrect: false,
              maxLines: 1,
              style: AppText.body(pal.text, size: 16).copyWith(fontWeight: FontWeight.w500),
              cursorColor: pal.primary,
              backgroundCursorColor: const Color(0x00000000),
              cursorWidth: 1.6,
              cursorRadius: const Radius.circular(2),
              selectionColor: pal.primarySoftStrong,
              keyboardType: widget.keyboardType,
              textInputAction: widget.textInputAction,
              inputFormatters: [
                if (widget.maxLength != null) LengthLimitingTextInputFormatter(widget.maxLength),
                ...?widget.inputFormatters,
              ],
              onChanged: widget.onChanged,
              onSubmitted: widget.onSubmitted,
              scrollPadding: const EdgeInsets.symmetric(vertical: 24),
              contextMenuBuilder: (context, editableTextState) => const SizedBox.shrink(),
            ),
          ),
          if (widget.trailing != null) ...[
            const SizedBox(width: 8),
            widget.trailing!,
          ],
        ],
      ),
    );
  }
}

/// Frosted, continuous-corner bar (used by the dock and the sheet scrim).
class SFrostedBar extends StatelessWidget {
  final Widget child;
  final double radius;
  final double elevation;
  final Color? color;
  final EdgeInsetsGeometry? padding;

  const SFrostedBar({
    super.key,
    required this.child,
    this.radius = Rd.xl,
    this.elevation = 16,
    this.color,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final bg = color ?? pal.surface.withValues(alpha: pal.isDark ? 0.86 : 0.88);
    return ClipPath(
      clipper: _SquircleClipper(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: SSurface(
          radius: radius,
          color: bg,
          borderColor: pal.isDark ? const Color(0xFF34343A) : const Color(0xD9FFFFFF),
          elevation: elevation,
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}

/// Bottom sheet shell with grabber, title and close button.
class SSheetFrame extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final Widget child;
  final bool showClose;
  final EdgeInsetsGeometry padding;

  const SSheetFrame({
    super.key,
    this.title,
    this.subtitle,
    required this.child,
    this.showClose = true,
    this.padding = const EdgeInsets.fromLTRB(20, 0, 20, 20),
  });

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
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title!, style: AppText.h2(pal.text, size: 20)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(subtitle!, style: AppText.small(pal.textSecondary)),
                      ],
                    ],
                  ),
                ),
                if (showClose)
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
          )
        else
          const SizedBox(height: 10),
        Padding(padding: padding, child: child),
      ],
    );
  }
}

Future<T?> showSSheet<T>(BuildContext context, WidgetBuilder builder, {bool dismissible = true}) {
  final pal = context.pal;
  final maxH = MediaQuery.sizeOf(context).height * 0.88;
  final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: '关闭',
    barrierColor: pal.scrim,
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (ctx, a1, a2) {
      return Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.fromLTRB(10, 0, 10, math.max(10, bottomInset > 0 ? 6 : 10)),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 540, maxHeight: maxH),
            child: ClipPath(
              clipper: _SquircleClipper(Rd.xxl),
              child: SSurface(
                radius: Rd.xxl,
                color: ctx.pal.surface,
                borderColor: ctx.pal.border,
                elevation: 26,
                child: builder(ctx),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (ctx, animation, secondary, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero).animate(curved),
          child: child,
        ),
      );
    },
  );
}

Future<T?> showSDialog<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool dismissible = true,
}) {
  final pal = context.pal;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: '关闭',
    barrierColor: pal.scrim,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, a1, a2) {
      return SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SSurface(
                radius: Rd.xxl,
                color: ctx.pal.surface,
                borderColor: ctx.pal.border,
                elevation: 26,
                padding: const EdgeInsets.all(22),
                child: builder(ctx),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (ctx, animation, secondary, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic);
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: ScaleTransition(scale: Tween<double>(begin: 0.94, end: 1).animate(curved), child: child),
      );
    },
  );
}

class SNoticePill extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool accent;
  final bool dense;

  const SNoticePill({super.key, required this.icon, required this.text, this.accent = false, this.dense = false});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final fg = accent ? pal.primary : pal.textSecondary;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 9 : 11, vertical: dense ? 5 : 7),
      decoration: ShapeDecoration(
        color: accent ? pal.primarySoft : pal.surfaceMuted,
        shape: SmoothRectangleBorder(borderRadius: smoothRadius(Rd.pill)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: dense ? 12 : 13, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: dense ? 11 : 12,
                height: 1.2,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.1,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Decorative washing-machine glyph used across device cards.
class WasherGlyph extends StatelessWidget {
  final int? deviceTypeId;
  final double size;
  final bool accent;
  final bool flat;

  const WasherGlyph({super.key, this.deviceTypeId, this.size = 56, this.accent = false, this.flat = false});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final bg = flat ? pal.surfaceMuted : (accent ? pal.primarySoft : pal.surfaceMuted);
    final fg = accent ? pal.primary : pal.text;
    final icon = isDryerType(deviceTypeId) ? LucideIcons.wind : LucideIcons.washingMachine;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          SSurface(
            radius: size * 0.32,
            color: bg,
            borderColor: const Color(0x00000000),
            width: size,
            height: size,
            child: Center(child: Icon(icon, size: size * 0.46, color: fg)),
          ),
          Positioned(
            right: size * 0.16,
            top: size * 0.16,
            child: Container(
              width: size * 0.11,
              height: size * 0.11,
              decoration: BoxDecoration(
                color: accent ? pal.primary : pal.textTertiary,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
