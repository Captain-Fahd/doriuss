import '../core/api_client.dart';
import '../core/api_exceptions.dart';
import '../core/token_storage.dart';
import 'auth_models.dart';

/// Owns the auth endpoints and the stored token. Widgets never call this
/// directly; AuthViewModel does.
class AuthRepository {
  AuthRepository({required ApiClient apiClient, required TokenStorage tokenStorage})
      : _api = apiClient,
        _tokens = tokenStorage;

  final ApiClient _api;
  final TokenStorage _tokens;

  /// Logs in and stores the token.
  ///
  /// Throws [AuthException] for bad credentials, [ApiException] for validation
  /// errors, [NetworkException] if the server is unreachable.
  Future<AuthResponse> login(String email, String password) async {
    final json = await _api.post(
      '/api/v1/auth/login',
      LoginRequest(email: email.trim(), password: password).toJson(),
    );
    final response = AuthResponse.fromJson(json);
    await _tokens.write(response.token);
    return response;
  }

  /// Creates an account. Does not log in; call [login] afterwards.
  ///
  /// Throws [ApiException] with statusCode 409 (taken) or 400 (invalid), each
  /// carrying per-field messages from the server.
  Future<User> register({
    required String username,
    required String email,
    required String password,
    String? displayName,
  }) async {
    final json = await _api.post(
      '/api/v1/auth/register',
      RegisterRequest(
        username: username.trim(),
        email: email.trim(),
        password: password,
        displayName: displayName?.trim(),
      ).toJson(),
    );
    return User.fromJson(json);
  }

  /// Validates the stored token by fetching the profile. Throws [AuthException]
  /// (and the token is cleared by ApiClient) if the server rejects it.
  Future<User> currentUser() async => User.fromJson(await _api.get('/api/v1/users/me'));

  Future<String?> getStoredToken() => _tokens.read();

  Future<void> logout() => _tokens.delete();
}
