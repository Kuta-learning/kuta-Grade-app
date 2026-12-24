import 'package:dio/dio.dart';

import '../../../core/constants/grade_level.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_response.dart';
import '../../../core/network/app_failure.dart';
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
          statusCode: 401,
          failureKind: AppFailureKind.unauthorized,
        );
      }

      // Network/timeout/server errors: fall back to the cached profile. When
      // no cache exists, preserve the structured failure metadata.
      final failure = AppFailure.fromDio(
        e,
        fallbackMessage:
            'Profile unavailable. Please check your connection and try again.',
      );
      return _loadCachedProfile(failure: failure);
    } catch (e) {
      return _loadCachedProfile(
        failure: AppFailure.from(
          e,
          fallbackMessage:
              'Profile unavailable. Please check your connection and try again.',
        ),
      );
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
      throw _profileExceptionFromDio(
        e,
        code: 'profile_update_failed',
        fallback: 'Failed to update your profile.',
      );
    } on ProfileException {
      rethrow;
    } catch (_) {
      throw const ProfileException(
        'An unexpected error occurred.',
        code: 'profile_update_failed',
        failureKind: AppFailureKind.generic,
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
      throw _profileExceptionFromDio(
        e,
        code: 'change_password_otp_failed',
        fallback: 'Failed to send verification OTP.',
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
      throw _profileExceptionFromDio(
        e,
        code: 'change_password_failed',
        fallback: 'Failed to change password.',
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

  Future<ProfileModel> _loadCachedProfile({AppFailure? failure}) async {
    final raw = await _storage.getString(StorageKeys.profileCache);
    final cached = ProfileModel.fromJsonString(raw);
    if (cached != null) return cached;
    if (failure != null) {
      throw ProfileException(
        failure.message,
        code: 'profile_unavailable',
        statusCode: failure.statusCode,
        failureKind: failure.failureKind,
      );
    }
    throw const ProfileException(
      'Profile unavailable. Please check your connection and try again.',
      code: 'profile_unavailable',
      failureKind: AppFailureKind.generic,
    );
  }

  Future<void> _cacheProfile(ProfileModel profile) async {
    await _storage.setString(StorageKeys.profileCache, profile.toJsonString());
  }

  ProfileException _profileExceptionFromDio(
    DioException error, {
    required String code,
    required String fallback,
  }) {
    final failure = AppFailure.fromDio(error, fallbackMessage: fallback);
    return ProfileException(
      failure.message,
      code: code,
      statusCode: failure.statusCode,
      failureKind: failure.failureKind,
    );
  }
}
