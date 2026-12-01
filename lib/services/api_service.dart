import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiService {
  final String baseUrl;
  final http.Client _client;

  static const Duration _timeout = Duration(seconds: 60);

  ApiService({required this.baseUrl, http.Client? client})
    : _client = client ?? http.Client();

  Uri _buildUri(String path) {
    final normalizedBase = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';

    final normalizedPath = path.startsWith('/') ? path.substring(1) : path;

    return Uri.parse(normalizedBase).resolve(normalizedPath);
  }

  Map<String, String> _headers({String? token, bool hasBody = false}) {
    final headers = <String, String>{'Accept': 'application/json'};

    if (hasBody) {
      headers['Content-Type'] = 'application/json';
    }

    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    return headers;
  }

  Future<http.Response> get(String path, {String? token}) async {
    return _client
        .get(_buildUri(path), headers: _headers(token: token))
        .timeout(_timeout);
  }

  Future<http.Response> post(
    String path, {
    Map<String, dynamic>? body,
    String? token,
  }) async {
    return _client
        .post(
          _buildUri(path),
          headers: _headers(token: token, hasBody: true),
          body: jsonEncode(body ?? {}),
        )
        .timeout(_timeout);
  }

  void dispose() {
    _client.close();
  }
}
