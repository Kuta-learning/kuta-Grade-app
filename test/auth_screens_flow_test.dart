import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kuta_grade/core/constants/academic_stream.dart';
import 'package:kuta_grade/core/constants/grade_level.dart';
import 'package:kuta_grade/core/router/route_names.dart';
import 'package:kuta_grade/core/storage/shared_prefs_storage.dart';
import 'package:kuta_grade/core/storage/storage_keys.dart';
import 'package:kuta_grade/features/authentication/bloc/academic_selection/academic_selection_bloc.dart';
import 'package:kuta_grade/features/authentication/bloc/auth_bloc.dart';
import 'package:kuta_grade/features/authentication/models/register_request.dart';
import 'package:kuta_grade/features/authentication/models/user_model.dart';
import 'package:kuta_grade/features/authentication/screens/forgot_password_screen.dart';
import 'package:kuta_grade/features/authentication/screens/grade_selection_screen.dart';
import 'package:kuta_grade/features/authentication/screens/login_screen.dart';
import 'package:kuta_grade/features/authentication/screens/otp_verification_screen.dart';
import 'package:kuta_grade/features/authentication/screens/reset_password_screen.dart';
import 'package:kuta_grade/features/authentication/services/auth_service.dart';

class _FlowFakeAuthService implements AuthService {
  String? lastLoginEmail;
  String? lastResetRequestEmail;
  String? lastOtpEmail;
  String? lastOtpCode;
  String? lastResetToken;
  String? lastResetPassword;
  bool failLogin = false;
  bool googleCalled = false;
  bool logoutCalled = false;

  @override
  Future<UserModel?> getCurrentUser() async => null;

