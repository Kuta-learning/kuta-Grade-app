import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_icons.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/app_http_logger.dart';
import '../../../core/router/app_router.dart';
import '../../../core/router/route_names.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../authentication/bloc/auth_bloc.dart';

/// Outcome of the startup connectivity / health check performed on [SplashScreen].
enum SplashHealthStatus { ok, noInternet, serverError }

enum _SplashPhase { connecting, checkingAuth, ready, failed }

/// Splash Screen that verifies backend connectivity alongside a staged
/// progress bar:
/// - Animates to 33% and waits while pinging the backend.
/// - On failure, holds at 33% and shows a minimal retry text + reload icon
///   (no card or extra content, and no redraw/fade of the hero logo).
/// - On success, advances through 66% (session check) to 100% and navigates.
class SplashScreen extends StatefulWidget {
  /// Optional override used in tests to simulate server health responses
  /// without performing live network I/O.
  final Future<bool> Function()? healthCheck;

  /// Optional status-level override used in tests to verify offline vs server
  /// error retry messages.
  final Future<SplashHealthStatus> Function()? healthStatusCheck;

  /// Base duration scale for each progress stage transition.
  final Duration minimumDuration;

  /// When true, opens the animation preview screen right after the splash
  /// screen so the loading animations can be inspected before entering the app.
  final bool openAnimationPreview;

  const SplashScreen({
    super.key,
    this.healthCheck,
    this.healthStatusCheck,
    this.minimumDuration = const Duration(milliseconds: 1000),
    this.openAnimationPreview = false,
  });

  /// Convenience wrapper returning `true` when [checkServerHealth] returns
  /// [SplashHealthStatus.ok].
  static Future<bool> defaultHealthCheck({
    Dio? dio,
    CancelToken? cancelToken,
  }) async {
    return await checkServerHealth(dio: dio, cancelToken: cancelToken) ==
        SplashHealthStatus.ok;
  }

