/// Centralized named route identifiers.
class RouteNames {
  static const String splash = '/';
  static const String onboarding = '/onboarding';
  static const String login = '/login';
  static const String register = '/register';
  static const String gradeSelection = '/grade-selection';
  static const String forgotPassword = '/forgot-password';
  static const String otpVerification = '/verify-otp';
  static const String resetPassword = '/reset-password';

  // Kindergarten route
  static const String kgHome = '/kg-home';

  // Shared Grade routes (Grade 6, 8, 12)
  static const String subjectDetail = '/subject-detail';
  static const String courses = '/courses';
  static const String courseDetail = '/course-detail';
  static const String chapterStudy = '/chapter-study';
  static const String quiz = '/quiz';
  static const String quizResult = '/quiz-result';

  // Grade 12 Matric Exam Simulator route
  static const String examSimulator = '/exam-simulator';
  static const String grade12MatricExam = '/grade-12-matric-exam';

  // Grade 12 Subject national exam papers list
  static const String subjectExams = '/subject-exams';
  static const String nationalExamAttempt = '/national-exam-attempt';
  static const String nationalExamResult = '/national-exam-result';
  static const String customExamHistory = '/custom-exam-history';

  // Profile, Payments, and Bookmarks routes
  static const String profile = '/profile';
  static const String editProfile = '/profile/edit';
  static const String payments = '/payments';
  static const String bookmarks = '/bookmarks';

  // Dev preview route
  static const String animationPreview = '/animation-preview';

  // High school notes screen
  static const String highSchoolNotes = '/high-school-notes';

  // Note detail screen
  static const String noteDetail = '/note-detail';

  // Lesson detail (reader) screen
  static const String lessonDetail = '/lesson-detail';

  RouteNames._();
}
