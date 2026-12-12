import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api_exceptions.dart';
import '../core/providers.dart';
import 'auth_models.dart';
import 'auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository(
      apiClient: ref.watch(apiClientProvider),
      tokenStorage: ref.watch(tokenStorageProvider),
    ));

/// The signed-in state of the app. main() calls [AuthNotifier.checkStoredAuth] once at startup.
final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

/// The signed-in user, or null. Watch this rather than [authProvider] when only
/// the user matters, so widgets don't rebuild on loading/error transitions.
final currentUserProvider = Provider<User?>((ref) {
  return switch (ref.watch(authProvider)) { Authenticated(:final user) => user, _ => null };
});

/// The four auth states from PHASE_1_TASKS F4.
sealed class AuthState {
  const AuthState();
}

/// Startup check or a login/register request in flight. The router does not
/// redirect while in this state, which avoids the login-screen flash at startup.
class AuthLoading extends AuthState {
  const AuthLoading();
}

class Unauthenticated extends AuthState {
  const Unauthenticated();
}

class Authenticated extends AuthState {
  const Authenticated(this.user);
  final User user;
}

class AuthError extends AuthState {
  const AuthError(this.message, {this.fieldErrors = const {}});

  /// Ready to show in the UI.
  final String message;

  /// Per-field server messages (e.g. `{'email': 'is already registered'}`).
  final Map<String, String> fieldErrors;
}

class AuthNotifier extends Notifier<AuthState> {
  late AuthRepository _repository;

  @override
  AuthState build() {
    _repository = ref.watch(authRepositoryProvider);
    // ApiClient signals when the session ends without us: revoked from another device, a password
    // reset, or simply expired. Say so on the login screen rather than just dropping back to it.
    final sub = ref.watch(apiClientProvider).unauthorized.listen((_) {
      if (state is Authenticated) state = const AuthError('You were signed out. Please log in again.');
    });
    ref.onDispose(sub.cancel);
    return const AuthLoading();
  }

  bool get isLoading => state is AuthLoading;
  User? get user => switch (state) { Authenticated(:final user) => user, _ => null };

  /// Call once at startup. A stored session is checked against the server, so an
  /// ended one sends the user to login instead of a broken home screen.
  Future<void> checkStoredAuth() async {
    _setState(const AuthLoading());
    Object? token;
    try {
      token = await _repository.getStoredTokens();
    } on Exception {
      // e.g. no keyring available on Linux. Signing in again beats an endless spinner.
      _setState(const Unauthenticated());
      return;
    }
    if (token == null) {
      _setState(const Unauthenticated());
      return;
    }
    try {
      _setState(Authenticated(await _repository.currentUser()));
    } on AuthException {
      _setState(const Unauthenticated()); // ApiClient has already cleared the tokens
    } on AppException catch (e) {
      // Offline etc.: keep the tokens so a retry can still succeed.
      _setState(AuthError(e.message));
    }
  }

  Future<void> login(String email, String password) async {
    _setState(const AuthLoading());
    try {
      final response = await _repository.login(email, password);
      _setState(Authenticated(response.user));
    } on AuthException {
      _setState(const AuthError('Invalid email or password.'));
    } on AppException catch (e) {
      _setState(e is ApiException && e.statusCode == 429
          ? const AuthError('Too many attempts. Wait a minute and try again.')
          : _errorFrom(e));
    }
  }

  /// Registers, then logs straight in so the user lands on the home screen.
  Future<void> register({
    required String username,
    required String email,
    required String password,
    String? displayName,
  }) async {
    _setState(const AuthLoading());
    try {
      await _repository.register(
        username: username,
        email: email,
        password: password,
        displayName: displayName,
      );
      final response = await _repository.login(email, password);
      _setState(Authenticated(response.user));
    } on AppException catch (e) {
      _setState(_errorFrom(e));
    }
  }

  /// Signs this device out: here at once, and on the server as soon as it's reachable.
  Future<void> logout() async {
    final ending = _repository.logout();
    _setState(const Unauthenticated());
    await ending;
  }

  /// Drop a stale error, e.g. when switching between login and register.
  void clearError() {
    if (state is AuthError) _setState(const Unauthenticated());
  }

  static AuthError _errorFrom(AppException e) {
    if (e is ApiException && e.fieldErrors.isNotEmpty) {
      final lines = e.fieldErrors.entries.map((f) => '${_label(f.key)} ${f.value}.');
      return AuthError(lines.join('\n'), fieldErrors: e.fieldErrors);
    }
    return AuthError(e.message);
  }

  static String _label(String field) => switch (field) {
        'displayName' => 'Display name',
        'body' || 'request' => 'Request',
        _ => field[0].toUpperCase() + field.substring(1),
      };

  void _setState(AuthState next) => state = next;
}
