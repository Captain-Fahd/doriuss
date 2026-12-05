import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api_exceptions.dart';
import 'auth_models.dart';
import 'auth_repository.dart';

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

class AuthViewModel extends ChangeNotifier {
  AuthViewModel(this._repository, {Stream<void>? unauthorized}) {
    // ApiClient signals when the server rejects our token mid-session.
    _unauthorizedSub = unauthorized?.listen((_) {
      if (_state is Authenticated) _setState(const Unauthenticated());
    });
  }

  final AuthRepository _repository;
  StreamSubscription<void>? _unauthorizedSub;

  AuthState _state = const AuthLoading();
  AuthState get state => _state;

  bool get isLoading => _state is AuthLoading;
  User? get user => switch (_state) { Authenticated(:final user) => user, _ => null };

  /// Call once at startup. A stored token is checked against the server, so an
  /// expired token sends the user to login instead of a broken home screen.
  Future<void> checkStoredAuth() async {
    _setState(const AuthLoading());
    final token = await _repository.getStoredToken();
    if (token == null) {
      _setState(const Unauthenticated());
      return;
    }
    try {
      _setState(Authenticated(await _repository.currentUser()));
    } on AuthException {
      await _repository.logout();
      _setState(const Unauthenticated());
    } on AppException catch (e) {
      // Offline etc.: keep the token so a retry can still succeed.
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
      _setState(_errorFrom(e));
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

  Future<void> logout() async {
    await _repository.logout();
    _setState(const Unauthenticated());
  }

  /// Drop a stale error, e.g. when switching between login and register.
  void clearError() {
    if (_state is AuthError) _setState(const Unauthenticated());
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

  void _setState(AuthState next) {
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _unauthorizedSub?.cancel();
    super.dispose();
  }
}
