/// Central registry of all local storage keys used across the application.
/// Always use these constants instead of raw strings to avoid typos and collisions.
abstract class StorageKeys {
  StorageKeys._();

  // ── Authentication ────────────────────────────────────────────────────────
  /// Serialized JSON string of the authenticated [UserModel].
  static const String authUser = 'auth_user';

  /// Bearer token returned by the auth API (store in secure storage in prod).
  static const String authToken = 'auth_token';

  /// Refresh token for silent re-authentication.
  static const String authRefreshToken = 'auth_refresh_token';

  // ── Onboarding & Academic Selection ───────────────────────────────────────
  /// Set to `"true"` once the user completes the introductory onboarding slides.
  static const String hasSeenOnboarding = 'has_seen_onboarding';

  /// Set to `"true"` once the user completes grade & academic stream selection.
  static const String hasSelectedGrade = 'has_selected_grade';

  /// Set to `"true"` once the welcome SnackBar has been shown on the dashboard.
  /// Cleared on logout so the user sees it again on next login.
  static const String hasSeenWelcomeSnackbar = 'has_seen_welcome_snackbar';

  /// Set to `"true"` once the one-time dashboard intro coach-marks tour has
  /// been completed or skipped. Never cleared afterwards (once-ever).
  static const String hasSeenDashboardIntro = 'has_seen_dashboard_intro';

  // ── Profile ───────────────────────────────────────────────────────────────
  /// Serialized JSON cache of the user's [ProfileModel] for the Profile screen.
  /// Cleared on logout via [ProfileBloc]'s reset flow.
  static const String profileCache = 'profile_cache';

  // ── National Exam Dashboard Cache ─────────────────────────────────────────
  /// Serialized JSON string of [NationalExamDashboardModel].
  static const String examDashboardCache = 'exam_dashboard_cache';

  /// Epoch timestamp (milliseconds) when [examDashboardCache] was last updated.
  static const String examDashboardCacheTime = 'exam_dashboard_cache_time';

  /// Generates cache key for curriculum topics of an exam subject/year(s)/grade.
  static String examSubjectTopicsCache(
    String subjectId,
    int? year,
    int? gradeLevel, {
    List<int>? years,
  }) {
    final normalizedYears = (years != null && years.isNotEmpty)
        ? (List<int>.from(years)..sort()).join('-')
        : (year?.toString() ?? 'all');
    return 'exam_topics_${subjectId}_${normalizedYears}_${gradeLevel ?? 'all'}';
  }

  /// Generates cache key for topic-based exam recommendations.
  static String examRecommendationsCache(String topicId) =>
      'exam_recommendations_$topicId';

  /// Generates cache key for topic-based short note recommendations.
  static String shortNotesRecommendationsCache(String topicId) =>
      'short_notes_recommendations_$topicId';

  // ── Bookmarks Cache ───────────────────────────────────────────────────────
  /// Serialized JSON string of bookmarked items list.
  static const String bookmarksCache = 'bookmarks_cache';

  /// Generates the storage key for saving the last active question index for an exam attempt.
  static String examAttemptQuestionIndex(String attemptId) =>
      'exam_attempt_q_index_$attemptId';

  /// Generates the storage key for saving the latest attempt ID for a given exam ID.
  static String examLatestAttemptId(String examId) =>
      'exam_latest_attempt_$examId';

  // ── Short Notes & Chapters Cache ──────────────────────────────────────────
  /// Serialized JSON cache of short notes subjects list.
  static const String notesSubjectsCache = 'notes_subjects_cache';

  /// Generates the cache key for a specific subject's chapters detail.
  static String notesSubjectDetailCache(String subjectId) =>
      'notes_subject_detail_$subjectId';

  /// Generates the cache key for a specific chapter lesson detail.
  static String notesChapterLessonCache(String chapterId) =>
      'notes_chapter_lesson_$chapterId';

  /// Serialized JSON cache of payments & bundles catalog + history.
  static const String paymentsCatalogCache = 'payments_catalog_cache';

  /// Generates cache key for subject exams shown in Multi-Exam purchase scope.
  static String paymentSubjectExamsCache(
    String subjectId,
    int gradeLevel,
    String? stream,
  ) =>
      'payment_subject_exams_${subjectId}_g${gradeLevel}_${stream ?? 'none'}';

  // ── User Preferences ─────────────────────────────────────────────────────
  /// App locale code (e.g. "en", "am").
  static const String preferredLocale = 'preferred_locale';

  /// Theme mode: "light", "dark", or "system".
  static const String themeMode = 'theme_mode';
}
