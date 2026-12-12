import '../core/api_client.dart';
import '../core/api_exceptions.dart';
import '../core/device_name.dart';
import '../core/token_storage.dart';
import 'auth_models.dart';

/// Owns the auth and account endpoints and the stored tokens. Widgets never call this directly.
class AuthRepository {
  AuthRepository({required ApiClient apiClient, required TokenStorage tokenStorage, String Function()? device})
      : _api = apiClient,
        _tokens = tokenStorage,
        _device = device ?? deviceName;

  final ApiClient _api;
  final TokenStorage _tokens;
  final String Function() _device;

  /// Logs in, starting a session for this device, and stores its tokens.
  ///
  /// Throws [AuthException] for bad credentials, [ApiException] for validation
  /// errors (and 429 when rate limited), [NetworkException] if the server is unreachable.
  Future<AuthResponse> login(String email, String password) async {
    final json = await _api.post(
      '/api/v1/auth/login',
      LoginRequest(email: email.trim(), password: password, deviceName: _device()).toJson(),
      false,
    );
    final response = AuthResponse.fromJson(json);
    await _tokens.write(response.tokens);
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
      false,
    );
    return User.fromJson(json);
  }

  /// Validates the stored session by fetching the profile. Throws [AuthException]
  /// (and the tokens are cleared by ApiClient) if the server rejects it.
  Future<User> currentUser() async => User.fromJson(await _api.get('/api/v1/users/me'));

  Future<AuthTokens?> getStoredTokens() => _tokens.read();

  /// Ends this device's session on the server and forgets it here.
  Future<void> logout() => _api.endSession();

  /// Emails a reset code if the address has an account; the answer is the same either way.
  Future<void> requestPasswordReset(String email) =>
      _api.post('/api/v1/auth/password-reset', {'email': email.trim()}, false);

  /// Sets a new password with the emailed code. Every device is signed out.
  Future<void> resetPassword(String code, String newPassword) => _api.post(
        '/api/v1/auth/password-reset/confirm',
        {'code': code.trim(), 'newPassword': newPassword},
        false,
      );

  /// Needs the current password; signs out every other device.
  Future<void> changePassword(String current, String next) =>
      _api.put('/api/v1/users/me/password', {'currentPassword': current, 'newPassword': next});

  /// This account's signed-in devices, most recently used first.
  Future<List<DeviceSession>> sessions() async =>
      (await _api.getList('/api/v1/sessions')).map(DeviceSession.fromJson).toList();

  Future<void> signOutDevice(String sessionId) => _api.delete('/api/v1/sessions/$sessionId');

  Future<void> signOutOtherDevices() => _api.delete('/api/v1/sessions');
}
