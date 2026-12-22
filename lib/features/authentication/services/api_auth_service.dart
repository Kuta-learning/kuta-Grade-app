import 'package:dio/dio.dart';
import '../../../core/cache/cache_manager.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../../core/constants/academic_stream.dart';
import '../../../core/constants/grade_level.dart';
import '../../../core/constants/oauth_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_response.dart';
import '../../../core/storage/shared_prefs_storage.dart';
import '../../../core/storage/storage_keys.dart';
import '../models/auth_response.dart';
import '../models/register_request.dart';
import '../models/user_model.dart';
import 'auth_service.dart';

/// Real HTTP-backed [AuthService] communicating with the Kuta Learning Render API.
/// Handles authentication, automatic token storage, and session lifecycle.
class ApiAuthService implements AuthService {
  final ApiClient _apiClient;
  final SharedPrefsStorage _storage;

  ApiAuthService({
    required ApiClient apiClient,
    required SharedPrefsStorage storage,
  }) : _apiClient = apiClient,
       _storage = storage;

  @override
  Future<UserModel?> getCurrentUser() async {
    final token = await _storage.getString(StorageKeys.authToken);
    if (token == null || token.isEmpty) {
      return null;
    }

    try {
      final response = await _apiClient.client.get(ApiEndpoints.me);
      if (response.statusCode == 200) {
        final userMap = ApiResponse.resourceMap(
          response.data,
          keys: const ['profile', 'user'],
        );
        if (userMap == null) return null;
        final user = UserModel.fromJson(userMap);

        // Update local cache
        await _storage.setString(StorageKeys.authUser, user.toJsonString());
        await _storage.setBool(
          StorageKeys.hasSelectedGrade,
          value: user.onboardingCompleted,
        );
        return user;
      }
    } on DioException catch (e) {
      // If 401 Unauthorized, token has expired and cannot be refreshed -> clear session
      if (e.response?.statusCode == 401) {
        await logout();
        return null;
      }

      // For network connection errors/timeouts, fall back to cached local user if available
      final cachedRaw = await _storage.getString(StorageKeys.authUser);
      if (cachedRaw != null && cachedRaw.isNotEmpty) {
        return UserModel.fromJsonString(cachedRaw);
      }
    } catch (_) {
      // Fallback to local storage on unexpected parsing failure
      final cachedRaw = await _storage.getString(StorageKeys.authUser);
      if (cachedRaw != null && cachedRaw.isNotEmpty) {
        return UserModel.fromJsonString(cachedRaw);
      }
    }

    return null;
  }

