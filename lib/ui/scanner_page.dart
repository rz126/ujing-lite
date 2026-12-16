import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../app_scope.dart';
import '../core/palette.dart';
import '../core/router.dart';
import '../core/squircle.dart';
import '../core/toast.dart';
import '../data/api_client.dart';
import '../models/models.dart';
import 'order_view.dart';
import 'program_page.dart';

/// Opens the scanner and routes the scanned device to the right next step.
Future<void> startScanFlow(BuildContext context) async {
  final outcome = await pushPage<ScanOutcome>(context, (_) => const ScannerPage());
  if (outcome == null || !context.mounted) return;
  await handleScanOutcome(context, outcome);
}

Future<void> handleScanOutcome(BuildContext context, ScanOutcome outcome) async {
  switch (outcome.kind) {
    case ScanKind.ready:
      final deviceId = outcome.deviceId ?? outcome.device?.deviceId ?? '';
      if (deviceId.isEmpty) {
        showToast('未识别到设备信息，请重新扫码', error: true);
        return;
      }
      if (outcome.message.isNotEmpty) showToast(outcome.message);
      await openProgramPage(context, deviceId, initial: null);
    case ScanKind.pendingOrder:
      final orderId = outcome.orderId ?? '';
      if (orderId.isEmpty) {
        showToast('订单信息不完整，请稍后重试', error: true);
        return;
      }
      await showOrderSheet(context, orderId);
    case ScanKind.bleUnsupported:
      await showSDialog<void>(
        context,
        builder: (ctx) {
          final pal = ctx.pal;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SSurface(
                    width: 40,
                    height: 40,
                    radius: 13,
                    color: pal.surfaceMuted,
                    borderColor: const Color(0x00000000),
                    child: Center(child: Icon(LucideIcons.bluetooth, size: 19, color: pal.text)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text('暂不支持蓝牙机型', style: AppText.h2(pal.text, size: 18))),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                outcome.message.isNotEmpty
                    ? outcome.message
                    : '这台设备需要通过蓝牙直连控制，当前版本仅支持在线机型完成远程下单、支付与开机。设备已保存到你的洗衣机列表，方便下次查看。',
                style: AppText.small(pal.textSecondary, size: 13.5).copyWith(height: 1.55),
              ),
              const SizedBox(height: 20),
              SButton(
                label: '知道了',
                size: SButtonSize.md,
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          );
        },
      );
    case ScanKind.blocked:
      showToast(outcome.message.isNotEmpty ? outcome.message : '这台设备暂时不可用，请换一台试试', error: true);
    case ScanKind.error:
      showToast(outcome.message.isNotEmpty ? outcome.message : '未识别的设备码，请重新扫码', error: true);
  }
}

class ScannerPage extends StatefulWidget {
  const ScannerPage({super.key});

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> with SingleTickerProviderStateMixin {
  static const _bg = Color(0xFF0D0D0F);
  static const _panel = Color(0xFF17171A);
  static const _panelBorder = Color(0xFF2A2A2F);
  static const _white = Color(0xFFF5F5F3);
  static const _muted = Color(0xFFA3A3A9);

  MobileScannerController? _controller;
  late final AnimationController _sweep;
  final _manualCtrl = TextEditingController();

  bool _cameraFailed = false;
  bool _manual = false;
  bool _handled = false;
  bool _checking = false;
  bool _torch = false;

  @override
  void initState() {
    super.initState();
    _sweep = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat(reverse: true);
    _controller = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      formats: const [BarcodeFormat.qrCode, BarcodeFormat.code128, BarcodeFormat.ean13],
    );
  }

