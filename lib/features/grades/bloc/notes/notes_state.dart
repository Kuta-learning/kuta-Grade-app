part of 'notes_bloc.dart';

/// Base state for Short Notes flow.
sealed class NotesState {
  const NotesState();
}

/// Initial state before any notes data is requested.
final class NotesInitial extends NotesState {
  const NotesInitial();
}

/// Asynchronous loading state.
final class NotesLoading extends NotesState {
  const NotesLoading();
}

/// Loaded state for HighSchoolNotesScreen containing subjects, active grades, and expansions.
final class NotesSubjectsLoaded extends NotesState {
  final List<NoteSubjectItem> subjects;
  final int? expandedSubjectIndex;
  final Map<int, String> selectedGrades;
  final String? curriculumType;
  final int? studentGrade;

  const NotesSubjectsLoaded({
    required this.subjects,
    this.expandedSubjectIndex = 0,
    this.selectedGrades = const {0: 'Grade 12'},
    this.curriculumType,
    this.studentGrade,
  });

  NotesSubjectsLoaded copyWith({
    List<NoteSubjectItem>? subjects,
    int? expandedSubjectIndex,
    bool clearExpandedSubject = false,
    Map<int, String>? selectedGrades,
    String? curriculumType,
    int? studentGrade,
  }) {
    return NotesSubjectsLoaded(
      subjects: subjects ?? this.subjects,
      expandedSubjectIndex: clearExpandedSubject
          ? null
          : (expandedSubjectIndex ?? this.expandedSubjectIndex),
      selectedGrades: selectedGrades ?? this.selectedGrades,
      curriculumType: curriculumType ?? this.curriculumType,
      studentGrade: studentGrade ?? this.studentGrade,
    );
  }
}

/// Loaded state for NoteDetailScreen containing chapters, pages, and download URL.
final class SubjectNotesDetailLoaded extends NotesState {
  final SubjectNotesDetail detail;
  final String subjectId;
  final int? gradeLevel;
  final String? topicId;
  final int? year;
  final String? activeDownloadMessage;

  const SubjectNotesDetailLoaded({
    required this.detail,
    this.subjectId = '',
    this.gradeLevel,
    this.topicId,
    this.year,
    this.activeDownloadMessage,
  });

  SubjectNotesDetailLoaded copyWith({
    SubjectNotesDetail? detail,
    String? subjectId,
    int? gradeLevel,
    String? topicId,
    int? year,
    String? activeDownloadMessage,
    bool clearActiveDownloadMessage = false,
  }) {
    return SubjectNotesDetailLoaded(
      detail: detail ?? this.detail,
      subjectId: subjectId ?? this.subjectId,
      gradeLevel: gradeLevel ?? this.gradeLevel,
      topicId: topicId ?? this.topicId,
      year: year ?? this.year,
      activeDownloadMessage: clearActiveDownloadMessage
          ? null
          : (activeDownloadMessage ?? this.activeDownloadMessage),
    );
  }
}

/// Loaded state for LessonDetailScreen containing interactive lesson objectives, diagrams, and steps.
final class LessonDetailLoaded extends NotesState {
  final LessonDetail lesson;
  final String chapterId;
  final bool isProgressSaving;
  final String? progressError;
  final String? actionMessage;
  final String? actionError;

  const LessonDetailLoaded({
    required this.lesson,
    this.chapterId = '',
    this.isProgressSaving = false,
    this.progressError,
    this.actionMessage,
    this.actionError,
  });

  LessonDetailLoaded copyWith({
    LessonDetail? lesson,
    String? chapterId,
    bool? isProgressSaving,
    String? progressError,
    bool clearProgressError = false,
    String? actionMessage,
    bool clearActionMessage = false,
    String? actionError,
    bool clearActionError = false,
  }) {
    return LessonDetailLoaded(
      lesson: lesson ?? this.lesson,
      chapterId: chapterId ?? this.chapterId,
      isProgressSaving: isProgressSaving ?? this.isProgressSaving,
      progressError: clearProgressError
          ? null
          : (progressError ?? this.progressError),
      actionMessage: clearActionMessage
          ? null
          : (actionMessage ?? this.actionMessage),
      actionError: clearActionError ? null : (actionError ?? this.actionError),
    );
  }
}

/// Locked / forbidden state returned when backend responds with 403.
final class NotesLocked extends NotesState {
  final String message;
  final String? chapterId;
  final String? subjectId;
  final String? title;
  final ContentAccess access;

  const NotesLocked(
    this.message, {
    this.chapterId,
    this.subjectId,
    this.title,
    this.access = const ContentAccess(state: ContentAccessState.locked),
  });
}

/// Failure state carrying user-facing error message.
final class NotesError extends NotesState {
  final String message;
  const NotesError(this.message);
}
