import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';

enum PayStatus { success, cancelled, failed, unsupported }

class PayResult {
  final PayStatus status;
  final String? channel;
  final String? orderId;
  final String message;
  final bool pendingConfirmation;

  const PayResult({
    required this.status,
    this.channel,
    this.orderId,
    this.message = '',
    this.pendingConfirmation = false,
  });

  bool get isSuccess => status == PayStatus.success;

  factory PayResult.success(String orderId, String channel, {bool pending = false, String message = ''}) => PayResult(
        status: PayStatus.success,
        orderId: orderId,
        channel: channel,
        pendingConfirmation: pending,
        message: message,
      );

  factory PayResult.cancelled(String channel, [String message = '已取消支付']) =>
      PayResult(status: PayStatus.cancelled, channel: channel, message: message);

  factory PayResult.failed(String channel, String message) =>
      PayResult(status: PayStatus.failed, channel: channel, message: message);

  factory PayResult.unsupported(String channel, String message) =>
      PayResult(status: PayStatus.unsupported, channel: channel, message: message);
}

/// Bridges Flutter to the native Alipay SDK (see MainActivity.kt).
class PaymentService {
  static const MethodChannel _channel = MethodChannel('ujing/pay');

  static Future<PayResult> invoke(PayRequest request) async {
    final channel = request.channel;
    if (kIsWeb) {
      return PayResult.unsupported(channel, 'Web 预览无法拉起支付 SDK，请在 Android 设备上使用');
    }
    if (request.isAlipay) {
      final info = (request.orderInfo ?? '').trim();
      if (info.isEmpty) {
        return PayResult.failed(channel, '服务端未返回支付宝订单参数');
      }
      return _invokeNative({
        'channel': 'alipay',
        'orderInfo': info,
        'payInfo': request.payInfo,
      }, channel);
    }
    return PayResult.unsupported(channel, '当前版本仅支持支付宝支付');
  }

  static Future<PayResult> _invokeNative(Map<String, dynamic> args, String channel) async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('pay', args);
      final map = raw is Map ? raw.map((k, v) => MapEntry(k.toString(), v)) : <String, dynamic>{};
      final status = (map['status'] ?? '').toString();
      final msg = (map['message'] ?? '').toString();
      switch (status) {
        case 'success':
          return PayResult.success('', channel);
        case 'cancel':
          return PayResult.cancelled(channel, msg.isNotEmpty ? msg : '已取消支付');
        case 'unsupported':
          return PayResult.unsupported(channel, msg.isNotEmpty ? msg : '未安装对应的支付应用');
        default:
          return PayResult.failed(channel, msg.isNotEmpty ? msg : '支付未完成，请重试');
      }
    } on PlatformException catch (e) {
      return PayResult.failed(channel, e.message?.trim().isNotEmpty == true ? e.message! : '支付失败，请重试');
    } on MissingPluginException {
      return PayResult.failed(channel, '当前设备不支持支付 SDK');
    } catch (_) {
      return PayResult.failed(channel, '支付失败，请重试');
    }
  }
}
