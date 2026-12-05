import 'package:client/auth/auth_repository.dart';
import 'package:client/auth/auth_view_model.dart';
import 'package:client/core/api_client.dart';
import 'package:client/core/token_storage.dart';
import 'package:client/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';

void main() {
  late FakeBackend backend;
  late InMemoryTokenStorage storage;

  Future<void> pumpApp(WidgetTester tester) async {
    final api = ApiClient(tokenStorage: storage, httpClient: backend.client, baseUrl: 'http://test');
    final vm = AuthViewModel(AuthRepository(apiClient: api, tokenStorage: storage),
        unauthorized: api.unauthorized);
    await tester.pumpWidget(DoriussApp(apiClient: api, authViewModel: vm));
    await vm.checkStoredAuth();
    await tester.pumpAndSettle();
  }

  setUp(() {
    backend = FakeBackend()..addUser('john', 'john@example.com', 'Password123');
    storage = InMemoryTokenStorage();
  });

  testWidgets('signed out -> login -> home -> logout', (tester) async {
    await pumpApp(tester);
    expect(find.text('Welcome back'), findsOneWidget);

    // Empty submit shows client-side validation, no request sent.
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Email is required'), findsOneWidget);
    expect(backend.requests, isEmpty);

    await tester.enterText(find.byKey(const Key('login-email')), 'john@example.com');
    await tester.enterText(find.byKey(const Key('login-password')), 'Password123');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    expect(find.text('Hello, john'), findsOneWidget);
    expect(find.textContaining('pong'), findsOneWidget);

    await tester.tap(find.byTooltip('Log out'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
    expect(await storage.read(), isNull);
  });

  testWidgets('wrong password shows the error inline', (tester) async {
    await pumpApp(tester);

    await tester.enterText(find.byKey(const Key('login-email')), 'john@example.com');
    await tester.enterText(find.byKey(const Key('login-password')), 'nope');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();

    expect(find.text('Invalid email or password.'), findsOneWidget);
  });

  testWidgets('stored token skips the login screen', (tester) async {
    backend.tokens['saved'] = 'john@example.com';
    await storage.write('saved');

    await pumpApp(tester);

    expect(find.text('Welcome back'), findsNothing);
    expect(find.text('Hello, john'), findsOneWidget);
  });

  testWidgets('register: mismatch, then taken email, then success', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text("Don't have an account? Register"));
    await tester.pumpAndSettle();
    expect(find.text('Create an account'), findsOneWidget);

    Future<void> fill(String email, String confirm) async {
      await tester.enterText(find.byKey(const Key('register-username')), 'jane_doe');
      await tester.enterText(find.byKey(const Key('register-email')), email);
      await tester.enterText(find.byKey(const Key('register-password')), 'Password123');
      await tester.enterText(find.byKey(const Key('register-confirm')), confirm);
      await tester.ensureVisible(find.text('Register'));
      await tester.tap(find.text('Register'));
      await tester.pumpAndSettle();
    }

    await fill('jane@example.com', 'different');
    expect(find.text('Passwords do not match'), findsOneWidget);

    await fill('john@example.com', 'Password123');
    expect(find.text('Email is already registered.'), findsOneWidget);

    await fill('jane@example.com', 'Password123');
    expect(find.text('Hello, jane_doe'), findsOneWidget);
  });
}
