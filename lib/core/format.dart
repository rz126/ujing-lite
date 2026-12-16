import '../models/models.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String fmtDate(DateTime? d) {
  if (d == null) return '--';
  return '${d.year}.${_two(d.month)}.${_two(d.day)}';
}

String fmtShortDate(DateTime? d) {
  if (d == null) return '--';
  final now = DateTime.now();
  if (d.year == now.year) return '${_two(d.month)}.${_two(d.day)}';
  return '${d.year}.${_two(d.month)}.${_two(d.day)}';
}

String fmtTime(DateTime? d) {
  if (d == null) return '--:--';
  return '${_two(d.hour)}:${_two(d.minute)}';
}

String fmtDateTime(DateTime? d) {
  if (d == null) return '--';
  return '${fmtDate(d)} ${fmtTime(d)}';
}

String fmtClock(int totalSeconds) {
  final s = totalSeconds < 0 ? 0 : totalSeconds;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = s % 60;
  if (h > 0) return '${_two(h)}:${_two(m)}:${_two(sec)}';
  return '${_two(m)}:${_two(sec)}';
}

String fmtMinutes(int totalSeconds) {
  final m = (totalSeconds + 59) ~/ 60;
  if (m <= 0) return '不到 1 分钟';
  if (m < 60) return '约 $m 分钟';
  final h = m ~/ 60;
  final rem = m % 60;
  return rem == 0 ? '约 $h 小时' : '约 $h 小时 $rem 分钟';
}

String relTime(DateTime? d) {
  if (d == null) return '从未';
  final now = DateTime.now();
  final diff = now.difference(d);
  if (diff.isNegative) return '刚刚';
  if (diff.inSeconds < 60) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  if (diff.inDays == 1) return '昨天';
  if (diff.inDays < 7) return '${diff.inDays} 天前';
  return fmtShortDate(d);
}

String fmtDay(DateTime? d) => d == null ? '--' : _two(d.day);

String fmtMonth(DateTime? d) => d == null ? '--' : '${d.month} 月';

String money(double v) => '¥${v.toStringAsFixed(2)}';

String orderDisplayNo(WashOrder o) {
  final n = o.orderNo;
  if (n != null && n.trim().isNotEmpty) return n.trim();
  return o.orderId;
}

String greetingFor(DateTime now) {
  final h = now.hour;
  if (h < 5) return '夜深了';
  if (h < 11) return '早上好';
  if (h < 14) return '中午好';
  if (h < 18) return '下午好';
  return '晚上好';
}
