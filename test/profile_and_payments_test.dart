import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kuta_grade/core/cache/cache_manager.dart';
import 'package:kuta_grade/core/constants/academic_stream.dart';
import 'package:kuta_grade/core/constants/grade_level.dart';
import 'package:kuta_grade/core/network/api_client.dart';
import 'package:kuta_grade/core/network/api_endpoints.dart';
import 'package:kuta_grade/features/authentication/bloc/auth_bloc.dart';
import 'package:kuta_grade/features/authentication/models/register_request.dart';
import 'package:kuta_grade/features/authentication/models/user_model.dart';
import 'package:kuta_grade/features/authentication/services/auth_service.dart';
import 'package:kuta_grade/features/payments/models/payment_models.dart';
import 'package:kuta_grade/features/payments/screens/payments_screen.dart';
import 'package:kuta_grade/features/payments/services/payment_service.dart';
import 'package:kuta_grade/features/profile/bloc/profile_bloc.dart';
import 'package:kuta_grade/features/profile/models/profile_model.dart';
import 'package:kuta_grade/features/profile/screens/edit_profile_screen.dart';
import 'package:kuta_grade/features/profile/screens/profile_screen.dart';
import 'package:kuta_grade/features/profile/services/profile_service.dart';
import 'package:kuta_grade/features/profile/widgets/profile_menu_list.dart';

class _FakeAuthService implements AuthService {
  String? requestedResetEmail;
  String? verifiedOtp;
  String? resetTokenUsed;
  String? resetNewPassword;

  @override
  Future<UserModel?> getCurrentUser() async => null;

  @override
  Future<UserModel> login({
    required String email,
    required String password,
  }) async =>
      const UserModel(id: 'u1', email: 'a@b.com', name: 'Student');

  @override
  Future<void> logout() async {}

  @override
  Future<UserModel> register(RegisterRequest request) async =>
      const UserModel(id: 'u1', email: 'a@b.com', name: 'Student');

  @override
  Future<void> requestPasswordReset(String email) async {
    requestedResetEmail = email;
  }

  @override
  Future<void> resetPassword({
    required String email,
    required String resetToken,
    required String newPassword,
  }) async {
    resetTokenUsed = resetToken;
    resetNewPassword = newPassword;
  }

  @override
  Future<UserModel> signInWithGoogle() async =>
      const UserModel(id: 'u1', email: 'a@b.com', name: 'Student');

  @override
  Future<UserModel> updateAcademicProfile({
    required GradeLevel gradeLevel,
    AcademicStream? stream,
  }) async =>
      UserModel(
        id: 'u1',
        email: 'a@b.com',
        name: 'Student',
        gradeLevel: gradeLevel,
        academicStream: stream,
      );

  @override
  Future<String> verifyOtp({
    required String email,
    required String otp,
  }) async {
    verifiedOtp = otp;
    return 'verified-reset-token';
  }
}

class _FakeProfileService implements ProfileService {
  ProfileModel current = const ProfileModel(
    userId: 'u1',
    fullName: 'Abebe Bikila',
    email: 'abebe@kuta.et',
    gradeLevel: GradeLevel.grade12,
    academicStream: AcademicStream.natural,
    schoolName: 'Menelik II Preparatory',
  );

  ProfileModel? lastUpdated;
  bool otpRequested = false;

  @override
  Future<ProfileModel> getCurrentProfile() async => current;

  @override
  Future<ProfileModel> updateProfile(ProfileModel profile) async {
    lastUpdated = profile;
    current = profile;
    return profile;
  }

  @override
  Future<String> requestChangePasswordOtp() async {
    otpRequested = true;
    return 'OTP sent';
  }

  @override
  Future<String> changePassword({
    required String currentPassword,
    required String newPassword,
    required String otp,
  }) async =>
      'Password updated';

  @override
  Future<void> clearCache() async {}
}

