import 'package:dio/dio.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_response.dart';
import '../models/course_models.dart';
import '../models/quiz_models.dart';
import 'courses_service.dart';

/// Real REST API client for Grades Courses, Lessons, and Quizzes.
/// All data comes exclusively from the backend. No mock fallback.
///
/// Endpoints:
/// 1. GET  /courses?gradeLevel=:gradeLevel
/// 2. GET  /courses/:courseId
/// 3. GET  /lessons/:lessonId
/// 4. POST /progress/lessons/:lessonId/complete
/// 5. GET  /quizzes/:quizId
/// 6. POST /quizzes/:quizId/submit
/// 7. GET  /quizzes/attempts/:attemptId
class ApiCoursesService implements CoursesService {
  final ApiClient _apiClient;

  ApiCoursesService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  @override
  Future<List<CourseModel>> getCoursesForGrade(int gradeLevel) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.coursesByGrade(gradeLevel),
      );

      if (response.statusCode == 200 && response.data != null) {
        final list = ApiResponse.resourceList(
          response.data,
          keys: const ['courses', 'items', 'results'],
        );
        return list
            .map((item) => ApiResponse.asMap(item))
            .whereType<Map<String, dynamic>>()
            .map(CourseModel.fromJson)
            .toList();
      }
      throw Exception('Failed to load courses: unexpected response format');
    } on DioException catch (e) {
      final msg = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(msg ?? 'Failed to load courses');
    }
  }

  @override
  Future<CourseModel> getCourseDetails(String courseId) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.courseDetail(courseId),
      );

      if (response.statusCode == 200 && response.data != null) {
        final courseMap = ApiResponse.resourceMap(
          response.data,
          keys: const ['course', 'item'],
        );
        if (courseMap != null) return CourseModel.fromJson(courseMap);
      }
      throw Exception('Failed to load course details');
    } on DioException catch (e) {
      final msg = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(msg ?? 'Failed to load course details');
    }
  }

  @override
  Future<LessonDetailContentModel> getLessonDetails(String lessonId) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.lessonView(lessonId),
      );

      if (response.statusCode == 200 && response.data != null) {
        final lessonMap = ApiResponse.resourceMap(
          response.data,
          keys: const ['lesson', 'content', 'item'],
        );
        if (lessonMap != null) {
          return LessonDetailContentModel.fromJson(lessonMap);
        }
      }
      throw Exception('Failed to load lesson');
    } on DioException catch (e) {
      final msg = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(msg ?? 'Failed to load lesson');
    }
  }

  @override
  Future<bool> completeLesson(String lessonId) async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.completeLesson(lessonId),
      );
      return response.statusCode == 200 || response.statusCode == 201;
    } on DioException catch (e) {
      final msg = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(msg ?? 'Failed to mark lesson complete');
    }
  }

  @override
  Future<QuizDetailModel> getQuiz(String quizId) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.quizDetail(quizId),
      );

      if (response.statusCode == 200 && response.data != null) {
        final quizMap = ApiResponse.resourceMap(
          response.data,
          keys: const ['quiz', 'item'],
        );
        if (quizMap != null) return QuizDetailModel.fromJson(quizMap);
      }
      throw Exception('Failed to load quiz');
    } on DioException catch (e) {
      final msg = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(msg ?? 'Failed to load quiz');
    }
  }

  @override
  Future<QuizSubmissionResponse> submitQuiz(
    String quizId,
    QuizSubmissionRequest request,
  ) async {
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.submitQuiz(quizId),
        data: request.toJson(),
      );

      if ((response.statusCode == 200 || response.statusCode == 201) &&
          response.data != null) {
        final resultMap = ApiResponse.resourceMap(
          response.data,
          keys: const ['attempt', 'result', 'submission'],
        );
        if (resultMap != null) {
          return QuizSubmissionResponse.fromJson(resultMap);
        }
      }
      throw Exception('Failed to submit quiz');
    } on DioException catch (e) {
      final msg = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(msg ?? 'Failed to submit quiz');
    }
  }

  @override
  Future<QuizAttemptReviewModel> getQuizAttemptReview(String attemptId) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.quizAttemptReview(attemptId),
      );

      if (response.statusCode == 200 && response.data != null) {
        final reviewMap = ApiResponse.resourceMap(
          response.data,
          keys: const ['attempt', 'result', 'review'],
        );
        if (reviewMap != null) {
          return QuizAttemptReviewModel.fromJson(reviewMap);
        }
      }
      throw Exception('Failed to load quiz review');
    } on DioException catch (e) {
      final msg = e.response?.data is Map<String, dynamic>
          ? (e.response?.data['message'] ?? e.message)
          : e.message;
      throw Exception(msg ?? 'Failed to load quiz review');
    }
  }
}