  @override
  Future<UserModel> register(RegisterRequest request) async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.register,
        data: request.toJson()
          ..['name'] = request.name.trim()
          ..['email'] = request.email.trim(),
      );

      final authResponse = AuthResponse.fromJson(
        ApiResponse.asMap(response.data) ?? const <String, dynamic>{},
      );

      // Persist access and refresh tokens
      await _storage.setString(StorageKeys.authToken, authResponse.token);
      if (authResponse.refreshToken != null) {
        await _storage.setString(
          StorageKeys.authRefreshToken,
          authResponse.refreshToken!,
        );
      }

      // Persist user session & mark grade selection from backend status
      await _storage.setString(
        StorageKeys.authUser,
        authResponse.user.toJsonString(),
      );
      await _storage.setBool(
        StorageKeys.hasSelectedGrade,
        value: authResponse.user.onboardingCompleted,
      );

      return authResponse.user;
    } on DioException catch (e) {
      final message =
          _extractErrorMessage(e) ?? 'Registration failed. Please try again.';
      throw AuthException(message, code: 'registration_failed');
    } catch (e) {
      throw AuthException(
        e is AuthException ? e.message : 'An unexpected error occurred.',
      );
    }
  }

  @override
  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.login,
        data: {'email': email.trim(), 'password': password},
      );

      final authResponse = AuthResponse.fromJson(
        ApiResponse.asMap(response.data) ?? const <String, dynamic>{},
      );

      await _persistSession(authResponse);

      return authResponse.user;
    } on DioException catch (e) {
      final message = _extractErrorMessage(e) ?? 'Invalid email or password.';
      throw AuthException(message, code: 'login_failed');
    } catch (e) {
      throw AuthException(
        e is AuthException ? e.message : 'An unexpected error occurred.',
      );
    }
  }

  // ── Google Sign-In ─────────────────────────────────────────────────────

  Future<void>? _googleSignInInitFuture;
  bool _googleSignInUsed = false;

  /// Initializes the Google Sign-In SDK exactly once per app session.
  Future<void> _ensureGoogleSignInInitialized() {
    _googleSignInUsed = true;
    return _googleSignInInitFuture ??= GoogleSignIn.instance.initialize(
      // No google-services.json is used; the backend's Web Client ID is passed
      // as the server client so Google issues an ID token it can verify.
      serverClientId: OAuthConfig.googleWebClientId,
    );
  }

  @override
  Future<UserModel> signInWithGoogle() async {
    try {
      await _ensureGoogleSignInInitialized();

      final googleUser = await GoogleSignIn.instance.authenticate();
      final idToken = googleUser.authentication.idToken;

      if (idToken == null || idToken.isEmpty) {
        throw const AuthException(
          'Google did not return an ID token. Please try again.',
          code: 'google_missing_id_token',
        );
      }

      final response = await _apiClient.client.post(
        ApiEndpoints.googleAuth,
        data: {'idToken': idToken},
      );

      final authResponse = AuthResponse.fromJson(
        ApiResponse.asMap(response.data) ?? const <String, dynamic>{},
      );

      await _persistSession(authResponse);

      return authResponse.user;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthException(
          'Google sign-in was cancelled.',
          code: 'google_canceled',
        );
      }
      throw AuthException(
        e.description ??
            'Google sign-in failed. Please check your device configuration and try again.',
        code: 'google_${e.code.name}',
      );
    } on DioException catch (e) {
      final message =
          _extractErrorMessage(e) ?? 'Google sign-in failed. Please try again.';
      throw AuthException(message, code: 'google_auth_failed');
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException(
        'Something went wrong during Google sign-in. Please try again.',
        code: 'google_auth_error',
      );
    }
  }

  /// Persists the JWT session returned by any successful auth flow.
  ///
  /// Both `/auth/login` and `/auth/google` return the same payload shape, so
  /// token storage and grade-onboarding flags must stay identical.
  Future<void> _persistSession(AuthResponse authResponse) async {
    await _storage.setString(StorageKeys.authToken, authResponse.token);
    if (authResponse.refreshToken != null) {
      await _storage.setString(
        StorageKeys.authRefreshToken,
        authResponse.refreshToken!,
      );
    }

    final user = authResponse.user;
    await _storage.setString(StorageKeys.authUser, user.toJsonString());
    await _storage.setBool(
      StorageKeys.hasSelectedGrade,
      value: user.onboardingCompleted,
    );
  }

  @override
  Future<UserModel> updateAcademicProfile({
    required GradeLevel gradeLevel,
    AcademicStream? stream,
  }) async {
    try {
      final payload = <String, dynamic>{
        'gradeLevel': gradeLevel.numericValue,
        if (stream != null) 'stream': stream.name.toUpperCase(),
      };

      final response = await _apiClient.client.post(
        ApiEndpoints.onboarding,
        data: payload,
      );

      final profile = ApiResponse.resourceMap(
        response.data,
        keys: const ['profile', 'user'],
      );
      if (profile == null) {
        throw const AuthException(
          'The server returned an invalid onboarding response.',
          code: 'invalid_onboarding_response',
        );
      }
      final updatedUser = UserModel.fromJson(profile);

      // Cache updated user and mark onboarding as complete
      await _storage.setString(
        StorageKeys.authUser,
        updatedUser.toJsonString(),
      );
      await _storage.setBool(StorageKeys.hasSelectedGrade, value: true);

      return updatedUser;
    } on DioException catch (e) {
      final message =
          _extractErrorMessage(e) ??
          'Failed to update academic profile. Please try again.';
      throw AuthException(message, code: 'onboarding_failed');
    } catch (e) {
      throw AuthException(
        e is AuthException ? e.message : 'An unexpected error occurred.',
      );
    }
  }

  @override
  Future<void> requestPasswordReset(String email) async {
    try {
      await _apiClient.client.post(
        ApiEndpoints.forgotPassword,
        data: {'email': email.trim()},
      );
    } on DioException catch (e) {
      final message =
          _extractErrorMessage(e) ?? 'Failed to send verification code.';
      throw AuthException(message, code: 'forgot_password_failed');
    } catch (e) {
      throw AuthException(
        e is AuthException ? e.message : 'An unexpected error occurred.',
      );
    }
  }

  @override
  Future<String> verifyOtp({required String email, required String otp}) async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.verifyOtp,
        data: {
          'email': email.trim(),
          'otp': otp.trim(),
          'type': 'FORGOT_PASSWORD',
        },
      );

      final data = ApiResponse.resourceMap(response.data) ?? const {};
      final resetToken = data['resetToken'] as String?;
      if (resetToken == null || resetToken.isEmpty) {
        throw const AuthException(
          'Verification failed: missing reset token.',
          code: 'invalid_reset_token',
        );
      }
      return resetToken;
    } on DioException catch (e) {
      final message =
          _extractErrorMessage(e) ?? 'Invalid or expired verification code.';
      throw AuthException(message, code: 'verify_otp_failed');
    } catch (e) {
      throw AuthException(
        e is AuthException ? e.message : 'An unexpected error occurred.',
      );
    }
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String resetToken,
    required String newPassword,
  }) async {
    try {
      await _apiClient.client.post(
        ApiEndpoints.resetPassword,
        data: {
          'email': email.trim(),
          'resetToken': resetToken,
          'password': newPassword,
        },
      );
    } on DioException catch (e) {
      final message =
          _extractErrorMessage(e) ??
          'Failed to reset password. Please try again.';
      throw AuthException(message, code: 'reset_password_failed');
    } catch (e) {
      throw AuthException(
        e is AuthException ? e.message : 'An unexpected error occurred.',
      );
    }
  }

  @override
  Future<void> logout() async {
    if (_googleSignInUsed) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Ignore platform sign-out errors during local logout.
      }
    }
    await CacheManager.instance.clearAll();
    await _storage.remove(StorageKeys.authToken);
    await _storage.remove(StorageKeys.authRefreshToken);
    await _storage.remove(StorageKeys.authUser);
    await _storage.remove(StorageKeys.hasSelectedGrade);
    await _storage.remove(StorageKeys.hasSeenWelcomeSnackbar);
  }

  // ── Error Extraction Helper ────────────────────────────────────────────────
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
