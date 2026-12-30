import 'dart:convert';
import 'package:dio/dio.dart';

import '../../../core/cache/cache_manager.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_response.dart';
import '../../../core/network/app_failure.dart';
import '../../../core/storage/storage_keys.dart';
import '../models/content_access.dart';
import '../models/curriculum_topic.dart';
import '../models/national_exam_models.dart';
import '../models/note_models.dart';
import '../models/topic_alignment_models.dart';
import 'api_notes_service.dart';
import 'notes_service.dart';

/// Service for curriculum topic discovery, multi-criteria filtering, and
/// bidirectional topic recommendations between Short Notes and Exams.
///
/// Reuses existing backend endpoints declared in [ApiEndpoints]:
/// - GET /student/subjects/:subjectId/topics
/// - GET /student/questions
/// - POST /student/custom-exams/start
/// - POST /student/custom-exams/:attemptId/submit
/// - GET /student/custom-exams/history
/// - GET /student/custom-exams/:attemptId
/// - GET /short-notes/subjects
/// - GET /short-notes/subjects/:subjectId
/// - GET /short-notes/notes
/// - GET /national-exams/recommendations
/// - GET /short-notes/recommendations
class TopicAlignmentService {
  final ApiClient _apiClient;
  final NotesService _notesService;
  final CacheManager _cacheManager;

  static const Duration _defaultCacheTtl = Duration(minutes: 5);

  List<NoteSubjectItem>? _shortNotesSubjectsCache;

  factory TopicAlignmentService({
    ApiClient? apiClient,
    NotesService? notesService,
    CacheManager? cacheManager,
  }) {
    final resolvedClient = apiClient ?? ApiClient();
    return TopicAlignmentService._internal(
      apiClient: resolvedClient,
      notesService: notesService ?? ApiNotesService(apiClient: resolvedClient),
      cacheManager: cacheManager ?? CacheManager.instance,
    );
  }

  TopicAlignmentService._internal({
    required ApiClient apiClient,
    required NotesService notesService,
    required CacheManager cacheManager,
  }) : _apiClient = apiClient,
       _notesService = notesService,
       _cacheManager = cacheManager;

  /// GET /student/subjects/:subjectId/topics?year=...&years=...&gradeLevel=...
  Future<List<CurriculumTopic>> getSubjectTopics(
    String subjectId, {
    int? year,
    List<int>? years,
    int? gradeLevel,
    bool forceRefresh = false,
  }) async {
    if (subjectId.trim().isEmpty) return const [];
    final effectiveYears = (years != null && years.isNotEmpty)
        ? (List<int>.from(years.toSet())..sort())
        : (year != null ? <int>[year] : const <int>[]);
    final cacheKey = StorageKeys.examSubjectTopicsCache(
      subjectId.trim(),
      effectiveYears.length == 1 ? effectiveYears.first : null,
      gradeLevel,
      years: effectiveYears.length > 1 ? effectiveYears : null,
    );
    return _cacheManager.get<List<CurriculumTopic>>(
      key: cacheKey,
      ttl: _defaultCacheTtl,
      forceRefresh: forceRefresh,
      fromJson: (raw) {
        final decoded = jsonDecode(raw);
        if (decoded is! List) return const [];
        return decoded
            .map(ApiResponse.asMap)
            .whereType<Map<String, dynamic>>()
            .map(CurriculumTopic.fromJson)
            .where((t) => t.id.isNotEmpty || t.name.isNotEmpty)
            .toList();
      },
      toJson: (topics) => jsonEncode(
        topics
            .map(
              (t) => {
                'id': t.id,
                'name': t.name,
                if (t.subjectId != null) 'subjectId': t.subjectId,
                if (t.subjectName != null) 'subjectName': t.subjectName,
                if (t.questionCount != null) 'questionCount': t.questionCount,
              },
            )
            .toList(),
      ),
      networkFetch: () async {
        try {
          final response = await _apiClient.client.get(
            ApiEndpoints.studentSubjectTopics(subjectId),
            queryParameters: {
              if (effectiveYears.length == 1) 'year': effectiveYears.first,
              if (effectiveYears.length > 1)
                'years': effectiveYears.join(','),
              'gradeLevel': ?gradeLevel,
            },
          );

          if (response.statusCode == 200 && response.data != null) {
            final list = ApiResponse.resourceList(
              response.data,
              keys: const ['topics', 'items', 'results'],
            );
            return list
                .map(ApiResponse.asMap)
                .whereType<Map<String, dynamic>>()
                .map(CurriculumTopic.fromJson)
                .where((t) => t.id.isNotEmpty || t.name.isNotEmpty)
                .toList();
          }
          return const [];
        } on DioException catch (e) {
          if (e.response?.statusCode == 404) return const [];
          throw AppFailure.fromDio(e, fallbackMessage: 'Failed to load topics');
        }
      },
    );
  }

