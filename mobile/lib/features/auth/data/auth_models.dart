class AuthUser {
  AuthUser({
    required this.userId,
    required this.email,
    required this.fullName,
    required this.emailVerified,
    required this.role,
  });

  final String userId;
  final String email;
  final String fullName;
  final bool emailVerified;
  final String role;

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      userId: json['user_id'] as String,
      email: json['email'] as String,
      fullName: json['full_name'] as String,
      emailVerified: json['email_verified'] as bool? ?? false,
      role: json['role'] as String? ?? 'regular',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'email': email,
      'full_name': fullName,
      'email_verified': emailVerified,
      'role': role,
    };
  }
}

class AuthSession {
  AuthSession({
    required this.accessToken,
    required this.expiresIn,
    required this.user,
  });

  final String accessToken;
  final int expiresIn;
  final AuthUser user;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    return AuthSession(
      accessToken: json['access_token'] as String,
      expiresIn: json['expires_in'] as int? ?? 0,
      user: AuthUser.fromJson(json['user'] as Map<String, dynamic>),
    );
  }
}
