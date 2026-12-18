import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_response.dart';
import '../models/curriculum_topic.dart';
import '../models/topic_alignment_models.dart';

/// Service for curriculum topic discovery, multi-criteria filtering, and
/// bidirectional topic recommendations between Short Notes and Exams.
///
/// Reuses existing backend endpoints declared in [ApiEndpoints]:
/// - GET /student/subjects/:subjectId/topics
/// - GET /student/questions
/// - GET /short-notes/notes
/// - GET /national-exams/recommendations
/// - GET /short-notes/recommendations
class TopicAlignmentService {
  final ApiClient _apiClient;

  // Lightweight session caches keyed by topicId / query so moving between
  // questions doesn't spam identical requests.
  final Map<String, ExamRecommendationsResponse> _examRecCache = {};
  final Map<String, ShortNotesRecommendationsResponse> _noteRecCache = {};
  final Map<String, List<CurriculumTopic>> _topicsCache = {};

  TopicAlignmentService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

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

  void clearCaches() {
    _examRecCache.clear();
    _noteRecCache.clear();
    _topicsCache.clear();
  }
}
