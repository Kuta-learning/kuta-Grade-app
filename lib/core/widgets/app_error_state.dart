import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_typography.dart';
import '../network/app_failure.dart';
import '../utils/responsive_layout.dart';

enum AppErrorKind { noInternet, server, sessionExpired, generic }

/// Simple, standardized error-state widget shared across Exam, Profile, and
/// Payments screens.
///
/// Prefers structured metadata from [error] (HTTP status, Dio failure type,
/// [AppFailureKind]) and falls back to detecting common connection / timeout /
/// server error strings so raw technical errors (e.g. `SocketException`,
/// `XMLHttpRequest`, `DioException`) are replaced with clear, student-friendly
/// guidance and a consistent outlined-blue **Try Again** button.
class AppErrorState extends StatelessWidget {
  static const Color _outlineBlue = Color(0xFF1E5BB0);

  /// Fallback heading when the error is a generic failure (not offline/server).
  final String title;

  /// Raw error string from a service or BLoC state.
  final String? message;

  /// Optional structured error object (e.g. [AppFailure], `PaymentException`,
  /// `ProfileException` or a `DioException`). When present, classification
  /// uses its status/failure metadata instead of parsing [message].
  final Object? error;

  /// Optional fallback body when [message] is null, empty or technical.
  final String fallbackMessage;

  /// Retry callback triggered by the **Try Again** button.
  final VoidCallback onRetry;

  /// Action label. Standardized to `Try Again` across the app.
  final String buttonLabel;

  /// Set to `false` when placing [AppErrorState] inside an existing scroll
  /// view (such as `ExamSimulatorScreen`'s `SingleChildScrollView`).
  final bool scrollable;

  const AppErrorState({
    super.key,
    required this.title,
    this.message,
    this.error,
    this.fallbackMessage = 'Please try again in a moment.',
    required this.onRetry,
    this.buttonLabel = 'Try Again',
    this.scrollable = true,
  });

  /// Classifies a raw error message into a user-friendly category.
  ///
  /// Kept for backward compatibility; structured errors should be passed via
  /// [error] so [classifyError] can use status/failure metadata directly.
  static AppErrorKind classify(String? rawMessage) {
    return _fromFailureKind(AppFailure.classifyMessage(rawMessage));
  }

  /// Classifies a structured or legacy error object.
  static AppErrorKind classifyError(Object? error) {
    if (error == null) return AppErrorKind.generic;
    if (error is String) return classify(error);
    return _fromFailureKind(AppFailure.classify(error));
  }

  static AppErrorKind _fromFailureKind(AppFailureKind kind) {
    return switch (kind) {
      AppFailureKind.noInternet => AppErrorKind.noInternet,
      AppFailureKind.server => AppErrorKind.server,
      AppFailureKind.unauthorized => AppErrorKind.sessionExpired,
      AppFailureKind.generic => AppErrorKind.generic,
    };
  }

  /// Returns a clean, student-friendly message for inline errors and snackbars.
  static String friendlyMessage(Object? error, {String? fallbackMessage}) {
    final fallback = fallbackMessage ?? 'Please try again in a moment.';
    if (error == null) return fallback;
    if (error is String) {
      final kind = classify(error);
      return _friendlyMessage(kind, error, fallback);
    }
    final kind = classifyError(error);
    final raw = _rawMessageFor(error);
    return _friendlyMessage(kind, raw, fallback);
  }

  static String? _rawMessageFor(Object? error) {
    if (error == null) return null;
    if (error is AppErrorDetails) return error.message;
    if (error is String) return error;
    // Empty fallback keeps raw cleaning here and lets [fallbackMessage] win
    // for technical/generic failures instead of the shared default.
    return AppFailure.from(error, fallbackMessage: '').message;
  }