  @override
  void dispose() {
    _sweep.dispose();
    _controller?.dispose();
    _manualCtrl.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled || _checking) return;
    String? raw;
    for (final b in capture.barcodes) {
      final v = b.rawValue;
      if (v != null && v.trim().isNotEmpty) {
        raw = v.trim();
        break;
      }
    }
    if (raw == null) return;
    _submit(raw);
  }

  Future<void> _submit(String code) async {
    final raw = code.trim();
    if (raw.isEmpty) {
      showToast('请输入设备码', error: true);
      return;
    }
    if (_checking) return;
    final state = AppScope.read(context);
    _handled = true;
    setState(() => _checking = true);
    try {
      await _controller?.stop();
    } catch (_) {}
    try {
      final outcome = await state.scan(raw);
      if (!mounted) return;
      Navigator.of(context).pop(outcome);
    } catch (e) {
      if (!mounted) return;
      if (e is UnauthorizedException) {
        Navigator.of(context).pop();
        return;
      }
      showToast(e is ApiException ? e.message : '扫码失败，请稍后重试', error: true);
      setState(() {
        _checking = false;
        _handled = false;
      });
      try {
        await _controller?.start();
      } catch (_) {}
    }
  }

  Future<void> _toggleTorch() async {
    final c = _controller;
    if (c == null) return;
    try {
      await c.toggleTorch();
      if (mounted) setState(() => _torch = !_torch);
    } catch (_) {
      showToast('当前设备不支持闪光灯', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final showCamera = !_cameraFailed && _controller != null;
    return ColoredBox(
      color: _bg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (showCamera)
            MobileScanner(
              controller: _controller!,
              onDetect: _onDetect,
              errorBuilder: (context, error) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && !_cameraFailed) setState(() => _cameraFailed = true);
                });
                return const ColoredBox(color: _bg);
              },
            )
          else
            const ColoredBox(color: _bg),
          if (showCamera)
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _sweep,
                builder: (context, _) => CustomPaint(
                  painter: _ScannerMaskPainter(progress: _sweep.value, holeSize: _holeSize(context)),
                ),
              ),
            ),
          // Top bar
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: PaletteScope(
              palette: AppPalette.dark,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: Row(
                    children: [
                      SIconButton(
                        icon: LucideIcons.x,
                        semanticLabel: '关闭扫码',
                        background: _panel.withValues(alpha: 0.86),
                        borderColor: _panelBorder,
                        foreground: _white,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('扫码洗衣', style: AppText.title(_white, size: 17)),
                            Text(
                              _cameraFailed ? '相机不可用 · 可手动输入设备编号' : '对准机身二维码，自动识别设备',
                              style: AppText.caption(_muted, size: 11.5),
                            ),
                          ],
                        ),
                      ),
                      if (showCamera)
                        SIconButton(
                          icon: _torch ? LucideIcons.zap : LucideIcons.zapOff,
                          semanticLabel: '闪光灯',
                          background: _panel.withValues(alpha: 0.86),
                          borderColor: _panelBorder,
                          foreground: _white,
                          onTap: _toggleTorch,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (showCamera && !_manual)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Padding(
                padding: EdgeInsets.only(bottom: 26 + MediaQuery.viewPaddingOf(context).bottom * 0.4),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: ShapeDecoration(
                      color: const Color(0xB30D0D0F),
                      shape: SmoothRectangleBorder(borderRadius: smoothRadius(Rd.pill)),
                    ),
                    child: Text(
                      _checking ? '正在识别设备…' : '将二维码放入取景框内',
                      style: AppText.small(_white, size: 12.5),
                    ),
                  ),
                ),
              ),
            ),
          // Bottom panel: manual code entry as a fallback when the camera is unavailable
          if (_cameraFailed || _manual)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: PaletteScope(
                palette: AppPalette.dark,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    child: _manualPanel(),
                  ),
                ),
              ),
            ),
          if (_checking)
            Positioned.fill(
              child: ColoredBox(
                color: const Color(0x66000000),
                child: Center(
                  child: SSurface(
                    radius: Rd.lg,
                    color: _panel,
                    borderColor: _panelBorder,
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SSpinner(color: _white, size: 18, stroke: 2),
                        const SizedBox(width: 12),
                        Text('正在识别设备…', style: AppText.small(_white, size: 13.5)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  double _holeSize(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return (w * 0.64).clamp(200.0, 280.0);
  }

  Widget _manualPanel() {
    return SSurface(
      radius: Rd.xxl,
      color: _panel,
      borderColor: _panelBorder,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SSurface(
                width: 34,
                height: 34,
                radius: 11,
                color: const Color(0xFF202024),
                borderColor: const Color(0x00000000),
                child: Center(child: Icon(LucideIcons.qrCode, size: 16, color: _white)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _cameraFailed ? '相机不可用 · 手动输入设备码' : '手动输入设备码',
                      style: AppText.bodyStrong(_white, size: 14),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '设备码通常印在机身二维码旁',
                      style: AppText.caption(_muted, size: 11.5),
                    ),
                  ],
                ),
              ),
              if (!_cameraFailed)
                Pressable(
                  onTap: () => setState(() => _manual = false),
                  semanticLabel: '收起手动输入',
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(LucideIcons.chevronDown, size: 18, color: _muted),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SField(
            controller: _manualCtrl,
            hint: '输入设备编号',
            icon: LucideIcons.scanLine,
            textInputAction: TextInputAction.done,
            height: 52,
            onChanged: (_) {
              if (_handled) setState(() => _handled = false);
            },
            onSubmitted: _submit,
          ),
          const SizedBox(height: 12),
          SButton(
            label: '确认并查询设备',
            icon: LucideIcons.qrCode,
            size: SButtonSize.md,
            loading: _checking,
            onPressed: _checking ? null : () => _submit(_manualCtrl.text),
          ),
        ],
      ),
    );
  }
}

class _ScannerMaskPainter extends CustomPainter {
  final double progress;
  final double holeSize;

  const _ScannerMaskPainter({required this.progress, required this.holeSize});

  @override
  void paint(Canvas canvas, Size size) {
    final hole = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.44),
      width: holeSize,
      height: holeSize,
    );
    final holePath = squirclePath(hole, 46);
    final mask = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(holePath, Offset.zero);
    canvas.drawPath(mask, Paint()..color = const Color(0x8C0D0D0F));

    // Sweeping scan line clipped to the hole.
    canvas.save();
    canvas.clipPath(holePath);
    final y = hole.top + 18 + (hole.height - 36) * progress;
    final lineRect = Rect.fromLTWH(hole.left + 22, y - 1, hole.width - 44, 2);
    canvas.drawRect(
      lineRect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x00FFFFFF), Color(0xCCFFFFFF), Color(0x00FFFFFF)],
        ).createShader(lineRect),
    );
    canvas.restore();

    canvas.drawPath(
      holePath,
      Paint()
        ..color = const Color(0xCCFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _ScannerMaskPainter old) => old.progress != progress || old.holeSize != holeSize;
}
