import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';
import 'api_exceptions.dart';
import 'token_storage.dart';

/// The one place that talks HTTP to the backend.
///
/// - Adds `Authorization: Bearer <access token>` to every request when signed in.
/// - Keeps the access token fresh: one about to expire is swapped (with the refresh token) before
///   the request, and a request answered 401 is retried once after a refresh. Only one refresh
///   runs at a time, since each refresh token works once.
/// - Decodes JSON and maps failures to [AppException]s.
/// - When the session can't be renewed (signed out elsewhere, revoked, expired), clears the tokens
///   and emits on [unauthorized], so the app drops back to the login screen in one place.
///
/// It reads the tokens from [TokenStorage] rather than from AuthRepository so AuthRepository can
/// itself use ApiClient without a circular dependency.
class ApiClient {
  ApiClient({
    required TokenStorage tokenStorage,
    http.Client? httpClient,
    String baseUrl = apiBaseUrl,
    DateTime Function()? now,
  })  : _tokens = tokenStorage,
        _http = httpClient ?? http.Client(),
        _baseUri = Uri.parse(baseUrl),
        _now = now ?? DateTime.now;

  final TokenStorage _tokens;
  final http.Client _http;
  final Uri _baseUri;
  final DateTime Function() _now;
  final _unauthorized = StreamController<void>.broadcast();
  Future<AuthTokens?>? _refreshing;

  static const _timeout = Duration(seconds: 15);

  /// Refresh this long before the access token expires, so it doesn't lapse in flight.
  static const _refreshMargin = Duration(seconds: 60);

  /// Fires when the session ends without the user logging out here.
  Stream<void> get unauthorized => _unauthorized.stream;

  Future<Map<String, dynamic>> get(String path) async => _asMap(await _send('GET', path));

  /// For endpoints that return a JSON array, e.g. `GET /api/v1/servers`.
  Future<List<Map<String, dynamic>>> getList(String path) async {
    final json = await _send('GET', path);
    return json is List ? json.whereType<Map<String, dynamic>>().toList() : const [];
  }

  /// [auth] false for public endpoints (login, register, password reset): no token is sent or renewed.
  Future<Map<String, dynamic>> post(String path, [Object? body, bool auth = true]) async =>
      _asMap(await _send('POST', path, body: body, auth: auth));

  Future<Map<String, dynamic>> put(String path, Object? body) async => _asMap(await _send('PUT', path, body: body));

  Future<Map<String, dynamic>> patch(String path, Object? body) async =>
      _asMap(await _send('PATCH', path, body: body));

  /// Most deletes answer 204 with no body.
  Future<void> delete(String path) async => _send('DELETE', path);

  /// A usable access token, renewing it first if it is about to expire (or [force]). Null when signed
  /// out. The WebSocket uses this for each (re)connect.
  ///
  /// Throws [NetworkException] if a needed refresh can't reach the server.
  Future<String?> accessToken({bool force = false}) async {
    final tokens = await _tokens.read();
    if (tokens == null) return null;
    if (!force && !_expiresSoon(tokens.access)) return tokens.access;
    return (await _refresh(tokens))?.access;
  }

  /// Ends this device's session on the server (best effort), then forgets the tokens.
  Future<void> endSession() async {
    await _refreshing?.catchError((_) => null); // don't log out with a token that is being swapped
    final tokens = await _tokens.read();
    await _tokens.delete();
    if (tokens == null) return;
    try {
      await _send('POST', '/api/v1/auth/logout', body: {'refreshToken': tokens.refresh}, auth: false);
    } on AppException {
      // Offline or already ended: the tokens are gone from this device either way.
    }
  }

  /// Returns the decoded body: a Map, a List, or null when empty/not JSON.
  Future<Object?> _send(String method, String path, {Object? body, bool auth = true}) async {
    String? token;
    if (auth) token = await accessToken();
    var response = await _request(method, path, body, token);

    if (response.statusCode == 401 && token != null) {
      // The token was refused (revoked session, clock skew...): renew once and try again.
      final renewed = await _refreshFrom(token);
      if (renewed != null) {
        token = renewed.access;
        response = await _request(method, path, body, token);
      }
    }

    final json = _decode(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) return json;

    final fieldErrors = _fieldErrors(_asMap(json));
    if (response.statusCode == 401) {
      if (token != null) await _signedOut();
      throw AuthException(
        fieldErrors.values.firstOrNull ?? 'Your session has ended. Please log in again.',
        fieldErrors: fieldErrors,
      );
    }
    throw ApiException(
      fieldErrors.values.firstOrNull ?? 'Something went wrong (HTTP ${response.statusCode}).',
      statusCode: response.statusCode,
      fieldErrors: fieldErrors,
    );
  }

  Future<http.Response> _request(String method, String path, Object? body, String? token) async {
    final request = http.Request(method, _baseUri.resolve(path))..headers['Accept'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    try {
      return await http.Response.fromStream(await _http.send(request).timeout(_timeout));
    } on TimeoutException {
      throw const NetworkException('The server took too long to respond.');
    } on http.ClientException {
      throw const NetworkException();
    }
  }

  /// Renews after [rejected] was refused, unless another request already did.
  Future<AuthTokens?> _refreshFrom(String rejected) async {
    final tokens = await _tokens.read();
    if (tokens == null) return null;
    if (tokens.access != rejected) return tokens; // someone else refreshed meanwhile
    return _refresh(tokens);
  }

  /// Swaps the refresh token for a new pair. One at a time: later callers share the first's result.
  /// Null (and signed out) if the server refuses; [NetworkException] if it can't be reached.
  Future<AuthTokens?> _refresh(AuthTokens current) {
    return _refreshing ??= () async {
      try {
        final response = await _request('POST', '/api/v1/auth/refresh', {'refreshToken': current.refresh}, null);
        if (response.statusCode == 200) {
          final json = _asMap(_decode(response.body));
          final next = AuthTokens(json['accessToken'] as String, json['refreshToken'] as String);
          await _tokens.write(next);
          return next;
        }
        if (response.statusCode == 401 || response.statusCode == 400) {
          await _signedOut();
          return null;
        }
        throw ApiException('Something went wrong (HTTP ${response.statusCode}).', statusCode: response.statusCode);
      } finally {
        _refreshing = null;
      }
    }();
  }

  Future<void> _signedOut() async {
    if (await _tokens.read() == null) return;
    await _tokens.delete();
    if (!_unauthorized.isClosed) _unauthorized.add(null);
  }

  /// Reads the JWT's `exp` without checking it (the server does that). Unreadable: assume it's fine.
  bool _expiresSoon(String jwt) {
    try {
      final parts = jwt.split('.');
      if (parts.length != 3) return false;
      final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
      final exp = (payload as Map<String, dynamic>)['exp'];
      if (exp is! int) return false;
      final expiry = DateTime.fromMillisecondsSinceEpoch(exp * 1000, isUtc: true);
      return _now().toUtc().add(_refreshMargin).isAfter(expiry);
    } on Object {
      return false;
    }
  }

  static Object? _decode(String body) {
    if (body.isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  static Map<String, dynamic> _asMap(Object? json) => json is Map<String, dynamic> ? json : const {};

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