  /// Detailed connectivity probe used by [SplashScreen].
  ///
  /// Calls `GET /health` first. Because some deployments do not mount `/health`
  /// under `/api` (returning `404`), a `404` falls back to `GET /auth/me` where
  /// any non-5xx API response (such as `401 Unauthorized`) confirms the backend
  /// is reachable. Network/timeout errors return [SplashHealthStatus.noInternet]
  /// and 5xx / unexpected responses return [SplashHealthStatus.serverError].
  static Future<SplashHealthStatus> checkServerHealth({
    Dio? dio,
    CancelToken? cancelToken,
  }) async {
    final ownsDio = dio == null;
    final client =
        dio ??
        Dio(
          BaseOptions(
            baseUrl: ApiEndpoints.baseUrl,
            connectTimeout: const Duration(seconds: 8),
            receiveTimeout: const Duration(seconds: 8),
            headers: const {'Accept': 'application/json'},
          ),
        );
    if (ownsDio) {
      client.interceptors.add(AppHttpLogger());
    }

    final options = Options(validateStatus: (_) => true);
    final stopwatch = Stopwatch()..start();

    try {
      if (kDebugMode) {
        debugPrint(
          '[SPLASH] Health probe -> GET ${client.options.baseUrl}${ApiEndpoints.health}',
        );
      }
      final response = await client.get(
        ApiEndpoints.health,
        cancelToken: cancelToken,
        options: options,
      );
      final status = response.statusCode;
      if (kDebugMode) {
        debugPrint(
          '[SPLASH] /health responded status=$status in ${stopwatch.elapsedMilliseconds}ms',
        );
      }
      if (status != null && status >= 200 && status < 300) {
        return SplashHealthStatus.ok;
      }

      if (status == 404) {
        if (kDebugMode) {
          debugPrint(
            '[SPLASH] /health returned 404 — falling back to GET ${client.options.baseUrl}${ApiEndpoints.me}',
          );
        }
        final fallback = await client.get(
          ApiEndpoints.me,
          cancelToken: cancelToken,
          options: options,
        );
        final fbStatus = fallback.statusCode;
        final alive = fbStatus != null && fbStatus >= 200 && fbStatus < 500;
        if (kDebugMode) {
          debugPrint(
            '[SPLASH] Fallback /auth/me responded status=$fbStatus in ${stopwatch.elapsedMilliseconds}ms -> alive=$alive',
          );
        }
        return alive ? SplashHealthStatus.ok : SplashHealthStatus.serverError;
      }

      if (kDebugMode) {
        debugPrint(
          '[SPLASH] Health probe treated as DOWN (status=$status, body=${response.data})',
        );
      }
      return SplashHealthStatus.serverError;
    } on DioException catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[SPLASH] Health probe DioException after ${stopwatch.elapsedMilliseconds}ms: '
          'type=${e.type}, status=${e.response?.statusCode}, message=${e.message}, error=${e.error}',
        );
      }
      final isConnectivityIssue =
          e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          (e.type == DioExceptionType.unknown && e.response == null);
      return isConnectivityIssue
          ? SplashHealthStatus.noInternet
          : SplashHealthStatus.serverError;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint(
          '[SPLASH] Health probe unexpected error after ${stopwatch.elapsedMilliseconds}ms: $e\n$st',
        );
      }
      return SplashHealthStatus.serverError;
    } finally {
      stopwatch.stop();
      if (ownsDio) {
        client.close();
      }
    }
  }

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  static const double _pingStageProgress = 0.33;
  static const double _authStageProgress = 0.66;
  static const double _readyStageProgress = 1.0;

  /// Plays once on initial mount so retries never redraw or re-fade the hero.
  late final AnimationController _heroController;
  late final Animation<double> _fadeAnimation;

  /// Controls only the bottom progress bar across real startup stages.
  late final AnimationController _progressController;

  CancelToken? _healthCancelToken;
  _SplashPhase _phase = _SplashPhase.connecting;
  SplashHealthStatus _lastFailure = SplashHealthStatus.serverError;
  bool _disposed = false;
  int _attemptId = 0;

  Duration get _stageDuration {
    final ms = (widget.minimumDuration.inMilliseconds * 0.35).round();
    return Duration(milliseconds: ms < 20 ? 20 : ms);
  }

  @override
  void initState() {
    super.initState();
    _heroController = AnimationController(
      vsync: this,
      duration: Duration(
        milliseconds: math.min(widget.minimumDuration.inMilliseconds, 450),
      ),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _heroController,
      curve: Curves.easeOut,
    );

    _progressController = AnimationController(
      vsync: this,
      lowerBound: 0.0,
      upperBound: 1.0,
      value: 0.0,
    );

    _heroController.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_disposed) {
        _startBootstrap();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _attemptId++;
    _healthCancelToken?.cancel('SplashScreen disposed');
    _heroController.dispose();
    _progressController.dispose();
    super.dispose();
  }

  Future<void> _animateProgressTo(double target, {Duration? duration}) async {
    if (_disposed || !mounted) return;
    try {
      await _progressController
          .animateTo(
            target.clamp(0.0, 1.0),
            duration: duration ?? _stageDuration,
            curve: Curves.easeOutCubic,
          )
          .orCancel;
    } catch (_) {
      // Canceled by retry or dispose.
    }
  }

  Future<void> _startBootstrap() async {
    final attempt = ++_attemptId;
    if (kDebugMode) {
      debugPrint(
        '[SPLASH] Starting bootstrap attempt #$attempt (baseUrl=${ApiEndpoints.baseUrl})',
      );
    }
    _healthCancelToken?.cancel('Superseded by retry');
    _healthCancelToken = CancelToken();

    if (_phase != _SplashPhase.connecting) {
      setState(() {
        _phase = _SplashPhase.connecting;
      });
    }

    // Reset only the progress bar — never reset _heroController.
    _progressController.value = 0.0;

    // Move smoothly to 33% and hold there until the server responds.
    final initialAnim = _animateProgressTo(_pingStageProgress);
    final healthFuture = _pingServer(_healthCancelToken!);

    final results = await Future.wait<Object?>([initialAnim, healthFuture]);
    if (!mounted || _disposed || attempt != _attemptId) return;

    final status = results[1] as SplashHealthStatus;
    if (kDebugMode) {
      debugPrint(
        '[SPLASH] Bootstrap attempt #$attempt result -> status=$status',
      );
    }
    if (status != SplashHealthStatus.ok) {
      setState(() {
        _lastFailure = status;
        _phase = _SplashPhase.failed;
      });
      return;
    }

    setState(() {
      _phase = _SplashPhase.checkingAuth;
    });

    await Future.wait([
      _animateProgressTo(_authStageProgress),
      _waitForAuthCheckIfNeeded(),
    ]);
    if (!mounted || _disposed || attempt != _attemptId) return;

    setState(() {
      _phase = _SplashPhase.ready;
    });

    await _animateProgressTo(_readyStageProgress);
    if (!mounted || _disposed || attempt != _attemptId) return;

    final destination = widget.openAnimationPreview
        ? RouteNames.animationPreview
        : await AppRouter.resolveInitialRoute();
    if (!mounted || _disposed || attempt != _attemptId) return;

    if (kDebugMode) {
      debugPrint('[SPLASH] Navigating to $destination');
    }
    context.go(destination);
  }

  Future<SplashHealthStatus> _pingServer(CancelToken cancelToken) async {
    final statusOverride = widget.healthStatusCheck;
    if (statusOverride != null) {
      try {
        return await statusOverride();
      } catch (_) {
        return SplashHealthStatus.serverError;
      }
    }

    final override = widget.healthCheck;
    if (override != null) {
      try {
        return (await override())
            ? SplashHealthStatus.ok
            : SplashHealthStatus.serverError;
      } catch (_) {
        return SplashHealthStatus.serverError;
      }
    }

    // Avoid launching real network I/O in headless widget smoke tests where no
    // healthCheck mock was injected (Dio schedules internal zero timers).
    if (WidgetsBinding.instance.runtimeType.toString().contains('Test')) {
      return SplashHealthStatus.ok;
    }

    return SplashScreen.checkServerHealth(cancelToken: cancelToken);
  }

  Future<void> _waitForAuthCheckIfNeeded() async {
    AuthBloc? authBloc;
    try {
      authBloc = context.read<AuthBloc>();
    } catch (_) {}

    if (authBloc == null) return;
    if (authBloc.state is! AuthLoading && authBloc.state is! AuthInitial) {
      return;
    }

    try {
      await authBloc.stream
          .firstWhere((s) => s is! AuthLoading && s is! AuthInitial)
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Proceed cleanly with local resolution if auth check timed out.
    }
  }

  void _handleRetry() {
    if (_phase != _SplashPhase.failed) return;

    AuthBloc? authBloc;
    try {
      authBloc = context.read<AuthBloc>();
    } catch (_) {}
    authBloc?.add(const AuthCheckRequested());

    _startBootstrap();
  }

  @override
  Widget build(BuildContext context) {
    final glowCircleSize = ResponsiveLayout.size(
      context,
      AppSpacing.space8 * 12,
      min: 240.0,
    );
    final glowOffset = -(ResponsiveLayout.size(
      context,
      AppSpacing.space8 * 3,
      min: 64.0,
    ));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.lightSurfaceStatusBar,
      child: Scaffold(
        backgroundColor: AppColors.surfaceApp,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Top-right Orange Ambient Glow
            Positioned(
              top: glowOffset,
              right: glowOffset,
              child: IgnorePointer(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: AppSpacing.space8,
                    sigmaY: AppSpacing.space8,
                  ),
                  child: Container(
                    width: glowCircleSize,
                    height: glowCircleSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.orange500.withValues(alpha: 0.1),
                    ),
                  ),
                ),
              ),
            ),

            // Bottom-left Blue Ambient Glow
            Positioned(
              bottom: glowOffset,
              left: glowOffset,
              child: IgnorePointer(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: AppSpacing.space8,
                    sigmaY: AppSpacing.space8,
                  ),
                  child: Container(
                    width: glowCircleSize,
                    height: glowCircleSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.navy700.withValues(alpha: 0.08),
                    ),
                  ),
                ),
              ),
            ),

            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                  final needsScroll =
                      constraints.maxHeight < 420 || textScale > 1.3;

                  final inner = Padding(
                    padding: ResponsiveLayout.symmetric(
                      context,
                      horizontal: AppSpacing.space6,
                      vertical: AppSpacing.space4,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: ResponsiveLayout.contentMaxWidth(
                          context,
                          phone: 360.0,
                          tablet: 460.0,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const SizedBox.shrink(),

                          // Center branding section (fades in once, never redraws on retry)
                          Padding(
                            padding: ResponsiveLayout.symmetric(
                              context,
                              vertical: AppSpacing.space4,
                            ),
                            child: _buildBrandHero(context),
                          ),

                          // Bottom progress / minimal retry + footer
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildStatusArea(
                                context,
                                availableWidth: constraints.maxWidth,
                              ),

                              ResponsiveLayout.vGap(context, 20.0),

                              _buildFooter(context),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );

                  if (needsScroll) {
                    return SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                          minWidth: constraints.maxWidth,
                        ),
                        child: Center(child: inner),
                      ),
                    );
                  }

                  return Center(child: inner);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrandHero(BuildContext context) {
    final logoCardSize = ResponsiveLayout.size(
      context,
      AppSpacing.space8 * 3,
      min: 76.0,
    );
    final badgeSize = ResponsiveLayout.size(
      context,
      AppSpacing.space6,
      min: 18.0,
    );
    final iconWidth = ResponsiveLayout.size(context, 44.0, min: 34.0);
    final iconHeight = ResponsiveLayout.size(context, 32.0, min: 24.0);

    return FadeTransition(
      opacity: _fadeAnimation,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: logoCardSize,
                height: logoCardSize,
                decoration: BoxDecoration(
                  color: AppColors.surfaceWhite,
                  borderRadius: AppRadius.roundedXl,
                  border: Border.all(color: AppColors.borderVariant, width: 1),
                  boxShadow: AppElevation.elevation2,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.secondAccent.withValues(alpha: 0.1),
                    borderRadius: AppRadius.roundedXl,
                  ),
                  child: Center(
                    child: SvgPicture.asset(
                      AppIcons.menuBookSvg,
                      width: iconWidth,
                      height: iconHeight,
                      colorFilter: const ColorFilter.mode(
                        AppColors.secondAccent,
                        BlendMode.srcIn,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: -(AppSpacing.space1 + 3.0),
                right: -(AppSpacing.space1 + 3.0),
                child: Container(
                  width: badgeSize,
                  height: badgeSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.orange500,
                    border: Border.all(
                      color: AppColors.surfaceWhite,
                      width: AppSpacing.space1,
                    ),
                    boxShadow: AppElevation.elevation1,
                  ),
                ),
              ),
            ],
          ),

          ResponsiveLayout.vGap(context, AppSpacing.space6),

          Text(
            AppConstants.appName,
            style: AppTypography.displayLg
                .copyWith(color: AppColors.textPrimary, letterSpacing: -0.7)
                .responsive(context),
            textAlign: TextAlign.center,
          ),

          ResponsiveLayout.vGap(context, AppSpacing.space2),

          Text(
            'Empowering Next-Gen Learning',
            style: AppTypography.bodyLg
                .copyWith(color: AppColors.textSecondary, letterSpacing: 0.4)
                .responsive(context),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStatusArea(
    BuildContext context, {
    required double availableWidth,
  }) {
    final trackWidth = math
        .min(288.0, math.max(180.0, availableWidth - 64.0))
        .toDouble();
    final trackHeight = ResponsiveLayout.size(
      context,
      AppSpacing.space2,
      min: 6.0,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Progress bar stays mounted and pauses cleanly at 33% on failure.
        Container(
          width: trackWidth,
          height: trackHeight,
          decoration: BoxDecoration(
            color: AppColors.borderVariant,
            borderRadius: BorderRadius.all(Radius.circular(AppRadius.xl2)),
          ),
          child: AnimatedBuilder(
            animation: _progressController,
            builder: (context, child) {
              return FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: _progressController.value.clamp(0.05, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.orange500,
                    borderRadius: BorderRadius.all(
                      Radius.circular(AppRadius.xl2),
                    ),
                    gradient: const LinearGradient(
                      colors: [AppColors.orange500, AppColors.orange600],
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        ResponsiveLayout.vGap(context, AppSpacing.space2),

        // Fixed-height slot prevents layout jump between status text & retry button.
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40.0),
          child: Center(
            child: _phase == _SplashPhase.failed
                ? _buildMinimalRetry(context)
                : AnimatedBuilder(
                    animation: _progressController,
                    builder: (context, child) {
                      final percentage = (_progressController.value * 100)
                          .round();
                      final label = switch (_phase) {
                        _SplashPhase.ready => 'READY',
                        _SplashPhase.checkingAuth =>
                          'LOADING ($percentage%)...',
                        _SplashPhase.connecting =>
                          'CONNECTING ($percentage%)...',
                        _SplashPhase.failed => 'Try again',
                      };

                      return Text(
                        label,
                        textAlign: TextAlign.center,
                        style: AppTypography.labelSm
                            .copyWith(
                              letterSpacing: 1.2,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            )
                            .responsive(context),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildMinimalRetry(BuildContext context) {
    final retryText = _lastFailure == SplashHealthStatus.noInternet
        ? 'Turn on internet · Try again'
        : 'Server error · Try again later';

    return InkWell(
      onTap: _handleRetry,
      borderRadius: BorderRadius.circular(20.0),
      child: Padding(
        padding: ResponsiveLayout.symmetric(
          context,
          horizontal: 12.0,
          vertical: 6.0,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                retryText,
                style: AppTypography.labelMdSemiBold
                    .copyWith(
                      color: AppColors.orange600,
                      fontWeight: FontWeight.w600,
                    )
                    .responsive(context),
              ),
              ResponsiveLayout.hGap(context, 4.0),
              Icon(
                Icons.refresh_rounded,
                size: ResponsiveLayout.size(context, 20.0, min: 18.0),
                color: AppColors.orange600,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: ResponsiveLayout.size(context, 6.0),
      children: [
        Text(
          'Kuta Learning',
          style: AppTypography.labelSm
              .copyWith(color: AppColors.textPrimary)
              .responsive(context),
        ),
        Container(
          width: AppSpacing.space1,
          height: AppSpacing.space1,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.textSecondary,
          ),
        ),
        Text(
          'v${AppConstants.appVersion}',
          style: AppTypography.labelSm
              .copyWith(color: AppColors.textSecondary)
              .responsive(context),
        ),
      ],
    );
  }
}
