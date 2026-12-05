import 'package:client/auth/auth_models.dart';
import 'package:client/auth/auth_view_model.dart';
import 'package:client/router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const user = User(id: '1', username: 'john', displayName: 'John', email: 'j@example.com');

  test('loading never redirects (no login flash at startup)', () {
    for (final loc in ['/', '/login', '/register', '/home']) {
      expect(authRedirect(const AuthLoading(), loc), isNull, reason: loc);
    }
  });

  test('signed out: protected routes go to /login, public ones stay', () {
    for (final state in [const Unauthenticated(), const AuthError('x')]) {
      expect(authRedirect(state, '/'), '/login');
      expect(authRedirect(state, '/home'), '/login');
      expect(authRedirect(state, '/login'), isNull);
      expect(authRedirect(state, '/register'), isNull);
    }
  });

  test('signed in: auth screens and splash go to /home', () {
    const state = Authenticated(user);
    expect(authRedirect(state, '/'), '/home');
    expect(authRedirect(state, '/login'), '/home');
    expect(authRedirect(state, '/register'), '/home');
    expect(authRedirect(state, '/home'), isNull);
  });
}
