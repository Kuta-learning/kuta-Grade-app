import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kuta_grade/core/cache/cache_manager.dart';
import 'package:kuta_grade/core/network/api_client.dart';
import 'package:kuta_grade/core/network/app_failure.dart';
import 'package:kuta_grade/core/storage/storage_keys.dart';
import 'package:kuta_grade/features/grades/models/national_exam_models.dart';
import 'package:kuta_grade/features/grades/services/national_exam_service.dart';
import 'package:kuta_grade/features/grades/services/topic_alignment_service.dart';

class _StubAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) responder;
  final List<RequestOptions> requests = [];

  _StubAdapter(this.responder);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return responder(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, [int statusCode = 200]) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CacheManager.instance.clearAll();
  });

  group('Multi-year filtering & pagination contracts', () {
    test('StorageKeys.examSubjectTopicsCache separates multi-year sorted keys', () {
      final single = StorageKeys.examSubjectTopicsCache('sub-1', 2016, 12);
      final multiA = StorageKeys.examSubjectTopicsCache(
        'sub-1',
        null,
        12,
        years: [2016, 2002, 2005],
      );
      final multiB = StorageKeys.examSubjectTopicsCache(
        'sub-1',
        null,
        12,
        years: [2002, 2005, 2016],
      );
      expect(multiA, equals(multiB));
      expect(multiA, isNot(equals(single)));
    });

    test('getSubjectTopics sends comma-separated years and preserves questionCount', () async {
      final adapter = _StubAdapter((options) {
        return _json({
          'topics': [
            {
              'id': 'top-calc',
              'name': 'Calculus',
              'subjectId': 'sub-math',
              'questionCount': 24,
            },
          ],
        });
      });
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'))
        ..httpClientAdapter = adapter;
      final service = TopicAlignmentService(
        apiClient: ApiClient(customDio: dio),
      );

      final topics = await service.getSubjectTopics(
        'sub-math',
        years: [2016, 2002, 2005],
        gradeLevel: 12,
        forceRefresh: true,
      );

      expect(adapter.requests.single.queryParameters['years'], '2002,2005,2016');
      expect(adapter.requests.single.queryParameters['year'], isNull);
      expect(adapter.requests.single.queryParameters['gradeLevel'], 12);
      expect(topics.single.questionCount, 24);

      // Re-reading from cache preserves questionCount
      final cached = await service.getSubjectTopics(
        'sub-math',
        years: [2002, 2005, 2016],
        gradeLevel: 12,
      );
      expect(adapter.requests.length, 1);
      expect(cached.single.questionCount, 24);
    });

    test('filterQuestionsPaginated sends years, page, limit and parses pagination + lockedExamsCount', () async {
      final adapter = _StubAdapter((options) {
        return _json({
          'questions': [
            {
              'id': 'q-1',
              'text': 'Find derivative of x^2',
              'examId': 'exam-2016',
              'year': 2016,
              'gradeLevel': 12,
            },
          ],
          'pagination': {
            'page': 1,
            'limit': 10,
            'totalCount': 27,
            'totalPages': 3,
            'hasMore': true,
          },
          'lockedExamsCount': 2,
        });
      });
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'))
        ..httpClientAdapter = adapter;
      final service = TopicAlignmentService(
        apiClient: ApiClient(customDio: dio),
      );

      final page = await service.filterQuestionsPaginated(
        subjectId: 'sub-math',
        topicId: 'top-calc',
        years: [2016, 2002, 2005],
        gradeLevel: 12,
        page: 1,
        limit: 10,
      );

      expect(adapter.requests.single.queryParameters['years'], '2002,2005,2016');
      expect(adapter.requests.single.queryParameters['page'], 1);
      expect(adapter.requests.single.queryParameters['limit'], 10);
      expect(page.questions.length, 1);
      expect(page.totalCount, 27);
      expect(page.totalPages, 3);
      expect(page.hasMore, isTrue);
      expect(page.lockedExamsCount, 2);
    });

    test('startCustomTopicExam sends multi-year array, page, limit, shuffle, durationMinutes', () async {
      final adapter = _StubAdapter((options) {
        return _json({
          'attemptId': 'cust-att-1',
          'status': 'IN_PROGRESS',
          'title': 'Math Custom',
          'timeRemainingSeconds': 1800,
          'lockedExamsCount': 1,
          'questions': [
            {
              'id': 'q-1',
              'text': '2 + 2 = ?',
              'options': [
                {'id': 'o-1', 'text': '4'},
              ],
            },
          ],
        }, 201);
      });
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'))
        ..httpClientAdapter = adapter;
      final service = TopicAlignmentService(
        apiClient: ApiClient(customDio: dio),
      );

      final attempt = await service.startCustomTopicExam(
        subjectId: 'sub-math',
        topicId: 'top-calc',
        years: [2016, 2002, 2005],
        page: 1,
        limit: 10,
        shuffle: true,
        durationMinutes: 30,
      );

      final body = adapter.requests.single.data as Map<String, dynamic>;
      expect(body['years'], [2002, 2005, 2016]);
      expect(body['year'], isNull);
      expect(body['page'], 1);
      expect(body['limit'], 10);
      expect(body['shuffle'], isTrue);
      expect(body['durationMinutes'], 30);
      expect(attempt.isCustomExam, isTrue);
      expect(attempt.lockedExamsCount, 1);
    });
  });

  group('National Exam preview & locked 403 handling', () {
    test('startExamAttempt throws ExamLockedException on 403 isPurchaseRequired', () async {
      final adapter = _StubAdapter((options) {
        return _json({
          'message': 'Purchase required to start this exam.',
          'isPurchaseRequired': true,
          'perExamPrice': 50,
          'shortNotesPrice': 30,
          'currency': 'ETB',
        }, 403);
      });
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'))
        ..httpClientAdapter = adapter;
      final service = NationalExamService(apiClient: ApiClient(customDio: dio));

      await expectLater(
        () => service.startExamAttempt('exam-locked'),
        throwsA(
          isA<ExamLockedException>()
              .having((e) => e.perExamPrice, 'perExamPrice', 50)
              .having((e) => e.shortNotesPrice, 'shortNotesPrice', 30)
              .having((e) => e.currency, 'currency', 'ETB'),
        ),
      );
    });

    test('startExamAttempt parses dynamic isPreview and questionLimit', () async {
      final adapter = _StubAdapter((options) {
        return _json({
          'attemptId': 'att-prev-1',
          'examId': 'exam-1',
          'status': 'IN_PROGRESS',
          'isPreview': true,
          'questionLimit': 5,
          'timeRemainingSeconds': 1800,
          'questions': const [],
        });
      });
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'))
        ..httpClientAdapter = adapter;
      final service = NationalExamService(apiClient: ApiClient(customDio: dio));

      final attempt = await service.startExamAttempt('exam-1');
      expect(attempt.isPreview, isTrue);
      expect(attempt.questionLimit, 5);
    });
  });

  group('Custom Exam parity lifecycle (save, pause, resume, timer, retake)', () {
    test('saveCustomExamProgress sends PUT with answers, flags, textResponse, and remaining time', () async {
      final adapter = _StubAdapter((options) => _json({'ok': true}));
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'))
        ..httpClientAdapter = adapter;
      final service = TopicAlignmentService(
        apiClient: ApiClient(customDio: dio),
      );

      final saved = await service.saveCustomExamProgress(
        'cust-1',
        timeRemainingSeconds: 1080,
        answers: const [
          ExamAnswerSubmission(
            questionId: 'q-1',
            selectedOptionId: 'o-2',
            isFlagged: true,
          ),
        ],
      );

      expect(saved, isTrue);
      expect(adapter.requests.single.method, 'PUT');
      expect(
        adapter.requests.single.path,
        '/student/custom-exams/cust-1/save-progress',
      );
      final body = adapter.requests.single.data as Map<String, dynamic>;
      expect(body['timeRemainingSeconds'], 1080);
      final answers = body['answers'] as List<dynamic>;
      expect(answers.single, {
        'questionId': 'q-1',
        'selectedOptionId': 'o-2',
        'textResponse': null,
        'isFlagged': true,
      });
    });

    test('pauseCustomExamAttempt and resumeCustomExamAttempt parse authoritative state', () async {
      final adapter = _StubAdapter((options) {
        if (options.path.endsWith('/pause')) {
          return _json({
            'attemptId': 'cust-1',
            'status': 'PAUSED',
            'durationMinutes': 20,
            'timeRemainingSeconds': 950,
            'elapsedSeconds': 250,
            'startedAt': '2026-12-24T12:00:00.000Z',
          });
        }
        return _json({
          'attemptId': 'cust-1',
          'status': 'IN_PROGRESS',
          'durationMinutes': 20,
          'timeRemainingSeconds': 950,
          'elapsedSeconds': 250,
        });
      });
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'))
        ..httpClientAdapter = adapter;
      final service = TopicAlignmentService(
        apiClient: ApiClient(customDio: dio),
      );

      final paused = await service.pauseCustomExamAttempt('cust-1');
      expect(paused.isPaused, isTrue);
      expect(paused.timeRemainingSeconds, 950);
      expect(paused.elapsedSeconds, 250);
      expect(paused.durationMinutes, 20);
      expect(paused.startedAt, isNotNull);

      final resumed = await service.resumeCustomExamAttempt('cust-1');
      expect(resumed.isInProgress, isTrue);
      expect(resumed.timeRemainingSeconds, 950);
      expect(resumed.elapsedSeconds, 250);
    });

    test('getCustomExamAttemptForResume restores savedAnswers and timer metadata', () async {
      final adapter = _StubAdapter((options) {
        return _json({
          'attemptId': 'cust-1',
          'status': 'PAUSED',
          'durationMinutes': 20,
          'timeRemainingSeconds': 900,
          'elapsedSeconds': 300,
          'startedAt': '2026-12-24T12:00:00.000Z',
          'savedAnswers': [
            {
              'questionId': 'q-1',
              'selectedOptionId': 'o-2',
              'isFlagged': true,
            },
          ],
          'questions': [
            {
              'id': 'q-1',
              'text': '2 + 2 = ?',
              'options': [
                {'id': 'o-1', 'text': '3'},
                {'id': 'o-2', 'text': '4'},
              ],
            },
          ],
        });
      });
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'))
        ..httpClientAdapter = adapter;
      final service = TopicAlignmentService(
        apiClient: ApiClient(customDio: dio),
      );

      final attempt = await service.getCustomExamAttemptForResume('cust-1');
      expect(attempt.isPaused, isTrue);
      expect(attempt.durationMinutes, 20);
      expect(attempt.timeRemainingSeconds, 900);
      expect(attempt.elapsedSeconds, 300);
      expect(attempt.startedAt, isNotNull);
      expect(attempt.questions.single.selectedOptionId, 'o-2');
      expect(attempt.questions.single.isFlagged, isTrue);
    });

    test('retakeCustomExamAttempt returns fresh attempt and surfaces 409 conflict', () async {
      var shouldConflict = false;
      final adapter = _StubAdapter((options) {
        if (shouldConflict) {
          return _json({
            'message': 'An active custom exam attempt already exists.',
          }, 409);
        }
        return _json({
          'attemptId': 'cust-2',
          'status': 'IN_PROGRESS',
          'durationMinutes': 20,
          'timeRemainingSeconds': 1200,
          'elapsedSeconds': 0,
          'questions': [
            {
              'id': 'q-1',
              'text': '2 + 2 = ?',
              'options': [
                {'id': 'o-2', 'text': '4'},
              ],
            },
          ],
        }, 201);
      });
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'))
        ..httpClientAdapter = adapter;
      final service = TopicAlignmentService(
        apiClient: ApiClient(customDio: dio),
      );

      final fresh = await service.retakeCustomExamAttempt('cust-1');
      expect(fresh.attemptId, 'cust-2');
      expect(fresh.isCustomExam, isTrue);
      expect(fresh.timeRemainingSeconds, 1200);
      expect(fresh.elapsedSeconds, 0);

      shouldConflict = true;
      await expectLater(
        () => service.retakeCustomExamAttempt('cust-1'),
        throwsA(
          isA<AppFailure>().having((e) => e.statusCode, 'statusCode', 409),
        ),
      );
    });
  });
}
