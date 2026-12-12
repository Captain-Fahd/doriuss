import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The signed-in device's tokens: a short-lived [access] token for requests, and the
/// [refresh] token that swaps for the next pair (once each).
class AuthTokens {
  const AuthTokens(this.access, this.refresh);

  final String access;
  final String refresh;

  @override
  bool operator ==(Object other) => other is AuthTokens && other.access == access && other.refresh == refresh;

  @override
  int get hashCode => Object.hash(access, refresh);

  @override
  String toString() => 'AuthTokens(hidden)';
}

/// Persists the tokens. An interface so tests can use an in-memory fake.
abstract interface class TokenStorage {
  Future<AuthTokens?> read();
  Future<void> write(AuthTokens tokens);
  Future<void> delete();
}

/// Windows Credential Manager / Keychain / Android Keystore / libsecret.
/// Both tokens are stored together as one JSON value, so they can't get out of step.
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'auth_tokens';

  /// Before refresh tokens, a single 7-day token lived here; the server no longer accepts those.
  static const _legacyKey = 'auth_token';
  final FlutterSecureStorage _storage;

  @override
  Future<AuthTokens?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) {
      if (await _storage.containsKey(key: _legacyKey)) await _storage.delete(key: _legacyKey);
      return null;
    }
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return AuthTokens(json['access'] as String, json['refresh'] as String);
    } on Object {
      await delete();
      return null;
    }
  }

  @override
  Future<void> write(AuthTokens tokens) =>
      _storage.write(key: _key, value: jsonEncode({'access': tokens.access, 'refresh': tokens.refresh}));

  @override
  Future<void> delete() => _storage.delete(key: _key);
}

/// Non-persistent storage, for tests.
class InMemoryTokenStorage implements TokenStorage {
  InMemoryTokenStorage([this._tokens]);

  AuthTokens? _tokens;

  @override
  Future<AuthTokens?> read() async => _tokens;

  @override
  Future<void> write(AuthTokens tokens) async => _tokens = tokens;

  @override
  Future<void> delete() async => _tokens = null;
}
