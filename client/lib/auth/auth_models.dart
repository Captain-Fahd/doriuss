// JSON shapes for /api/v1/auth/* and /api/v1/users/me.
// Hand-written fromJson/toJson, following the pattern in ping.dart.

class LoginRequest {
  const LoginRequest({required this.email, required this.password});

  final String email;
  final String password;

  Map<String, Object?> toJson() => {'email': email, 'password': password};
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

/// The server's reply to a successful login: a token plus the user's profile.
class AuthResponse {
  const AuthResponse({required this.token, required this.user});

  final String token;
  final User user;

  static AuthResponse fromJson(Map<String, Object?> json) {
    return AuthResponse(token: json['token'] as String, user: User.fromJson(json));
  }
}
