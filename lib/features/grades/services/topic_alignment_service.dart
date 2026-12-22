import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_response.dart';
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
/// - GET /student/custom-exams/:attemptId
/// - GET /short-notes/subjects
/// - GET /short-notes/subjects/:subjectId
/// - GET /short-notes/notes
/// - GET /national-exams/recommendations
/// - GET /short-notes/recommendations
class TopicAlignmentService {
  final ApiClient _apiClient;
  final NotesService _notesService;

  // Lightweight session caches keyed by topicId / query so moving between
  // questions doesn't spam identical requests.
  final Map<String, ExamRecommendationsResponse> _examRecCache = {};
  final Map<String, ShortNotesRecommendationsResponse> _noteRecCache = {};
  final Map<String, List<CurriculumTopic>> _topicsCache = {};
  List<NoteSubjectItem>? _shortNotesSubjectsCache;

  TopicAlignmentService({
    ApiClient? apiClient,
    NotesService? notesService,
  }) : _apiClient = apiClient ?? ApiClient(),
       _notesService =
           notesService ??
           ApiNotesService(apiClient: apiClient ?? ApiClient());

  /// GET /student/subjects/:subjectId/topics?year=...&gradeLevel=...
  Future<List<CurriculumTopic>> getSubjectTopics(
    String subjectId, {
    int? year,
    int? gradeLevel,
    bool forceRefresh = false,
  }) async {
    if (subjectId.trim().isEmpty) return const [];
    final cacheKey = '${subjectId}_${year ?? 'all'}_${gradeLevel ?? 'all'}';
    if (!forceRefresh && _topicsCache.containsKey(cacheKey)) {
      return _topicsCache[cacheKey]!;
    }

    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.studentSubjectTopics(subjectId),
        queryParameters: {
          if (year != null) 'year': year,
          if (gradeLevel != null) 'gradeLevel': gradeLevel,
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        final list = ApiResponse.resourceList(
          response.data,
          keys: const ['topics', 'items', 'results'],
        );
        final parsed = list
            .map(ApiResponse.asMap)
            .whereType<Map<String, dynamic>>()
            .map(CurriculumTopic.fromJson)
            .where((t) => t.id.isNotEmpty || t.name.isNotEmpty)
            .toList();
        _topicsCache[cacheKey] = parsed;
        return parsed;
      }
      return const [];
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return const [];
      final msg =
          ApiResponse.message(e.response?.data) ??
          e.message ??
          'Failed to load topics';
      throw Exception(msg);
    }
  }

  /// GET /student/questions?subjectId=...&topicId=...&year=...&gradeLevel=...
  Future<List<FilteredExamQuestionItem>> filterQuestions({
    required String subjectId,
    String? topicId,
    int? year,
    int? gradeLevel,
  }) async {
    if (subjectId.trim().isEmpty) return const [];

    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.studentQuestions,
        queryParameters: {
          'subjectId': subjectId,
          if (topicId != null && topicId.isNotEmpty) 'topicId': topicId,
          if (year != null) 'year': year,
          if (gradeLevel != null) 'gradeLevel': gradeLevel,
        },
      );

      if (response.statusCode == 200 && response.data != null) {
        final list = ApiResponse.resourceList(
          response.data,
          keys: const ['questions', 'items', 'results'],
        );
        return list
            .map(ApiResponse.asMap)
            .whereType<Map<String, dynamic>>()
            .map(FilteredExamQuestionItem.fromJson)
            .toList();
      }
      return const [];
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return const [];
      final msg =
          ApiResponse.message(e.response?.data) ??
          e.message ??
          'Failed to filter exam questions';
      throw Exception(msg);
    }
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
          if (gradeLevel != null) 'gradeLevel': gradeLevel,
          if (year != null) 'year': year,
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
      final msg =
          ApiResponse.message(e.response?.data) ??
          e.message ??
          'Failed to filter short notes';
      throw Exception(msg);
    }
  }

  /// GET /national-exams/recommendations?topicId=...
  Future<ExamRecommendationsResponse> getExamRecommendationsByTopic(
    String topicId, {
    bool forceRefresh = false,
  }) async {
    if (topicId.trim().isEmpty) return const ExamRecommendationsResponse();
    if (!forceRefresh && _examRecCache.containsKey(topicId)) {
      return _examRecCache[topicId]!;
    }

    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.examRecommendations,
        queryParameters: {'topicId': topicId},
      );
      if (response.statusCode == 200 && response.data != null) {
        final parsed = ExamRecommendationsResponse.fromDynamic(response.data);
        _examRecCache[topicId] = parsed;
        return parsed;
      }
      return const ExamRecommendationsResponse();
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return const ExamRecommendationsResponse();
      }
      final msg =
          ApiResponse.message(e.response?.data) ??
          e.message ??
          'Failed to load related exams';
      throw Exception(msg);
    }
  }

  /// GET /short-notes/recommendations?topicId=...
  Future<ShortNotesRecommendationsResponse> getShortNotesRecommendationsByTopic(
    String topicId, {
    bool forceRefresh = false,
  }) async {
    if (topicId.trim().isEmpty) {
      return const ShortNotesRecommendationsResponse();
    }
    if (!forceRefresh && _noteRecCache.containsKey(topicId)) {
      return _noteRecCache[topicId]!;
    }

    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.shortNotesRecommendations,
        queryParameters: {'topicId': topicId},
      );
      if (response.statusCode == 200 && response.data != null) {
        final parsed = ShortNotesRecommendationsResponse.fromDynamic(
          response.data,
        );
        _noteRecCache[topicId] = parsed;
        return parsed;
      }
      return const ShortNotesRecommendationsResponse();
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return const ShortNotesRecommendationsResponse();
      }
      final msg =
          ApiResponse.message(e.response?.data) ??
          e.message ??
          'Failed to load related short notes';
      throw Exception(msg);
    }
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
    int? gradeLevel,
    int? limit,
    bool shuffle = false,
    int? durationMinutes,
    int? passingScore,
    String? title,
  }) async {
    if (subjectId.trim().isEmpty) {
      throw Exception('Subject is required to start a topic exam.');
    }
    if ((topicId == null || topicId.trim().isEmpty) && year == null) {
      throw Exception('Topic or exam year is required to start a custom exam.');
    }

    try {
      final body = <String, dynamic>{
        'subjectId': subjectId.trim(),
        if (topicId != null && topicId.trim().isNotEmpty)
          'topicId': topicId.trim(),
        if (year != null) 'year': year,
        if (gradeLevel != null) 'gradeLevel': gradeLevel,
        if (limit != null && limit > 0) 'limit': limit,
        if (shuffle) 'shuffle': shuffle,
        if (durationMinutes != null && durationMinutes > 0)
          'durationMinutes': durationMinutes,
        if (passingScore != null) 'passingScore': passingScore,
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
      throw Exception('Failed to start topic practice exam.');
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
      throw Exception(msg);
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
        if (timeRemainingSeconds != null)
          'timeRemainingSeconds': timeRemainingSeconds,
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
      throw Exception('Failed to submit custom exam');
    } on DioException catch (e) {
      final msg =
          ApiResponse.message(e.response?.data) ??
          e.message ??
          'Failed to submit custom exam';
      throw Exception(msg);
    }
  }

  /// GET /student/custom-exams/:attemptId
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
      throw Exception('Failed to fetch custom exam attempt');
    } on DioException catch (e) {
      final msg =
          ApiResponse.message(e.response?.data) ??
          e.message ??
          'Failed to fetch custom exam attempt';
      throw Exception(msg);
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
    _examRecCache.clear();
    _noteRecCache.clear();
    _topicsCache.clear();
    _shortNotesSubjectsCache = null;
  }
}
