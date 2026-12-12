import 'package:client/auth/auth_notifier.dart';
import 'package:client/core/api_client.dart';
import 'package:client/core/providers.dart';
import 'package:client/core/token_storage.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';
import 'test_app.dart';

/// Storage whose reads fail, like a Linux session with no keyring.
class _BrokenStorage extends InMemoryTokenStorage {
  @override
  Future<AuthTokens?> read() async => throw Exception('no secret service');
}

void main() {
  late FakeBackend backend;
  late InMemoryTokenStorage storage;
  late ProviderContainer container;
  late ApiClient api;
  late AuthNotifier vm;

  AuthState state() => container.read(authProvider);

  setUp(() {
    backend = FakeBackend()..addUser('john', 'john@example.com', 'Password123');
    storage = InMemoryTokenStorage();
    container = testContainer(backend, storage);
    api = container.read(apiClientProvider);
    vm = container.read(authProvider.notifier);
  });

  test('starts loading, then unauthenticated with no stored token', () async {
    expect(state(), isA<AuthLoading>());
    await vm.checkStoredAuth();
    expect(state(), isA<Unauthenticated>());
  });

  test('unreadable token storage ends signed out instead of loading forever', () async {
    final broken = testContainer(backend, _BrokenStorage());

    await broken.read(authProvider.notifier).checkStoredAuth();

    expect(broken.read(authProvider), isA<Unauthenticated>());
  });

  test('valid stored token restores the session', () async {
    await storage.write(backend.sessionFor('john@example.com'));

    await vm.checkStoredAuth();

    expect(container.read(currentUserProvider)?.username, 'john');
  });

  test('a session that ended elsewhere is cleared at startup', () async {
    await storage.write(const AuthTokens('expired', 'revoked'));

    await vm.checkStoredAuth();

    expect(state(), isA<Unauthenticated>());
    expect(await storage.read(), isNull);
  });

  test('offline at startup keeps the token and reports an error', () async {
    final saved = backend.sessionFor('john@example.com');
    await storage.write(saved);
    backend.offline = true;

    await vm.checkStoredAuth();

    expect(state(), isA<AuthError>());
    expect(await storage.read(), saved);
  });

  test('login success stores the token and authenticates', () async {
    await vm.checkStoredAuth(); // start signed out, as the login screen does
    final states = <Type>[];
    container.listen(authProvider, (_, next) => states.add(next.runtimeType));

    await vm.login('JOHN@example.com', 'Password123');

    expect(states, [AuthLoading, Authenticated]);
    expect(container.read(currentUserProvider)?.email, 'john@example.com');
    expect(await storage.read(), isNotNull);
  });

  test('wrong password gives a readable error', () async {
    await vm.login('john@example.com', 'wrong');

    final error = state() as AuthError;
    expect(error.message, 'Invalid email or password.');
  });

  test('register logs straight in', () async {
    await vm.register(username: 'Jane', email: 'jane@example.com', password: 'Password123');

    expect(container.read(currentUserProvider)?.username, 'jane');
    expect(container.read(currentUserProvider)?.displayName, 'Jane');
  });

  test('register with a taken email maps the 409 to a field message', () async {
    await vm.register(username: 'other', email: 'john@example.com', password: 'Password123');

    final error = state() as AuthError;
    expect(error.message, 'Email is already registered.');
    expect(error.fieldErrors, {'email': 'is already registered'});
  });

  test('login names this device', () async {
    await vm.login('john@example.com', 'Password123');

    expect(backend.sessions.values.single.device, isNotEmpty);
    expect(backend.sessions.values.single.device, isNot('Unknown device'));
  });

  test('an access token that expired mid-session is renewed silently', () async {
    await vm.login('john@example.com', 'Password123');
    backend.tokens.clear(); // the server no longer accepts the access token

    await api.get('/api/v1/ping');

    expect(state(), isA<Authenticated>());
  });

  test('a session revoked elsewhere signs the user out and says so', () async {
    await vm.login('john@example.com', 'Password123');
    backend.tokens.clear();
    backend.sessions.clear(); // signed out from another device

    await expectLater(api.get('/api/v1/ping'), throwsA(anything));
    await Future<void>.delayed(Duration.zero);

    expect((state() as AuthError).message, 'You were signed out. Please log in again.');
  });

  test('logout ends the session on the server too', () async {
    await vm.login('john@example.com', 'Password123');
    await vm.logout();

    expect(state(), isA<Unauthenticated>());
    expect(await storage.read(), isNull);
    expect(backend.sessions, isEmpty);
  });
}
