import 'package:client/core/api_client.dart';
import 'package:client/core/api_exceptions.dart';
import 'package:client/core/token_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';

void main() {
  late FakeBackend backend;
  late InMemoryTokenStorage storage;
  late ApiClient api;

  setUp(() {
    backend = FakeBackend()..addUser('john', 'john@example.com', 'Password123');
    backend.tokens['good'] = 'john@example.com';
    storage = InMemoryTokenStorage();
    api = ApiClient(tokenStorage: storage, httpClient: backend.client, baseUrl: 'http://test');
  });

  test('adds bearer header when a token is stored', () async {
    await storage.write('good');
    final json = await api.get('/api/v1/ping');

    expect(json['message'], 'pong');
    expect(backend.requests.single.headers['Authorization'], 'Bearer good');
  });

  test('sends no auth header without a token', () async {
    await expectLater(api.get('/api/v1/ping'), throwsA(isA<AuthException>()));
    expect(backend.requests.single.headers.containsKey('Authorization'), isFalse);
  });

  test('401 with a stored token clears it and signals unauthorized', () async {
    await storage.write('expired');
    final signalled = expectLater(api.unauthorized, emits(null));

    await expectLater(api.get('/api/v1/ping'), throwsA(isA<AuthException>()));
    await signalled;
    expect(await storage.read(), isNull);
  });

  test('server field errors are exposed on ApiException', () async {
    backend.addUser('jane', 'jane@example.com', 'Password123');
    final call = api.post('/api/v1/auth/register',
        {'username': 'other', 'email': 'jane@example.com', 'password': 'Password123'});

    await expectLater(
      call,
      throwsA(isA<ApiException>()
          .having((e) => e.statusCode, 'statusCode', 409)
          .having((e) => e.fieldErrors, 'fieldErrors', {'email': 'is already registered'})),
    );
  });

  test('connection failure becomes NetworkException', () async {
    backend.offline = true;
    await expectLater(api.get('/api/v1/ping'), throwsA(isA<NetworkException>()));
  });
}
