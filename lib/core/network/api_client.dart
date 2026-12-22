import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'api_endpoints.dart';
import 'app_http_logger.dart';
import 'auth_interceptor.dart';

/// Central HTTP Client wrapper configured with base options, timeouts, and interceptors.
class ApiClient {
  final Dio dio;

  /// Optional callback invoked when a protected request fails with 401 and
  /// silent token refresh is impossible or fails.
  VoidCallback? onSessionExpired;

  ApiClient({Dio? customDio, this.onSessionExpired})
    : dio =
          customDio ??
          Dio(
            BaseOptions(
              baseUrl: ApiEndpoints.baseUrl,
              connectTimeout: const Duration(seconds: 25),
              receiveTimeout: const Duration(seconds: 25),
              headers: {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
              },
            ),
          ) {
    dio.interceptors.addAll([
      AuthInterceptor(
        dio: dio,
        onSessionExpired: () => onSessionExpired?.call(),
      ),
      AppHttpLogger(),
    ]);
  }

  /// Helper getter for accessing the underlying [Dio] instance.
  Dio get client => dio;
}
