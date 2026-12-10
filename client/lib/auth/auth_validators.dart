// Client-side checks that mirror the backend's RegisterRequest/LoginRequest
// constraints. Keep these in sync with
// backend/.../auth/dto/RegisterRequest.java. The server stays the source of truth.

final _usernamePattern = RegExp(r'^[A-Za-z0-9_.]+$');

String? validateUsername(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Username is required';
  if (v.length < 3 || v.length > 32) return 'Username must be 3–32 characters';
  if (!_usernamePattern.hasMatch(v)) {
    return "Only letters, digits, '_' and '.' are allowed";
  }
  return null;
}

String? validateEmail(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Email is required';
  // Deliberately loose: the server does the real check.
  if (!v.contains('@') || v.startsWith('@') || v.endsWith('@')) return 'Enter a valid email';
  return null;
}

/// For registration: same length rules as the server (BCrypt caps at 72 bytes).
String? validateNewPassword(String? value) {
  final v = value ?? '';
  if (v.isEmpty) return 'Password is required';
  if (v.length < 8) return 'Password must be at least 8 characters';
  if (v.length > 72) return 'Password must be at most 72 characters';
  return null;
}

/// For login: only check it's present; any rule here would leak policy.
String? validateRequired(String? value, String label) {
  if ((value ?? '').isEmpty) return '$label is required';
  return null;
}
