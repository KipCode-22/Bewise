class TokenPair {
  const TokenPair({required this.accessToken, required this.refreshToken});

  final String accessToken;
  final String refreshToken;

  factory TokenPair.fromJson(Map<String, dynamic> json) => TokenPair(
        accessToken: json['access_token'] as String,
        refreshToken: json['refresh_token'] as String,
      );
}

class SessionUser {
  const SessionUser({required this.id, required this.email, required this.role});

  final String id;
  final String email;
  final String role;

  bool get isAdmin => role == 'ADMIN';

  factory SessionUser.fromJson(Map<String, dynamic> json) => SessionUser(
        id: json['id'] as String,
        email: json['email'] as String,
        role: json['role'] as String,
      );
}
