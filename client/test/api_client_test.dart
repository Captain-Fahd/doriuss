import 'dart:convert';

import 'package:client/core/api_client.dart';
import 'package:client/core/api_exceptions.dart';
import 'package:client/core/token_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';

/// A JWT-shaped token whose payload says it expires at [exp]; only the client reads it.
String jwtExpiring(DateTime exp) {
  String part(Map<String, Object> json) => base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'exp': exp.millisecondsSinceEpoch ~/ 1000})}.sig';
}

void main() {
  late FakeBackend backend;
  late InMemoryTokenStorage storage;
  late ApiClient api;

  setUp(() {
    backend = FakeBackend()..addUser('john', 'john@example.com', 'Password123');
    storage = InMemoryTokenStorage();
    api = ApiClient(tokenStorage: storage, httpClient: backend.client, baseUrl: 'http://test');
  });

  test('adds bearer header when signed in', () async {
    final tokens = backend.sessionFor('john@example.com');
    await storage.write(tokens);
    final json = await api.get('/api/v1/ping');

    expect(json['message'], 'pong');
    expect(backend.requests.single.headers['Authorization'], 'Bearer ${tokens.access}');
  });

  test('sends no auth header without a token', () async {
    await expectLater(api.get('/api/v1/ping'), throwsA(isA<AuthException>()));
    expect(backend.requests.single.headers.containsKey('Authorization'), isFalse);
  });

  test('a refused access token is renewed once and the request retried', () async {
    final tokens = backend.sessionFor('john@example.com');
    backend.tokens.remove(tokens.access); // e.g. it expired on the server's clock
    await storage.write(tokens);

    final json = await api.get('/api/v1/ping');

    expect(json['message'], 'pong');
    expect(backend.refreshCount, 1);
    final stored = await storage.read();
    expect(stored, isNot(tokens));
    expect(backend.tokens[stored!.access], 'john@example.com');
  });

  test('a token about to expire is renewed before the request', () async {
    final tokens = backend.sessionFor('john@example.com');
    final soon = jwtExpiring(DateTime.now().add(const Duration(seconds: 30)));
    backend.tokens[soon] = 'john@example.com';
    await storage.write(AuthTokens(soon, tokens.refresh));

    await api.get('/api/v1/ping');

    expect(backend.refreshCount, 1);
    expect(backend.requests.first.url.path, '/api/v1/auth/refresh');
  });

  test('concurrent requests share one refresh', () async {
    final tokens = backend.sessionFor('john@example.com');
    backend.tokens.remove(tokens.access);
    await storage.write(tokens);

    await Future.wait([api.get('/api/v1/ping'), api.get('/api/v1/ping'), api.get('/api/v1/users/me')]);

    expect(backend.refreshCount, 1);
  });

  test('a session that cannot be renewed clears the tokens and signals unauthorized', () async {
    await storage.write(const AuthTokens('revoked', 'revoked-refresh'));
    final signalled = expectLater(api.unauthorized, emits(null));

    await expectLater(api.get('/api/v1/ping'), throwsA(isA<AuthException>()));
    await signalled;
    expect(await storage.read(), isNull);
  });

  test('accessToken(force) renews for the WebSocket', () async {
    final tokens = backend.sessionFor('john@example.com');
    await storage.write(tokens);

    expect(await api.accessToken(), tokens.access);
    final renewed = await api.accessToken(force: true);
    expect(renewed, isNot(tokens.access));
    expect(backend.tokens[renewed], 'john@example.com');
  });

  test('endSession logs out on the server and forgets the tokens', () async {
    final tokens = backend.sessionFor('john@example.com');
    await storage.write(tokens);

    await api.endSession();

    expect(await storage.read(), isNull);
    expect(backend.sessions, isEmpty);
    expect(backend.tokens.containsKey(tokens.access), isFalse);
  });

  test('endSession offline still forgets the tokens', () async {
    await storage.write(backend.sessionFor('john@example.com'));
    backend.offline = true;

    await api.endSession();

    expect(await storage.read(), isNull);
  });

  test('server field errors are exposed on ApiException', () async {
    backend.addUser('jane', 'jane@example.com', 'Password123');
    final call = api.post('/api/v1/auth/register',
        {'username': 'other', 'email': 'jane@example.com', 'password': 'Password123'}, false);

    await expectLater(
      call,
      throwsA(isA<ApiException>()
          .having((e) => e.statusCode, 'statusCode', 409)
          .having((e) => e.fieldErrors, 'fieldErrors', {'email': 'is already registered'})),
    );
  });

  test('connection failure becomes NetworkException, and keeps the tokens', () async {
    final tokens = backend.sessionFor('john@example.com');
    backend.tokens.remove(tokens.access);
    await storage.write(tokens);
    backend.offline = true;

    await expectLater(api.get('/api/v1/ping'), throwsA(isA<NetworkException>()));
    expect(await storage.read(), tokens);
  });
}