  @override
  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    lastLoginEmail = email;
    if (failLogin) {
      throw const AuthException('Invalid credentials');
    }
    const user = UserModel(
      id: 'stu-1',
      email: 'student@kuta.app',
      name: 'Student',
      gradeLevel: GradeLevel.grade12,
      academicStream: AcademicStream.natural,
      onboardingCompleted: true,
    );
    final storage = await SharedPrefsStorage.getInstance();
    await storage.setBool(StorageKeys.hasSeenOnboarding, value: true);
    await storage.setString(StorageKeys.authToken, 'jwt-login');
    await storage.setString(StorageKeys.authUser, user.toJsonString());
    await storage.setBool(StorageKeys.hasSelectedGrade, value: true);
    return user;
  }

  @override
  Future<UserModel> signInWithGoogle() async {
    googleCalled = true;
    const user = UserModel(
      id: 'g-1',
      email: 'google@kuta.app',
      name: 'Google Student',
      gradeLevel: GradeLevel.grade12,
      onboardingCompleted: true,
    );
    final storage = await SharedPrefsStorage.getInstance();
    await storage.setBool(StorageKeys.hasSeenOnboarding, value: true);
    await storage.setString(StorageKeys.authToken, 'jwt-google');
    await storage.setString(StorageKeys.authUser, user.toJsonString());
    await storage.setBool(StorageKeys.hasSelectedGrade, value: true);
    return user;
  }

  @override
  Future<UserModel> register(RegisterRequest request) async => UserModel(
    id: 'r-1',
    email: request.email,
    name: request.name,
  );

  @override
  Future<UserModel> updateAcademicProfile({
    required GradeLevel gradeLevel,
    AcademicStream? stream,
  }) async {
    return UserModel(
      id: 'r-1',
      email: 'student@kuta.app',
      name: 'Student',
      gradeLevel: gradeLevel,
      academicStream: stream,
      onboardingCompleted: true,
    );
  }

  @override
  Future<void> requestPasswordReset(String email) async {
    lastResetRequestEmail = email;
  }

  @override
  Future<String> verifyOtp({
    required String email,
    required String otp,
  }) async {
    lastOtpEmail = email;
    lastOtpCode = otp;
    return 'reset-tok-99';
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String resetToken,
    required String newPassword,
  }) async {
    lastResetToken = resetToken;
    lastResetPassword = newPassword;
  }

  @override
  Future<void> logout() async {
    logoutCalled = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FlowFakeAuthService fakeAuth;
  late AuthBloc authBloc;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SharedPrefsStorage.resetForTesting();
    await SharedPrefsStorage.getInstance();
    fakeAuth = _FlowFakeAuthService();
    authBloc = AuthBloc(fakeAuth);
  });

  tearDown(() async {
    await authBloc.close();
  });

  Widget buildApp(String initialLocation) {
    final router = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: RouteNames.login,
          builder: (_, state) => LoginScreen(
            prefillEmail: state.uri.queryParameters['email'],
            isJustRegistered:
                state.uri.queryParameters['registered'] == 'true',
          ),
        ),
        GoRoute(
          path: RouteNames.forgotPassword,
          builder: (_, _) => const ForgotPasswordScreen(),
        ),
        GoRoute(
          path: RouteNames.otpVerification,
          builder: (_, state) => OtpVerificationScreen(
            email: state.uri.queryParameters['email'] ?? '',
          ),
        ),
        GoRoute(
          path: RouteNames.resetPassword,
          builder: (_, state) => ResetPasswordScreen(
            email: state.uri.queryParameters['email'] ?? '',
            resetToken: state.uri.queryParameters['token'] ?? '',
          ),
        ),
        GoRoute(
          path: RouteNames.gradeSelection,
          builder: (_, _) => BlocProvider(
            create: (_) => AcademicSelectionBloc(
              authService: fakeAuth,
              authBloc: authBloc,
            ),
            child: const GradeSelectionScreen(),
          ),
        ),
        GoRoute(
          path: RouteNames.grade12MatricExam,
          builder: (_, _) => const Scaffold(body: Text('Grade12Dashboard')),
        ),
      ],
    );

    return BlocProvider<AuthBloc>.value(
      value: authBloc,
      child: MaterialApp.router(routerConfig: router),
    );
  }

  group('LoginScreen flows', () {
    void usePhoneViewport(WidgetTester tester) {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    }

    testWidgets('sanitizes email and navigates to dashboard on success', (
      tester,
    ) async {
      usePhoneViewport(tester);
      await tester.pumpWidget(buildApp(RouteNames.login));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).at(0),
        '  STUDENT@Kuta.APP ',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'Password1');
      await tester.ensureVisible(find.text('Login'));
      await tester.tap(find.text('Login'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(fakeAuth.lastLoginEmail, 'student@kuta.app');
      expect(find.text('Grade12Dashboard'), findsOneWidget);
    });

    testWidgets('shows AuthFailure snackbar on bad credentials', (tester) async {
      usePhoneViewport(tester);
      fakeAuth.failLogin = true;
      await tester.pumpWidget(buildApp(RouteNames.login));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'student@kuta.app');
      await tester.enterText(find.byType(TextFormField).at(1), 'Password1');
      await tester.ensureVisible(find.text('Login'));
      await tester.tap(find.text('Login'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Invalid credentials'), findsOneWidget);
    });

    testWidgets('supports Sign in with Google button', (tester) async {
      usePhoneViewport(tester);
      await tester.pumpWidget(buildApp(RouteNames.login));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Sign in with Google'));
      await tester.tap(find.text('Sign in with Google'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(fakeAuth.googleCalled, isTrue);
      expect(find.text('Grade12Dashboard'), findsOneWidget);
    });
  });

  group('Password recovery E2E UI flow', () {
    testWidgets('ForgotPassword -> OTP -> ResetPassword -> Login', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(buildApp(RouteNames.forgotPassword));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).first,
        '  Abebe@Kuta.APP ',
      );
      await tester.ensureVisible(find.text('Send Instructions'));
      await tester.tap(find.text('Send Instructions'));
      await tester.pumpAndSettle();
      expect(fakeAuth.lastResetRequestEmail, 'abebe@kuta.app');
      expect(find.text('Enter Verification Code'), findsOneWidget);

      // Wait briefly if needed and paste 6-digit OTP into first box
      await tester.enterText(find.byType(TextFormField).first, '654321');
      await tester.pumpAndSettle();

      expect(fakeAuth.lastOtpEmail, 'abebe@kuta.app');
      expect(fakeAuth.lastOtpCode, '654321');
      expect(find.text('Create New Password'), findsOneWidget);

      // Weak password (missing number) fails validation
      await tester.enterText(find.byType(TextFormField).at(0), 'onlyletters');
      await tester.enterText(find.byType(TextFormField).at(1), 'onlyletters');
      await tester.ensureVisible(find.text('Reset Password'));
      await tester.tap(find.text('Reset Password'));
      await tester.pumpAndSettle();
      expect(
        find.text('Password must contain at least one number'),
        findsOneWidget,
      );

      // Strong matching password succeeds and returns to Login
      await tester.enterText(find.byType(TextFormField).at(0), 'NewPass123');
      await tester.enterText(find.byType(TextFormField).at(1), 'NewPass123');
      await tester.ensureVisible(find.text('Reset Password'));
      await tester.tap(find.text('Reset Password'));
      await tester.pumpAndSettle();

      expect(fakeAuth.lastResetToken, 'reset-tok-99');
      expect(fakeAuth.lastResetPassword, 'NewPass123');
      expect(find.text('Welcome Back'), findsOneWidget);
    });
  });

  group('GradeSelectionScreen completion keeps session', () {
    testWidgets('enters dashboard directly without logging out', (
      tester,
    ) async {
      await tester.pumpWidget(buildApp(RouteNames.gradeSelection));
      await tester.pumpAndSettle();

      // Step 1 (Grade 12 default) -> Step 2
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Step 2 (Natural default) -> Enter Dashboard
      await tester.tap(find.text('Enter Dashboard'));
      await tester.pumpAndSettle();

      expect(fakeAuth.logoutCalled, isFalse);
      expect(find.text('Grade12Dashboard'), findsOneWidget);
    });
  });
}
