import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuta_grade/core/network/app_failure.dart';
import 'package:kuta_grade/core/widgets/app_error_state.dart';
import 'package:kuta_grade/features/payments/services/payment_service.dart';
import 'package:kuta_grade/features/profile/services/profile_service.dart';

void main() {
  group('AppErrorState.classify', () {
    test('detects offline / connection errors', () {
      expect(
        AppErrorState.classify('SocketException: Failed host lookup'),
        AppErrorKind.noInternet,
      );
      expect(
        AppErrorState.classify(
          'The connection errored: The XMLHttpRequest onError callback was called.',
        ),
        AppErrorKind.noInternet,
      );
      expect(
        AppErrorState.classify('DioExceptionType.connectionError'),
        AppErrorKind.noInternet,
      );
    });

    test('detects timeout and 5xx server errors', () {
      expect(
        AppErrorState.classify('Request timed out after 15s'),
        AppErrorKind.server,
      );
      expect(
        AppErrorState.classify('500 Internal Server Error'),
        AppErrorKind.server,
      );
      expect(
        AppErrorState.classify('503 Service Unavailable'),
        AppErrorKind.server,
      );
    });

    test('falls back to generic for business/other errors', () {
      expect(
        AppErrorState.classify('No subject ID provided.'),
        AppErrorKind.generic,
      );
      expect(AppErrorState.classify(null), AppErrorKind.generic);
    });

    test('prefers structured metadata from AppFailure and typed exceptions', () {
      expect(
        AppErrorState.classifyError(
          const AppFailure(
            'boom',
            statusCode: 503,
            failureKind: AppFailureKind.server,
          ),
        ),
        AppErrorKind.server,
      );
      expect(
        AppErrorState.classifyError(
          const AppFailure('backend rejected', statusCode: 401),
        ),
        AppErrorKind.sessionExpired,
      );
      expect(
        AppErrorState.classifyError(
          const PaymentException('backend rejected', statusCode: 500),
        ),
        AppErrorKind.server,
      );
      expect(
        AppErrorState.classifyError(
          const PaymentException(
            'connection failed',
            failureKind: AppFailureKind.noInternet,
          ),
        ),
        AppErrorKind.noInternet,
      );
      expect(
        AppErrorState.classifyError(
          const ProfileException('backend rejected', statusCode: 401),
        ),
        AppErrorKind.sessionExpired,
      );
    });

    test('classifies DioException by failure type and HTTP status', () {
      final options = RequestOptions(path: '/national-exams');
      DioException dioWith({
        DioExceptionType type = DioExceptionType.badResponse,
        int? statusCode,
      }) {
        return DioException(
          requestOptions: options,
          type: type,
          response: statusCode == null
              ? null
              : Response(requestOptions: options, statusCode: statusCode),
        );
      }

      expect(
        AppErrorState.classifyError(
          dioWith(type: DioExceptionType.connectionError),
        ),
        AppErrorKind.noInternet,
      );
      expect(
        AppErrorState.classifyError(
          dioWith(type: DioExceptionType.receiveTimeout),
        ),
        AppErrorKind.server,
      );
      expect(
        AppErrorState.classifyError(dioWith(statusCode: 500)),
        AppErrorKind.server,
      );
      expect(
        AppErrorState.classifyError(dioWith(statusCode: 401)),
        AppErrorKind.sessionExpired,
      );
    });
  });

  group('AppErrorState.friendlyMessage', () {
    test('returns failure-kind guidance for structured errors', () {
      expect(
        AppErrorState.friendlyMessage(
          const AppFailure('raw', statusCode: 500),
        ),
        'The server is temporarily unavailable. Please try again shortly.',
      );
      expect(
        AppErrorState.friendlyMessage(
          const PaymentException(
            'raw',
            failureKind: AppFailureKind.noInternet,
          ),
        ),
        'Please check your internet connection and try again.',
      );
      expect(
        AppErrorState.friendlyMessage(
          const ProfileException('raw', statusCode: 401),
        ),
        'Your session has expired. Please log in again.',
      );
      expect(
        AppErrorState.friendlyMessage(
          DioException(
            requestOptions: RequestOptions(path: '/test'),
            type: DioExceptionType.connectionTimeout,
          ),
        ),
        'The server is temporarily unavailable. Please try again shortly.',
      );
    });

    test('cleans readable backend messages and falls back for technical noise', () {
      expect(
        AppErrorState.friendlyMessage(
          const PaymentException('Insufficient balance for this request.'),
        ),
        'Insufficient balance for this request.',
      );
      expect(
        AppErrorState.friendlyMessage(
          Exception('FormatException: Unexpected character'),
          fallbackMessage: 'Unable to update bookmark. Please try again.',
        ),
        'Unable to update bookmark. Please try again.',
      );
      expect(
        AppErrorState.friendlyMessage(
          null,
          fallbackMessage: 'Unable to load history. Please try again.',
        ),
        'Unable to load history. Please try again.',
      );
    });
  });

  group('AppErrorState widget', () {
    testWidgets('renders friendly offline state and calls onRetry', (tester) async {
      var retried = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppErrorState(
              title: 'Unable to load exams',
              message: 'SocketException: Network is unreachable',
              onRetry: () => retried = true,
            ),
          ),
        ),
      );

      expect(find.text('No Internet Connection'), findsOneWidget);
      expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);
      expect(find.textContaining('SocketException'), findsNothing);

      await tester.tap(find.text('Try Again'));
      expect(retried, isTrue);
    });

    testWidgets('renders server unavailable state cleanly at compact 320x568', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppErrorState(
              title: 'Unable to load profile',
              message: '502 Bad Gateway',
              onRetry: () {},
            ),
          ),
        ),
      );

      expect(find.text('Server Unavailable'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('preserves readable backend generic error messages', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppErrorState(
              title: 'Unable to load exam papers',
              message: 'Exception: No subject ID provided. Please go back.',
              onRetry: () {},
            ),
          ),
        ),
      );

      expect(find.text('Unable to load exam papers'), findsOneWidget);
      expect(
        find.text('No subject ID provided. Please go back.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    });

    testWidgets('uses structured server metadata and hides raw details', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppErrorState(
              title: 'Unable to load exams',
              error: const AppFailure(
                'DioException [bad response]: status code 503',
                statusCode: 503,
                failureKind: AppFailureKind.server,
              ),
              onRetry: () {},
            ),
          ),
        ),
      );

      expect(find.text('Server Unavailable'), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
      expect(
        find.text(
          'The server is temporarily unavailable. Please try again shortly.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.text('Try Again'), findsOneWidget);
    });

    testWidgets('shows session-expired copy for 401 with screen title', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppErrorState(
              title: 'Unable to load profile',
              error: const ProfileException(
                'Backend rejected the token',
                code: 'unauthorized',
                statusCode: 401,
                failureKind: AppFailureKind.unauthorized,
              ),
              onRetry: () {},
            ),
          ),
        ),
      );

      expect(find.text('Unable to load profile'), findsOneWidget);
      expect(
        find.text('Your session has expired. Please log in again.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_rounded), findsNothing);
      expect(find.text('Try Again'), findsOneWidget);
    });
  });
}
