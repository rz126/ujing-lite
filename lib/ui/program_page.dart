import 'package:figma_squircle/figma_squircle.dart';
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
import 'common.dart';
import 'order_view.dart';

Future<void> openProgramPage(BuildContext context, String deviceId, {ProgramInfo? initial}) {
  return pushPage<void>(context, (_) => ProgramPage(deviceId: deviceId, initial: initial));
}

class ProgramPage extends StatefulWidget {
  final String deviceId;
  final ProgramInfo? initial;
  const ProgramPage({super.key, required this.deviceId, this.initial});

  @override
  State<ProgramPage> createState() => _ProgramPageState();
}

class _ProgramPageState extends State<ProgramPage> {
  ProgramInfo? _info;
  bool _loading = false;
  String? _error;
  bool _submitting = false;
  int? _selectedModelId;
  Map<String, LiquidOption> _liquids = {};

  @override
  void initState() {
    super.initState();
    final st = AppScope.read(context);
    _info = widget.initial ?? st.deviceById(widget.deviceId)?.lastPrograms;
    if (_info != null) {
      _ensureSelection(_info!);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(silent: _info != null));
  }

  WashProgram? get _selectedProgram {
    final info = _info;
    if (info == null || info.programs.isEmpty) return null;
    for (final p in info.programs) {
      if (p.workModelId == _selectedModelId) return p;
    }
    for (final p in info.programs) {
      if (p.isDefault) return p;
    }
    return info.programs.first;
  }

  void _ensureSelection(ProgramInfo info) {
    if (info.programs.isEmpty) {
      _selectedModelId = null;
      _liquids = {};
      return;
    }
    WashProgram? current;
    for (final p in info.programs) {
      if (p.workModelId == _selectedModelId) current = p;
    }
    current ??= info.programs.firstWhere((p) => p.isDefault, orElse: () => info.programs.first);
    _selectedModelId = current.workModelId;
    _resetLiquids(info, current);
  }

  /// 门店把某项配置为“必选”时（isForceDetergent / isForceDisinfectant），
  /// 原版只允许使用后台标记为默认（isDefaultChoose）的选项，且不可取消。
  bool _isForced(ProgramInfo info, String key) {
    if (key == 'wp_detergentGearId') return info.isForceDetergent;
    if (key == 'wp_disinfectantGearId') return info.isForceDisinfectant;
    return false;
  }

  bool _featureVisible(ProgramInfo info, LiquidFeature f) {
    if (!f.enabled) return false;
    // 必选项必须带有默认选项，否则服务端配置视为无效，整项不展示。
    if (_isForced(info, f.key) && !f.options.any((o) => o.isDefault)) return false;
    return true;
  }

  List<LiquidOption> _optionsFor(ProgramInfo info, LiquidFeature f) {
    if (!_isForced(info, f.key)) return f.options;
    return f.options.where((o) => o.isDefault).toList();
  }

  void _resetLiquids(ProgramInfo info, WashProgram program) {
    final next = <String, LiquidOption>{};
    for (final f in program.features) {
      if (!_featureVisible(info, f)) continue;
      final def = f.defaultOption;
      if (def != null) next[f.key] = def;
    }
    _liquids = next;
  }

  void _selectProgram(ProgramInfo info, WashProgram program) {
    if (program.workModelId == _selectedModelId) return;
    setState(() {
      _selectedModelId = program.workModelId;
      _resetLiquids(info, program);
    });
  }

  void _selectLiquid(ProgramInfo info, LiquidFeature feature, LiquidOption option) {
    final forced = _isForced(info, feature.key);
    setState(() {
      final isSelected = _liquids[feature.key]?.id == option.id;
      if (isSelected) {
        // 非必选项再次点击可取消投放（原版为可反选的单选组）；必选项不可取消。
        if (!forced) _liquids.remove(feature.key);
      } else {
        _liquids[feature.key] = option;
      }
    });
  }

