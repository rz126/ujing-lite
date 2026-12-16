import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../app_scope.dart';
import '../core/palette.dart';
import '../core/squircle.dart';
import '../core/toast.dart';
import '../data/api_client.dart';
import 'common.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _mobile = TextEditingController();
  final _captcha = TextEditingController();
  final _captchaFocus = FocusNode();

  bool _sending = false;
  bool _submitting = false;
  int _cooldown = 0;
  Timer? _cooldownTimer;
  String? _error;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _mobile.dispose();
    _captcha.dispose();
    _captchaFocus.dispose();
    super.dispose();
  }

  bool get _mobileValid => RegExp(r'^1\d{10}$').hasMatch(_mobile.text.trim());

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    setState(() => _cooldown = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_cooldown <= 1) {
        t.cancel();
        setState(() => _cooldown = 0);
      } else {
        setState(() => _cooldown -= 1);
      }
    });
  }

  Future<void> _sendCaptcha() async {
    if (_sending || _cooldown > 0) return;
    if (!_mobileValid) {
      setState(() => _error = '请输入正确的 11 位手机号');
      showToast('请输入正确的 11 位手机号', error: true);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final msg = await AppScope.read(context).requestCaptcha(_mobile.text.trim());
      if (!mounted) return;
      _startCooldown(60);
      showToast(msg);
      _captchaFocus.requestFocus();
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException ? e.message : '验证码发送失败，请稍后重试';
      setState(() => _error = msg);
      showToast(msg, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final mobile = _mobile.text.trim();
    final captcha = _captcha.text.trim();
    if (!_mobileValid) {
      setState(() => _error = '请输入正确的 11 位手机号');
      return;
    }
    if (captcha.isEmpty) {
      setState(() => _error = '请输入短信验证码');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await AppScope.read(context).login(mobile: mobile, captcha: captcha);
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException ? e.message : '登录失败，请检查网络后重试';
      setState(() => _error = msg);
      showToast(msg, error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final state = AppScope.of(context);
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final busy = _submitting || state.connecting;

    return SizedBox.expand(
      child: ColoredBox(
        color: pal.bg,
        child: SafeArea(
          bottom: false,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: EdgeInsets.fromLTRB(Sp.xxl, Sp.xxxl, Sp.xxl, Sp.xxl + insets),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: Sp.xxl),
                  Row(
                    children: [
                      const BrandMark(size: 48),
                      const Spacer(),
                      const PillTag('仅洗衣机服务', accent: true, icon: LucideIcons.washingMachine),
                    ],
                  ),
                  const SizedBox(height: Sp.xxl),
                  Text('净洗', style: AppText.display(pal.text, size: 36)),
                  const SizedBox(height: 10),
                  Text(
                    '扫码、下单、支付、启动，\n一部手机完成一次洗衣。',
                    style: AppText.body(pal.textSecondary, size: 15).copyWith(height: 1.55),
                  ),
                  const SizedBox(height: Sp.giant),
                  const _FieldLabel('手机号'),
                  const SizedBox(height: Sp.sm),
                  SField(
                    controller: _mobile,
                    hint: '请输入手机号',
                    icon: LucideIcons.smartphone,
                    prefixText: '+86',
                    maxLength: 11,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _captchaFocus.requestFocus(),
                  ),
                  const SizedBox(height: Sp.lg),
                  const _FieldLabel('短信验证码'),
                  const SizedBox(height: Sp.sm),
                  SField(
                    controller: _captcha,
                    hint: '请输入 6 位验证码',
                    icon: LucideIcons.shieldCheck,
                    maxLength: 6,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    onSubmitted: (_) => _submit(),
                    trailing: Pressable(
                      onTap: (_sending || _cooldown > 0) ? null : _sendCaptcha,
                      semanticLabel: '获取验证码',
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                        child: _sending
                            ? SSpinner(color: pal.primary, size: 16, stroke: 2)
                            : Text(
                                _cooldown > 0 ? '${_cooldown}s 后重发' : '获取验证码',
                                style: AppText.small(
                                  _cooldown > 0 ? pal.textTertiary : pal.primary,
                                  size: 13,
                                ).copyWith(fontWeight: FontWeight.w600),
                              ),
                      ),
                    ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: _error == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: Sp.md),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 1.5),
                                  child: Icon(LucideIcons.circleAlert, size: 14, color: pal.text),
                                ),
                                const SizedBox(width: 6),
                                Expanded(child: Text(_error!, style: AppText.small(pal.text, size: 12.5))),
                              ],
                            ),
                          ),
                  ),
                  const SizedBox(height: Sp.xl),
                  SButton(
                    label: busy ? '正在登录…' : '登录',
                    loading: busy,
                    onPressed: busy ? null : _submit,
                    trailingIcon: busy ? null : LucideIcons.arrowRight,
                  ),
                  const SizedBox(height: Sp.xxl),
                  Text(
                    '登录即表示同意《用户服务协议》与《隐私政策》',
                    textAlign: TextAlign.center,
                    style: AppText.caption(pal.textTertiary, size: 11.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(text, style: AppText.label(pal.textSecondary, size: 11.5)),
    );
  }
}
