import '../../../core/network/app_failure.dart';
import '../models/profile_model.dart';

/// Typed exception thrown by [ProfileService] implementations.
/// Mirrors [AuthException] from the authentication module.
class ProfileException implements Exception, AppErrorDetails {
  @override
  final String message;
  final String? code;

  @override
  final int? statusCode;

  @override
  final AppFailureKind? failureKind;

  const ProfileException(
    this.message, {
    this.code,
    this.statusCode,
    this.failureKind,
  });

  @override
  String toString() => 'ProfileException($code): $message';
}

/// Service contract managing user profile data.
/// Mirrors the [AuthService] patterns (live API + cached fallback).
abstract class ProfileService {
  /// Loads the current user's profile from the live API (`GET /auth/me`).
  /// Falls back to the cached profile on network errors.
  Future<ProfileModel> getCurrentProfile();

  /// Persists editable profile fields via `PUT /auth/profile`
  /// (`name`, `avatarUrl`, `gradeLevel`, `stream`).
  /// Throws [ProfileException] on failure.
  Future<ProfileModel> updateProfile(ProfileModel profile);

  /// Requests an OTP for changing the authenticated user's password.
  Future<String> requestChangePasswordOtp();

  /// Changes the authenticated user's password using the emailed OTP.
  Future<String> changePassword({
    required String currentPassword,
    required String newPassword,
    required String otp,
  });

  /// Removes the locally cached profile (called on logout/reset).
  Future<void> clearCache();
}
