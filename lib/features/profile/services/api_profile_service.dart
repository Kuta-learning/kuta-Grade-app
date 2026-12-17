import 'package:dio/dio.dart';

import '../../../core/constants/grade_level.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_response.dart';
import '../../../core/storage/shared_prefs_storage.dart';
import '../../../core/storage/storage_keys.dart';
import '../../authentication/models/user_model.dart';
import '../models/profile_model.dart';
import 'profile_service.dart';

/// Real HTTP-backed [ProfileService] communicating with the Kuta Learning Render API.
/// Mirrors [ApiAuthService]: live fetch with cached fallback and typed errors.
class ApiProfileService implements ProfileService {
  final ApiClient _apiClient;
  final SharedPrefsStorage _storage;

  ApiProfileService({
    required ApiClient apiClient,
    required SharedPrefsStorage storage,
  }) : _apiClient = apiClient,
       _storage = storage;

  @override
  Future<ProfileModel> getCurrentProfile() async {
    final token = await _storage.getString(StorageKeys.authToken);
    if (token == null || token.isEmpty) {
      return _loadCachedProfile();
    }

    try {
      final response = await _apiClient.client.get(ApiEndpoints.me);
      if (response.statusCode == 200 && response.data is Map<String, dynamic>) {
        final userMap = ApiResponse.resourceMap(
          response.data,
          keys: const ['profile', 'user'],
        );
        if (userMap == null) return await _loadCachedProfile();
        final profile = ProfileModel.fromJson(userMap);

        // Refresh the local cache
        await _cacheProfile(profile);
        return profile;
      }
      return await _loadCachedProfile();
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        // Session expired: drop local profile data; session cleanup is owned
        // by AuthBloc (mirrors ApiAuthService behavior on 401).
        await clearCache();
        throw const ProfileException(
          'Your session has expired. Please log in again.',
          code: 'unauthorized',
        );
      }

      // Network/timeout errors: fall back to the cached profile.
      return _loadCachedProfile();
    } catch (_) {
      return _loadCachedProfile();
    }
  }

  @override
  Future<ProfileModel> updateProfile(ProfileModel profile) async {
    try {
      final body = <String, dynamic>{
        'name': profile.fullName.trim(),
        if (profile.avatarUrl != null && profile.avatarUrl!.trim().isNotEmpty)
          'avatarUrl': profile.avatarUrl!.trim(),
        if (profile.gradeLevel != null)
          'gradeLevel': profile.gradeLevel!.numericValue,
        if (profile.gradeLevel == GradeLevel.grade12 &&
            profile.academicStream != null)
          'stream': profile.academicStream!.name.toUpperCase(),
      };

      final response = await _apiClient.client.put(
        ApiEndpoints.profile,
        data: body,
      );

      final profileMap = ApiResponse.resourceMap(
        response.data,
        keys: const ['profile', 'user'],
      );
      if (profileMap == null) {
        throw const ProfileException('The server returned an invalid profile.');
      }
      final updated = ProfileModel.fromJson(profileMap);

      // Preserve fields from the submitted model if backend omits any in response.
      final merged = updated.copyWith(
        fullName: updated.fullName.isNotEmpty
            ? updated.fullName
            : profile.fullName.trim(),
        email: updated.email.isNotEmpty ? updated.email : profile.email,
        gradeLevel: updated.gradeLevel ?? profile.gradeLevel,
        academicStream: updated.academicStream ?? profile.academicStream,
        avatarUrl: updated.avatarUrl ?? profile.avatarUrl,
      );

      await _cacheProfile(merged);
      await _syncAuthUser(merged);
      return merged;
    } on DioException catch (e) {
      final message =
          _extractErrorMessage(e) ?? 'Failed to update your profile.';
      throw ProfileException(message, code: 'profile_update_failed');
    } catch (e) {
      throw ProfileException(
        e is ProfileException ? e.message : 'An unexpected error occurred.',
      );
    }
  }

  @override
  Future<String> requestChangePasswordOtp() async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.requestChangePasswordOtp,
      );
      if (response.data is Map<String, dynamic>) {
        final msg = response.data['message'] as String?;
        if (msg != null && msg.isNotEmpty) return msg;
      }
      return 'Verification OTP sent to your email.';
    } on DioException catch (e) {
      throw ProfileException(
        _extractErrorMessage(e) ?? 'Failed to send verification OTP.',
        code: 'change_password_otp_failed',
      );
    }
  }

  @override
  Future<String> changePassword({
    required String currentPassword,
    required String newPassword,
    required String otp,
  }) async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.changePassword,
        data: {
          'currentPassword': currentPassword,
          'newPassword': newPassword,
          'otp': otp.trim(),
        },
      );
      if (response.data is Map<String, dynamic>) {
        final msg = response.data['message'] as String?;
        if (msg != null && msg.isNotEmpty) return msg;
      }
      return 'Password changed successfully.';
    } on DioException catch (e) {
      throw ProfileException(
        _extractErrorMessage(e) ?? 'Failed to change password.',
        code: 'change_password_failed',
      );
    }
  }

  Future<void> _syncAuthUser(ProfileModel profile) async {
    try {
      final rawUser = await _storage.getString(StorageKeys.authUser);
      final existing = UserModel.fromJsonString(rawUser);
      if (existing == null) return;
      final synced = existing.copyWith(
        name: profile.fullName,
        avatarUrl: profile.avatarUrl,
        gradeLevel: profile.gradeLevel,
        academicStream: profile.academicStream,
        onboardingCompleted:
            profile.gradeLevel != null || existing.onboardingCompleted,
      );
      await _storage.setString(StorageKeys.authUser, synced.toJsonString());
    } catch (_) {}
  }

  @override
  Future<void> clearCache() async {
    await _storage.remove(StorageKeys.profileCache);
  }

  // ── Cache helpers ─────────────────────────────────────────────────────────

  Future<ProfileModel> _loadCachedProfile() async {
    final raw = await _storage.getString(StorageKeys.profileCache);
    final cached = ProfileModel.fromJsonString(raw);
    if (cached != null) return cached;
    throw const ProfileException(
      'Profile unavailable. Please check your connection and try again.',
      code: 'profile_unavailable',
    );
  }

  Future<void> _cacheProfile(ProfileModel profile) async {
    await _storage.setString(StorageKeys.profileCache, profile.toJsonString());
  }

  // ── Error Extraction Helper (mirrors ApiAuthService) ──────────────────────
  String? _extractErrorMessage(DioException e) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return 'Connection timed out. Please check your internet connection.';
    }

    if (e.type == DioExceptionType.connectionError) {
      return 'Cannot reach the server. Please check your internet connection.';
    }

    final data = e.response?.data;
    if (data is Map<String, dynamic>) {
      final msg = data['message'] ?? data['error'];
      if (msg is String && msg.isNotEmpty) {
        return msg;
      }
      if (msg is List && msg.isNotEmpty) {
        return msg.first.toString();
      }
    }

    return e.response?.statusMessage;
  }
}
