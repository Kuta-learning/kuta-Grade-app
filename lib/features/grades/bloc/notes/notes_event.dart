part of 'notes_bloc.dart';

/// Base event for Short Notes flow.
sealed class NotesEvent {
  const NotesEvent();
}

/// Request to fetch the subjects list.
final class LoadNotesSubjects extends NotesEvent {
  final bool forceRefresh;
  final int? studentGrade;
  const LoadNotesSubjects({this.forceRefresh = false, this.studentGrade});
}

/// Toggles accordion expansion for a subject index.
final class ToggleSubjectExpand extends NotesEvent {
  final int index;
  const ToggleSubjectExpand(this.index);
}

/// Selects a grade pill inside an expanded subject card.
final class SelectGradeLevel extends NotesEvent {
  final int subjectIndex;
  final String gradeName;
  const SelectGradeLevel(this.subjectIndex, this.gradeName);
}

/// Requests full notes summary and chapters list for a subject view.
final class LoadSubjectNotesDetail extends NotesEvent {
  final String subjectId;

  /// Grade level to filter chapters (e.g. 10 for Grade 10).
  /// Null means fetch for the student's own grade (default backend behaviour).
  final int? gradeLevel;

  /// Optional topic UUID to filter chapters by curriculum topic.
  final String? topicId;

  /// Optional exam year filter routed through `GET /short-notes/notes`.
  final int? year;

  final bool forceRefresh;
  const LoadSubjectNotesDetail(
    this.subjectId, {
    this.gradeLevel,
    this.topicId,
    this.year,
    this.forceRefresh = false,
  });
}

/// Requests reader lesson details for an individual chapter.
final class LoadChapterLessonDetail extends NotesEvent {
  final String chapterId;
  final bool forceRefresh;
  const LoadChapterLessonDetail(this.chapterId, {this.forceRefresh = false});
}

/// Updates progress state when a user finishes reading a chapter.
final class UpdateChapterProgressEvent extends NotesEvent {
  final String chapterId;
  final bool isRead;
  const UpdateChapterProgressEvent(this.chapterId, {this.isRead = true});
}

/// Requests download URL for chapter notes PDF.
final class DownloadChapterPdfEvent extends NotesEvent {
  final String chapterId;
  final String? pdfUrl;
  final ContentAccess access;

  const DownloadChapterPdfEvent(
    this.chapterId, {
    required this.access,
    this.pdfUrl,
  });
}
