import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuta_grade/core/constants/academic_stream.dart';
import 'package:kuta_grade/core/constants/app_typography.dart';
import 'package:kuta_grade/core/constants/grade_level.dart';
import 'package:kuta_grade/features/authentication/bloc/academic_selection/academic_selection_bloc.dart';
import 'package:kuta_grade/features/authentication/bloc/auth_bloc.dart';
import 'package:kuta_grade/features/authentication/models/register_request.dart';
import 'package:kuta_grade/features/authentication/models/user_model.dart';
import 'package:kuta_grade/features/authentication/screens/forgot_password_screen.dart';
import 'package:kuta_grade/features/authentication/screens/grade_selection_screen.dart';
import 'package:kuta_grade/features/authentication/screens/login_screen.dart';
import 'package:kuta_grade/features/authentication/screens/otp_verification_screen.dart';
import 'package:kuta_grade/features/authentication/screens/register_screen.dart';
import 'package:kuta_grade/features/authentication/screens/reset_password_screen.dart';
import 'package:kuta_grade/features/authentication/services/auth_service.dart';
import 'package:kuta_grade/features/common/screens/onboarding_screen.dart';

class _FakeAuthService implements AuthService {
  @override
  Future<UserModel> signInWithGoogle() async {
    return UserModel(
      id: 'google-test-123',
      email: 'google@test.app',
      name: 'Google Test Student',
      gradeLevel: GradeLevel.grade6,
    );
  }

  @override
  Future<UserModel?> getCurrentUser() async => null;

  @override
  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    return UserModel(
      id: 'test-123',
      email: email,
      name: 'Test Student',
      gradeLevel: GradeLevel.grade6,
    );
  }

  @override
  Future<UserModel> register(RegisterRequest request) async {
    return UserModel(
      id: 'test-123',
      email: request.email,
      name: request.name,
      gradeLevel: request.gradeLevel ?? GradeLevel.grade6,
    );
  }

  @override
  Future<UserModel> updateAcademicProfile({
    required GradeLevel gradeLevel,
    AcademicStream? stream,
  }) async {
    return UserModel(
      id: 'test-123',
      email: 'student@kuta.app',
      name: 'Test Student',
      gradeLevel: gradeLevel,
      academicStream: stream,
    );
  }

  @override
  Future<void> requestPasswordReset(String email) async {}

  @override
  Future<String> verifyOtp({
    required String email,
    required String otp,
  }) async => 'fake-reset-token';

  @override
  Future<void> resetPassword({
    required String email,
    required String resetToken,
    required String newPassword,
  }) async {}

  @override
  Future<void> logout() async {}
}