  /// Cleans technical prefixes while keeping meaningful backend messages intact.
  static String _friendlyMessage(
    AppErrorKind kind,
    String? raw,
    String fallback,
  ) {
    switch (kind) {
      case AppErrorKind.noInternet:
        return 'Please check your internet connection and try again.';
      case AppErrorKind.server:
        return 'The server is temporarily unavailable. Please try again shortly.';
      case AppErrorKind.sessionExpired:
        return 'Your session has expired. Please log in again.';
      case AppErrorKind.generic:
        final cleaned = AppFailure.cleanMessage(raw);
        if (cleaned == null || cleaned.isEmpty) return fallback;
        // Hide raw client/transport noise behind the screen's fallback message.
        if (AppFailure.isTechnicalMessage(cleaned)) {
          return fallback;
        }
        return cleaned;
    }
  }

  @override
  Widget build(BuildContext context) {
    final kind = error != null ? classifyError(error) : classify(message);
    final (IconData icon, Color iconColor, Color badgeBg, String heading) =
        switch (kind) {
          AppErrorKind.noInternet => (
            Icons.wifi_off_rounded,
            _outlineBlue,
            const Color(0xFFEFF6FF),
            'No Internet Connection',
          ),
          AppErrorKind.server => (
            Icons.cloud_off_rounded,
            AppColors.orange500,
            const Color(0xFFFFF7ED),
            'Server Unavailable',
          ),
          AppErrorKind.sessionExpired || AppErrorKind.generic => (
            Icons.error_outline_rounded,
            AppColors.error,
            AppColors.error.withValues(alpha: 0.10),
            title,
          ),
        };

    final rawMessage = error != null ? _rawMessageFor(error) : message;
    final bodyText = _friendlyMessage(kind, rawMessage, fallbackMessage);
    final badgeSize = ResponsiveLayout.size(context, 64.0, min: 52.0);
    final iconSize = ResponsiveLayout.size(context, 30.0, min: 26.0);
    final buttonRadius = BorderRadius.circular(
      ResponsiveLayout.size(context, 12.0, min: 10.0),
    );

    final content = Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: ResponsiveLayout.isTablet(context) ? 460.0 : 380.0,
        ),
        child: Padding(
          padding: ResponsiveLayout.symmetric(
            context,
            horizontal: 24,
            vertical: 28,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: badgeSize,
                height: badgeSize,
                decoration: BoxDecoration(
                  color: badgeBg,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: iconSize, color: iconColor),
              ),
              ResponsiveLayout.vGap(context, 16),
              Text(
                heading,
                textAlign: TextAlign.center,
                style: AppTypography.titleMd
                    .copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.headlineDark,
                    )
                    .responsive(context),
              ),
              ResponsiveLayout.vGap(context, 6),
              Text(
                bodyText,
                textAlign: TextAlign.center,
                style: AppTypography.bodyMd
                    .copyWith(
                      fontSize: 13.5,
                      height: 1.45,
                      color: AppColors.textSecondary,
                    )
                    .responsive(context),
              ),
              ResponsiveLayout.vGap(context, 20),
              OutlinedButton.icon(
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: _outlineBlue,
                  side: const BorderSide(color: _outlineBlue, width: 1.4),
                  minimumSize: const Size(0, 48),
                  padding: ResponsiveLayout.symmetric(
                    context,
                    horizontal: 22,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(borderRadius: buttonRadius),
                ),
                icon: Icon(
                  Icons.refresh_rounded,
                  size: ResponsiveLayout.size(context, 18.0, min: 16.0),
                ),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    buttonLabel,
                    maxLines: 1,
                    style: AppTypography.labelMd
                        .copyWith(
                          fontFamily: AppTypography.fontFamilyPoppins,
                          color: _outlineBlue,
                          fontWeight: FontWeight.w600,
                        )
                        .responsive(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!scrollable) return content;

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: ClampingScrollPhysics(),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: constraints.hasBoundedHeight
                  ? constraints.maxHeight
                  : 0.0,
            ),
            // Extra bottom space nudges the centered error block 100px up
            // while keeping every part reachable on short screens.
            child: Padding(
              padding: const EdgeInsets.only(bottom: 200),
              child: content,
            ),
          ),
        );
      },
    );
  }
}
