import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kuta_grade/core/cache/cache_manager.dart';
import 'package:kuta_grade/core/network/api_client.dart';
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
}
