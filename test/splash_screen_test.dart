import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kuta_grade/core/constants/grade_level.dart';
import 'package:kuta_grade/core/network/api_endpoints.dart';
import 'package:kuta_grade/core/router/route_names.dart';
import 'package:kuta_grade/core/storage/shared_prefs_storage.dart';
import 'package:kuta_grade/core/storage/storage_keys.dart';
import 'package:kuta_grade/features/authentication/models/user_model.dart';
import 'package:kuta_grade/features/common/screens/splash_screen.dart';

class _HealthAdapter implements HttpClientAdapter {
  final int Function(RequestOptions options)? statusFor;
  final int statusCode;
  final bool shouldThrow;

  _HealthAdapter({
    this.statusCode = 200,
    this.shouldThrow = false,
    this.statusFor,
  });

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (shouldThrow) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        message: 'Network down',
      );
    }
    final code = statusFor?.call(options) ?? statusCode;
    return ResponseBody.fromString(
      jsonEncode({'status': code < 500 ? 'ok' : 'down'}),
      code,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SharedPrefsStorage.resetForTesting();
  });

  group('SplashScreen.defaultHealthCheck', () {
    test('returns true on 200 response', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://example.com/api'));
      dio.httpClientAdapter = _HealthAdapter(statusCode: 200);

      final alive = await SplashScreen.defaultHealthCheck(dio: dio);
      expect(alive, isTrue);
    });

    test('falls back to /auth/me and returns true on 401 when /health returns 404', () async {
      final requestedPaths = <String>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://example.com/api'));
      dio.httpClientAdapter = _HealthAdapter(
        statusFor: (options) {
          requestedPaths.add(options.path);
          return options.path == ApiEndpoints.health ? 404 : 401;
        },
      );

      final alive = await SplashScreen.defaultHealthCheck(dio: dio);
      expect(alive, isTrue);
      expect(requestedPaths, [ApiEndpoints.health, ApiEndpoints.me]);
    });

    test('returns serverError on 503 response', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://example.com/api'));
      dio.httpClientAdapter = _HealthAdapter(statusCode: 503);

      final status = await SplashScreen.checkServerHealth(dio: dio);
      expect(status, SplashHealthStatus.serverError);
      expect(await SplashScreen.defaultHealthCheck(dio: dio), isFalse);
    });

    test('returns noInternet on connection error', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://example.com/api'));
      dio.httpClientAdapter = _HealthAdapter(shouldThrow: true);

      final status = await SplashScreen.checkServerHealth(dio: dio);
      expect(status, SplashHealthStatus.noInternet);
      expect(await SplashScreen.defaultHealthCheck(dio: dio), isFalse);
    });
  });

  group('SplashScreen connectivity & navigation flow', () {
    Widget buildRouterApp({
      Future<bool> Function()? healthCheck,
      Future<SplashHealthStatus> Function()? healthStatusCheck,
    }) {
      final router = GoRouter(
        initialLocation: RouteNames.splash,
        routes: [
          GoRoute(
            path: RouteNames.splash,
            builder: (_, _) => SplashScreen(
              healthCheck: healthCheck,
              healthStatusCheck: healthStatusCheck,
              minimumDuration: const Duration(milliseconds: 50),
            ),
          ),
          GoRoute(
            path: RouteNames.onboarding,
            builder: (_, _) => const Scaffold(body: Text('OnboardingRoute')),
          ),
          GoRoute(
            path: RouteNames.register,
            builder: (_, _) => const Scaffold(body: Text('RegisterRoute')),
          ),
          GoRoute(
            path: RouteNames.grade12MatricExam,
            builder: (_, _) => const Scaffold(body: Text('DashboardRoute')),
          ),
        ],
      );

      return MaterialApp.router(routerConfig: router);
    }

    testWidgets('holds at 33% while health check is pending', (tester) async {
      final completer = Completer<bool>();
      await tester.pumpWidget(
        buildRouterApp(healthCheck: () => completer.future),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('CONNECTING (33%)...'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);

      completer.complete(true);
      await tester.pumpAndSettle();

      expect(find.text('OnboardingRoute'), findsOneWidget);
    });

    testWidgets('navigates to onboarding when health check succeeds on fresh install', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildRouterApp(healthCheck: () async => true),
      );
      await tester.pumpAndSettle();

      expect(find.text('OnboardingRoute'), findsOneWidget);
    });

    testWidgets('navigates to dashboard when health check succeeds and session is active', (
      tester,
    ) async {
      final storage = await SharedPrefsStorage.getInstance();
      await storage.setBool(StorageKeys.hasSeenOnboarding, value: true);
      await storage.setString(StorageKeys.authToken, 'jwt-123');
      const user = UserModel(
        id: 'u1',
        email: 'student@kuta.app',
        name: 'Abebe',
        gradeLevel: GradeLevel.grade12,
        onboardingCompleted: true,
      );
      await storage.setString(StorageKeys.authUser, user.toJsonString());
      await storage.setBool(StorageKeys.hasSelectedGrade, value: true);

      await tester.pumpWidget(
        buildRouterApp(healthCheck: () async => true),
      );
      await tester.pumpAndSettle();

      expect(find.text('DashboardRoute'), findsOneWidget);
    });

    testWidgets('shows Turn on internet · Try again when offline', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildRouterApp(
          healthStatusCheck: () async => SplashHealthStatus.noInternet,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Turn on internet · Try again'), findsOneWidget);
      expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
    });

    testWidgets('shows minimal Server error retry text on failure and retries without fading hero', (
      tester,
    ) async {
      var alive = false;
      await tester.pumpWidget(
        buildRouterApp(healthCheck: () async => alive),
      );
      await tester.pumpAndSettle();

      // Minimal retry UI: no bulky card/paragraph copy.
      expect(find.text('Server error · Try again later'), findsOneWidget);
      expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
      expect(find.text('Server Unreachable'), findsNothing);

      alive = true;
      await tester.tap(find.text('Server error · Try again later'));
      await tester.pump();

      // Hero stays at full opacity during retry (never redraws from 0).
      final heroFade = tester.widget<FadeTransition>(
        find.byType(FadeTransition).first,
      );
      expect(heroFade.opacity.value, 1.0);

      await tester.pumpAndSettle();
      expect(find.text('OnboardingRoute'), findsOneWidget);
    });

    const sizes = <String, Size>{
      'compact 320x568': Size(320, 568),
      'iPhone SE 375x667': Size(375, 667),
      'landscape 667x375': Size(667, 375),
      'iPad 768x1024': Size(768, 1024),
    };

    for (final entry in sizes.entries) {
      testWidgets('retry UI renders overflow-free at ${entry.key}', (
        tester,
      ) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
        });

        await tester.pumpWidget(
          buildRouterApp(
            healthStatusCheck: () async => SplashHealthStatus.noInternet,
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Turn on internet · Try again'), findsOneWidget);
        expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
      });
    }
  });
}
