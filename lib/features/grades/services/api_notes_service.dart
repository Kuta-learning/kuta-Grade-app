import 'package:dio/dio.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_response.dart';
import '../models/note_models.dart';
import 'notes_service.dart';

/// Live REST API client for Short Notes & Lessons.
/// All data comes exclusively from the backend. No mock fallback.
///
/// Endpoints:
/// 1. GET  /short-notes/subjects
/// 2. GET  /short-notes/subjects/:subjectId
/// 3. GET  /short-notes/chapters/:chapterId
/// 4. POST /short-notes/chapters/:chapterId/progress
/// 5. GET  /short-notes/chapters/:chapterId/download
class ApiNotesService implements NotesService {
  final ApiClient _apiClient;

  ApiNotesService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  @override
  Future<List<NoteSubjectItem>> getShortNotesSubjects() async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.shortNotesSubjects,
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = ApiResponse.asMap(response.data);
        final list = ApiResponse.resourceList(
          response.data,
          keys: const ['subjects', 'items', 'results'],
        );
        final studentGrade = (data?['studentGrade'] as num?)?.toInt();
        final curriculumType = data?['curriculumType'] as String?;
        return list
            .map(
              (item) => NoteSubjectItem.fromJson(
                ApiResponse.asMap(item) ?? const <String, dynamic>{},
                parentStudentGrade: studentGrade,
                parentCurriculumType: curriculumType,
              ),
            )
            .toList();
      }
      throw Exception('Failed to load notes subjects');
    } on DioException catch (e) {
      final msg = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(msg ?? 'Failed to load notes subjects');
    }
  }

  @override
  Future<SubjectNotesDetail> getSubjectNotesDetails(
    String subjectId, {
    int? gradeLevel,
    String? topicId,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (gradeLevel != null) {
        queryParams['grade'] = gradeLevel;
      }
      if (topicId != null && topicId.isNotEmpty) {
        queryParams['topicId'] = topicId;
      }
      final response = await _apiClient.client.get(
        ApiEndpoints.shortNotesSubjectDetail(subjectId),
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      );

      if (response.statusCode == 200 && response.data != null) {
        final itemMap = ApiResponse.resourceMap(
          response.data,
          keys: const ['subject', 'detail', 'notes'],
        );
        if (itemMap != null) return SubjectNotesDetail.fromJson(itemMap);
      }
      throw Exception('Failed to load subject notes');
    } on DioException catch (e) {
      final msg = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(msg ?? 'Failed to load subject notes');
    }
  }

  @override
  Future<LessonDetail> getChapterNoteDetail(String chapterId) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.chapterLessonDetail(chapterId),
      );

      if (response.statusCode == 200 && response.data != null) {
        final itemMap = ApiResponse.resourceMap(
          response.data,
          keys: const ['chapter', 'note', 'detail'],
        );
        if (itemMap != null) return LessonDetail.fromJson(itemMap);
      }
      throw Exception('Failed to load chapter content');
    } on DioException catch (e) {
      final msg = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(msg ?? 'Failed to load chapter content');
    }
  }

  @override
  Future<void> updateChapterReadingProgress(
    String chapterId, {
    required bool isRead,
  }) async {
    try {
      await _apiClient.client.post(
        ApiEndpoints.chapterReadingProgress(chapterId),
        data: {'readPercentage': isRead ? 100 : 0, 'isRead': isRead},
      );
    } on DioException catch (e) {
      final msg = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(msg ?? 'Failed to update reading progress');
    }
  }

  @override
  Future<String> downloadChapterPdf(String chapterId) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.downloadChapterPdf(chapterId),
      );

      if (response.statusCode == 200 && response.data != null) {
        final map = ApiResponse.resourceMap(
          response.data,
          keys: const ['download', 'file'],
        );
        final rawUrl =
            map?['downloadUrl'] as String? ??
            map?['url'] as String? ??
            map?['pdfUrl'] as String?;
        if (rawUrl != null && rawUrl.isNotEmpty) {
          return _resolveUrl(rawUrl);
        }
      }
      throw Exception('PDF download URL not available');
    } on DioException catch (e) {
      final msg = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(msg ?? 'Failed to download PDF');
    }
  }

  /// Resolves a URL that may be absolute or relative (e.g. /uploads/notes/x.pdf)
  /// against the API base URL so both forms produce a usable link.
  String _resolveUrl(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }
    final base = ApiEndpoints.baseUrl.trimRight().replaceAll(
      RegExp(r'/api$'),
      '',
    );
    final path = url.startsWith('/') ? url : '/$url';
    return '$base$path';
  }
}
