import 'package:dio/dio.dart';

import 'api_response.dart';

/// User-facing failure categories shared by services, BLoCs and UI widgets.
///
/// - [noInternet]: connection could not be established (offline / DNS / socket).
/// - [server]: server-side failure (5xx) or request timeout.
/// - [unauthorized]: expired/invalid session (HTTP 401).
/// - [generic]: clean backend message or a friendly fallback (4xx etc.).
enum AppFailureKind { noInternet, server, unauthorized, generic }

/// Contract implemented by typed exceptions so metadata survives up to the UI.
abstract interface class AppErrorDetails {
  String get message;

  /// HTTP status code when the failure came from a server response.
  int? get statusCode;

  /// Explicit classification when it is already known by the thrower.
  AppFailureKind? get failureKind;
}

/// Structured failure carrying both a friendly [message] and machine-readable
/// classification metadata so [AppErrorState] does not rely on parsing strings.
class AppFailure implements Exception, AppErrorDetails {
  @override
  final String message;

  @override
  final int? statusCode;

  @override
  final AppFailureKind? failureKind;

  /// Dio failure type when the failure originated from a network request.
  final DioExceptionType? dioType;

  /// Whether [message] came directly from a backend response.
  final bool hasBackendMessage;

  /// Underlying error kept for logging/diagnostics.
  final Object? cause;

  const AppFailure(
    this.message, {
    this.statusCode,
    this.failureKind,
    this.dioType,
    this.hasBackendMessage = false,
    this.cause,
  });

  /// Builds a structured failure from any caught error.
  ///
  /// Existing [AppFailure] instances are returned unchanged. [DioException]s
  /// are converted using their failure type, HTTP status and backend payload.
  factory AppFailure.from(Object? error, {String? fallbackMessage}) {
    if (error is AppFailure) return error;
    if (error is DioException) {
      return AppFailure.fromDio(error, fallbackMessage: fallbackMessage);
    }

    final fallback = fallbackMessage ?? 'Something went wrong. Please try again.';

    if (error is AppErrorDetails) {
      final kind =
          error.failureKind ??
          (error.statusCode != null
              ? classifyStatus(error.statusCode)
              : classifyMessage(error.message));
      final message = _messageForKind(
        kind,
        raw: error.message,
        fallback: fallback,
      );
      return AppFailure(
        message,
        statusCode: error.statusCode,
        failureKind: kind,
        cause: error,
      );
    }

    final raw = cleanMessage(error?.toString());
    final kind = classifyMessage(raw ?? '');
    return AppFailure(
      _messageForKind(kind, raw: raw, fallback: fallback),
      failureKind: kind,
      cause: error,
    );
  }

  /// Builds a structured failure from a [DioException].
  factory AppFailure.fromDio(DioException error, {String? fallbackMessage}) {
    final status = error.response?.statusCode;
    final kind = classifyDio(error);
    final backend = cleanMessage(extractBackendMessage(error.response?.data));
    final fallback = fallbackMessage ?? 'Something went wrong. Please try again.';
    final message = _messageForKind(kind, raw: backend, fallback: fallback);
    return AppFailure(
      message,
      statusCode: status,
      failureKind: kind,
      dioType: error.type,
      hasBackendMessage:
          kind == AppFailureKind.generic &&
          backend != null &&
          !isTechnicalMessage(backend) &&
          message == backend,
      cause: error,
    );
  }

  /// Classifies a caught error using structured metadata when available and
  /// falling back to message inspection for legacy/plain exceptions.
  static AppFailureKind classify(Object? error) {
    if (error == null) return AppFailureKind.generic;
    if (error is DioException) return classifyDio(error);
    if (error is AppFailure) {
      return error.failureKind ??
          (error.statusCode != null
              ? classifyStatus(error.statusCode)
              : classifyMessage(error.message));
    }
    if (error is AppErrorDetails) {
      final kind = error.failureKind;
      if (kind != null) return kind;
      if (error.statusCode != null) return classifyStatus(error.statusCode);
      return classifyMessage(error.message);
    }
    if (error is String) return classifyMessage(error);
    return classifyMessage(error.toString());
  }

