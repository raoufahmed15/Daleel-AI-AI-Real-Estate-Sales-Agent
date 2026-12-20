import 'dart:typed_data';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.status, this.code, this.message);
  final int status;
  final String code;
  final String message;
  @override
  String toString() => message;
}

/// Thin HTTP client. No UI or business logic here.
class ApiClient {
  ApiClient(
    this.baseUrl, {
    this.timeout = const Duration(seconds: 15),
    this.authorization,
  });
  final String baseUrl;
  final Duration timeout;
  final String? authorization;
  final http.Client _client = http.Client();

  Future<dynamic> _parseResponse(http.StreamedResponse streamed) async {
    final res = await http.Response.fromStream(streamed);
    final text = utf8.decode(res.bodyBytes);
    dynamic data;
    if (text.isNotEmpty) {
      try {
        data = jsonDecode(text);
      } catch (_) {}
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return data;
    var code = 'http_${res.statusCode}';
    var message = 'Request failed (${res.statusCode})';
    if (data is Map && data['error'] is Map) {
      final err = data['error'] as Map;
      code = (err['code'] ?? code).toString();
      message = (err['message'] ?? message).toString();
      final details = err['details'];
      if (details is List && details.isNotEmpty) {
        message +=
            ': ${details.map((d) => d is Map ? '${d['field']} ${d['message']}' : '$d').join('; ')}';
      }
    } else if (data is Map && data['detail'] != null) {
      message = data['detail'].toString();
    } else if (data is Map && data['message'] != null) {
      message = data['message'].toString();
    }
    throw ApiException(res.statusCode, code, message);
  }

  Uri _uri(String path, Map<String, dynamic>? query) {
    final params = <String, String>{};
    query?.forEach((k, v) {
      if (v != null && v.toString().isNotEmpty) params[k] = v.toString();
    });
    return Uri.parse('$baseUrl$path')
        .replace(queryParameters: params.isEmpty ? null : params);
  }

  Future<dynamic> _send(String method, String path,
      {Map<String, dynamic>? query,
      Object? body,
      String? authorization}) async {
    final req = http.Request(method, _uri(path, query));
    req.headers['Content-Type'] = 'application/json';
    final token = authorization ?? this.authorization;
    if (token != null && token.isNotEmpty) {
      req.headers['Authorization'] = 'Bearer $token';
    }
    if (body != null) req.body = jsonEncode(body);
    try {
      final streamed = await _client.send(req).timeout(timeout);
      return await _parseResponse(streamed);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(
          0, 'network_error', 'Cannot reach the backend at $baseUrl');
    }
  }

  Future<dynamic> postMultipart(
    String path, {
    required Uint8List bytes,
    required String filename,
    Map<String, String> fields = const {},
  }) async {
    final request = http.MultipartRequest('POST', _uri(path, null))
      ..fields.addAll(fields)
      ..files.add(http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: filename,
      ));
    final token = authorization;
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    try {
      return await _parseResponse(await _client.send(request).timeout(timeout));
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(
          0, 'network_error', 'Cannot reach the backend at $baseUrl');
    }
  }

  Future<dynamic> get(String path,
          {Map<String, dynamic>? query, String? authorization}) =>
      _send('GET', path, query: query, authorization: authorization);
  Future<dynamic> post(String path, {Object? body, String? authorization}) =>
      _send('POST', path, body: body, authorization: authorization);
  Future<dynamic> put(String path, {Object? body}) =>
      _send('PUT', path, body: body);
  Future<dynamic> patch(String path, {Object? body}) =>
      _send('PATCH', path, body: body);
  Future<dynamic> delete(String path, {Map<String, dynamic>? query}) =>
      _send('DELETE', path, query: query);
}
