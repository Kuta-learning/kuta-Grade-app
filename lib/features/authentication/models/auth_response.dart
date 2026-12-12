import 'user_model.dart';
import '../../../core/network/api_response.dart';

/// Response payload returned by `/auth/register` and `/auth/login`.
class AuthResponse {
  final String token;
  final String? refreshToken;
  final String? role;
  final UserModel user;

  const AuthResponse({
    required this.token,
    this.refreshToken,
    this.role,
    required this.user,
  });

  factory AuthResponse.fromJson(Map<String, dynamic> json) {
    final envelope = ApiResponse.resourceMap(json) ?? json;
    final profileData =
        ApiResponse.asMap(envelope['profile']) ??
        ApiResponse.asMap(envelope['user']) ??
        ApiResponse.asMap(json['profile']) ??
        ApiResponse.asMap(json['user']) ??
        envelope;
    return AuthResponse(
      token: (envelope['token'] ?? json['token'] ?? '') as String,
      refreshToken:
          envelope['refreshToken'] as String? ??
          json['refreshToken'] as String?,
      role: envelope['role'] as String? ?? json['role'] as String?,
      user: UserModel.fromJson(profileData),
    );
  }
}
