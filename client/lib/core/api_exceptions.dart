/// Typed errors that repositories throw. ViewModels turn these into UI text;
/// raw `http`/`dart:io` exceptions never leave the data layer.
sealed class AppException implements Exception {
  const AppException(this.message);

  /// Human-readable, safe to show in the UI.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// The server could not be reached (offline, wrong host, server down).
class NetworkException extends AppException {
  const NetworkException([super.message = "Can't reach the server. Check your connection."]);
}

/// The server answered with an error status.
///
/// [fieldErrors] mirrors the backend's `{ "errors": { field: message } }` body.
class ApiException extends AppException {
  const ApiException(
    super.message, {
    required this.statusCode,
    this.fieldErrors = const {},
  });

  final int statusCode;
  final Map<String, String> fieldErrors;
}

/// Login rejected, or a stored session is no longer valid.
class AuthException extends ApiException {
  const AuthException(super.message, {super.statusCode = 401, super.fieldErrors});
}
