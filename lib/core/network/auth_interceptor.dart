import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../storage/shared_prefs_storage.dart';
import '../storage/storage_keys.dart';
import 'api_endpoints.dart';
import 'api_response.dart';
import 'app_http_logger.dart';

/// Dio interceptor that:
/// 1. Automatically attaches the JWT Bearer token to authenticated outgoing requests.
/// 2. Intercepts 401 Unauthorized responses, attempts silent token refresh with the 30-day refresh token,
///    and automatically retries the failed request upon successful refresh.
class AuthInterceptor extends QueuedInterceptor {
  final Dio dio;
  final Dio _refreshDio;
  final VoidCallback? onSessionExpired;

  AuthInterceptor({
    required this.dio,
    Dio? refreshDio,
    this.onSessionExpired,
  }) : _refreshDio =
           refreshDio ??
           Dio(
             BaseOptions(
               baseUrl: ApiEndpoints.baseUrl,
               connectTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 15),
               headers: {
                 'Content-Type': 'application/json',
                 'Accept': 'application/json',
               },
             ),
           ) {
    if (refreshDio == null) {
      _refreshDio.interceptors.add(AppHttpLogger());
    }
  }

  static bool _isPublicAuthPath(String path) {
    return path.contains(ApiEndpoints.login) ||
        path.contains(ApiEndpoints.register) ||
        path.contains(ApiEndpoints.googleAuth) ||
        path.contains(ApiEndpoints.refreshToken) ||
        path.contains(ApiEndpoints.forgotPassword) ||
        path.contains(ApiEndpoints.verifyOtp) ||
        path.contains(ApiEndpoints.resetPassword);
  }

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    // Skip attaching token if already explicitly set (e.g. in custom requests)
    if (!options.headers.containsKey('Authorization')) {
      final storage = SharedPrefsStorage.instanceOrNull;
      final token = await storage?.getString(StorageKeys.authToken);

      if (token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }

    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final response = err.response;
    final path = err.requestOptions.path;

    final is401 = response?.statusCode == 401;
    final isPublicAuthEndpoint = _isPublicAuthPath(path);
    final alreadyRefreshed =
        err.requestOptions.extra['authRefreshAttempted'] == true;

    if (is401 && !isPublicAuthEndpoint && !alreadyRefreshed) {
      final storage = SharedPrefsStorage.instanceOrNull;
      final refreshToken = await storage?.getString(
        StorageKeys.authRefreshToken,
      );

      if (refreshToken != null && refreshToken.isNotEmpty) {
        try {
          final refreshResponse = await _refreshDio.post(
            ApiEndpoints.refreshToken,
            data: {'refreshToken': refreshToken},
          );

          if (refreshResponse.statusCode == 200) {
            final data = ApiResponse.resourceMap(refreshResponse.data);
            final newToken = data?['token'] as String?;
            final newRefreshToken = data?['refreshToken'] as String?;

            if (newToken != null && newToken.isNotEmpty) {
              await storage?.setString(StorageKeys.authToken, newToken);
              if (newRefreshToken != null && newRefreshToken.isNotEmpty) {
                await storage?.setString(
                  StorageKeys.authRefreshToken,
                  newRefreshToken,
                );
              }

              // Update the failed request options with the new token and retry
              final originalOptions = err.requestOptions;
              originalOptions.headers['Authorization'] = 'Bearer $newToken';
              originalOptions.extra['authRefreshAttempted'] = true;

              final retryResponse = await dio.fetch(originalOptions);
              return handler.resolve(retryResponse);
            }
          }
        } catch (_) {
          // Refresh failed — fall through to session clear below.
        }
      }

      // Refresh token missing, invalid response, or refresh attempt failed.
      await storage?.remove(StorageKeys.authToken);
      await storage?.remove(StorageKeys.authRefreshToken);
      await storage?.remove(StorageKeys.authUser);
      await storage?.remove(StorageKeys.hasSelectedGrade);
      onSessionExpired?.call();
    }

    handler.next(err);
  }
}
