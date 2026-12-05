import 'package:client/auth/auth_repository.dart';
import 'package:client/auth/auth_view_model.dart';
import 'package:client/core/api_client.dart';
import 'package:client/core/token_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';

void main() {
  late FakeBackend backend;
  late InMemoryTokenStorage storage;
  late ApiClient api;
  late AuthViewModel vm;

  setUp(() {
    backend = FakeBackend()..addUser('john', 'john@example.com', 'Password123');
    storage = InMemoryTokenStorage();
    api = ApiClient(tokenStorage: storage, httpClient: backend.client, baseUrl: 'http://test');
    vm = AuthViewModel(AuthRepository(apiClient: api, tokenStorage: storage), unauthorized: api.unauthorized);
  });

  test('starts loading, then unauthenticated with no stored token', () async {
    expect(vm.state, isA<AuthLoading>());
    await vm.checkStoredAuth();
    expect(vm.state, isA<Unauthenticated>());
  });

  test('valid stored token restores the session', () async {
    backend.tokens['saved'] = 'john@example.com';
    await storage.write('saved');

    await vm.checkStoredAuth();

    expect(vm.user?.username, 'john');
  });

  test('rejected stored token is cleared', () async {
    await storage.write('expired');

    await vm.checkStoredAuth();

    expect(vm.state, isA<Unauthenticated>());
    expect(await storage.read(), isNull);
  });

  test('offline at startup keeps the token and reports an error', () async {
    await storage.write('saved');
    backend.offline = true;

    await vm.checkStoredAuth();

    expect(vm.state, isA<AuthError>());
    expect(await storage.read(), 'saved');
  });

  test('login success stores the token and authenticates', () async {
    final states = <Type>[];
    vm.addListener(() => states.add(vm.state.runtimeType));

    await vm.login('JOHN@example.com', 'Password123');

    expect(states, [AuthLoading, Authenticated]);
    expect(vm.user?.email, 'john@example.com');
    expect(await storage.read(), isNotNull);
  });

  test('wrong password gives a readable error', () async {
    await vm.login('john@example.com', 'wrong');

    final state = vm.state as AuthError;
    expect(state.message, 'Invalid email or password.');
  });

  test('register logs straight in', () async {
    await vm.register(username: 'Jane', email: 'jane@example.com', password: 'Password123');

    expect(vm.user?.username, 'jane');
    expect(vm.user?.displayName, 'Jane');
  });

  test('register with a taken email maps the 409 to a field message', () async {
    await vm.register(username: 'other', email: 'john@example.com', password: 'Password123');

    final state = vm.state as AuthError;
    expect(state.message, 'Email is already registered.');
    expect(state.fieldErrors, {'email': 'is already registered'});
  });

  test('a 401 mid-session signs the user out', () async {
    await vm.login('john@example.com', 'Password123');
    backend.tokens.clear(); // server forgets the token (expired)

    await expectLater(api.get('/api/v1/ping'), throwsA(anything));
    await Future<void>.delayed(Duration.zero);

    expect(vm.state, isA<Unauthenticated>());
  });

  test('logout clears the token', () async {
    await vm.login('john@example.com', 'Password123');
    await vm.logout();

    expect(vm.state, isA<Unauthenticated>());
    expect(await storage.read(), isNull);
  });
}
