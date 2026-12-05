import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A tiny in-memory imitation of the Phase 1 backend, for client tests.
class FakeBackend {
  final users = <String, Map<String, String>>{}; // email -> user
  final tokens = <String, String>{}; // token -> email
  final requests = <http.Request>[];
  bool offline = false;

  late final client = MockClient((request) async {
    requests.add(request);
    if (offline) throw http.ClientException('Connection refused');

    final body = request.body.isEmpty ? <String, dynamic>{} : jsonDecode(request.body) as Map<String, dynamic>;
    final auth = request.headers['Authorization'];
    final email = auth != null && auth.startsWith('Bearer ') ? tokens[auth.substring(7)] : null;

    switch ((request.method, request.url.path)) {
      case ('POST', '/api/v1/auth/register'):
        final username = (body['username'] as String).toLowerCase();
        final mail = (body['email'] as String).toLowerCase();
        if (users.values.any((u) => u['username'] == username)) {
          return _json(409, {'errors': {'username': 'is already taken'}});
        }
        if (users.containsKey(mail)) {
          return _json(409, {'errors': {'email': 'is already registered'}});
        }
        users[mail] = {
          'id': 'id-$username',
          'username': username,
          'displayName': (body['displayName'] as String?) ?? body['username'] as String,
          'email': mail,
          'password': body['password'] as String,
        };
        return _json(201, _public(users[mail]!));
      case ('POST', '/api/v1/auth/login'):
        final user = users[(body['email'] as String).toLowerCase()];
        if (user == null || user['password'] != body['password']) {
          return _json(401, {'errors': {'credentials': 'invalid email or password'}});
        }
        final token = 'token-${tokens.length + 1}';
        tokens[token] = user['email']!;
        return _json(200, {'token': token, ..._public(user)});
      case ('GET', '/api/v1/users/me'):
        if (email == null) return http.Response('', 401);
        return _json(200, _public(users[email]!));
      case ('GET', '/api/v1/ping'):
        if (email == null) return http.Response('', 401);
        return _json(200, {'status': 'ok', 'message': 'pong', 'serverTime': '2026-12-05T00:00:00Z'});
    }
    return http.Response('', 404);
  });

  void addUser(String username, String email, String password) {
    users[email] = {
      'id': 'id-$username',
      'username': username,
      'displayName': username,
      'email': email,
      'password': password,
    };
  }

  static Map<String, String> _public(Map<String, String> u) =>
      {for (final k in ['id', 'username', 'displayName', 'email']) k: u[k]!};

  static http.Response _json(int status, Object body) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});
}
