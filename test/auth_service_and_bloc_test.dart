import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kuta_grade/core/constants/academic_stream.dart';
import 'package:kuta_grade/core/constants/grade_level.dart';
import 'package:kuta_grade/core/network/api_client.dart';
import 'package:kuta_grade/core/network/api_endpoints.dart';
import 'package:kuta_grade/core/network/auth_interceptor.dart';
import 'package:kuta_grade/core/storage/shared_prefs_storage.dart';
import 'package:kuta_grade/core/storage/storage_keys.dart';
import 'package:kuta_grade/features/authentication/bloc/academic_selection/academic_selection_bloc.dart';
import 'package:kuta_grade/features/authentication/bloc/auth_bloc.dart';
import 'package:kuta_grade/features/authentication/models/auth_response.dart';
import 'package:kuta_grade/features/authentication/models/register_request.dart';
import 'package:kuta_grade/features/authentication/models/user_model.dart';
import 'package:kuta_grade/features/authentication/services/api_auth_service.dart';
import 'package:kuta_grade/features/authentication/services/auth_service.dart';
import 'package:kuta_grade/features/authentication/utils/auth_validators.dart';

typedef _MockResponder =
    ResponseBody Function(
      RequestOptions options,
      Map<String, dynamic>? body,
    );

class _MockAdapter implements HttpClientAdapter {
  final _MockResponder responder;
  final List<RequestOptions> requests = [];

  _MockAdapter(this.responder);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    Map<String, dynamic>? body;
    if (options.data is Map<String, dynamic>) {
      body = options.data as Map<String, dynamic>;
    }
    return responder(options, body);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Map<String, dynamic> data, [int statusCode = 200]) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

class _StubAuthService implements AuthService {
  UserModel? currentUser;
  AuthException? errorToThrow;
  bool throwGenericError = false;
  bool logoutCalled = false;

  @override
  Future<UserModel?> getCurrentUser() async => currentUser;

