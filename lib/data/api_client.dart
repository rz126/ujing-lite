import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int? code;
  final int? statusCode;

  ApiException(this.message, {this.code, this.statusCode});

  @override
  String toString() => message;
}

class UnauthorizedException extends ApiException {
  UnauthorizedException([super.message = '登录已失效，请重新登录']) : super(statusCode: 401);
}

class ApiEnvelope {
  final int code;
  final String message;
  final dynamic data;
  final Map<String, String> headers;

  const ApiEnvelope({required this.code, required this.message, this.data, this.headers = const {}});
}

class UjingApiClient {
  static const String origin = 'https://phoenix.ujing.online';
  static const String apiPrefix = '/api/v1/';
  static const String appVersion = '2.4.21';
  static const String weexVersion = '1.1.85';

  final http.Client _client;
  String? token;

  UjingApiClient({http.Client? client}) : _client = client ?? http.Client();

  Map<String, String> _headers({bool withAuth = true, bool body = false}) {
    return {
      'x-app-code': 'BA',
      'weex-version': weexVersion,
      'x-app-version': appVersion,
      'x-mobile-brand': 'Xiaomi',
      'x-mobile-model': '2211133C',
      'user-agent': 'okhttp/4.3.1',
      'accept': 'application/json',
      if (body) 'content-type': 'application/json; charset=utf-8',
      if (withAuth && token != null && token!.isNotEmpty) 'authorization': 'Bearer $token',
    };
  }

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final base = Uri.parse('$origin$apiPrefix$path');
    if (query == null || query.isEmpty) return base;
    final q = <String, String>{};
    query.forEach((k, v) {
      if (v == null) return;
      if (v is bool) {
        q[k] = v.toString();
      } else {
        q[k] = v.toString();
      }
    });
    return base.replace(queryParameters: {...base.queryParameters, ...q});
  }

  Future<ApiEnvelope> send(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Map<String, dynamic>? body,
    bool withAuth = true,
    Duration timeout = const Duration(seconds: 18),
  }) async {
    final uri = _uri(path, query);
    http.Response res;
    try {
      if (method == 'GET') {
        res = await _client.get(uri, headers: _headers(withAuth: withAuth)).timeout(timeout);
      } else {
        res = await _client
            .post(uri, headers: _headers(withAuth: withAuth, body: true), body: jsonEncode(body ?? const {}))
            .timeout(timeout);
      }
    } catch (e) {
      throw ApiException('网络连接失败，请检查网络后重试');
    }

    final headers = <String, String>{};
    res.headers.forEach((k, v) => headers[k.toLowerCase()] = v);

    dynamic decoded;
    if (res.bodyBytes.isNotEmpty) {
      try {
        decoded = jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {
        decoded = null;
      }
    }

    if (res.statusCode == 401) {
      throw UnauthorizedException(_messageOf(decoded) ?? '登录已失效，请重新登录');
    }

    if (decoded is Map) {
      final m = decoded.map((k, v) => MapEntry(k.toString(), v));
      final code = int.tryParse('${m['code'] ?? ''}') ?? (res.statusCode == 200 ? 0 : res.statusCode);
      final message = _messageOf(m) ?? '';
      if (res.statusCode >= 400) {
        throw ApiException(message.isNotEmpty ? message : '请求失败（${res.statusCode}）', code: code, statusCode: res.statusCode);
      }
      if (code != 0 && code != 1703) {
        throw ApiException(message.isNotEmpty ? _friendly(message) : '请求失败（$code）', code: code, statusCode: res.statusCode);
      }
      return ApiEnvelope(code: code, message: message, data: m['data'] ?? (code == 1703 ? m : null), headers: headers);
    }

    if (res.statusCode >= 400) {
      throw ApiException('请求失败（${res.statusCode}）', statusCode: res.statusCode);
    }
    return ApiEnvelope(code: 0, message: '', data: decoded, headers: headers);
  }

  String? _messageOf(dynamic decoded) {
    if (decoded is Map) {
      for (final k in ['message', 'msg', 'error', 'reason', 'statusText']) {
        final v = decoded[k];
        if (v != null && v.toString().trim().isNotEmpty) {
          if (v is Map && v['message'] != null) return v['message'].toString();
          if (v is String) return v;
        }
      }
    }
    return null;
  }

  String _friendly(String m) {
    return m.replaceFirst(RegExp(r'^E:\d+-'), '').trim();
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query, Duration? timeout}) async {
    final env = await send('GET', path, query: query, timeout: timeout ?? const Duration(seconds: 18));
    return env.data;
  }

  Future<dynamic> post(String path, {Map<String, dynamic>? body, Map<String, dynamic>? query}) async {
    final env = await send('POST', path, query: query, body: body);
    return env.data;
  }
}
