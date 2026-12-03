import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Thin transport layer. Tokens are supplied per request and never persisted.
class ApiClient {
  ApiClient({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? const String.fromEnvironment('API_BASE_URL');

  final http.Client _client;
  final String _baseUrl;

  Future<dynamic> get(String path, {String? token}) async =>
      _decode(await _request('GET', path, token: token));

  Future<dynamic> post(
    String path, {
    Object? body,
    String? token,
    String? idempotencyKey,
  }) async => _decode(
    await _request(
      'POST',
      path,
      body: body,
      token: token,
      idempotencyKey: idempotencyKey,
    ),
  );

  Future<dynamic> put(String path, {Object? body, String? token}) async =>
      _decode(await _request('PUT', path, body: body, token: token));

  Future<dynamic> patch(String path, {Object? body, String? token}) async =>
      _decode(await _request('PATCH', path, body: body, token: token));

  Future<void> delete(String path, {required String token}) async {
    await _request('DELETE', path, token: token);
  }

  Future<Uint8List> getImage(String path, {required String token}) async {
    final response = await _request(
      'GET',
      path,
      token: token,
      accept: 'image/jpeg, image/png',
    );
    final contentType = response.headers['content-type']?.split(';').first;
    if (contentType != 'image/jpeg' && contentType != 'image/png') {
      throw const ApiException('La API devolvió una imagen inválida.');
    }
    return response.bodyBytes;
  }

  Object? _decode(http.Response response) {
    try {
      return response.bodyBytes.isEmpty
          ? null
          : jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const ApiException('La API devolvió una respuesta inválida.');
    }
  }

  Future<http.Response> _request(
    String method,
    String path, {
    Object? body,
    String? token,
    String? idempotencyKey,
    String accept = 'application/json',
  }) async {
    final base = Uri.tryParse(_baseUrl);
    if (base == null ||
        !base.hasAuthority ||
        !['http', 'https'].contains(base.scheme)) {
      throw const ApiException('Configura una URL válida con API_BASE_URL.');
    }
    if (!path.startsWith('/') || path.startsWith('//')) {
      throw const ApiException('La ruta de la API debe comenzar con /.');
    }
    final request = http.Request(method, base.resolve(path));
    request.headers['Accept'] = accept;
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (idempotencyKey != null) {
      request.headers['Idempotency-Key'] = idempotencyKey;
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      final streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 15));
      final response = await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        String? code;
        try {
          if (_decode(response) case {'code': final String value}) code = value;
        } on ApiException {
          // HTML and other upstream error responses do not have an API code.
        }
        throw ApiException(
          'La API respondió con el código ${response.statusCode}.',
          statusCode: response.statusCode,
          code: code,
        );
      }
      return response;
    } on TimeoutException {
      throw const ApiException(
        'La conexión con la API agotó el tiempo de espera.',
      );
    } on http.ClientException {
      throw const ApiException('No se pudo conectar con la API.');
    }
  }

  void close() => _client.close();
}

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.code});
  final String message;
  final int? statusCode;
  final String? code;
  @override
  String toString() => message;
}