  /// GET /student/questions?subjectId=...&topicId=...&year(s)=...&page=...&limit=...
  /// Returns DB-paginated filtered questions along with `totalCount`,
  /// `totalPages`, `hasMore`, and `lockedExamsCount`.
  Future<FilteredQuestionsPage> filterQuestionsPaginated({
    required String subjectId,
    String? topicId,
    int? year,
    List<int>? years,
    int? gradeLevel,
    int page = 1,
    int limit = 10,
  }) async {
    if (subjectId.trim().isEmpty) return const FilteredQuestionsPage();

    final effectiveYears = (years != null && years.isNotEmpty)
        ? (List<int>.from(years.toSet())..sort())
        : (year != null ? <int>[year] : const <int>[]);

    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.studentQuestions,
        queryParameters: {
          'subjectId': subjectId,
          if (topicId != null && topicId.isNotEmpty) 'topicId': topicId,
          if (effectiveYears.length == 1) 'year': effectiveYears.first,
          if (effectiveYears.length > 1) 'years': effectiveYears.join(','),
          'gradeLevel': ?gradeLevel,
          'page': page,
          'limit': limit.clamp(1, 100),
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        return FilteredQuestionsPage.fromDynamic(response.data);
      }
      return const FilteredQuestionsPage();
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return const FilteredQuestionsPage();
      throw AppFailure.fromDio(
        e,
        fallbackMessage: 'Failed to filter exam questions',
      );
    }
  }

  /// GET /student/questions?subjectId=...&topicId=...&year(s)=...&gradeLevel=...
  Future<List<FilteredExamQuestionItem>> filterQuestions({
    required String subjectId,
    String? topicId,
    int? year,
    List<int>? years,
    int? gradeLevel,
    int page = 1,
    int limit = 10,
  }) async {
    final result = await filterQuestionsPaginated(
      subjectId: subjectId,
      topicId: topicId,
      year: year,
      years: years,
      gradeLevel: gradeLevel,
      page: page,
      limit: limit,
    );
    return result.questions;
  }

  /// GET /short-notes/notes?gradeLevel=...&subjectId=...&topicId=...&year=...
  Future<List<RecommendedShortNoteItem>> filterShortNotes({
    String? subjectId,
    String? topicId,
    int? gradeLevel,
    int? year,
  }) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.shortNotesList,
        queryParameters: {
          if (subjectId != null && subjectId.isNotEmpty) 'subjectId': subjectId,
          if (topicId != null && topicId.isNotEmpty) 'topicId': topicId,
          'gradeLevel': ?gradeLevel,
          'year': ?year,
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        final list = ApiResponse.resourceList(
          response.data,
          keys: const ['notes', 'chapters', 'shortNotes', 'items', 'results'],
        );
        return list
            .map(ApiResponse.asMap)
            .whereType<Map<String, dynamic>>()
            .map(RecommendedShortNoteItem.fromJson)
            .toList();
      }
      return const [];
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return const [];
      throw AppFailure.fromDio(e, fallbackMessage: 'Failed to filter short notes');
    }
  }

  /// GET /national-exams/recommendations?topicId=...
  Future<ExamRecommendationsResponse> getExamRecommendationsByTopic(
    String topicId, {
    bool forceRefresh = false,
  }) async {
    final cleanId = topicId.trim();
    if (cleanId.isEmpty) return const ExamRecommendationsResponse();
    final cacheKey = StorageKeys.examRecommendationsCache(cleanId);

    return _cacheManager.get<ExamRecommendationsResponse>(
      key: cacheKey,
      ttl: _defaultCacheTtl,
      forceRefresh: forceRefresh,
      fromJson: (raw) => ExamRecommendationsResponse.fromDynamic(jsonDecode(raw)),
      toJson: (rec) => jsonEncode({
        if (rec.topic != null)
          'topic': {
            'id': rec.topic!.id,
            'name': rec.topic!.name,
            if (rec.topic!.subjectId != null) 'subjectId': rec.topic!.subjectId,
            if (rec.topic!.subjectName != null)
              'subjectName': rec.topic!.subjectName,
          },
        'exams': rec.exams
            .map(
              (e) => {
                'id': e.id,
                'title': e.title,
                if (e.subjectId != null) 'subjectId': e.subjectId,
                if (e.subjectName != null) 'subjectName': e.subjectName,
                if (e.topicId != null) 'topicId': e.topicId,
                if (e.topicName != null) 'topicName': e.topicName,
                if (e.year != null) 'year': e.year,
                if (e.gradeLevel != null) 'gradeLevel': e.gradeLevel,
                if (e.durationMinutes != null)
                  'durationMinutes': e.durationMinutes,
                if (e.totalQuestions != null) 'totalQuestions': e.totalQuestions,
                if (e.matchingQuestionsCount != null)
                  'matchingQuestionsCount': e.matchingQuestionsCount,
                'userStatus': e.userStatus.name.toUpperCase(),
                if (e.attemptId != null) 'attemptId': e.attemptId,
                'accessState': e.access.state.name.toUpperCase(),
                'isLocked': e.access.isLocked,
              },
            )
            .toList(),
        'sampleQuestions': rec.sampleQuestions
            .map(
              (q) => {
                'id': q.id,
                'text': q.text,
                if (q.resourceUrl != null) 'resourceUrl': q.resourceUrl,
                if (q.order != null) 'order': q.order,
                if (q.topicId != null) 'topicId': q.topicId,
                if (q.topicName != null) 'topicName': q.topicName,
                if (q.subjectId != null) 'subjectId': q.subjectId,
                if (q.subjectName != null) 'subjectName': q.subjectName,
                if (q.examId != null) 'examId': q.examId,
                if (q.examTitle != null) 'examTitle': q.examTitle,
                if (q.year != null) 'year': q.year,
                if (q.gradeLevel != null) 'gradeLevel': q.gradeLevel,
                'options': q.options
                    .map(
                      (o) => {
                        'id': o.id,
                        'text': o.text,
                        if (o.label != null) 'label': o.label,
                      },
                    )
                    .toList(),
                'accessState': q.access.state.name.toUpperCase(),
                'isLocked': q.access.isLocked,
              },
            )
            .toList(),
      }),
      networkFetch: () async {
        try {
          final response = await _apiClient.client.get(
            ApiEndpoints.examRecommendations,
            queryParameters: {'topicId': cleanId},
          );
          if (response.statusCode == 200 && response.data != null) {
            return ExamRecommendationsResponse.fromDynamic(response.data);
          }
          return const ExamRecommendationsResponse();
        } on DioException catch (e) {
          if (e.response?.statusCode == 404) {
            return const ExamRecommendationsResponse();
          }
          throw AppFailure.fromDio(
            e,
            fallbackMessage: 'Failed to load related exams',
          );
        }
      },
    );
  }

  /// GET /short-notes/recommendations?topicId=...
  Future<ShortNotesRecommendationsResponse> getShortNotesRecommendationsByTopic(
    String topicId, {
    bool forceRefresh = false,
  }) async {
    final cleanId = topicId.trim();
    if (cleanId.isEmpty) {
      return const ShortNotesRecommendationsResponse();
    }
    final cacheKey = StorageKeys.shortNotesRecommendationsCache(cleanId);

    return _cacheManager.get<ShortNotesRecommendationsResponse>(
      key: cacheKey,
      ttl: _defaultCacheTtl,
      forceRefresh: forceRefresh,
      fromJson: (raw) =>
          ShortNotesRecommendationsResponse.fromDynamic(jsonDecode(raw)),
      toJson: (rec) => jsonEncode({
        if (rec.topic != null)
          'topic': {
            'id': rec.topic!.id,
            'name': rec.topic!.name,
            if (rec.topic!.subjectId != null) 'subjectId': rec.topic!.subjectId,
            if (rec.topic!.subjectName != null)
              'subjectName': rec.topic!.subjectName,
          },
        'notes': rec.notes
            .map(
              (n) => {
                'id': n.id,
                'chapterId': n.chapterId,
                'chapterNumber': n.chapterNumber,
                'title': n.title,
                'description': n.description,
                if (n.subjectId != null) 'subjectId': n.subjectId,
                if (n.subjectName != null) 'subjectName': n.subjectName,
                if (n.topicId != null) 'topicId': n.topicId,
                if (n.topicName != null) 'topicName': n.topicName,
                if (n.gradeLevel != null) 'gradeLevel': n.gradeLevel,
                if (n.year != null) 'year': n.year,
                'pageCount': n.pageCount,
                'fileSize': n.fileSize,
                if (n.pdfUrl != null) 'pdfUrl': n.pdfUrl,
                'accessState': n.access.state.name.toUpperCase(),
                'isLocked': n.access.isLocked,
              },
            )
            .toList(),
      }),
      networkFetch: () async {
        try {
          final response = await _apiClient.client.get(
            ApiEndpoints.shortNotesRecommendations,
            queryParameters: {'topicId': cleanId},
          );
          if (response.statusCode == 200 && response.data != null) {
            return ShortNotesRecommendationsResponse.fromDynamic(response.data);
          }
          return const ShortNotesRecommendationsResponse();
        } on DioException catch (e) {
          if (e.response?.statusCode == 404) {
            return const ShortNotesRecommendationsResponse();
          }
          throw AppFailure.fromDio(
            e,
            fallbackMessage: 'Failed to load related short notes',
          );
        }
      },
    );
  }

  /// POST /student/custom-exams/start
  ///
  /// Starts a topic-filtered (or year-filtered) custom exam for the given
  /// [subjectId]. Only call when the student explicitly chooses to start practice.
  ///
  /// Throws [CustomExamLockedException] on HTTP 403 (`isPurchaseRequired: true`)
  /// and [CustomExamEmptyException] on HTTP 404 (no matching questions).
  Future<ExamAttempt> startCustomTopicExam({
    required String subjectId,
    String? topicId,
    int? year,
    List<int>? years,
    int? gradeLevel,
    int? page,
    int? limit,
    bool shuffle = false,
    int? durationMinutes,
    int? passingScore,
    String? title,
  }) async {
    if (subjectId.trim().isEmpty) {
      throw Exception('Subject is required to start a topic exam.');
    }
    final effectiveYears = (years != null && years.isNotEmpty)
        ? (List<int>.from(years.toSet())..sort())
        : (year != null ? <int>[year] : const <int>[]);
    if ((topicId == null || topicId.trim().isEmpty) && effectiveYears.isEmpty) {
      throw Exception('Topic or exam year is required to start a custom exam.');
    }

    try {
      final body = <String, dynamic>{
        'subjectId': subjectId.trim(),
        if (topicId != null && topicId.trim().isNotEmpty)
          'topicId': topicId.trim(),
        if (effectiveYears.length == 1) 'year': effectiveYears.first,
        if (effectiveYears.length > 1) 'years': effectiveYears,
        'gradeLevel': ?gradeLevel,
        if (page != null && page > 0) 'page': page,
        if (limit != null && limit > 0) 'limit': limit.clamp(1, 200),
        if (shuffle) 'shuffle': shuffle,
        if (durationMinutes != null && durationMinutes > 0)
          'durationMinutes': durationMinutes,
        'passingScore': ?passingScore,
        if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
      };

      final response = await _apiClient.client.post(
        ApiEndpoints.customExamStart,
        data: body,
      );

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          response.data != null) {
        final map = ApiResponse.resourceMap(
          response.data,
          keys: const ['attempt', 'exam', 'data'],
        );
        if (map != null) {
          return ExamAttempt.fromJson(map, isCustomExam: true);
        }
      }
      throw const AppFailure(
        'Failed to start topic practice exam.',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final dataMap = ApiResponse.asMap(e.response?.data);
      final msg =
          ApiResponse.message(e.response?.data) ??
          e.message ??
          'Failed to start topic practice exam';

      if (status == 403) {
        final lockedCountRaw = dataMap?['lockedExamsCount'];
        final lockedCount = lockedCountRaw is num ? lockedCountRaw.toInt() : 0;
        throw CustomExamLockedException(
          message: msg,
          lockedExamsCount: lockedCount,
        );
      }
      if (status == 404) {
        throw CustomExamEmptyException(msg);
      }
      throw AppFailure.fromDio(
        e,
        fallbackMessage: 'Failed to start topic practice exam',
      );
    }
  }

  /// PUT /student/custom-exams/:attemptId/save-progress
  /// Autosaves custom exam choices, flags, and countdown timer.
  Future<bool> saveCustomExamProgress(
    String attemptId, {
    required int timeRemainingSeconds,
    required List<ExamAnswerSubmission> answers,
  }) async {
    try {
      final response = await _apiClient.client.put(
        ApiEndpoints.customExamSaveProgress(attemptId),
        data: {
          'timeRemainingSeconds': timeRemainingSeconds,
          'answers': answers.map((a) => a.toSaveProgressJson()).toList(),
        },
      );
      return response.statusCode == 200 ||
          response.statusCode == 201 ||
          response.statusCode == 204;
    } on DioException {
      return false;
    }
  }

  /// POST /student/custom-exams/:attemptId/pause
  /// Pauses a custom exam attempt and returns authoritative status & remaining time.
  Future<AttemptStateResponse> pauseCustomExamAttempt(
    String attemptId, {
    int? timeRemainingSeconds,
    List<ExamAnswerSubmission>? answers,
  }) async {
    try {
      final hasBody = timeRemainingSeconds != null || answers != null;
      final response = await _apiClient.client.post(
        ApiEndpoints.customExamPause(attemptId),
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
      if ((response.statusCode == 200 || response.statusCode == 201) &&
          response.data != null) {
        final map = ApiResponse.resourceMap(
          response.data,
          keys: const ['attempt', 'exam', 'data'],
        );
        if (map != null) return AttemptStateResponse.fromJson(map);
      }
      throw const AppFailure(
        'Failed to pause custom exam attempt',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      throw AppFailure.fromDio(
        e,
        fallbackMessage: 'Failed to pause custom exam',
      );
    }
  }

  /// POST /student/custom-exams/:attemptId/resume
  /// Resumes a paused custom exam attempt and returns authoritative status & remaining time.
  Future<AttemptStateResponse> resumeCustomExamAttempt(String attemptId) async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.customExamResume(attemptId),
      );
      if ((response.statusCode == 200 || response.statusCode == 201) &&
          response.data != null) {
        final map = ApiResponse.resourceMap(
          response.data,
          keys: const ['attempt', 'exam', 'data'],
        );
        if (map != null) return AttemptStateResponse.fromJson(map);
      }
      throw const AppFailure(
        'Failed to resume custom exam attempt',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      throw AppFailure.fromDio(
        e,
        fallbackMessage: 'Failed to resume custom exam',
      );
    }
  }

  /// POST /student/custom-exams/:attemptId/retake
  /// Starts a fresh custom exam attempt with the same questions, filters, and settings.
  /// Throws [AppFailure] with `statusCode == 409` if an `IN_PROGRESS` or `PAUSED`
  /// attempt already exists.
  Future<ExamAttempt> retakeCustomExamAttempt(String attemptId) async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.customExamRetake(attemptId),
      );
      if ((response.statusCode == 200 || response.statusCode == 201) &&
          response.data != null) {
        final map = ApiResponse.resourceMap(
          response.data,
          keys: const ['attempt', 'exam', 'data'],
        );
        if (map != null) {
          return ExamAttempt.fromJson(map, isCustomExam: true);
        }
      }
      throw const AppFailure(
        'Failed to retake custom exam',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      throw AppFailure.fromDio(
        e,
        fallbackMessage: 'Failed to retake custom exam',
      );
    }
  }

  /// POST /student/custom-exams/:attemptId/submit
  Future<ExamResultReview> submitCustomTopicExam(
    String attemptId, {
    required List<ExamAnswerSubmission> answers,
    int? timeRemainingSeconds,
  }) async {
    try {
      final payload = <String, dynamic>{
        'answers': answers
            .map((a) => {...a.toSubmitJson(), 'textResponse': null})
            .toList(),
        'timeRemainingSeconds': ?timeRemainingSeconds,
      };
      final response = await _apiClient.client.post(
        ApiEndpoints.customExamSubmit(attemptId),
        data: payload,
      );

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          response.data != null) {
        final map = ApiResponse.resourceMap(
          response.data,
          keys: const ['result', 'attempt', 'review'],
        );
        if (map != null) return ExamResultReview.fromJson(map);
      }
      throw const AppFailure(
        'Failed to submit custom exam',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      throw AppFailure.fromDio(e, fallbackMessage: 'Failed to submit custom exam');
    }
  }

  /// GET /student/custom-exams/history (API v2.2.0)
  Future<CustomExamHistoryResponse> getCustomExamHistory({
    String? subjectId,
    String? topicId,
    int? gradeLevel,
    String? status,
    int limit = 50,
  }) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.customExamHistory,
        queryParameters: {
          if (subjectId != null && subjectId.isNotEmpty) 'subjectId': subjectId,
          if (topicId != null && topicId.isNotEmpty) 'topicId': topicId,
          'gradeLevel': ?gradeLevel,
          if (status != null && status.isNotEmpty) 'status': status,
          'limit': limit,
        },
      );
      if (response.statusCode == 200 && response.data != null) {
        return CustomExamHistoryResponse.fromDynamic(response.data);
      }
      return const CustomExamHistoryResponse();
    } on DioException catch (e) {
      throw AppFailure.fromDio(
        e,
        fallbackMessage: 'Failed to fetch custom exam history',
      );
    }
  }

  /// GET /student/custom-exams/:attemptId
  /// Fetches a submitted custom exam attempt for review.
  Future<ExamResultReview> getCustomExamAttempt(String attemptId) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.customExamDetail(attemptId),
      );
      if (response.statusCode == 200 && response.data != null) {
        final map = ApiResponse.resourceMap(
          response.data,
          keys: const ['result', 'attempt', 'review'],
        );
        if (map != null) return ExamResultReview.fromJson(map);
      }
      throw const AppFailure(
        'Failed to fetch custom exam attempt',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      throw AppFailure.fromDio(
        e,
        fallbackMessage: 'Failed to fetch custom exam attempt',
      );
    }
  }

  /// GET /student/custom-exams/:attemptId
  /// Fetches an `IN_PROGRESS` custom exam attempt so the student can resume it
  /// in [NationalExamAttemptScreen].
  Future<ExamAttempt> getCustomExamAttemptForResume(String attemptId) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.customExamDetail(attemptId),
      );
      if (response.statusCode == 200 && response.data != null) {
        final map = ApiResponse.resourceMap(
          response.data,
          keys: const ['attempt', 'exam', 'data'],
        );
        if (map != null) {
          return ExamAttempt.fromJson(map, isCustomExam: true);
        }
      }
      throw const AppFailure(
        'Failed to resume custom exam attempt',
        failureKind: AppFailureKind.generic,
      );
    } on DioException catch (e) {
      throw AppFailure.fromDio(
        e,
        fallbackMessage: 'Failed to resume custom exam attempt',
      );
    }
  }

  /// Returns true when [itemGrade] belongs to the same grade/curriculum tier
  /// as [targetGrade] (Primary <= 8 vs High School 9..12).
  static bool isGradeCompatible(int? itemGrade, int? targetGrade) {
    if (itemGrade == null || targetGrade == null) return true;
    if (targetGrade <= 8) return itemGrade == targetGrade;
    return itemGrade >= 9;
  }

  /// Filters, ranks (exact topic + subject + grade first), deduplicates, and
  /// strips locked question text from exam recommendations.
  static ExamRecommendationsResponse alignExamRecommendations(
    ExamRecommendationsResponse raw, {
    String? topicId,
    String? subjectId,
    int? gradeLevel,
  }) {
    final targetTopic = topicId?.trim() ?? '';
    final targetSubject = subjectId?.trim() ?? '';

    final seenExamKeys = <String>{};
    final alignedExams = <RecommendedExamItem>[];
    for (final exam in raw.exams) {
      final itemSubject = exam.subjectId?.trim() ?? '';
      if (targetSubject.isNotEmpty &&
          itemSubject.isNotEmpty &&
          itemSubject != targetSubject) {
        continue;
      }
      final itemTopic = exam.topicId?.trim() ?? '';
      if (targetTopic.isNotEmpty &&
          itemTopic.isNotEmpty &&
          itemTopic != targetTopic) {
        continue;
      }
      if (!isGradeCompatible(exam.gradeLevel, gradeLevel)) {
        continue;
      }
      final dedupKey = exam.id.isNotEmpty
          ? exam.id
          : '${exam.title.toLowerCase()}_${exam.year ?? ''}';
      if (dedupKey.isEmpty || !seenExamKeys.add(dedupKey)) continue;
      alignedExams.add(exam);
    }

    int examScore(RecommendedExamItem item) {
      var score = 0;
      if (targetTopic.isNotEmpty && item.topicId?.trim() == targetTopic) {
        score += 4;
      }
      if (targetSubject.isNotEmpty && item.subjectId?.trim() == targetSubject) {
        score += 2;
      }
      if (gradeLevel != null && item.gradeLevel == gradeLevel) {
        score += 1;
      }
      if (!item.access.requiresPurchase) score += 1;
      return score;
    }

    alignedExams.sort((a, b) => examScore(b).compareTo(examScore(a)));

    final seenQuestionKeys = <String>{};
    final alignedQuestions = <FilteredExamQuestionItem>[];
    for (final q in raw.sampleQuestions) {
      final itemSubject = q.subjectId?.trim() ?? '';
      if (targetSubject.isNotEmpty &&
          itemSubject.isNotEmpty &&
          itemSubject != targetSubject) {
        continue;
      }
      final itemTopic = q.topicId?.trim() ?? '';
      if (targetTopic.isNotEmpty &&
          itemTopic.isNotEmpty &&
          itemTopic != targetTopic) {
        continue;
      }
      if (!isGradeCompatible(q.gradeLevel, gradeLevel)) {
        continue;
      }
      final dedupKey = q.id.isNotEmpty ? q.id : q.text.trim().toLowerCase();
      if (dedupKey.isEmpty || !seenQuestionKeys.add(dedupKey)) continue;

      // Never expose locked question text or options in recommendations.
      final sanitized = q.access.requiresPurchase
          ? FilteredExamQuestionItem(
              id: q.id,
              text: '',
              resourceUrl: null,
              order: q.order,
              topicId: q.topicId,
              topicName: q.topicName,
              subjectId: q.subjectId,
              subjectName: q.subjectName,
              examId: q.examId,
              examTitle: q.examTitle,
              year: q.year,
              gradeLevel: q.gradeLevel,
              options: const [],
              explanation: null,
              access: q.access,
            )
          : q;
      alignedQuestions.add(sanitized);
    }

    int questionScore(FilteredExamQuestionItem item) {
      var score = 0;
      if (targetTopic.isNotEmpty && item.topicId?.trim() == targetTopic) {
        score += 4;
      }
      if (targetSubject.isNotEmpty && item.subjectId?.trim() == targetSubject) {
        score += 2;
      }
      if (gradeLevel != null && item.gradeLevel == gradeLevel) {
        score += 1;
      }
      return score;
    }

    alignedQuestions.sort((a, b) => questionScore(b).compareTo(questionScore(a)));

    return ExamRecommendationsResponse(
      topic: raw.topic,
      exams: alignedExams,
      sampleQuestions: alignedQuestions,
    );
  }

  /// Filters, ranks (exact topic + subject + grade first), and deduplicates
  /// recommended Short Notes.
  static ShortNotesRecommendationsResponse alignShortNoteRecommendations(
    ShortNotesRecommendationsResponse raw, {
    String? topicId,
    String? subjectId,
    int? gradeLevel,
  }) {
    final targetTopic = topicId?.trim() ?? '';
    final targetSubject = subjectId?.trim() ?? '';

    final seenKeys = <String>{};
    final alignedNotes = <RecommendedShortNoteItem>[];
    for (final note in raw.notes) {
      final itemSubject = note.subjectId?.trim() ?? '';
      if (targetSubject.isNotEmpty &&
          itemSubject.isNotEmpty &&
          itemSubject != targetSubject) {
        continue;
      }
      final itemTopic = note.topicId?.trim() ?? '';
      if (targetTopic.isNotEmpty &&
          itemTopic.isNotEmpty &&
          itemTopic != targetTopic) {
        continue;
      }
      if (!isGradeCompatible(note.gradeLevel, gradeLevel)) {
        continue;
      }
      final dedupKey = note.chapterId.isNotEmpty ? note.chapterId : note.id;
      if (dedupKey.isEmpty || !seenKeys.add(dedupKey)) continue;
      alignedNotes.add(note);
    }

    int noteScore(RecommendedShortNoteItem item) {
      var score = 0;
      if (targetTopic.isNotEmpty && item.topicId?.trim() == targetTopic) {
        score += 4;
      }
      if (targetSubject.isNotEmpty && item.subjectId?.trim() == targetSubject) {
        score += 2;
      }
      if (gradeLevel != null && item.gradeLevel == gradeLevel) {
        score += 1;
      }
      if (!item.access.requiresPurchase) score += 1;
      return score;
    }

    alignedNotes.sort((a, b) => noteScore(b).compareTo(noteScore(a)));

    return ShortNotesRecommendationsResponse(
      topic: raw.topic,
      notes: alignedNotes,
    );
  }

  /// Short Notes -> Related Exams:
  /// Fetches topic recommendations via `GET /national-exams/recommendations`
  /// and supplements sample questions with `GET /student/questions` when needed.
  Future<ExamRecommendationsResponse> getRelatedExamsForNote({
    String? topicId,
    String? subjectId,
    int? gradeLevel,
    int? year,
    bool forceRefresh = false,
  }) async {
    final cleanTopic = topicId?.trim() ?? '';
    final cleanSubject = subjectId?.trim() ?? '';
    if (cleanTopic.isEmpty) {
      return const ExamRecommendationsResponse();
    }

    var rec = await getExamRecommendationsByTopic(
      cleanTopic,
      forceRefresh: forceRefresh,
    );

    if (rec.sampleQuestions.isEmpty && cleanSubject.isNotEmpty) {
      try {
        final questions = await filterQuestions(
          subjectId: cleanSubject,
          topicId: cleanTopic,
          gradeLevel:
              (gradeLevel != null && gradeLevel <= 8) ? gradeLevel : null,
          year: year,
        );
        if (questions.isNotEmpty) {
          rec = ExamRecommendationsResponse(
            topic: rec.topic,
            exams: rec.exams,
            sampleQuestions: questions,
          );
        }
      } catch (_) {
        // Non-fatal: still return whatever exam recommendations loaded.
      }
    }

    return alignExamRecommendations(
      rec,
      topicId: cleanTopic,
      subjectId: cleanSubject,
      gradeLevel: gradeLevel,
    );
  }

  /// Exams -> Related Short Notes:
  /// Fetches recommendations via `GET /short-notes/recommendations?topicId=...`,
  /// enforces ID/grade alignment and deduplication, and falls back to the
  /// documented Short Notes endpoints (`GET /short-notes/subjects`,
  /// `GET /short-notes/subjects/:subjectId`, `GET /short-notes/notes`) when
  /// the dedicated recommendation list is empty.
  Future<ShortNotesRecommendationsResponse> getRelatedShortNotesForExam({
    String? topicId,
    String? subjectId,
    String? subjectName,
    int? gradeLevel,
    bool forceRefresh = false,
  }) async {
    final cleanTopic = topicId?.trim() ?? '';
    final cleanSubject = subjectId?.trim() ?? '';
    if (cleanTopic.isEmpty) {
      return const ShortNotesRecommendationsResponse();
    }

    final rawRec = await getShortNotesRecommendationsByTopic(
      cleanTopic,
      forceRefresh: forceRefresh,
    );
    final aligned = alignShortNoteRecommendations(
      rawRec,
      topicId: cleanTopic,
      subjectId: cleanSubject,
      gradeLevel: gradeLevel,
    );
    if (aligned.notes.isNotEmpty) return aligned;

    // Fallback to documented Short Notes endpoints when recommendations are empty.
    try {
      var resolvedSubjectId = cleanSubject;
      var resolvedSubjectName = subjectName?.trim() ?? '';

      if (resolvedSubjectId.isEmpty) {
        _shortNotesSubjectsCache ??=
            await _notesService.getShortNotesSubjects();
        for (final sub in _shortNotesSubjectsCache!) {
          if (resolvedSubjectName.isNotEmpty &&
              sub.name.toLowerCase() == resolvedSubjectName.toLowerCase()) {
            resolvedSubjectId = sub.id;
            resolvedSubjectName = sub.name;
            break;
          }
        }
      }

      final fallbackNotes = <RecommendedShortNoteItem>[];
      final queryGrade =
          (gradeLevel != null && gradeLevel <= 8) ? gradeLevel : null;

      if (resolvedSubjectId.isNotEmpty) {
        final detail = await _notesService.getSubjectNotesDetails(
          resolvedSubjectId,
          gradeLevel: queryGrade,
          topicId: cleanTopic,
        );
        for (final chapter in detail.chapters) {
          final chapterHasExplicitTopic =
              (chapter.topicId != null && chapter.topicId!.isNotEmpty) ||
              chapter.topics.any((t) => t.id.isNotEmpty);
          final matchesTopic =
              chapter.topicId == cleanTopic ||
              chapter.topics.any((t) => t.id == cleanTopic) ||
              chapter.notes.any((n) => n.topicId == cleanTopic);

          if (chapterHasExplicitTopic && !matchesTopic) continue;

          fallbackNotes.add(
            RecommendedShortNoteItem(
              id: chapter.id,
              chapterId: chapter.id,
              chapterNumber: chapter.chapterNumber,
              title: chapter.title,
              description: chapter.description,
              subjectId: chapter.subjectId ?? detail.subjectId,
              subjectName: chapter.subjectName ?? detail.subjectTitle,
              topicId: chapter.topicId ?? cleanTopic,
              topicName: chapter.topicName ?? rawRec.topic?.name,
              gradeLevel: chapter.gradeLevel ?? detail.selectedGrade,
              year: chapter.year,
              pageCount: chapter.pageCount,
              fileSize: chapter.fileSize,
              pdfUrl: chapter.pdfUrl,
              access: resolveContentAccess(chapter.access, detail.access),
            ),
          );
        }
      }

      if (fallbackNotes.isEmpty) {
        final listed = await filterShortNotes(
          subjectId: resolvedSubjectId.isNotEmpty ? resolvedSubjectId : null,
          topicId: cleanTopic,
          gradeLevel: queryGrade,
        );
        fallbackNotes.addAll(listed);
      }

      if (fallbackNotes.isNotEmpty) {
        return alignShortNoteRecommendations(
          ShortNotesRecommendationsResponse(
            topic: rawRec.topic,
            notes: fallbackNotes,
          ),
          topicId: cleanTopic,
          subjectId: resolvedSubjectId,
          gradeLevel: gradeLevel,
        );
      }
    } catch (_) {
      // Return empty aligned response gracefully if fallback endpoints fail.
    }

    return aligned;
  }

  void clearCaches() {
    _shortNotesSubjectsCache = null;
  }
}