  @override
  Future<UserModel> login({
    required String email,
    required String password,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    if (throwGenericError) throw Exception('boom');
    return currentUser!;
  }

  @override
  Future<UserModel> register(RegisterRequest request) async {
    if (errorToThrow != null) throw errorToThrow!;
    return UserModel(
      id: 'new-1',
      email: request.email,
      name: request.name,
      gradeLevel: request.gradeLevel,
    );
  }

  @override
  Future<UserModel> signInWithGoogle() async {
    if (errorToThrow != null) throw errorToThrow!;
    return currentUser!;
  }

  @override
  Future<UserModel> updateAcademicProfile({
    required GradeLevel gradeLevel,
    AcademicStream? stream,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    return UserModel(
      id: 'u1',
      email: 'student@kuta.app',
      name: 'Student',
      gradeLevel: gradeLevel,
      academicStream: stream,
      onboardingCompleted: true,
    );
  }

  @override
  Future<void> requestPasswordReset(String email) async {}

  @override
  Future<String> verifyOtp({required String email, required String otp}) async =>
      'token';

  @override
  Future<void> resetPassword({
    required String email,
    required String resetToken,
    required String newPassword,
  }) async {}

  @override
  Future<void> logout() async {
    logoutCalled = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SharedPrefsStorage.resetForTesting();
  });

  group('AuthValidators', () {
    test('accepts Latin and Ethiopic names, rejects digits and short names', () {
      expect(AuthValidators.validateName('Abel Abebe'), isNull);
      expect(AuthValidators.validateName('አቤል አበበ'), isNull);
      expect(AuthValidators.validateName('A'), isNotNull);
      expect(AuthValidators.validateName('Student123'), isNotNull);
    });

    test('validates emails and strong passwords consistently', () {
      expect(AuthValidators.validateEmail('user@kuta.app'), isNull);
      expect(AuthValidators.validateEmail('bad@email'), isNotNull);
      expect(AuthValidators.validateStrongPassword('Pass1234'), isNull);
      expect(AuthValidators.validateStrongPassword('onlyletters'), isNotNull);
      expect(AuthValidators.validateStrongPassword('12345678'), isNotNull);
      expect(AuthValidators.validateStrongPassword('short1'), isNotNull);
      expect(
        AuthValidators.validateConfirmPassword('Pass1234', 'Mismatch1'),
        isNotNull,
      );
    });
  });

  group('AuthResponse & UserModel parsing', () {
    test('parses wrapped data/profile envelope correctly', () {
      final res = AuthResponse.fromJson({
        'data': {
          'token': 'jwt-1',
          'refreshToken': 'ref-1',
          'role': 'STUDENT',
          'profile': {
            'id': 'stu-1',
            'email': 'hanna@kuta.app',
            'name': 'Hanna',
            'gradeLevel': 12,
            'stream': 'SOCIAL',
            'onboardingCompleted': true,
          },
        },
      });

      expect(res.token, 'jwt-1');
      expect(res.refreshToken, 'ref-1');
      expect(res.user.gradeLevel, GradeLevel.grade12);
      expect(res.user.academicStream, AcademicStream.social);
      expect(res.user.onboardingCompleted, isTrue);
    });
  });

  group('ApiAuthService & AuthInterceptor', () {
    test('login persists tokens, user, and hasSelectedGrade', () async {
      final storage = await SharedPrefsStorage.getInstance();
      final dio = Dio(BaseOptions(baseUrl: 'http://example.com/api'));
      dio.httpClientAdapter = _MockAdapter((options, body) {
        expect(options.path, ApiEndpoints.login);
        expect(body?['email'], 'abebe@kuta.app');
        return _jsonResponse({
          'token': 'acc-1',
          'refreshToken': 'ref-1',
          'profile': {
            'id': '1',
            'email': 'abebe@kuta.app',
            'name': 'Abebe',
            'gradeLevel': 12,
            'stream': 'NATURAL',
            'onboardingCompleted': true,
          },
        });
      });

      final service = ApiAuthService(
        apiClient: ApiClient(customDio: dio),
        storage: storage,
      );

      final user = await service.login(
        email: '  abebe@kuta.app  ',
        password: 'Password1',
      );
      expect(user.email, 'abebe@kuta.app');
      expect(await storage.getString(StorageKeys.authToken), 'acc-1');
      expect(await storage.getString(StorageKeys.authRefreshToken), 'ref-1');
      expect(await storage.getBool(StorageKeys.hasSelectedGrade), isTrue);
    });

    test('getCurrentUser clears session on 401 and falls back on network error', () async {
      final storage = await SharedPrefsStorage.getInstance();
      await storage.setString(StorageKeys.authToken, 'tok-1');
      const cached = UserModel(
        id: '1',
        email: 'abebe@kuta.app',
        name: 'Abebe',
        gradeLevel: GradeLevel.grade8,
        onboardingCompleted: true,
      );
      await storage.setString(StorageKeys.authUser, cached.toJsonString());

      var return401 = false;
      final dio = Dio(BaseOptions(baseUrl: 'http://example.com/api'));
      dio.httpClientAdapter = _MockAdapter((options, _) {
        if (return401) {
          throw DioException(
            requestOptions: options,
            response: Response(requestOptions: options, statusCode: 401),
            type: DioExceptionType.badResponse,
          );
        }
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      });

      final service = ApiAuthService(
        apiClient: ApiClient(customDio: dio),
        storage: storage,
      );

      final offlineUser = await service.getCurrentUser();
      expect(offlineUser?.email, 'abebe@kuta.app');

      return401 = true;
      final expiredUser = await service.getCurrentUser();
      expect(expiredUser, isNull);
      expect(await storage.getString(StorageKeys.authToken), isNull);
    });

    test('AuthInterceptor refreshes token on 401 and retries request', () async {
      final storage = await SharedPrefsStorage.getInstance();
      await storage.setString(StorageKeys.authToken, 'expired-token');
      await storage.setString(StorageKeys.authRefreshToken, 'refresh-1');

      final refreshDio = Dio(BaseOptions(baseUrl: 'http://example.com/api'));
      refreshDio.httpClientAdapter = _MockAdapter((options, body) {
        expect(options.path, ApiEndpoints.refreshToken);
        expect(body?['refreshToken'], 'refresh-1');
        return _jsonResponse({
          'token': 'fresh-token',
          'refreshToken': 'refresh-2',
        });
      });

      var attempt = 0;
      final mainDio = Dio(BaseOptions(baseUrl: 'http://example.com/api'));
      mainDio.interceptors.add(
        AuthInterceptor(dio: mainDio, refreshDio: refreshDio),
      );
      mainDio.httpClientAdapter = _MockAdapter((options, _) {
        attempt++;
        if (attempt == 1) {
          return _jsonResponse({'message': 'Expired'}, 401);
        }
        expect(options.headers['Authorization'], 'Bearer fresh-token');
        return _jsonResponse({'ok': true});
      });

      final response = await mainDio.get(ApiEndpoints.me);
      expect(response.statusCode, 200);
      expect(await storage.getString(StorageKeys.authToken), 'fresh-token');
      expect(await storage.getString(StorageKeys.authRefreshToken), 'refresh-2');
    });

    test('AuthInterceptor clears session and triggers onSessionExpired when refresh fails', () async {
      final storage = await SharedPrefsStorage.getInstance();
      await storage.setString(StorageKeys.authToken, 'expired-token');
      await storage.setString(StorageKeys.authRefreshToken, 'bad-refresh');
      await storage.setString(StorageKeys.authUser, '{"id":"1"}');

      final refreshDio = Dio(BaseOptions(baseUrl: 'http://example.com/api'));
      refreshDio.httpClientAdapter = _MockAdapter(
        (options, _) => _jsonResponse({'message': 'Invalid refresh'}, 401),
      );

      var expiredTriggered = false;
      final mainDio = Dio(BaseOptions(baseUrl: 'http://example.com/api'));
      mainDio.interceptors.add(
        AuthInterceptor(
          dio: mainDio,
          refreshDio: refreshDio,
          onSessionExpired: () => expiredTriggered = true,
        ),
      );
      mainDio.httpClientAdapter = _MockAdapter(
        (options, _) => _jsonResponse({'message': 'Unauthorized'}, 401),
      );

      await expectLater(
        () => mainDio.get(ApiEndpoints.me),
        throwsA(isA<DioException>()),
      );

      expect(expiredTriggered, isTrue);
      expect(await storage.getString(StorageKeys.authToken), isNull);
      expect(await storage.getString(StorageKeys.authUser), isNull);
    });
  });

  group('AuthBloc & AcademicSelectionBloc', () {
    test('AuthBloc emits AuthAuthenticated and AuthFailure properly', () async {
      final service = _StubAuthService()
        ..currentUser = const UserModel(
          id: '1',
          email: 'user@kuta.app',
          name: 'Student',
          gradeLevel: GradeLevel.grade12,
          onboardingCompleted: true,
        );
      final bloc = AuthBloc(service);

      bloc.add(const LoginRequested(email: 'user@kuta.app', password: 'Password1'));
      await expectLater(
        bloc.stream,
        emitsInOrder([isA<AuthLoading>(), isA<AuthAuthenticated>()]),
      );

      service.errorToThrow = const AuthException('Cancelled', code: 'google_canceled');
      bloc.add(const GoogleSignInRequested());
      await expectLater(
        bloc.stream,
        emitsInOrder([
          isA<AuthLoading>(),
          predicate<AuthState>((s) => s is AuthFailure && s.message == 'Cancelled'),
        ]),
      );

      await bloc.close();
    });

    test('AuthBloc handles SessionExpired and LogoutRequested', () async {
      final service = _StubAuthService();
      final bloc = AuthBloc(service);

      bloc.add(const SessionExpired());
      await expectLater(
        bloc.stream,
        emits(
          predicate<AuthState>(
            (s) => s is AuthUnauthenticated && s.sessionExpired,
          ),
        ),
      );
      expect(service.logoutCalled, isTrue);

      await bloc.close();
    });

    test('AcademicSelectionBloc surfaces AuthException failure state', () async {
      final service = _StubAuthService()
        ..errorToThrow = const AuthException('Onboarding failed');
      final bloc = AcademicSelectionBloc(authService: service);

      bloc.add(const SubmitAcademicSelection());
      await expectLater(
        bloc.stream,
        emitsInOrder([
          predicate<AcademicSelectionState>(
            (s) => s.status == AcademicSelectionStatus.submitting,
          ),
          predicate<AcademicSelectionState>(
            (s) =>
                s.status == AcademicSelectionStatus.failure &&
                s.errorMessage == 'Onboarding failed',
          ),
        ]),
      );

      await bloc.close();
    });
  });
}