class _FakePaymentService extends PaymentService {
  ExamPurchaseScope? lastExamScope;
  List<String> lastSubjectIds = const [];
  int? lastYear;
  List<String> lastExamIds = const [];
  bool? lastIncludesShortNotes;
  bool? lastNotesAllSubjects;
  String? lastRedeemedCode;
  int yearsFetchCount = 0;

  @override
  Future<List<PaymentYearBundle>> getExamYears({
    int? gradeLevel,
    String? stream,
  }) async {
    yearsFetchCount++;
    return const [
      PaymentYearBundle(
        year: 2024,
        label: '2024 National Exams',
        price: 250,
        examCount: 6,
      ),
      PaymentYearBundle(
        year: 2023,
        label: '2023 National Exams',
        price: 200,
        examCount: 6,
        isUnlocked: true,
      ),
    ];
  }

  @override
  Future<List<PaymentSubjectOption>> getExamSubjects({
    int? gradeLevel,
    String? stream,
  }) async =>
      const [
        PaymentSubjectOption(
          id: 'sub-math',
          name: 'Mathematics',
          examCount: 8,
          price: 300,
          shortNotesPrice: 150,
        ),
        PaymentSubjectOption(
          id: 'sub-phys',
          name: 'Physics',
          examCount: 7,
          price: 280,
          shortNotesPrice: 140,
        ),
      ];

  @override
  Future<List<PaymentExamOption>> getExamsBySubject(
    String subjectId, {
    int? gradeLevel,
    String? stream,
  }) async =>
      const [
        PaymentExamOption(
          id: 'exam-2024-math',
          title: 'Grade 12 Mathematics 2024',
          year: 2024,
          price: 75,
        ),
      ];

  @override
  Future<ShortNotesPricingSummary> getShortNotesPricing({
    int? gradeLevel,
    String? stream,
  }) async =>
      const ShortNotesPricingSummary(
        allSubjectsPrice: 500,
        currency: 'ETB',
        subjects: [
          PaymentSubjectOption(
            id: 'sub-math',
            name: 'Mathematics',
            shortNotesPrice: 150,
          ),
        ],
      );

  @override
  Future<List<PurchaseRecord>> getExamPurchases() async => const [
        PurchaseRecord(
          id: 'p1',
          category: 'Exam Bundle',
          scope: 'YEAR',
          status: 'PENDING',
          amount: 250,
          includesExams: true,
          includesShortNotes: false,
          description: 'Year 2024 Bundle',
        ),
      ];

  @override
  Future<List<PurchaseRecord>> getShortNotesPurchases() async => const [];

  @override
  Future<PurchaseSubmitResult> createExamPurchase({
    required ExamPurchaseScope scope,
    List<String> examIds = const [],
    List<String> subjectIds = const [],
    int? year,
    int? gradeLevel,
    bool includesExams = true,
    bool includesShortNotes = false,
  }) async {
    lastExamScope = scope;
    lastSubjectIds = subjectIds;
    lastYear = year;
    lastExamIds = examIds;
    lastIncludesShortNotes = includesShortNotes;
    return const PurchaseSubmitResult(
      purchaseId: 'pur-123',
      status: 'PENDING',
      message: 'Purchase request created.',
    );
  }

  @override
  Future<PurchaseSubmitResult> createShortNotesPurchase({
    required bool allSubjects,
    List<String> subjectIds = const [],
    int? gradeLevel,
  }) async {
    lastNotesAllSubjects = allSubjects;
    lastSubjectIds = subjectIds;
    return const PurchaseSubmitResult(
      purchaseId: 'pur-notes-1',
      status: 'PENDING',
      message: 'Short Notes request created.',
    );
  }