/// Pumps [screen] at a logical size, optionally overriding the accessibility
/// text scale or simulating the virtual keyboard.
Future<void> _pumpAt(
  WidgetTester tester,
  Widget screen,
  Size size, {
  double textScale = 1.0,
  double keyboardInset = 0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) {
          final data = MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            viewInsets: EdgeInsets.only(bottom: keyboardInset),
          );
          return MediaQuery(data: data, child: screen);
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Widget _withAuthBloc(Widget child) {
  return BlocProvider<AuthBloc>(
    create: (_) => AuthBloc(_FakeAuthService()),
    child: child,
  );
}

Widget _gradeSelection() {
  return BlocProvider<AcademicSelectionBloc>(
    create: (_) => AcademicSelectionBloc(authService: _FakeAuthService()),
    child: const GradeSelectionScreen(),
  );
}

void main() {
  group('AppTypography responsive scale', () {
    Future<(double factor, double heading, double body, double label, double caption)>
        metricsFor(WidgetTester tester, Size size) async {
      late (double, double, double, double, double) metrics;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: size),
          child: Builder(
            builder: (context) {
              metrics = (
                AppTypography.scaleFactor(context),
                AppTypography.scaledFontSize(context, 32),
                AppTypography.scaledFontSize(context, 17),
                AppTypography.scaledFontSize(context, 14),
                AppTypography.scaledFontSize(context, 10),
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return metrics;
    }

    testWidgets('keeps standard phones at the 1.0x baseline', (tester) async {
      final metrics = await metricsFor(tester, const Size(390, 844));
      expect(metrics.$1, 1.0);
      expect(metrics.$2, 32.0);
      expect(metrics.$3, 17.0);
      expect(metrics.$4, 14.0);
      expect(metrics.$5, 10.0);
    });

    testWidgets('gently shrinks typography on compact phones', (tester) async {
      final se = await metricsFor(tester, const Size(375, 667));
      expect(se.$1, 0.92);
      expect(se.$2, closeTo(29.44, 0.001));
      expect(se.$3, closeTo(15.64, 0.001));
      // Labels keep a readable 13 dp floor.
      expect(se.$4, 13.0);
      // Microcopy keeps its designed size.
      expect(se.$5, 10.0);

      final small = await metricsFor(tester, const Size(320, 568));
      expect(small.$1, 0.88);
      expect(small.$2, closeTo(28.16, 0.001));
    });

    testWidgets('applies a modest, clamped upscale on tablets', (tester) async {
      final ipad = await metricsFor(tester, const Size(768, 1024));
      expect(ipad.$1, closeTo(1.1317, 0.001));
      expect(ipad.$2, closeTo(36.21, 0.05));

      final large = await metricsFor(tester, const Size(1024, 1366));
      expect(large.$1, closeTo(1.18, 0.001));
    });

    testWidgets('scales custom inline font sizes through the same helper', (
      tester,
    ) async {
      late TextStyle scaled;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(375, 667)),
          child: Builder(
            builder: (context) {
              scaled = AppTypography.displayLg
                  .copyWith(fontSize: 32)
                  .responsive(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(scaled.fontSize, closeTo(29.44, 0.001));
      // Font family and weight survive the scale.
      expect(scaled.fontFamily, AppTypography.fontFamilyPoppins);
      expect(scaled.fontWeight, FontWeight.w700);
    });
  });

  group('Onboarding responsiveness', () {
    testWidgets('fits an iPhone SE 375x667 without scrolling', (tester) async {
      await _pumpAt(
        tester,
        const OnboardingScreen(),
        const Size(375, 667),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Excel in Your Exams'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);

      // No scroll fallback should be needed on a normal portrait phone.
      expect(find.byType(SingleChildScrollView), findsNothing);

      // The CTA is fully on screen.
      final ctaBottom = tester.getBottomRight(find.text('Next')).dy;
      expect(ctaBottom, lessThanOrEqualTo(667));
    });

    testWidgets('fits a 320x568 compact phone without overflow', (tester) async {
      await _pumpAt(
        tester,
        const OnboardingScreen(),
        const Size(320, 568),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Excel in Your Exams'), findsOneWidget);
      expect(find.byType(SingleChildScrollView), findsNothing);
    });

    testWidgets('caps the illustration size on tablets', (tester) async {
      await _pumpAt(
        tester,
        const OnboardingScreen(),
        const Size(768, 1024),
      );

      expect(tester.takeException(), isNull);
      final images = find.byType(Image);
      expect(images, findsWidgets);
      for (var i = 0; i < images.evaluate().length; i++) {
        final imageSize = tester.getSize(images.at(i));
        expect(imageSize.width, lessThanOrEqualTo(360.0));
        expect(imageSize.height, lessThanOrEqualTo(360.0));
      }
    });

    testWidgets('uses a scroll fallback for large accessibility text', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        const OnboardingScreen(),
        const Size(375, 667),
        textScale: 2.0,
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
    });

    testWidgets('uses a scroll fallback in landscape', (tester) async {
      await _pumpAt(
        tester,
        const OnboardingScreen(),
        const Size(667, 375),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
    });
  });

  group('Authentication screens stay overflow-free', () {
    final screens = <String, Widget Function()>{
      'login': () => _withAuthBloc(const LoginScreen()),
      'register': () => _withAuthBloc(const RegisterScreen()),
      'forgot password': () => _withAuthBloc(const ForgotPasswordScreen()),
      'otp verification': () => _withAuthBloc(
            const OtpVerificationScreen(email: 'student@example.com'),
          ),
      'reset password': () => _withAuthBloc(
            const ResetPasswordScreen(
              email: 'student@example.com',
              resetToken: 'token',
            ),
          ),
      'grade selection': _gradeSelection,
    };

    const sizes = <String, Size>{
      'iPhone SE 375x667': Size(375, 667),
      'compact 320x568': Size(320, 568),
      'iPad 768x1024': Size(768, 1024),
      'landscape 667x375': Size(667, 375),
    };

    for (final sizeEntry in sizes.entries) {
      for (final screenEntry in screens.entries) {
        testWidgets(
          '${screenEntry.key} renders at ${sizeEntry.key}',
          (tester) async {
            await _pumpAt(tester, screenEntry.value(), sizeEntry.value);
            expect(
              tester.takeException(),
              isNull,
              reason: '${screenEntry.key} overflowed at ${sizeEntry.key}',
            );
          },
        );
      }
    }

    const shortenedSizes = <String, Size>{
      'iPhone SE 375x667': Size(375, 667),
      'compact 320x568': Size(320, 568),
    };

    for (final sizeEntry in shortenedSizes.entries) {
      for (final screenEntry in screens.entries) {
        testWidgets(
          '${screenEntry.key} survives 2x text at ${sizeEntry.key}',
          (tester) async {
            await _pumpAt(
              tester,
              screenEntry.value(),
              sizeEntry.value,
              textScale: 2.0,
            );
            expect(
              tester.takeException(),
              isNull,
              reason:
                  '${screenEntry.key} overflowed at 2x text on ${sizeEntry.key}',
            );
          },
        );
      }
    }

    testWidgets('login scrolls when the keyboard is open', (tester) async {
      await _pumpAt(
        tester,
        _withAuthBloc(const LoginScreen()),
        const Size(375, 667),
        keyboardInset: 300,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Login'), findsOneWidget);
    });

    testWidgets('register scrolls when the keyboard is open', (tester) async {
      await _pumpAt(
        tester,
        _withAuthBloc(const RegisterScreen()),
        const Size(320, 568),
        keyboardInset: 260,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Sign Up'), findsOneWidget);
    });

    testWidgets('OTP boxes fit a 320 dp wide screen', (tester) async {
      await _pumpAt(
        tester,
        _withAuthBloc(
          const OtpVerificationScreen(email: 'student@example.com'),
        ),
        const Size(320, 568),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(TextFormField), findsNWidgets(6));

      final firstBox = tester.getSize(find.byType(TextFormField).first);
      expect(firstBox.height, greaterThanOrEqualTo(44.0));
    });

    testWidgets('tablet forms are constrained instead of edge-to-edge', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        _withAuthBloc(const LoginScreen()),
        const Size(768, 1024),
      );

      expect(tester.takeException(), isNull);
      final fieldWidth = tester.getSize(find.byType(TextFormField).first).width;
      expect(fieldWidth, lessThanOrEqualTo(460.0));
    });

    testWidgets('auth screens survive 2x accessibility text on a small phone', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        _withAuthBloc(const LoginScreen()),
        const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Welcome Back'), findsOneWidget);
    });
  });
}
