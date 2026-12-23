import 'package:flutter_dotenv/flutter_dotenv.dart';

/// API endpoint constants for Kuta Learning backend services.
///
/// Sensitive/environment-specific values (like the base URL) are injected at
/// startup from the local `.env` file — see `.env.example`.
class ApiEndpoints {
  ApiEndpoints._();

  /// Backend base URL, loaded from the `API_BASE_URL` environment entry.
  static String get baseUrl {
    final configured = dotenv.isInitialized
        ? dotenv.maybeGet('API_BASE_URL')?.trim()
        : null;
    final value = (configured == null || configured.isEmpty)
        ? 'http://23.88.34.41/api'
        : configured;
    return value.replaceFirst(RegExp(r'/+$'), '');
  }

  /// Public media root used for relative `/uploads/...` URLs returned by the
  /// backend. The API server and media server currently share the same host.
  static String get mediaBaseUrl =>
      '${baseUrl.replaceFirst(RegExp(r'/api$'), '')}/uploads/';

  /// Resolves relative media paths (e.g. `/uploads/avatar.png` or `avatar.png`)
  /// against the backend origin / [mediaBaseUrl].
  static String? resolveMediaUrl(String? url) {
    if (url == null || url.trim().isEmpty) return null;
    final trimmed = url.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final hostRoot = baseUrl.replaceFirst(RegExp(r'/api$'), '');
    if (trimmed.startsWith('/uploads/') || trimmed.startsWith('uploads/')) {
      final path = trimmed.startsWith('/') ? trimmed : '/$trimmed';
      return hostRoot.isEmpty ? path : '$hostRoot$path';
    }
    final cleanFile = trimmed.startsWith('/') ? trimmed.substring(1) : trimmed;
    return '$mediaBaseUrl$cleanFile';
  }

  static const String health = '/health';

  // ── Authentication ────────────────────────────────────────────────────────
  static const String register = '/auth/register';
  static const String registerKids = '/auth/register/kids';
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
  static const String changePasswordRequestOtp = requestChangePasswordOtp;
  static const String changePassword = '/auth/change-password';

  // ── National Exams & Exam Simulator ───────────────────────────────────────
  static const String nationalExamsDashboard = '/national-exams/dashboard';
  static const String nationalExamsSubjects = '/national-exams/subjects';
  static const String nationalExamYears = '/national-exams/years';
  static const String nationalExamsYears = nationalExamYears;
  static String nationalExamsByYear(int year) =>
      '/national-exams/years/$year/exams';
  static String nationalExamsBySubject(String subjectId) =>
      '/national-exams/subjects/$subjectId/exams';
  static const String nationalExamPurchases = '/national-exams/purchases';
  static String singleExamPurchase(String examId) =>
      '/national-exams/$examId/purchases';
  static String nationalExamPurchase(String examId) =>
      singleExamPurchase(examId);
  static String startExam(String examId) => '/national-exams/$examId/start';
  static String retakeExam(String examId) => '/national-exams/$examId/retake';
  static String pauseExam(String attemptId) =>
      '/national-exams/attempts/$attemptId/pause';
  static String pauseExamAttempt(String attemptId) => pauseExam(attemptId);
  static String resumeExam(String attemptId) =>
      '/national-exams/attempts/$attemptId/resume';
  static String resumeExamAttempt(String attemptId) => resumeExam(attemptId);
  static String saveExamProgress(String attemptId) =>
      '/national-exams/attempts/$attemptId/save-progress';
  static String submitExam(String attemptId) =>
      '/national-exams/attempts/$attemptId/submit';
  static String examAttemptResult(String attemptId) =>
      '/national-exams/attempts/$attemptId';

  // ── Short Notes & Lessons ──────────────────────────────────────────────────
  static const String shortNotesPricing = '/short-notes/pricing';
  static const String shortNotesPurchases = '/short-notes/purchases';
  static const String shortNotesPurchaseList = shortNotesPurchases;
  static const String shortNotesSubjects = '/short-notes/subjects';
  static const String shortNotesList = '/short-notes/notes';
  static String shortNotesSubjectDetail(String subjectId) =>
      '/short-notes/subjects/$subjectId';
  static String chapterLessonDetail(String chapterId) =>
      '/short-notes/chapters/$chapterId';
  static String shortNotesChapterDetail(String chapterId) =>
      chapterLessonDetail(chapterId);
  static String chapterReadingProgress(String chapterId) =>
      '/short-notes/chapters/$chapterId/progress';
  static String downloadChapterPdf(String chapterId) =>
      '/short-notes/chapters/$chapterId/download';