  @override
  Future<RedeemKeyResult> redeemActivationKey(String code) async {
    lastRedeemedCode = code;
    return const RedeemKeyResult(
      message: 'School license activated.',
      schoolName: 'Menelik II Preparatory',
      summary: 'Grade 12 Natural Science Bundle',
    );
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CacheManager.instance.clearAll();
  });

  testWidgets(
    'ProfileScreen shows Edit Profile button, Activation Code card, and removes Payments button, Subscription & Points',
    (tester) async {
      final profileService = _FakeProfileService();
      final paymentService = _FakePaymentService();
      final authBloc = AuthBloc(_FakeAuthService());
      final profileBloc = ProfileBloc(profileService);
      String? pushedRoute;

      final router = GoRouter(
        initialLocation: '/profile',
        routes: [
          GoRoute(
            path: '/profile',
            builder: (_, _) => ProfileScreen(paymentService: paymentService),
          ),
          GoRoute(
            path: '/profile/edit',
            builder: (_, _) {
              pushedRoute = '/profile/edit';
              return const Scaffold(body: Text('Edit Target'));
            },
          ),
          GoRoute(
            path: '/payments',
            builder: (_, _) {
              pushedRoute = '/payments';
              return const Scaffold(body: Text('Payments Target'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: authBloc),
            BlocProvider.value(value: profileBloc),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Edit Profile'), findsOneWidget);
      expect(find.text('Payments'), findsNothing);

      // Subscription & points removed
      expect(find.text('Manage Subscription'), findsNothing);
      expect(find.text('TOTAL POINTS'), findsNothing);
      expect(find.text('GLOBAL RANK'), findsNothing);

      // Activation code card is directly visible on ProfileScreen and works
      expect(find.text('School Activation Code'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'KUTA-XXXX-XXXX'),
        'KUTA-9999-ABCD',
      );
      await tester.tap(find.text('Activate'));
      await tester.pumpAndSettle();
      expect(paymentService.lastRedeemedCode, 'KUTA-9999-ABCD');
      expect(find.text('School: Menelik II Preparatory'), findsOneWidget);

      // Tapping Edit Profile routes to /profile/edit
      await tester.tap(find.text('Edit Profile'));
      await tester.pumpAndSettle();
      expect(pushedRoute, '/profile/edit');
    },
  );

  testWidgets(
    'ProfileMenuList dropdowns expand to display Chapa, Help Center, and Privacy Policy',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProfileMenuList(),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Payment Methods'));
      await tester.pumpAndSettle();
      expect(find.text('Chapa Payment'), findsOneWidget);
      expect(find.text('Telebirr'), findsOneWidget);
      expect(find.text('Browse Payment Packages'), findsNothing);

      await tester.tap(find.text('Help Center'));
      await tester.pumpAndSettle();
      expect(find.text('School Activation Codes'), findsOneWidget);

      await tester.tap(find.text('Privacy Policy'));
      await tester.pumpAndSettle();
      expect(find.text('Information We Collect'), findsOneWidget);
    },
  );

  testWidgets(
    'EditProfileScreen omits Avatar URL & Kindergarten, saves name/grade, and runs 3-step password change',
    (tester) async {
      final profileService = _FakeProfileService();
      final authService = _FakeAuthService();
      final authBloc = AuthBloc(authService);
      final profileBloc = ProfileBloc(profileService)
        ..add(const ProfileLoadRequested());

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: authBloc),
            BlocProvider.value(value: profileBloc),
          ],
          child: const MaterialApp(
            home: EditProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('abebe@kuta.et'), findsWidgets);
      expect(find.text('Menelik II Preparatory'), findsOneWidget);
      expect(find.text('Kindergarten'), findsNothing);
      expect(find.text('Avatar URL (optional)'), findsNothing);

      // Verify 3-step auth-aligned password flow: Send OTP -> Verify OTP -> Set New Password
      await tester.ensureVisible(find.text('Change Password'));
      await tester.tap(find.text('Change Password'));
      await tester.pumpAndSettle();

      expect(find.text('Step 1 of 3: Verify Your Email'), findsOneWidget);

      await tester.ensureVisible(find.text('Send Verification Code'));
      await tester.tap(find.text('Send Verification Code'));
      await tester.pumpAndSettle();

      expect(authService.requestedResetEmail, 'abebe@kuta.et');
      expect(find.text('Step 2 of 3: Verify OTP Code'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Verification Code (OTP)'),
        '123456',
      );
      await tester.ensureVisible(find.text('Verify Code'));
      await tester.tap(find.text('Verify Code'));
      await tester.pumpAndSettle();

      expect(authService.verifiedOtp, '123456');
      expect(find.text('Step 3 of 3: Set New Password'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'New Password'),
        'NewPass123',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Confirm New Password'),
        'NewPass123',
      );
      await tester.ensureVisible(find.text('Update Password'));
      await tester.tap(find.text('Update Password'));
      await tester.pumpAndSettle();

      expect(authService.resetTokenUsed, 'verified-reset-token');
      expect(authService.resetNewPassword, 'NewPass123');
      expect(find.text('Password Updated'), findsOneWidget);

      // Now edit name & grade and save profile
      await tester.ensureVisible(find.widgetWithText(TextFormField, 'Abebe Bikila'));
      final nameField = find.widgetWithText(TextFormField, 'Abebe Bikila');
      await tester.enterText(nameField, 'Kebede Tadesse');
      await tester.ensureVisible(find.text('Grade 8'));
      await tester.tap(find.text('Grade 8'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Save Changes'));
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      // Confirm grade-change warning dialog
      expect(find.text('Change Grade or Stream?'), findsOneWidget);
      await tester.tap(find.text('Continue & Save'));
      await tester.pumpAndSettle();

      expect(profileService.lastUpdated?.fullName, 'Kebede Tadesse');
      expect(profileService.lastUpdated?.gradeLevel, GradeLevel.grade8);
      expect(profileService.lastUpdated?.academicStream, isNull);
    },
  );

  testWidgets(
    'PaymentsScreen shows read-only Academic Plan without Chapa banner, caches catalog, and force-reloads on purchase',
    (tester) async {
      final fakeService = _FakePaymentService();

      await tester.pumpWidget(
        MaterialApp(
          home: PaymentsScreen(paymentService: fakeService),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Powered by Chapa'), findsNothing);
      expect(find.text('Your Academic Plan'), findsOneWidget);
      expect(find.text('Grade 12 • Natural Science'), findsOneWidget);
      expect(fakeService.yearsFetchCount, 1);

      // Re-entering PaymentsScreen hits CacheManager (0 additional fetches)
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        MaterialApp(
          home: PaymentsScreen(paymentService: fakeService),
        ),
      );
      await tester.pumpAndSettle();
      expect(fakeService.yearsFetchCount, 1);

      // Select By Exam Year -> 2024 National Exams -> include Short Notes -> submit
      await tester.ensureVisible(find.text('By Exam Year'));
      await tester.tap(find.text('By Exam Year'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('2024 National Exams'));
      await tester.tap(find.text('2024 National Exams'));
      await tester.pumpAndSettle();

      final verticalScrollable = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      );
      await tester.scrollUntilVisible(
        find.text('Bundle Short Notes with Exams'),
        150,
        scrollable: verticalScrollable.first,
      );
      await tester.tap(find.text('Bundle Short Notes with Exams'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Pay 250 ETB via Chapa'),
        150,
        scrollable: verticalScrollable.first,
      );
      await tester.tap(find.text('Pay 250 ETB via Chapa'));
      await tester.pumpAndSettle();

      expect(fakeService.lastExamScope, ExamPurchaseScope.year);
      expect(fakeService.lastYear, 2024);
      expect(fakeService.lastIncludesShortNotes, isTrue);
      // Force reload ran after purchase submission
      expect(fakeService.yearsFetchCount, 2);

      // Switch to Short Notes tab
      await tester.tap(find.text('Short Notes').first);
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pay 500 ETB via Chapa'));
      await tester.pumpAndSettle();
      expect(fakeService.lastNotesAllSubjects, isTrue);

      // Switch to Code & History tab
      await tester.tap(find.text('Code & History'));
      await tester.pumpAndSettle();
      expect(find.text('Year 2024 Bundle'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'KUTA-XXXX-XXXX'),
        'KUTA-2026-ABCD',
      );
      await tester.ensureVisible(find.text('Activate School License'));
      await tester.tap(find.text('Activate School License'));
      await tester.pumpAndSettle();

      expect(fakeService.lastRedeemedCode, 'KUTA-2026-ABCD');
      expect(find.text('School: Menelik II Preparatory'), findsOneWidget);
      expect(find.text('School license activated.'), findsWidgets);
    },
  );

  test(
    'PaymentService serializes exam bundles, short notes, 409 conflicts, and key redemption',
    () async {
      final capturedRequests = <Map<String, dynamic>>[];
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            capturedRequests.add({
              'method': options.method,
              'path': options.path,
              'data': options.data,
            });
            if (options.path == '/national-exams/purchases' &&
                options.data is Map &&
                (options.data as Map)['scope'] == 'YEAR') {
              return handler.reject(
                DioException(
                  requestOptions: options,
                  response: Response(
                    requestOptions: options,
                    statusCode: 409,
                    data: {
                      'purchaseId': 'existing-99',
                      'message': 'Pending request already exists',
                    },
                  ),
                  type: DioExceptionType.badResponse,
                ),
              );
            }
            return handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 201,
                data: {'purchaseId': 'new-1', 'status': 'PENDING'},
              ),
            );
          },
        ),
      );

      final service = PaymentService(apiClient: ApiClient(customDio: dio));

      final allResult = await service.createExamPurchase(
        scope: ExamPurchaseScope.allSubjects,
        gradeLevel: 12,
        includesShortNotes: true,
      );
      expect(allResult.status, 'PENDING');
      expect(allResult.isConflictPending, isFalse);

      final conflictResult = await service.createExamPurchase(
        scope: ExamPurchaseScope.year,
        year: 2024,
        gradeLevel: 12,
      );
      expect(conflictResult.isConflictPending, isTrue);
      expect(conflictResult.purchaseId, 'existing-99');

      await service.createShortNotesPurchase(
        allSubjects: false,
        subjectIds: const ['sub-1'],
        gradeLevel: 12,
      );

      await service.redeemActivationKey('KUTA-1111-2222');

      expect(capturedRequests[0]['data'], {
        'scope': 'ALL_SUBJECTS',
        'allSubjects': true,
        'gradeLevel': 12,
        'includesExams': true,
        'includesShortNotes': true,
      });
      expect(capturedRequests[1]['data'], {
        'scope': 'YEAR',
        'year': 2024,
        'gradeLevel': 12,
        'includesExams': true,
        'includesShortNotes': false,
      });
      expect(capturedRequests[2]['data'], {
        'scope': 'SUBJECT',
        'subjectId': 'sub-1',
        'gradeLevel': 12,
      });
      expect(capturedRequests[3]['path'], '/student/redeem-key');
      expect(capturedRequests[3]['data'], {'code': 'KUTA-1111-2222'});
    },
  );

  test(
    'ApiEndpoints and ApiClient resolve API_BASE_URL and /uploads media paths from dotenv',
    () {
      dotenv.loadFromString(envString: 'API_BASE_URL=http://23.88.34.41/api');
      expect(ApiEndpoints.baseUrl, 'http://23.88.34.41/api');
      expect(ApiEndpoints.mediaBaseUrl, 'http://23.88.34.41/uploads/');
      expect(
        ApiEndpoints.resolveMediaUrl('/uploads/avatar.png'),
        'http://23.88.34.41/uploads/avatar.png',
      );
      expect(ApiClient().client.options.baseUrl, 'http://23.88.34.41/api');
    },
  );
}
