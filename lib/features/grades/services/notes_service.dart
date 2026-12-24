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

  /// Fetches reader lesson details for an individual chapter.
  Future<LessonDetail> getChapterNoteDetail(String chapterId);

  /// Requests download link for chapter notes PDF.
  Future<String> downloadChapterPdf(String chapterId);
}

/// Optional capabilities used by the live Short Notes service. Keeping these
/// separate preserves compatibility with existing lightweight service doubles.
abstract interface class GradeAwareNotesService {
  Future<List<NoteSubjectItem>> getShortNotesSubjectsForGrade({
    int? gradeLevel,
    String? stream,
  });
}

abstract interface class FilteredNotesService {
  Future<List<ChapterNoteItem>> getFilteredShortNotes({
    String? subjectId,
    String? topicId,
    int? gradeLevel,
    int? year,
  });
}

abstract interface class NotesProgressService {
  Future<dynamic> updateChapterReadingProgress(
    String chapterId, {
    required bool isRead,
  });
}
