import '../models/note_models.dart';

/// Abstract contract for Grade Short Notes, Lessons, and PDF resources.
abstract class NotesService {
  /// Fetches subjects with their available grade options.
  Future<List<NoteSubjectItem>> getShortNotesSubjects();

  /// Fetches comprehensive details for a specific subject notes view.
  /// Pass [gradeLevel] (e.g. 10) and optional [topicId] so the backend
  /// filters chapters to that grade and topic.
  Future<SubjectNotesDetail> getSubjectNotesDetails(
    String subjectId, {
    int? gradeLevel,
    String? topicId,
  });

  /// Filters short note chapters across grade, subject, topic, and exam year
  /// via `GET /short-notes/notes`.
  Future<List<ChapterNoteItem>> getFilteredShortNotes({
    String? subjectId,
    String? topicId,
    int? gradeLevel,
    int? year,
  });

  /// Fetches reader lesson details for an individual chapter.
  Future<LessonDetail> getChapterNoteDetail(String chapterId);

  /// Updates user reading progress for a chapter and returns the normalized
  /// server progress (0.0..1.0) when included in the response.
  Future<double?> updateChapterReadingProgress(
    String chapterId, {
    required bool isRead,
  });

  /// Requests download link for chapter notes PDF.
  Future<String> downloadChapterPdf(String chapterId);
}
