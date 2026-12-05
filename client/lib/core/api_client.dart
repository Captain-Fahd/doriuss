import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'api_exceptions.dart';
import 'token_storage.dart';

/// The one place that talks HTTP to the backend.
///
/// - Adds `Authorization: Bearer <token>` to every request when a token is stored.
/// - Decodes JSON and maps failures to [AppException]s.
/// - On a 401 for a request that carried a token, clears the token and emits on
///   [unauthorized], so the app can drop back to the login screen in one place.
///
/// It reads the token from [TokenStorage] rather than from AuthRepository so
/// AuthRepository can itself use ApiClient without a circular dependency.
class ApiClient {
  ApiClient({
    required TokenStorage tokenStorage,
    http.Client? httpClient,
    String baseUrl = apiBaseUrl,
  })  : _tokens = tokenStorage,
        _http = httpClient ?? http.Client(),
        _baseUri = Uri.parse(baseUrl);

  final TokenStorage _tokens;
  final http.Client _http;
  final Uri _baseUri;
  final _unauthorized = StreamController<void>.broadcast();

  static const _timeout = Duration(seconds: 15);

  /// Fires when the server rejects our stored token (expired, user deleted...).
  Stream<void> get unauthorized => _unauthorized.stream;

  Future<Map<String, dynamic>> get(String path) => _send('GET', path);

  Future<Map<String, dynamic>> post(String path, Object? body) => _send('POST', path, body: body);

  Future<Map<String, dynamic>> _send(String method, String path, {Object? body}) async {
    final token = await _tokens.read();
    final request = http.Request(method, _baseUri.resolve(path))
      ..headers['Accept'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request).timeout(_timeout));
    } on TimeoutException {
      throw const NetworkException('The server took too long to respond.');
    } on http.ClientException {
      throw const NetworkException();
    }

    final json = _decode(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) return json;

    final fieldErrors = _fieldErrors(json);
    if (response.statusCode == 401) {
      if (token != null) {
        await _tokens.delete();
        _unauthorized.add(null);
      }
      throw AuthException(
        fieldErrors.values.firstOrNull ?? 'Your session has expired. Please log in again.',
        fieldErrors: fieldErrors,
      );
    }
    throw ApiException(
      fieldErrors.values.firstOrNull ?? 'Something went wrong (HTTP ${response.statusCode}).',
      statusCode: response.statusCode,
      fieldErrors: fieldErrors,
    );
  }

  static Map<String, dynamic> _decode(String body) {
    if (body.isEmpty) return const {};
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } on FormatException {
      return const {};
    }
  }

  static Map<String, String> _fieldErrors(Map<String, dynamic> json) {
    final errors = json['errors'];
    if (errors is! Map) return const {};
    return {for (final e in errors.entries) '${e.key}': '${e.value}'};
  }

  void dispose() {
    _unauthorized.close();
    _http.close();
  }
}
