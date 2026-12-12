import 'package:flutter_dotenv/flutter_dotenv.dart';

/// API endpoint constants for Kuta Learning backend services.
///
/// Sensitive/environment-specific values (like the base URL) are injected at
/// startup from the local `.env` file — see `.env.example`.
class ApiEndpoints {
  ApiEndpoints._();

  /// Backend base URL, loaded from the `API_BASE_URL` environment entry.
  static String get baseUrl => dotenv.isInitialized
      ? (dotenv.maybeGet('API_BASE_URL', fallback: '') ?? '')
      : '';

  /// Static media / uploads root URL (strips trailing `/api` from [baseUrl]).
  static String get mediaBaseUrl {
    final base = baseUrl.replaceAll(RegExp(r'/+$'), '');
    if (base.endsWith('/api')) {
      return base.substring(0, base.length - 4);
    }
    return base;
  }

  /// Resolves relative media paths (e.g. `/uploads/avatar.png`) against [mediaBaseUrl].
  static String? resolveMediaUrl(String? url) {
    if (url == null || url.trim().isEmpty) return null;
    final trimmed = url.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final path = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return mediaBaseUrl.isEmpty ? path : '$mediaBaseUrl$path';
  }

  // ── Authentication ────────────────────────────────────────────────────────
  static const String register = '/auth/register';
  static const String login = '/auth/login';
  static const String refreshToken = '/auth/refresh-token';
  static const String me = '/auth/me';
  static const String onboarding = '/auth/onboarding';
  static const String profile = '/auth/profile';
  static const String googleAuth = '/auth/google';

  // ── Password Management & OTP ─────────────────────────────────────────────
  static const String forgotPassword = '/auth/forgot-password';
  static const String verifyOtp = '/auth/verify-otp';
  static const String resetPassword = '/auth/reset-password';
  static const String requestChangePasswordOtp =
      '/auth/change-password/request-otp';
  static const String changePassword = '/auth/change-password';

  // ── National Exams & Exam Simulator ───────────────────────────────────────
  static const String nationalExamsDashboard = '/national-exams/dashboard';
  static const String nationalExamsSubjects = '/national-exams/subjects';
  static const String nationalExamYears = '/national-exams/years';
  static String nationalExamsByYear(int year) =>
      '/national-exams/years/$year/exams';
  static String nationalExamsBySubject(String subjectId) =>
      '/national-exams/subjects/$subjectId/exams';
  static const String nationalExamPurchases = '/national-exams/purchases';
  static String singleExamPurchase(String examId) =>
      '/national-exams/$examId/purchases';
  static String startExam(String examId) => '/national-exams/$examId/start';
  static String retakeExam(String examId) => '/national-exams/$examId/retake';
  static String pauseExam(String attemptId) =>
      '/national-exams/attempts/$attemptId/pause';
  static String resumeExam(String attemptId) =>
      '/national-exams/attempts/$attemptId/resume';
  static String saveExamProgress(String attemptId) =>
      '/national-exams/attempts/$attemptId/save-progress';
  static String submitExam(String attemptId) =>
      '/national-exams/attempts/$attemptId/submit';
  static String examAttemptResult(String attemptId) =>
      '/national-exams/attempts/$attemptId';

  // ── Short Notes & Lessons ──────────────────────────────────────────────────
  static const String shortNotesPricing = '/short-notes/pricing';
  static const String shortNotesPurchases = '/short-notes/purchases';
  static const String shortNotesSubjects = '/short-notes/subjects';
  static String shortNotesSubjectDetail(String subjectId) =>
      '/short-notes/subjects/$subjectId';
  static String chapterLessonDetail(String chapterId) =>
      '/short-notes/chapters/$chapterId';
  static String chapterReadingProgress(String chapterId) =>
      '/short-notes/chapters/$chapterId/progress';
  static String downloadChapterPdf(String chapterId) =>
      '/short-notes/chapters/$chapterId/download';

  // ── School Licensing & Media Uploads ───────────────────────────────────────
  static const String redeemKey = '/student/redeem-key';
  static const String upload = '/upload';

  // ── Grades Courses, Lessons & Quizzes ──────────────────────────────────────
  static String coursesByGrade(dynamic gradeLevel) =>
      '/courses?gradeLevel=$gradeLevel';
  static String courseDetail(String courseId) => '/courses/$courseId';
  static String lessonView(String lessonId) => '/lessons/$lessonId';
  static String completeLesson(String lessonId) =>
      '/progress/lessons/$lessonId/complete';
  static String quizDetail(String quizId) => '/quizzes/$quizId';
  static String submitQuiz(String quizId) => '/quizzes/$quizId/submit';
  static String quizAttemptReview(String attemptId) =>
      '/quizzes/attempts/$attemptId';

  // ── Bookmarks ─────────────────────────────────────────────────────────────
  static const String bookmarks = '/bookmarks';
  static const String bookmarkToggle = '/bookmarks/toggle';
  static const String bookmarkCheck = '/bookmarks/check';
  static String bookmarkById(String id) => '/bookmarks/$id';
}
