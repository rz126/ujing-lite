import 'dart:async';

import 'package:flutter/foundation.dart';

class ToastData {
  final String message;
  final bool error;
  final int serial;

  const ToastData({required this.message, required this.error, required this.serial});
}

final ValueNotifier<ToastData?> appToast = ValueNotifier<ToastData?>(null);
int _toastSerial = 0;
Timer? _toastTimer;

void showToast(String message, {bool error = false}) {
  if (message.trim().isEmpty) return;
  _toastSerial += 1;
  appToast.value = ToastData(message: message.trim(), error: error, serial: _toastSerial);
  _toastTimer?.cancel();
  _toastTimer = Timer(const Duration(milliseconds: 2600), () {
    final current = appToast.value;
    if (current != null && current.serial == _toastSerial) {
      appToast.value = null;
    }
  });
}
