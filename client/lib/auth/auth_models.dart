import '../core/token_storage.dart';

// JSON shapes for /api/v1/auth/* and /api/v1/users/me.
// Hand-written fromJson/toJson, following the pattern in ping.dart.

class LoginRequest {
  const LoginRequest({required this.email, required this.password, this.deviceName});

  final String email;
  final String password;

  /// Shown in the account's device list.
  final String? deviceName;

  Map<String, Object?> toJson() =>
      {'email': email, 'password': password, if (deviceName != null) 'deviceName': deviceName};
}

class RegisterRequest {
  const RegisterRequest({
    required this.username,
    required this.email,
    required this.password,
    this.displayName,
  });

  final String username;
  final String email;
  final String password;

  /// Optional; the server falls back to the username.
  final String? displayName;

  Map<String, Object?> toJson() => {
        'username': username,
        'email': email,
        'password': password,
        if (displayName != null && displayName!.isNotEmpty) 'displayName': displayName,
      };
}

class User {
  const User({
    required this.id,
    required this.username,
    required this.displayName,
    required this.email,
  });

  final String id;
  final String username;
  final String displayName;
  final String email;

  static User fromJson(Map<String, Object?> json) {
    return User(
      id: json['id'] as String,
      username: json['username'] as String,
      displayName: (json['displayName'] as String?) ?? json['username'] as String,
      email: json['email'] as String,
    );
  }

  @override
  String toString() => 'User{id: $id, username: $username}';
}

/// The server's reply to a successful login: the tokens plus the user's profile.
class AuthResponse {
  const AuthResponse({required this.tokens, required this.user});

  final AuthTokens tokens;
  final User user;

  static AuthResponse fromJson(Map<String, Object?> json) {
    return AuthResponse(
      tokens: AuthTokens(json['accessToken'] as String, json['refreshToken'] as String),
      user: User.fromJson(json),
    );
  }
}

/// One signed-in device, from `GET /api/v1/sessions`.
class DeviceSession {
  const DeviceSession({
    required this.id,
    required this.deviceName,
    required this.lastUsedAt,
    required this.createdAt,
    required this.current,
    this.lastIp,
  });

  final String id;
  final String deviceName;
  final DateTime lastUsedAt;
  final DateTime createdAt;
  final String? lastIp;

  /// The device asking.
  final bool current;

  static DeviceSession fromJson(Map<String, Object?> json) => DeviceSession(
        id: json['id'] as String,
        deviceName: json['deviceName'] as String,
        lastUsedAt: DateTime.parse(json['lastUsedAt'] as String),
        createdAt: DateTime.parse(json['createdAt'] as String),
        lastIp: json['lastIp'] as String?,
        current: json['current'] as bool? ?? false,
      );
}
