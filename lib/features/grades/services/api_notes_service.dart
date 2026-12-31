import 'package:dio/dio.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_response.dart';
import '../models/content_access.dart';
import '../models/note_models.dart';
import 'notes_service.dart';

/// Live REST API client for Short Notes & Lessons.
/// All data comes exclusively from the backend. No mock fallback.
///
/// Endpoints:
/// 1. GET  /short-notes/subjects
/// 2. GET  /short-notes/subjects/:subjectId
/// 3. GET  /short-notes/notes
/// 4. GET  /short-notes/chapters/:chapterId
/// 5. POST /short-notes/chapters/:chapterId/progress
/// 6. GET  /short-notes/chapters/:chapterId/download
class ApiNotesService implements NotesService {
  final ApiClient _apiClient;

  ApiNotesService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  Map<String, dynamic>? _payloadWithSiblings(
    dynamic raw, {
    required List<String> resourceKeys,
  }) {
    final root = ApiResponse.asMap(raw);
    if (root == null) return null;
    final data = ApiResponse.asMap(root['data']);
    final payload = data ?? root;

    for (final key in resourceKeys) {
      final nested = ApiResponse.asMap(payload[key]);
      if (nested != null) {
        return payload.length > 1 ? {...nested, ...payload} : nested;
      }
    }
    return payload;
  }

  Never _throwError(DioException e, String fallback) {
    final status = e.response?.statusCode;
    final data = ApiResponse.asMap(e.response?.data);
    final serverMessage = ApiResponse.message(e.response?.data);

    if (status == 403) {
      final access = data != null
          ? ContentAccess.fromJson(data)
          : const ContentAccess(state: ContentAccessState.locked);
      final normalizedAccess = access.requiresPurchase || access.isPreview
          ? shortNoteAccess(access)
          : const ContentAccess(state: ContentAccessState.locked);
      throw ShortNotesLockedException(
        message:
            serverMessage ?? 'Purchase required to access this short note.',
        chapterTitle:
            data?['title']?.toString() ?? data?['chapterTitle']?.toString(),
        access: normalizedAccess,
      );
    }
    if (status == 401) {
      throw Exception(serverMessage ?? 'Please sign in to access short notes.');
    }
    if (status == 404) {
      throw Exception(serverMessage ?? 'Requested short notes were not found.');
    }
    if (status != null && status >= 500) {
      throw Exception(
        serverMessage ??
            'Server error while loading short notes. Please try again.',
      );
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.connectionError) {
      throw Exception('Network error. Check your connection and try again.');
    }
    throw Exception(serverMessage ?? e.message ?? fallback);
  }

  @override
  Future<List<NoteSubjectItem>> getShortNotesSubjects() async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.shortNotesSubjects,
      );

      if (response.statusCode == 200 && response.data != null) {
        final data = ApiResponse.resourceMap(
          response.data,
          keys: const ['subjects', 'items', 'results'],
        );
        final list = ApiResponse.resourceList(
          response.data,
          keys: const ['subjects', 'items', 'results'],
        );
        final rawStudentGrade = data?['studentGrade'];
        final studentGrade = rawStudentGrade is num
            ? rawStudentGrade.toInt()
            : int.tryParse(rawStudentGrade?.toString() ?? '');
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
      _throwError(e, 'Failed to load notes subjects');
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
        final itemMap = _payloadWithSiblings(
          response.data,
          resourceKeys: const ['subject', 'detail', 'notes'],
        );
        if (itemMap != null) return SubjectNotesDetail.fromJson(itemMap);
      }
      throw Exception('Failed to load subject notes');
    } on DioException catch (e) {
      _throwError(e, 'Failed to load subject notes');
    }
  }

  @override
  Future<List<ChapterNoteItem>> getFilteredShortNotes({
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
            .map(ChapterNoteItem.fromJson)
            .toList();
      }
      throw Exception('Failed to filter short notes');
    } on DioException catch (e) {
      _throwError(e, 'Failed to filter short notes');
    }
  }

  @override
  Future<LessonDetail> getChapterNoteDetail(String chapterId) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.chapterLessonDetail(chapterId),
      );

      if (response.statusCode == 200 && response.data != null) {
        final itemMap = _payloadWithSiblings(
          response.data,
          resourceKeys: const ['chapter', 'note', 'detail'],
        );
        if (itemMap != null) return LessonDetail.fromJson(itemMap);
      }
      throw Exception('Failed to load chapter content');
    } on DioException catch (e) {
      _throwError(e, 'Failed to load chapter content');
    }
  }

  @override
  Future<double?> updateChapterReadingProgress(
    String chapterId, {
    required bool isRead,
  }) async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.chapterReadingProgress(chapterId),
        data: {'readPercentage': isRead ? 100 : 0, 'isRead': isRead},
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final map = ApiResponse.resourceMap(
          response.data,
          keys: const ['progress', 'readProgress', 'chapter'],
        );
        if (map != null) {
          final rawPct = map['progressPercent'] ?? map['readPercentage'];
          if (rawPct is num) {
            final pct = rawPct.toDouble();
            return (pct > 1.0 ? pct / 100.0 : pct).clamp(0.0, 1.0);
          }
          if (map['isRead'] is bool) {
            return (map['isRead'] as bool) ? 1.0 : 0.0;
          }
        }
        return isRead ? 1.0 : 0.0;
      }
      throw Exception('Failed to update reading progress');
    } on DioException catch (e) {
      _throwError(e, 'Failed to update reading progress');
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
      _throwError(e, 'Failed to download PDF');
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
