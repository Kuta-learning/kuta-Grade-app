import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kuta_grade/core/cache/cache_manager.dart';
import 'package:kuta_grade/core/constants/academic_stream.dart';
import 'package:kuta_grade/core/constants/grade_level.dart';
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
import 'package:kuta_grade/features/profile/widgets/profile_header_card.dart';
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

  @override
  Future<ProfileModel> getCurrentProfile() async => current;

  @override
  Future<ProfileModel> updateProfile(ProfileModel profile) async {
    lastUpdated = profile;
    current = profile;
    return profile;
  }

  @override
  Future<String> requestChangePasswordOtp() async => 'OTP sent';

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

class _FailingProfileService extends _FakeProfileService {
  @override
  Future<ProfileModel> getCurrentProfile() async {
    throw const ProfileException(
      'Failed to load your profile. Please check your internet connection and try again.',
    );
  }
}

class _FakePaymentService extends PaymentService {
  String? lastRedeemedCode;

  @override
  Future<List<PaymentYearBundle>> getExamYears({
    int? gradeLevel,
    String? stream,
  }) async =>
      const [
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
  }) async =>
      const PurchaseSubmitResult(
        purchaseId: 'pur-123',
        status: 'PENDING',
        message: 'Purchase request created.',
      );

  @override
  Future<PurchaseSubmitResult> createShortNotesPurchase({
    required bool allSubjects,
    List<String> subjectIds = const [],
    int? gradeLevel,
  }) async =>
      const PurchaseSubmitResult(
        purchaseId: 'pur-notes-1',
        status: 'PENDING',
        message: 'Short Notes request created.',
      );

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

class _FailingPaymentService extends _FakePaymentService {
  @override
  Future<List<PaymentYearBundle>> getExamYears({
    int? gradeLevel,
    String? stream,
  }) async {
    throw const PaymentException(
      'Unable to connect to the payments server. Please check your network connection and try again.',
    );
  }
}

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

Widget _profileScreen({
  ProfileService? profileService,
  PaymentService? paymentService,
}) {
  return MultiBlocProvider(
    providers: [
      BlocProvider<AuthBloc>(create: (_) => AuthBloc(_FakeAuthService())),
      BlocProvider<ProfileBloc>(
        create: (_) => ProfileBloc(profileService ?? _FakeProfileService()),
      ),
    ],
    child: ProfileScreen(
      paymentService: paymentService ?? _FakePaymentService(),
    ),
  );
}

Widget _editProfileScreen() {
  final authBloc = AuthBloc(_FakeAuthService());
  final profileBloc = ProfileBloc(_FakeProfileService())
    ..add(const ProfileLoadRequested());
  return MultiBlocProvider(
    providers: [
      BlocProvider<AuthBloc>.value(value: authBloc),
      BlocProvider<ProfileBloc>.value(value: profileBloc),
    ],
    child: const EditProfileScreen(),
  );
}

Widget _paymentsScreen({
  int initialTabIndex = 0,
  PaymentService? paymentService,
}) {
  return PaymentsScreen(
    paymentService: paymentService ?? _FakePaymentService(),
    initialTabIndex: initialTabIndex,
  );
}