  Future<void> _load({bool silent = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      if (!silent) _error = null;
    });
    try {
      final info = await AppScope.read(context).loadPrograms(widget.deviceId);
      if (!mounted) return;
      setState(() {
        _info = info;
        _error = null;
        _ensureSelection(info);
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException ? e.message : '程序信息加载失败，请稍后重试';
      setState(() => _error = msg);
      if (silent) showToast(msg, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  double get _total {
    final program = _selectedProgram;
    if (program == null) return 0;
    var sum = program.price;
    for (final opt in _liquids.values) {
      sum += opt.effectivePrice;
    }
    return sum;
  }

  Future<void> _submit() async {
    final info = _info;
    final program = _selectedProgram;
    if (info == null || program == null || _submitting) return;
    if (!info.supportsRemoteStart) {
      showToast('当前设备暂不支持在线下单', error: true);
      return;
    }
    // 门店开启“双投放”（isOpenDoubleExposure）时，若洗衣液/除菌液有未选的，
    // 下单前先确认，避免用户误以为会默认投放。
    if (info.isOpenDoubleExposure) {
      final missing = <String>[];
      for (final f in program.features) {
        if (!_featureVisible(info, f)) continue;
        if (_liquids[f.key] == null) missing.add(f.name);
      }
      if (missing.isNotEmpty) {
        final ok = await showConfirmDialog(
          context,
          title: '未选择${missing.join('和')}',
          message: '本次洗涤将不会添加${missing.join('、')}，确认继续下单吗？',
          confirmLabel: '继续下单',
          cancelLabel: '返回选择',
        );
        if (ok != true || !mounted) return;
      }
    }
    setState(() => _submitting = true);
    try {
      final order = await AppScope.read(context).createOrder(
        info: info,
        program: program,
        liquids: Map.of(_liquids),
        deviceKey: widget.deviceId,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        AwPageRoute<void>(builder: (_) => OrderPage(orderId: order.orderId, autoCashier: true)),
      );
    } catch (e) {
      if (mounted) showToast(e is ApiException ? e.message : '下单失败，请稍后重试', error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final info = _info;
    final program = _selectedProgram;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final device = AppScope.of(context).deviceById(widget.deviceId);
    final title = device?.displayName ??
        (info != null
            ? (info.deviceId.isEmpty ? '${info.storeName} · ${info.typeLabel}' : '${info.storeName} · ${info.deviceNo} 号机')
            : '选择洗涤程序');
    final subtitle = info != null ? '${info.typeLabel} · ${info.storeName}' : null;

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
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.h2(pal.text, size: 18)),
                        if (subtitle != null)
                          Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption(pal.textSecondary, size: 11.5)),
                      ],
                    ),
                  ),
                  const SizedBox(width: Sp.sm),
                  SIconButton(
                    icon: LucideIcons.refreshCw,
                    semanticLabel: '刷新程序信息',
                    onTap: _loading ? null : () => _load(silent: true),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(child: _content(info, program)),
                  if (info != null && program != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(14, 0, 14, 12 + bottomInset * 0.5),
                        child: _bottomBar(pal, info, program),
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

  Widget _content(ProgramInfo? info, WashProgram? program) {
    final pal = context.pal;
    if (info == null) {
      if (_error != null && !_loading) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(parent: ClampingScrollPhysics()),
          child: EmptyState(
            icon: LucideIcons.washingMachine,
            title: '没有拿到程序信息',
            message: _error!,
            action: SButton(
              label: '重试',
              icon: LucideIcons.refreshCw,
              variant: SButtonVariant.secondary,
              size: SButtonSize.md,
              expanded: false,
              onPressed: () => _load(),
            ),
          ),
        );
      }
      return const Center(child: SSpinner(color: Color(0xFF8A8A90), size: 22, stroke: 2));
    }
    final bottomPad = 112 + MediaQuery.viewPaddingOf(context).bottom * 0.5;
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _deviceHero(info),
          const SizedBox(height: Sp.md),
          if (!info.supportsRemoteStart) ...[
            _notice(
              pal,
              icon: LucideIcons.bluetooth,
              text: '当前设备暂不支持在线下单与远程启动，请换一台设备试试。',
            ),
            const SizedBox(height: Sp.sm),
          ],
          if (info.warmTip != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Sp.sm),
              child: _notice(pal, icon: LucideIcons.info, text: info.warmTip!),
            ),
          if (info.notice != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Sp.sm),
              child: _notice(pal, icon: LucideIcons.flame, text: info.notice!),
            ),
          const SizedBox(height: Sp.sm),
          Text('选择洗涤程序', style: AppText.title(pal.text, size: 14.5).copyWith(letterSpacing: 0.2)),
          const SizedBox(height: Sp.sm),
          if (info.programs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text('这台设备暂未配置可用的洗涤程序', style: AppText.small(pal.textSecondary)),
            )
          else
            for (final p in info.programs)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ProgramTile(
                  program: p,
                  selected: p.workModelId == program?.workModelId,
                  onTap: () => _selectProgram(info, p),
                ),
              ),
          if (program != null &&
              program.features.any((f) => _featureVisible(info, f))) ...[
            const SizedBox(height: Sp.lg),
            Text('洗护添加', style: AppText.title(pal.text, size: 14.5).copyWith(letterSpacing: 0.2)),
            const SizedBox(height: 4),
            Text('按需选择洗衣液或除菌液，设备会在洗涤时自动投放', style: AppText.caption(pal.textSecondary, size: 12)),
            const SizedBox(height: Sp.sm),
            for (final f in program.features.where((f) => _featureVisible(info, f)))
              Padding(
                padding: const EdgeInsets.only(bottom: Sp.md),
                child: _FeaturePicker(
                  feature: f,
                  options: _optionsFor(info, f),
                  forced: _isForced(info, f.key),
                  selectedId: _liquids[f.key]?.id,
                  onSelect: (o) => _selectLiquid(info, f, o),
                ),
              ),
          ],
          const SizedBox(height: Sp.md),
          if (program != null) _summaryCard(pal, program),
        ],
      ),
    );
  }

  Widget _deviceHero(ProgramInfo info) {
    final pal = context.pal;
    return SSurface(
      radius: Rd.xxl,
      color: pal.surface,
      borderColor: pal.border,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              WasherGlyph(deviceTypeId: info.deviceTypeId, size: 56, accent: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(info.storeName, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.h2(pal.text, size: 19)),
                    const SizedBox(height: 4),
                    Text(
                      info.deviceId.isEmpty ? '${info.typeLabel} · 已选机型' : '${info.deviceNo} 号机 · ${info.typeLabel}',
                      style: AppText.small(pal.textSecondary, size: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              PillTag(
                hasBleModule(info.moduleType) ? '蓝牙 + 在线启动' : '支持在线启动',
                accent: true,
                icon: hasBleModule(info.moduleType) ? LucideIcons.bluetooth : LucideIcons.zap,
                dense: true,
              ),
              PillTag('信息更新于 ${relTime(info.fetchedAt)}', icon: LucideIcons.clock, dense: true),
              if (info.storeMobile != null) PillTag('客服 ${info.storeMobile}', icon: LucideIcons.smartphone, dense: true),
            ],
          ),
        ],
      ),
    );
  }

  Widget _notice(AppPalette pal, {required IconData icon, required String text}) {
    return SSurface(
      radius: Rd.md,
      color: pal.surfaceMuted,
      borderColor: const Color(0x00000000),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(padding: const EdgeInsets.only(top: 1.5), child: Icon(icon, size: 14, color: pal.textSecondary)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: AppText.small(pal.textSecondary, size: 12.5).copyWith(height: 1.5))),
        ],
      ),
    );
  }

  Widget _summaryCard(AppPalette pal, WashProgram program) {
    final rows = <Widget>[
      _sumRow(pal, '洗涤程序 · ${program.name}', money(program.price)),
      for (final f in program.features)
        if (_liquids[f.key] != null && _liquids[f.key]!.effectivePrice > 0)
          _sumRow(pal, '${f.name} · ${_liquids[f.key]!.name}', money(_liquids[f.key]!.effectivePrice), muted: true),
    ];
    return SSurface(
      radius: Rd.lg,
      color: pal.surface,
      borderColor: pal.border,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        children: [
          ...rows,
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Container(height: 1, color: pal.border)),
          Row(
            children: [
              Expanded(child: Text('合计', style: AppText.bodyStrong(pal.text, size: 14))),
              Text(money(_total), style: AppText.number(pal.text, size: 19)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sumRow(AppPalette pal, String label, String value, {bool muted = false}) {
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
            style: AppText.small(muted ? pal.textSecondary : pal.text, size: 13.5).copyWith(fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar(AppPalette pal, ProgramInfo info, WashProgram program) {
    final disabled = !info.supportsRemoteStart;
    return SFrostedBar(
      radius: Rd.xxl,
      padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('合计 · ${program.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption(pal.textSecondary, size: 11.5)),
                const SizedBox(height: 2),
                Text(money(_total), style: AppText.number(pal.text, size: 23)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SButton(
            label: disabled ? '暂不支持' : '下单并支付',
            trailingIcon: disabled ? null : LucideIcons.arrowRight,
            expanded: false,
            loading: _submitting,
            onPressed: disabled || _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _ProgramTile extends StatelessWidget {
  final WashProgram program;
  final bool selected;
  final VoidCallback onTap;

  const _ProgramTile({required this.program, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Pressable(
      onTap: onTap,
      semanticLabel: program.name,
      pressedScale: 0.985,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        decoration: ShapeDecoration(
          color: selected ? pal.primarySoft : pal.surface,
          shape: SmoothRectangleBorder(
            borderRadius: smoothRadius(Rd.lg),
            side: BorderSide(color: selected ? pal.primary : pal.border, width: selected ? 1.6 : 1),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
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
                          program.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.bodyStrong(pal.text, size: 15.5),
                        ),
                      ),
                      if (program.hasPromo) ...[
                        const SizedBox(width: 6),
                        const PillTag('优惠', accent: true, dense: true),
                      ],
                      if (program.durationLabel != null) ...[
                        const SizedBox(width: 8),
                        Icon(LucideIcons.clock, size: 12, color: pal.textTertiary),
                        const SizedBox(width: 3),
                        Text(program.durationLabel!, style: AppText.caption(pal.textTertiary, size: 11.5)),
                      ],
                    ],
                  ),
                  if (program.description != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      program.description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.small(pal.textSecondary, size: 12.5),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    if (program.hasPromo) ...[
                      Text(
                        money(program.basePrice),
                        style: AppText.caption(pal.textTertiary, size: 11.5).copyWith(decoration: TextDecoration.lineThrough),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      money(program.price),
                      style: AppText.number(selected ? pal.primary : pal.text, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: selected ? pal.primary : const Color(0x00000000),
                    shape: BoxShape.circle,
                    border: Border.all(color: selected ? pal.primary : pal.borderStrong, width: 1.5),
                  ),
                  child: selected ? Icon(LucideIcons.check, size: 12, color: pal.onPrimary) : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FeaturePicker extends StatelessWidget {
  final LiquidFeature feature;
  final List<LiquidOption> options;
  final bool forced;
  final String? selectedId;
  final ValueChanged<LiquidOption> onSelect;

  const _FeaturePicker({
    required this.feature,
    required this.options,
    this.forced = false,
    required this.selectedId,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    LiquidOption? selected;
    for (final o in options) {
      if (o.id == selectedId) selected = o;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(LucideIcons.droplets, size: 14, color: pal.textSecondary),
            const SizedBox(width: 6),
            Text(feature.name, style: AppText.bodyStrong(pal.text, size: 13.5)),
            if (forced) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: ShapeDecoration(
                  color: pal.primarySoft,
                  shape: SmoothRectangleBorder(borderRadius: smoothRadius(Rd.xs)),
                ),
                child: Text('必选', style: AppText.caption(pal.primary, size: 10.5).copyWith(fontWeight: FontWeight.w600)),
              ),
            ],
            const SizedBox(width: 8),
            Text(
              selected == null ? '未选择' : (forced ? '已选 ${selected.name}' : '已选 ${selected.name} · 可再次点击取消'),
              style: AppText.caption(pal.textTertiary, size: 11.5),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: options.map((o) {
            final isSelected = o.id == selectedId;
            final price = o.effectivePrice;
            return Pressable(
              onTap: () => onSelect(o),
              semanticLabel: o.name,
              pressedScale: 0.96,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 170),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: ShapeDecoration(
                  color: isSelected ? pal.primarySoft : pal.surface,
                  shape: SmoothRectangleBorder(
                    borderRadius: smoothRadius(Rd.md),
                    side: BorderSide(color: isSelected ? pal.primary : pal.border, width: isSelected ? 1.5 : 1),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isSelected) ...[
                      Icon(LucideIcons.check, size: 13, color: pal.primary),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      o.name,
                      style: AppText.small(isSelected ? pal.primary : pal.text, size: 13).copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (price > 0) ...[
                      const SizedBox(width: 5),
                      Text(
                        '+${money(price)}',
                        style: AppText.caption(isSelected ? pal.primary : pal.textSecondary, size: 11.5),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        if (selected?.tip != null) ...[
          const SizedBox(height: 8),
          Text(selected!.tip!, style: AppText.caption(pal.textTertiary, size: 11.5).copyWith(height: 1.45)),
        ],
        if (feature.tip != null && feature.tip!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(feature.tip!, style: AppText.caption(pal.textTertiary, size: 11.5).copyWith(height: 1.45)),
        ],
      ],
    );
  }
}