  /// Classifies a [DioException] by transport failure type and status code.
  static AppFailureKind classifyDio(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return AppFailureKind.noInternet;
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return AppFailureKind.server;
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode;
        return status == null ? AppFailureKind.generic : classifyStatus(status);
      case DioExceptionType.cancel:
        return AppFailureKind.generic;
      case DioExceptionType.unknown:
        final nested = error.error?.toString() ?? '';
        final nestedKind = classifyMessage(nested);
        if (nestedKind != AppFailureKind.generic) return nestedKind;
        final messageKind = classifyMessage(error.message ?? '');
        return messageKind == AppFailureKind.generic &&
                error.response?.statusCode != null
            ? classifyStatus(error.response!.statusCode!)
            : messageKind;
    }
  }

  /// Maps an HTTP status code to a failure kind (non-special 4xx are generic).
  static AppFailureKind classifyStatus(int? statusCode) {
    if (statusCode == null) return AppFailureKind.generic;
    if (statusCode == 401) return AppFailureKind.unauthorized;
    if (statusCode >= 500 && statusCode <= 599) {
      return AppFailureKind.server;
    }
    return AppFailureKind.generic;
  }

  /// Classifies a raw string for legacy/plain errors. Prefer metadata when
  /// available; this is the fallback path.
  static AppFailureKind classifyMessage(String? rawMessage) {
    final lower = (rawMessage ?? '').trim().toLowerCase();
    if (lower.isEmpty) return AppFailureKind.generic;

    const offlineTokens = [
      'socketexception',
      'failed host lookup',
      'network is unreachable',
      'no internet',
      'connection error',
      'connectionerror',
      'connection errored',
      'connection refused',
      'connection reset',
      'connection closed',
      'xmlhttprequest',
      'network layer',
      'network_error',
      'handshakeexception',
      'clientexception',
      'software caused connection abort',
    ];
    if (offlineTokens.any(lower.contains)) {
      return AppFailureKind.noInternet;
    }

    final serverStatusPattern = RegExp(
      r'(?:\bstatus(?:\s*code)?\s*(?:of|is|:|=)?\s*5\d{2}\b)|\b5\d{2}\b',
      caseSensitive: false,
    );
    const serverTokens = [
      'timeout',
      'timed out',
      'internal server error',
      'bad gateway',
      'service unavailable',
      'gateway timeout',
      'server error',
      'server unavailable',
      'temporarily unavailable',
    ];
    if (serverStatusPattern.hasMatch(lower) ||
        serverTokens.any(lower.contains)) {
      return AppFailureKind.server;
    }

    final unauthorizedStatusPattern = RegExp(r'\b401\b');
    const unauthorizedTokens = [
      'unauthorized',
      'session has expired',
      'session expired',
      'token expired',
      'please log in again',
      'please login again',
    ];
    if (unauthorizedStatusPattern.hasMatch(lower) ||
        unauthorizedTokens.any(lower.contains)) {
      return AppFailureKind.unauthorized;
    }

    return AppFailureKind.generic;
  }

  /// Extracts a human-readable message from a backend response payload.
  static String? extractBackendMessage(dynamic data) {
    if (data == null) return null;

    final direct = ApiResponse.message(data);
    if (direct != null) {
      final trimmed = direct.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }

    if (data is Map) {
      final nested = ApiResponse.message(data['data']);
      if (nested != null && nested.trim().isNotEmpty) return nested.trim();

      final errors = data['errors'];
      if (errors is List && errors.isNotEmpty) {
        final first = errors.first;
        if (first is String && first.trim().isNotEmpty) return first.trim();
        if (first is Map) {
          final msg = first['message'] ?? first['msg'] ?? first['error'];
          if (msg is String && msg.trim().isNotEmpty) return msg.trim();
        }
      }
    }

    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isNotEmpty &&
          trimmed.length <= 300 &&
          !trimmed.startsWith('<') &&
          !trimmed.startsWith('{')) {
        return trimmed;
      }
    }

    return null;
  }

  /// Removes technical exception prefixes from a message.
  static String? cleanMessage(String? raw) {
    if (raw == null) return null;
    var value = raw.trim();
    if (value.isEmpty) return null;
    for (var i = 0; i < 3; i++) {
      final next = value
          .replaceFirst(
            RegExp(
              r'^(?:Exception|DioException|Error):\s*',
              caseSensitive: false,
            ),
            '',
          )
          .replaceFirst(
            RegExp(r'^DioException\s*\[[^\]]*\]:\s*', caseSensitive: false),
            '',
          )
          .replaceFirst(
            RegExp(r'^ProfileException(?:\([^)]*\))?:\s*'),
            '',
          )
          .replaceFirst(RegExp(r'^PaymentException:\s*'), '')
          .trim();
      if (next == value) break;
      value = next;
    }
    return value.isEmpty ? null : value;
  }

  /// True when a message still contains transport/parser noise that should
  /// never be shown to a student.
  static bool isTechnicalMessage(String message) {
    final lower = message.toLowerCase();
    const tokens = [
      'socketexception',
      'dioexception',
      'xmlhttprequest',
      'validatestatus',
      'formatexception',
      'typeerror',
      'nosuchmethoderror',
      'rangeerror',
      'handshakeexception',
      'clientexception',
      'stack trace',
      '<!doctype',
      '<html',
      'the connection errored',
      'the exception was thrown',
      'this exception was thrown',
    ];
    if (tokens.any(lower.contains)) return true;
    return RegExp(r'\n\s*#\d+\s').hasMatch(message);
  }

  static String _messageForKind(
    AppFailureKind kind, {
    String? raw,
    required String fallback,
  }) {
    switch (kind) {
      case AppFailureKind.noInternet:
        return 'Please check your internet connection and try again.';
      case AppFailureKind.server:
        return 'The server is temporarily unavailable. Please try again shortly.';
      case AppFailureKind.unauthorized:
        return 'Your session has expired. Please log in again.';
      case AppFailureKind.generic:
        final cleaned = cleanMessage(raw);
        if (cleaned == null ||
            cleaned.isEmpty ||
            isTechnicalMessage(cleaned)) {
          return fallback;
        }
        return cleaned;
    }
  }

  @override
  String toString() => message;
}