Widget _profileMenuScreen() {
  return const Scaffold(
    body: SingleChildScrollView(
      padding: EdgeInsets.all(16),
      child: ProfileMenuList(),
    ),
  );
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CacheManager.instance.clearAll();
  });

  const sizes = <String, Size>{
    'iPhone SE 375x667': Size(375, 667),
    'compact 320x568': Size(320, 568),
    'iPad 768x1024': Size(768, 1024),
    'landscape 667x375': Size(667, 375),
  };

  const shortSizes = <String, Size>{
    'iPhone SE 375x667': Size(375, 667),
    'compact 320x568': Size(320, 568),
  };

  group('Profile screens responsiveness', () {
    for (final sizeEntry in sizes.entries) {
      testWidgets(
        'ProfileScreen renders at ${sizeEntry.key}',
        (tester) async {
          await _pumpAt(tester, _profileScreen(), sizeEntry.value);
          expect(tester.takeException(), isNull);
          expect(find.text('Kuta Learning'), findsOneWidget);
          expect(find.text('Edit Profile'), findsOneWidget);
          expect(find.text('Payments'), findsOneWidget);
          expect(find.text('School Activation Code'), findsOneWidget);
          expect(find.text('Logout'), findsOneWidget);
        },
      );

      testWidgets(
        'EditProfileScreen renders at ${sizeEntry.key}',
        (tester) async {
          await _pumpAt(tester, _editProfileScreen(), sizeEntry.value);
          expect(tester.takeException(), isNull);
          expect(find.text('Edit Profile'), findsOneWidget);
          expect(find.text('Student Information'), findsOneWidget);
          expect(find.text('Change Password'), findsOneWidget);
          expect(find.text('Save Changes'), findsOneWidget);
          expect(find.text('abebe@kuta.et'), findsWidgets);
        },
      );
    }

    for (final sizeEntry in shortSizes.entries) {
      testWidgets(
        'ProfileScreen survives 2x text at ${sizeEntry.key}',
        (tester) async {
          await _pumpAt(
            tester,
            _profileScreen(),
            sizeEntry.value,
            textScale: 2.0,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('School Activation Code'), findsOneWidget);
          expect(find.text('Activate'), findsOneWidget);
        },
      );

      testWidgets(
        'EditProfileScreen survives 2x text at ${sizeEntry.key}',
        (tester) async {
          await _pumpAt(
            tester,
            _editProfileScreen(),
            sizeEntry.value,
            textScale: 2.0,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Student Information'), findsOneWidget);
          expect(find.text('Save Changes'), findsOneWidget);
          expect(find.text('Change Password'), findsOneWidget);
        },
      );

      testWidgets(
        'ProfileMenuList dropdowns survive 2x text at ${sizeEntry.key}',
        (tester) async {
          await _pumpAt(
            tester,
            _profileMenuScreen(),
            sizeEntry.value,
            textScale: 2.0,
          );
          expect(tester.takeException(), isNull);

          final menus = <String, String>{
            'Payment Methods': 'Chapa Payment',
            'Help Center': 'School Activation Codes',
            'Privacy Policy': 'Information We Collect',
          };
          for (final entry in menus.entries) {
            await tester.ensureVisible(find.text(entry.key));
            await tester.tap(find.text(entry.key));
            await tester.pumpAndSettle();
            expect(
              tester.takeException(),
              isNull,
              reason: '${entry.key} dropdown overflowed',
            );
            expect(find.text(entry.value), findsOneWidget);
          }
        },
      );
    }

    testWidgets('ProfileScreen error state fits 2x text at 320', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        _profileScreen(profileService: _FailingProfileService()),
        const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Unable to load profile'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
    });

    testWidgets(
      'EditProfile password stages stay overflow-free at 320 with 2x text',
      (tester) async {
        await _pumpAt(
          tester,
          _editProfileScreen(),
          const Size(320, 568),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('Change Password'));
        await tester.tap(find.text('Change Password'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Step 1 of 3: Verify Your Email'), findsOneWidget);

        await tester.ensureVisible(find.text('Send Verification Code'));
        await tester.tap(find.text('Send Verification Code'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Step 2 of 3: Verify OTP Code'), findsOneWidget);

        // Let the 'Code Sent' SnackBar dismiss so it does not cover the button.
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Verification Code (OTP)'),
          '123456',
        );
        await tester.ensureVisible(find.text('Verify Code'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Verify Code'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Step 3 of 3: Set New Password'), findsOneWidget);
        expect(find.text('Update Password'), findsOneWidget);
      },
    );

    testWidgets('Profile actions keep accessible touch targets at 320', (
      tester,
    ) async {
      await _pumpAt(tester, _profileScreen(), const Size(320, 568));
      expect(tester.takeException(), isNull);

      final editButton = find
          .ancestor(of: find.text('Edit Profile'), matching: find.byType(InkWell))
          .first;
      final paymentsButton = find
          .ancestor(of: find.text('Payments'), matching: find.byType(InkWell))
          .first;
      final activateButton = find.widgetWithText(ElevatedButton, 'Activate');
      final logoutButton = find
          .ancestor(of: find.text('Logout'), matching: find.byType(InkWell))
          .first;

      expect(tester.getSize(editButton).height, greaterThanOrEqualTo(48.0));
      expect(tester.getSize(paymentsButton).height, greaterThanOrEqualTo(48.0));
      expect(tester.getSize(activateButton).height, greaterThanOrEqualTo(48.0));
      expect(tester.getSize(logoutButton).height, greaterThanOrEqualTo(48.0));
    });

    testWidgets('EditProfile chips and buttons keep accessible targets at 320', (
      tester,
    ) async {
      await _pumpAt(tester, _editProfileScreen(), const Size(320, 568));
      expect(tester.takeException(), isNull);

      final chip = find
          .ancestor(of: find.text('Grade 8'), matching: find.byType(InkWell))
          .first;
      final saveButton = find.widgetWithText(ElevatedButton, 'Save Changes');
      expect(tester.getSize(chip).height, greaterThanOrEqualTo(44.0));
      expect(tester.getSize(saveButton).height, greaterThanOrEqualTo(48.0));
    });

    testWidgets('ProfileScreen scrolls with keyboard inset at 375x667', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        _profileScreen(),
        const Size(375, 667),
        keyboardInset: 300,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Edit Profile'), findsOneWidget);
    });

    testWidgets('EditProfileScreen scrolls with keyboard inset at 320x568', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        _editProfileScreen(),
        const Size(320, 568),
        keyboardInset: 260,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Student Information'), findsOneWidget);
    });

    testWidgets('Profile content is width-capped on tablets', (tester) async {
      await _pumpAt(tester, _profileScreen(), const Size(768, 1024));
      expect(tester.takeException(), isNull);
      final width = tester.getSize(find.byType(ProfileHeaderCard)).width;
      expect(width, lessThanOrEqualTo(560.0));
      expect(width, greaterThan(450.0));
    });

    testWidgets('EditProfile content is width-capped on tablets', (
      tester,
    ) async {
      await _pumpAt(tester, _editProfileScreen(), const Size(768, 1024));
      expect(tester.takeException(), isNull);
      final width = tester.getSize(find.byType(TextFormField).first).width;
      expect(width, lessThanOrEqualTo(560.0));
      expect(width, greaterThan(400.0));
    });
  });

  group('Payments screens responsiveness', () {
    const tabLabels = <int, String>{
      0: 'Exam Bundles',
      1: 'Short Notes',
      2: 'Code & History',
    };

    for (final sizeEntry in sizes.entries) {
      for (final tabEntry in tabLabels.entries) {
        testWidgets(
          'PaymentsScreen tab ${tabEntry.key} renders at ${sizeEntry.key}',
          (tester) async {
            await _pumpAt(
              tester,
              _paymentsScreen(initialTabIndex: tabEntry.key),
              sizeEntry.value,
            );
            expect(
              tester.takeException(),
              isNull,
              reason:
                  'Payments tab ${tabEntry.key} overflowed at ${sizeEntry.key}',
            );
            expect(find.text('Payments & Bundles'), findsOneWidget);
            expect(find.text(tabEntry.value), findsOneWidget);
          },
        );
      }
    }

    for (final sizeEntry in shortSizes.entries) {
      for (final tabEntry in tabLabels.entries) {
        testWidgets(
          'PaymentsScreen tab ${tabEntry.key} survives 2x text at ${sizeEntry.key}',
          (tester) async {
            await _pumpAt(
              tester,
              _paymentsScreen(initialTabIndex: tabEntry.key),
              sizeEntry.value,
              textScale: 2.0,
            );
            expect(
              tester.takeException(),
              isNull,
              reason:
                  'Payments tab ${tabEntry.key} overflowed at 2x text on ${sizeEntry.key}',
            );
          },
        );
      }
    }

    testWidgets(
      'Payments exam scopes stay overflow-free at 320 with 2x text',
      (tester) async {
        await _pumpAt(
          tester,
          _paymentsScreen(),
          const Size(320, 568),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);

        final scopes = <String, String>{
          'By Subject(s)': 'Select Subjects (All Years Included)',
          'By Exam Year': 'Select Exam Year (All Subjects)',
          'Specific Exams': 'Select Individual Exam Papers',
        };
        for (final entry in scopes.entries) {
          await tester.ensureVisible(find.text(entry.key));
          await tester.pumpAndSettle();
          await tester.tap(find.text(entry.key));
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: '${entry.key} overflowed at 320 with 2x text',
          );
          expect(
            find.text(entry.value),
            findsOneWidget,
            reason: '${entry.key} did not become selected',
          );
        }
        expect(find.text('Grade 12 Mathematics 2024'), findsOneWidget);
      },
    );

    testWidgets(
      'Payments Short Notes subject selection fits 320 with 2x text',
      (tester) async {
        await _pumpAt(
          tester,
          _paymentsScreen(initialTabIndex: 1),
          const Size(320, 568),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(find.text('Select Subject(s)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Select Subject(s)'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Mathematics'), findsOneWidget);
      },
    );

    testWidgets(
      'Payments activation result renders at 320 with 2x text',
      (tester) async {
        final service = _FakePaymentService();
        await _pumpAt(
          tester,
          _paymentsScreen(initialTabIndex: 2, paymentService: service),
          const Size(320, 568),
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);

        await tester.enterText(
          find.widgetWithText(TextField, 'KUTA-XXXX-XXXX'),
          'KUTA-2026-ABCD',
        );
        await tester.ensureVisible(find.text('Activate School License'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Activate School License'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(service.lastRedeemedCode, 'KUTA-2026-ABCD');
        expect(find.text('School: Menelik II Preparatory'), findsOneWidget);
      },
    );

    testWidgets('Payments error state fits 2x text at 320', (tester) async {
      await _pumpAt(
        tester,
        _paymentsScreen(paymentService: _FailingPaymentService()),
        const Size(320, 568),
        textScale: 2.0,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Unable to load payments'), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
    });

    testWidgets('Payments submit button and chips keep targets at 320', (
      tester,
    ) async {
      await _pumpAt(tester, _paymentsScreen(), const Size(320, 568));
      expect(tester.takeException(), isNull);

      final submitButton = find.widgetWithText(
        ElevatedButton,
        'Submit Chapa Payment Request',
      );
      final chip = find
          .ancestor(of: find.text('All Subjects'), matching: find.byType(InkWell))
          .first;
      expect(tester.getSize(submitButton).height, greaterThanOrEqualTo(48.0));
      expect(tester.getSize(chip).height, greaterThanOrEqualTo(44.0));
    });

    testWidgets('Payments activation button keeps target at 320', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        _paymentsScreen(initialTabIndex: 2),
        const Size(320, 568),
      );
      expect(tester.takeException(), isNull);

      final activateButton = find.widgetWithText(
        ElevatedButton,
        'Activate School License',
      );
      expect(
        tester.getSize(activateButton).height,
        greaterThanOrEqualTo(48.0),
      );
    });

    testWidgets('Payments content is width-capped on tablets', (tester) async {
      await _pumpAt(
        tester,
        _paymentsScreen(),
        const Size(768, 1024),
      );
      expect(tester.takeException(), isNull);
      final capped = find.byWidgetPredicate(
        (widget) => widget is ConstrainedBox && widget.constraints.maxWidth == 560.0,
      );
      expect(capped, findsWidgets);
      final width = tester.getSize(capped.first).width;
      expect(width, lessThanOrEqualTo(560.0));
      expect(width, greaterThan(450.0));
    });

    testWidgets('Payments scrolls with keyboard inset at 375x667', (
      tester,
    ) async {
      await _pumpAt(
        tester,
        _paymentsScreen(initialTabIndex: 2),
        const Size(375, 667),
        keyboardInset: 260,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Redeem School Activation Code'), findsOneWidget);
    });
  });
}