  // ── Topic Discovery, Recommendations, Custom Exams & Media Uploads ──────────
  static String studentSubjectTopics(String subjectId) =>
      '/student/subjects/$subjectId/topics';
  static const String studentQuestions = '/student/questions';
  static const String customExamStart = '/student/custom-exams/start';
  static const String customExamHistory = '/student/custom-exams/history';
  static String customExamSubmit(String attemptId) =>
      '/student/custom-exams/$attemptId/submit';
  static String customExamDetail(String attemptId) =>
      '/student/custom-exams/$attemptId';
  static const String examRecommendations = '/national-exams/recommendations';
  static const String shortNotesRecommendations =
      '/short-notes/recommendations';
  static const String redeemKey = '/student/redeem-key';
  static const String redeemSchoolKey = redeemKey;
  static const String uploadLimits = '/upload/limits';
  static const String upload = '/upload';
  static const String uploadDownload = '/upload/download';

  // ── Grades Courses, Lessons & Quizzes ──────────────────────────────────────
  static String coursesByGrade(dynamic gradeLevel) =>
      '/courses?gradeLevel=$gradeLevel';
  static String courseDetail(String courseId) => '/courses/$courseId';
  static String courseChapters(String courseId) =>
      '/courses/$courseId/chapters';
  static String chapterTopics(String courseId, String chapterId) =>
      '/courses/$courseId/chapters/$chapterId/topics';
  static String topicLessons(
    String courseId,
    String chapterId,
    String topicId,
  ) => '/courses/$courseId/chapters/$chapterId/topics/$topicId/lessons';
  static String lessonContents(
    String courseId,
    String chapterId,
    String topicId,
    String lessonId,
  ) =>
      '/courses/$courseId/chapters/$chapterId/topics/$topicId/lessons/$lessonId/contents';
  static String courseProgress(String courseId) =>
      '/progress/courses/$courseId';
  static String lessonView(String lessonId) => '/lessons/$lessonId';
  static String completeLesson(String lessonId) =>
      '/progress/lessons/$lessonId/complete';
  static String quizDetail(String quizId) => '/quizzes/$quizId';
  static String submitQuiz(String quizId) => '/quizzes/$quizId/submit';
  static String quizAttemptReview(String attemptId) =>
      '/quizzes/attempts/$attemptId';
  static String topicQuiz(String courseId, String chapterId, String topicId) =>
      '/courses/$courseId/chapters/$chapterId/topics/$topicId/quiz';
  static String topicQuizAvailability(
    String courseId,
    String chapterId,
    String topicId,
  ) =>
      '/courses/$courseId/chapters/$chapterId/topics/$topicId/quiz/availability';
  static String topicQuizAttempts(
    String courseId,
    String chapterId,
    String topicId,
  ) => '/courses/$courseId/chapters/$chapterId/topics/$topicId/quiz/attempts';
  static String startTopicQuizAttempt(
    String courseId,
    String chapterId,
    String topicId,
    String quizId,
  ) =>
      '/courses/$courseId/chapters/$chapterId/topics/$topicId/quiz/$quizId/start';
  static String submitTopicQuizAttempt(
    String courseId,
    String chapterId,
    String topicId,
    String quizId,
  ) =>
      '/courses/$courseId/chapters/$chapterId/topics/$topicId/quiz/$quizId/submit';

  // ── Practice ───────────────────────────────────────────────────────────────
  static const String practiceRandomQuestion = '/practice/random-question';
  static const String verifyPracticeRandomQuestion =
      '/practice/random-question/verify';
  static const String practiceTopics = '/practice/topics';
  static String startPracticeTopic(String topicId) =>
      '/practice/topics/$topicId/start';
  static String practiceAttempt(String attemptId) =>
      '/practice/attempts/$attemptId';
  static String submitPracticeAttempt(String attemptId) =>
      '/practice/attempts/$attemptId/submit';
  static const String practicePreview = '/practice/preview';

  // ── Bookmarks ─────────────────────────────────────────────────────────────
  static const String bookmarks = '/bookmarks';
  static const String bookmarkToggle = '/bookmarks/toggle';
  static const String bookmarkCheck = '/bookmarks/check';
  static String bookmarkById(String id) => '/bookmarks/$id';
}
