import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../core/cache/cache_manager.dart';
import '../../../core/cache/cache_response.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_response.dart';
import '../../../core/network/app_failure.dart';
import '../../../core/storage/storage_keys.dart';
import '../models/national_exam_dashboard_model.dart';
import '../models/national_exam_models.dart';

/// Central service for all National Exam Simulator backend integrations.
/// Supports Dashboard, Subjects with Progress, Papers, Starting, Autosaving,
/// Submitting, and Attempt Review.
class NationalExamService {
  final ApiClient _apiClient;
  final CacheManager? _customCacheManager;

  /// Default TTL for the exam dashboard cache: 5 minutes.
  static const Duration defaultDashboardTtl = Duration(minutes: 5);

  /// Monotonically incremented whenever an exam attempt changes state
  /// (paused, resumed, submitted, retaken, or saved on leave) so mounted
  /// screens (`ExamSimulatorScreen`, `SubjectExamsScreen`, `BookmarksScreen`)
  /// stay synchronized without requiring a manual pull-to-refresh.
  static final ValueNotifier<int> examStateVersion = ValueNotifier<int>(0);

  /// Broadcasts an exam state mutation and clears cached dashboard data.
  static Future<void> notifyExamStateChanged({CacheManager? cache}) async {
    await (cache ?? CacheManager.instance).invalidate(
      StorageKeys.examDashboardCache,
    );
    examStateVersion.value++;
  }

  NationalExamService({ApiClient? apiClient, CacheManager? cacheManager})
    : _apiClient = apiClient ?? ApiClient(),
      _customCacheManager = cacheManager;

  CacheManager get _cache => _customCacheManager ?? CacheManager.instance;

  /// Unwraps attempt/result payloads without mistaking embedded child objects
  /// (such as the `exam` details inside a start/retake response) for response
  /// envelopes.
  ///
  /// The backend returns flat attempt payloads like:
  /// `{ attemptId, status, timeRemainingSeconds, exam: {...}, questions: [...] }`
  /// but older shapes wrap the payload in `{ data: ... }` or `{ attempt: ... }`.
  static Map<String, dynamic>? _unwrapExamResource(
    dynamic raw, {
    required List<String> wrapperKeys,
  }) {
    final map = ApiResponse.asMap(raw);
    if (map == null) return null;

    final unwrapped = ApiResponse.asMap(map['data']) ?? map;

    const resourceKeys = [
      'attemptId',
      'questions',
      'timeRemainingSeconds',
      'isPreview',
      'questionLimit',
      'score',
      'accuracyPercentage',
      'correctAnswers',
    ];
    if (resourceKeys.any(unwrapped.containsKey)) return unwrapped;

    for (final key in wrapperKeys) {
      final nested = ApiResponse.asMap(unwrapped[key]);
      if (nested != null) return nested;
    }
    return unwrapped;
  }

  /// Streams the cached dashboard and revalidates in the background using [CacheManager].
  Stream<CacheResponse<NationalExamDashboardModel>> watchDashboard({
    Duration ttl = defaultDashboardTtl,
    bool forceRefresh = false,
    int? expectedGradeLevel,
    String? expectedStream,
  }) {
    final normalizedStream = expectedStream?.trim().toUpperCase();
    return _cache.watch<NationalExamDashboardModel>(
      key: StorageKeys.examDashboardCache,
      ttl: ttl,
      networkFetch: getDashboard,
      fromJson: (raw) => NationalExamDashboardModel.fromJsonString(raw)!,
      toJson: (model) => model.toJsonString(),
      guard:
          (expectedGradeLevel != null ||
              (normalizedStream != null && normalizedStream.isNotEmpty))
          ? (dash) {
              if (expectedGradeLevel != null &&
                  dash.student.gradeLevel != expectedGradeLevel) {
                return false;
              }
              if (expectedGradeLevel == 12 &&
                  normalizedStream != null &&
                  normalizedStream.isNotEmpty &&
                  dash.student.stream.trim().isNotEmpty &&
                  dash.student.stream.trim().toUpperCase() !=
                      normalizedStream) {
                return false;
              }
              return true;
            }
          : null,
      forceRefresh: forceRefresh,
    );
  }

  /// Invalidates the local exam dashboard cache and notifies listeners.
  Future<void> invalidateDashboardCache() {
    return notifyExamStateChanged(cache: _cache);
  }

  /// 1. GET /national-exams/dashboard
  /// Fetches the banner exam, student grade/stream, and subject cards with completion stats.
  Future<NationalExamDashboardModel> getDashboard() async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.nationalExamsDashboard,
      );

      if (response.statusCode == 200) {
        final data = ApiResponse.resourceMap(
          response.data,
          keys: const ['dashboard'],
        );
        if (data != null) return NationalExamDashboardModel.fromJson(data);
      }
      throw const AppFailure(
        'Failed to load exam dashboard',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      throw AppFailure.fromDio(e, fallbackMessage: 'Failed to load exam dashboard');
    }
  }

  /// 2. GET /national-exams/subjects
  /// Fetches subjects list with total exams, completed exams, accuracy %, and progress %.
  Future<List<NationalExamSubjectModel>> getSubjects() async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.nationalExamsSubjects,
      );

      if (response.statusCode == 200) {
        return ApiResponse.resourceList(
              response.data,
              keys: const ['subjects', 'items', 'results'],
            )
            .map(ApiResponse.asMap)
            .whereType<Map<String, dynamic>>()
            .map(NationalExamSubjectModel.fromJson)
            .toList();
      }
      return [];
    } on DioException catch (e) {
      throw AppFailure.fromDio(e, fallbackMessage: 'Failed to load exam subjects');
    }
  }

  /// 3. GET /national-exams/subjects/{subjectId}/exams?order=desc
  /// Fetches official papers with status (NOT_STARTED, IN_PROGRESS, SUBMITTED) and latest score.
  Future<List<ExamPaperItem>> getExamsForSubject(
    String subjectId, {
    String order = 'desc',
    int? gradeLevel,
  }) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.nationalExamsBySubject(subjectId),
        queryParameters: {'order': order, 'gradeLevel': ?gradeLevel},
      );

      if (response.statusCode == 200) {
        final list = ApiResponse.resourceList(
          response.data,
          keys: const ['exams', 'items', 'results'],
        );
        return list
            .map(ApiResponse.asMap)
            .whereType<Map<String, dynamic>>()
            .map(ExamPaperItem.fromJson)
            .toList();
      }
      return [];
    } on DioException catch (e) {
      throw AppFailure.fromDio(
        e,
        fallbackMessage: 'Failed to load exams for subject',
      );
    }
  }

  /// 4. POST /national-exams/{examId}/start
  /// Starts an exam or requests the limited preview payload.
  ///
  /// The server decides whether this is a full attempt or a limited preview
  /// from the student's entitlement and the exam's access state.
  Future<ExamAttempt> startExamAttempt(String examId) async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.startExam(examId),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final map = _unwrapExamResource(
          response.data,
          wrapperKeys: const ['attempt', 'preview', 'exam'],
        );
        if (map != null) return ExamAttempt.fromJson(map);
      }
      throw const AppFailure(
        'Failed to start exam attempt',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      final dataMap = ApiResponse.asMap(e.response?.data);
      if (e.response?.statusCode == 403 &&
          (dataMap?['isPurchaseRequired'] == true)) {
        final msg =
            AppFailure.extractBackendMessage(e.response?.data) ??
            e.message ??
            'Purchase required to start this exam.';
        double? parsePrice(dynamic value) =>
            value is num ? value.toDouble() : double.tryParse('$value');
        throw ExamLockedException(
          message: msg,
          perExamPrice: parsePrice(dataMap?['perExamPrice']),
          shortNotesPrice: parsePrice(dataMap?['shortNotesPrice']),
          currency: dataMap?['currency']?.toString() ?? 'ETB',
        );
      }
      throw AppFailure.fromDio(e, fallbackMessage: 'Failed to start exam');
    }
  }

  /// 5. PUT /national-exams/attempts/{attemptId}/save-progress
  /// Autosaves student choices and countdown timer.
  Future<bool> saveExamProgress(
    String attemptId, {
    required int timeRemainingSeconds,
    required List<ExamAnswerSubmission> answers,
  }) async {
    try {
      // TEMP SAVE-PROGRESS PROBE: payload builder lives in the probe block at
      // the bottom of this class; remove once the backend 500 is diagnosed.
      final payload = _tempBuildSaveProgressPayload(
        timeRemainingSeconds: timeRemainingSeconds,
        answers: answers,
      );
      final response = await _apiClient.client.put(
        ApiEndpoints.saveExamProgress(attemptId),
        data: payload,
      );
      return response.statusCode == 200 ||
          response.statusCode == 201 ||
          response.statusCode == 204;
    } on DioException catch (e) {
      // TEMP SAVE-PROGRESS PROBE START
      if (_enableTempSaveProgressProbe &&
          e.response?.statusCode == 500 &&
          answers.isNotEmpty) {
        if (await _tempProbeSaveProgress(
          attemptId,
          timeRemainingSeconds: timeRemainingSeconds,
          answers: answers,
        )) {
          return true;
        }
      }
      // TEMP SAVE-PROGRESS PROBE END
      return false;
    }
  }

  /// 6. POST /national-exams/attempts/{attemptId}/submit
  /// Server-side grading, accuracy calculation, and timer validation.
  Future<ExamResultReview> submitExamAttempt(
    String attemptId, {
    required List<ExamAnswerSubmission> answers,
    int? timeRemainingSeconds,
  }) async {
    try {
      final payload = {
        'answers': answers.map((a) => a.toSubmitJson()).toList(),
        'timeRemainingSeconds': ?timeRemainingSeconds,
      };
      final response = await _apiClient.client.post(
        ApiEndpoints.submitExam(attemptId),
        data: payload,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final map = _unwrapExamResource(
          response.data,
          wrapperKeys: const ['result', 'attempt', 'review'],
        );
        if (map != null) {
          await invalidateDashboardCache();
          return ExamResultReview.fromJson(map);
        }
      }
      throw const AppFailure(
        'Failed to submit exam attempt',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      throw AppFailure.fromDio(e, fallbackMessage: 'Failed to submit exam');
    }
  }

  /// 7. GET /national-exams/attempts/{attemptId}
  /// Returns score, accuracy, and question review with explanations.
  Future<ExamResultReview> getExamAttemptResult(String attemptId) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.examAttemptResult(attemptId),
      );

      if (response.statusCode == 200) {
        final map = _unwrapExamResource(
          response.data,
          wrapperKeys: const ['result', 'attempt', 'review'],
        );
        if (map != null) {
          final parsed = ExamResultReview.fromJson(map);
          final hasGrading = parsed.questions.any(
            (q) =>
                q.gradedCorrect != null ||
                q.isCorrect ||
                (q.correctOptionId?.isNotEmpty ?? false) ||
                (q.correctOptionText?.isNotEmpty ?? false),
          );
          if (!hasGrading) {
            final sampleItem =
                (map['questions'] is List &&
                    (map['questions'] as List).isNotEmpty)
                ? (map['questions'] as List).first
                : (map['review'] is List && (map['review'] as List).isNotEmpty)
                ? (map['review'] as List).first
                : (map['answers'] is List &&
                      (map['answers'] as List).isNotEmpty)
                ? (map['answers'] as List).first
                : null;
            final sampleKeys = sampleItem is Map
                ? sampleItem.keys.toList()
                : null;
            debugPrint(
              '[EXAM RESULT] GET $attemptId returned no per-question grading. '
              'topKeys=${map.keys.toList()}, sampleItemKeys=$sampleKeys, '
              'parsedQuestions=${parsed.questions.length}',
            );
          }
          return parsed;
        }
      }
      throw const AppFailure(
        'Failed to fetch exam results',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      throw AppFailure.fromDio(e, fallbackMessage: 'Failed to load exam result');
    }
  }

  /// 8. POST /national-exams/attempts/{attemptId}/pause
  /// Stores server-calculated remaining time and pauses the attempt timer.
  Future<AttemptStateResponse> pauseExamAttempt(
    String attemptId, {
    int? timeRemainingSeconds,
    List<ExamAnswerSubmission>? answers,
  }) async {
    try {
      final hasBody = timeRemainingSeconds != null || answers != null;
      final response = await _apiClient.client.post(
        ApiEndpoints.pauseExamAttempt(attemptId),
        data: hasBody
            ? {
                'timeRemainingSeconds': ?timeRemainingSeconds,
                if (answers != null)
                  'answers': answers
                      .map((a) => a.toSaveProgressJson())
                      .toList(),
              }
            : null,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final map = _unwrapExamResource(
          response.data,
          wrapperKeys: const ['attempt', 'exam'],
        );
        if (map != null) {
          await invalidateDashboardCache();
          return AttemptStateResponse.fromJson(map);
        }
      }
      throw const AppFailure(
        'Failed to pause exam attempt',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      throw AppFailure.fromDio(e, fallbackMessage: 'Failed to pause exam');
    }
  }

  /// 9. POST /national-exams/attempts/{attemptId}/resume
  /// Resumes the attempt timer using the stored remaining time.
  Future<AttemptStateResponse> resumeExamAttempt(String attemptId) async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.resumeExamAttempt(attemptId),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final map = _unwrapExamResource(
          response.data,
          wrapperKeys: const ['attempt', 'exam'],
        );
        if (map != null) {
          await invalidateDashboardCache();
          return AttemptStateResponse.fromJson(map);
        }
      }
      throw const AppFailure(
        'Failed to resume exam attempt',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      throw AppFailure.fromDio(e, fallbackMessage: 'Failed to resume exam');
    }
  }

  /// 10. POST /national-exams/{examId}/retake
  /// Creates a new fresh attempt ID with no saved answers and a reset timer.
  Future<ExamAttempt> retakeExam(String examId) async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.retakeExam(examId),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final map = _unwrapExamResource(
          response.data,
          wrapperKeys: const ['attempt', 'preview', 'exam'],
        );
        if (map != null) {
          await invalidateDashboardCache();
          return ExamAttempt.fromJson(map);
        }
      }
      throw const AppFailure(
        'Failed to retake exam',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      throw AppFailure.fromDio(e, fallbackMessage: 'Failed to retake exam');
    }
  }

  /// GET /national-exams/years
  Future<List<Map<String, dynamic>>> getAvailableYears({
    int? gradeLevel,
    String? stream,
  }) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.nationalExamsYears,
        queryParameters: {
          'gradeLevel': ?gradeLevel,
          if (stream != null && stream.isNotEmpty) 'stream': stream,
        },
      );
      return ApiResponse.resourceList(
        response.data,
        keys: const ['years', 'items', 'results'],
      ).map(ApiResponse.asMap).whereType<Map<String, dynamic>>().toList();
    } on DioException catch (e) {
      throw AppFailure.fromDio(e, fallbackMessage: 'Failed to load exam years');
    }
  }

  /// GET /national-exams/years/:year/exams
  Future<List<ExamPaperItem>> getExamsForYear(
    int year, {
    int? gradeLevel,
    String? stream,
  }) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.nationalExamsByYear(year),
        queryParameters: {
          'gradeLevel': ?gradeLevel,
          if (stream != null && stream.isNotEmpty) 'stream': stream,
        },
      );
      return ApiResponse.resourceList(
            response.data,
            keys: const ['exams', 'items', 'results'],
          )
          .map(ApiResponse.asMap)
          .whereType<Map<String, dynamic>>()
          .map(ExamPaperItem.fromJson)
          .toList();
    } on DioException catch (e) {
      throw AppFailure.fromDio(
        e,
        fallbackMessage: 'Failed to load exams for $year',
      );
    }
  }

  /// POST /national-exams/purchases. Returns the server purchase request.
  Future<Map<String, dynamic>> createPurchaseRequest(
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.nationalExamPurchases,
        data: body,
      );
      return ApiResponse.resourceMap(
            response.data,
            keys: const ['purchase', 'request'],
          ) ??
          const {};
    } on DioException catch (e) {
      throw AppFailure.fromDio(
        e,
        fallbackMessage: 'Failed to create purchase request',
      );
    }
  }

  /// GET /national-exams/purchases
  Future<List<Map<String, dynamic>>> getPurchases() async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.nationalExamPurchases,
      );
      return ApiResponse.resourceList(
        response.data,
        keys: const ['purchases', 'items', 'results'],
      ).map(ApiResponse.asMap).whereType<Map<String, dynamic>>().toList();
    } on DioException catch (e) {
      throw AppFailure.fromDio(e, fallbackMessage: 'Failed to load purchases');
    }
  }

  /// POST /national-exams/:examId/retake
  Future<ExamAttempt> retakeExamAttempt(String examId) => retakeExam(examId);

  // ===========================================================================
  // TEMP SAVE-PROGRESS PROBE START
  // Temporary diagnostics for the backend 500 on PUT .../save-progress when
  // answers is non-empty. Delete this entire block and revert the
  // `_tempBuildSaveProgressPayload` call in `saveExamProgress` once the correct
  // backend answer shape is known.
  // ===========================================================================
  static const bool _enableTempSaveProgressProbe = true;
  static int? _tempWorkingSaveProgressVariant;

  static const List<String> _tempProbeVariantLabels = <String>[
    'textResponse="" + isFlagged',
    'textResponse="" without isFlagged',
    'textResponse=null without isFlagged',
    'questionId + selectedOptionId only',
    'selectedOptionId + selectedOptionIds[] + textResponse=""',
    'selectedOptionIds[] only + textResponse=""',
  ];

  static Map<String, dynamic> _tempProbeAnswer(
    int variant,
    ExamAnswerSubmission a,
  ) {
    switch (variant) {
      case 0:
        return {
          'questionId': a.questionId,
          'selectedOptionId': a.selectedOptionId,
          'textResponse': '',
          'isFlagged': a.isFlagged,
        };
      case 1:
        return {
          'questionId': a.questionId,
          'selectedOptionId': a.selectedOptionId,
          'textResponse': '',
        };
      case 2:
        return {
          'questionId': a.questionId,
          'selectedOptionId': a.selectedOptionId,
          'textResponse': null,
        };
      case 3:
        return {
          'questionId': a.questionId,
          'selectedOptionId': a.selectedOptionId,
        };
      case 4:
        return {
          'questionId': a.questionId,
          'selectedOptionId': a.selectedOptionId,
          'selectedOptionIds': [a.selectedOptionId],
          'textResponse': '',
          'isFlagged': a.isFlagged,
        };
      case 5:
        return {
          'questionId': a.questionId,
          'selectedOptionIds': [a.selectedOptionId],
          'textResponse': '',
        };
      default:
        return a.toSaveProgressJson();
    }
  }

  Map<String, dynamic> _tempBuildSaveProgressPayload({
    required int timeRemainingSeconds,
    required List<ExamAnswerSubmission> answers,
  }) {
    final variant = _tempWorkingSaveProgressVariant;
    return {
      'timeRemainingSeconds': timeRemainingSeconds,
      'answers': variant == null
          ? answers.map((a) => a.toSaveProgressJson()).toList()
          : answers.map((a) => _tempProbeAnswer(variant, a)).toList(),
    };
  }

  Future<bool> _tempProbeSaveProgress(
    String attemptId, {
    required int timeRemainingSeconds,
    required List<ExamAnswerSubmission> answers,
  }) async {
    debugPrint(
      '🧪 [SAVE-PROGRESS PROBE] Base payload returned 500; trying '
      '${_tempProbeVariantLabels.length} variants...',
    );
    for (var i = 0; i < _tempProbeVariantLabels.length; i++) {
      final payload = {
        'timeRemainingSeconds': timeRemainingSeconds,
        'answers': answers.map((a) => _tempProbeAnswer(i, a)).toList(),
      };
      try {
        final response = await _apiClient.client.put(
          ApiEndpoints.saveExamProgress(attemptId),
          data: payload,
          options: Options(validateStatus: (_) => true),
        );
        final ok =
            response.statusCode == 200 ||
            response.statusCode == 201 ||
            response.statusCode == 204;
        debugPrint(
          '🧪 [SAVE-PROGRESS PROBE] variant $i '
          '(${_tempProbeVariantLabels[i]}) -> ${response.statusCode} '
          'body=${response.data}',
        );
        if (ok) {
          _tempWorkingSaveProgressVariant = i;
          debugPrint(
            '🧪 [SAVE-PROGRESS PROBE] ✅ variant $i works. Payload: $payload',
          );
          return true;
        }
      } catch (e) {
        debugPrint(
          '🧪 [SAVE-PROGRESS PROBE] variant $i '
          '(${_tempProbeVariantLabels[i]}) threw: $e',
        );
      }
    }
    debugPrint(
      '🧪 [SAVE-PROGRESS PROBE] ❌ All variants failed. This is a backend '
      'handler/DB issue.',
    );
    return false;
  }
  // ===========================================================================
  // TEMP SAVE-PROGRESS PROBE END
  // ===========================================================================
}
