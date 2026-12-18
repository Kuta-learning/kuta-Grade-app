import 'package:flutter_test/flutter_test.dart';
import 'package:kuta_grade/features/grades/bloc/grades_bloc.dart';
import 'package:kuta_grade/features/grades/models/curriculum_topic.dart';
import 'package:kuta_grade/features/grades/models/national_exam_models.dart';
import 'package:kuta_grade/features/grades/models/note_models.dart';
import 'package:kuta_grade/features/grades/models/topic_alignment_models.dart';
import 'package:kuta_grade/features/grades/services/notes_service.dart';

class _TopicFilteringFakeNotesService implements NotesService {
  final List<(String, int?, String?)> calls = [];

  @override
  Future<List<NoteSubjectItem>> getShortNotesSubjects() async => const [];

  @override
  Future<SubjectNotesDetail> getSubjectNotesDetails(
    String subjectId, {
    int? gradeLevel,
    String? topicId,
  }) async {
    calls.add((subjectId, gradeLevel, topicId));
    return SubjectNotesDetail.fromJson({
      'subjectId': subjectId,
      'subjectTitle': 'Biology',
      'selectedGrade': gradeLevel ?? 10,
      if (topicId != null) 'topicId': topicId,
      'chapters': [
        {
          'id': topicId == 'topic-flower' ? 'chap-flower' : 'chap-cell',
          'chapterNumber': '1',
          'title': topicId == 'topic-flower' ? 'Flower Structure' : 'Cell Biology',
          'gradeLevel': gradeLevel ?? 10,
          'topicId': topicId ?? 'topic-cell',
          'topicName': topicId == 'topic-flower' ? 'Plant Biology' : 'Cell',
        },
      ],
    });
  }

  @override
  Future<LessonDetail> getChapterNoteDetail(String chapterId) async {
    return LessonDetail.fromJson({
      'chapterId': chapterId,
      'title': 'Flower Structure',
      'subjectId': 'sub-bio',
      'subject': {'id': 'sub-bio', 'name': 'Biology'},
      'topicId': 'topic-flower',
      'topic': {'id': 'topic-flower', 'name': 'Plant Biology'},
      'gradeLevel': 10,
      'year': 2024,
      'content': 'Stamen and pistil overview.',
    });
  }

  @override
  Future<void> updateChapterReadingProgress(
    String chapterId, {
    required bool isRead,
  }) async {}

  @override
  Future<String> downloadChapterPdf(String chapterId) async => '';
}

void main() {
  group('Part 3 Filtering & Topic Alignment Models', () {
    test('CurriculumTopic.parseTopicList parses direct topic and topics array', () {
      final topics = CurriculumTopic.parseTopicList({
        'topicId': 't-1',
        'topic': {'id': 't-1', 'name': 'Calculus'},
        'topics': [
          {'id': 't-1', 'name': 'Calculus'},
          {'id': 't-2', 'name': 'Algebra', 'questionCount': 12},
        ],
      }, fallbackSubjectId: 'sub-math');

      expect(topics.length, 2);
      expect(topics[0].id, 't-1');
      expect(topics[0].name, 'Calculus');
      expect(topics[0].subjectId, 'sub-math');
      expect(topics[1].id, 't-2');
      expect(topics[1].questionCount, 12);
    });

    test('LessonDetail & ChapterNoteItem preserve subjectId, topicId, topicName, year', () {
      final lesson = LessonDetail.fromJson({
        'id': 'chap-1',
        'title': 'Derivatives',
        'subject': {'id': 'sub-math', 'name': 'Mathematics'},
        'topic': {'id': 'topic-calc', 'name': 'Calculus'},
        'gradeLevel': 12,
        'year': 2024,
        'content': 'Power rule',
      });

      expect(lesson.subjectId, 'sub-math');
      expect(lesson.subject, 'Mathematics');
      expect(lesson.topicId, 'topic-calc');
      expect(lesson.topicName, 'Calculus');
      expect(lesson.year, 2024);
      expect(lesson.gradeLevel, 'Grade 12');

      final chapter = ChapterNoteItem.fromJson({
        'id': 'chap-1',
        'title': 'Derivatives',
        'subjectId': 'sub-math',
        'topicId': 'topic-calc',
        'topicName': 'Calculus',
        'gradeLevel': 12,
        'year': 2024,
      });

      expect(chapter.subjectId, 'sub-math');
      expect(chapter.topicId, 'topic-calc');
      expect(chapter.topicName, 'Calculus');
      expect(chapter.year, 2024);
    });

    test('ExamQuestion & ExamQuestionReviewItem preserve topicId and subjectId', () {
      final q = ExamQuestion.fromJson({
        'id': 'q-1',
        'order': 1,
        'text': 'Find d/dx(x^2)',
        'topicId': 'topic-calc',
        'topic': {'id': 'topic-calc', 'name': 'Calculus'},
        'exam': {
          'id': 'exam-2024',
          'title': 'Math 2024',
          'year': 2024,
          'gradeLevel': 12,
          'subjectId': 'sub-math',
        },
        'options': const [],
      });

      expect(q.topicId, 'topic-calc');
      expect(q.topicName, 'Calculus');
      expect(q.subjectId, 'sub-math');
      expect(q.examId, 'exam-2024');
      expect(q.year, 2024);
      expect(q.gradeLevel, 12);

      final review = ExamQuestionReviewItem.fromJson({
        'questionId': 'q-1',
        'text': 'Find d/dx(x^2)',
        'isCorrect': true,
        'topicId': 'topic-calc',
        'topic': {'id': 'topic-calc', 'name': 'Calculus'},
        'exam': {'id': 'exam-2024', 'title': 'Math 2024', 'year': 2024},
        'subjectId': 'sub-math',
      });

      expect(review.topicId, 'topic-calc');
      expect(review.topicName, 'Calculus');
      expect(review.subjectId, 'sub-math');
      expect(review.year, 2024);
    });

    test('ExamRecommendationsResponse parses exams and sampleQuestions safely', () {
      final parsed = ExamRecommendationsResponse.fromDynamic({
        'topic': {'id': 'topic-calc', 'name': 'Calculus'},
        'exams': [
          {
            'id': 'exam-2024',
            'title': 'Mathematics 2024',
            'year': 2024,
            'gradeLevel': 12,
            'matchingQuestionsCount': 5,
          },
        ],
        'sampleQuestions': [
          {
            'id': 'q-99',
            'text': 'Evaluate limit...',
            'examId': 'exam-2024',
            'year': 2024,
            'options': const [],
          },
        ],
      });

      expect(parsed.topic?.id, 'topic-calc');
      expect(parsed.exams.length, 1);
      expect(parsed.exams.first.id, 'exam-2024');
      expect(parsed.exams.first.matchingQuestionsCount, 5);
      expect(parsed.sampleQuestions.length, 1);
      expect(parsed.sampleQuestions.first.id, 'q-99');
    });

    test('ShortNotesRecommendationsResponse parses topic and notes cleanly', () {
      final parsed = ShortNotesRecommendationsResponse.fromDynamic({
        'topic': {'id': 'topic-flower', 'name': 'Plant Biology'},
        'notes': [
          {
            'id': 'note-1',
            'chapterId': 'chap-flower',
            'chapterNumber': '3',
            'title': 'Flower Structure',
            'subject': {'id': 'sub-bio', 'name': 'Biology'},
            'gradeLevel': 10,
          },
        ],
      });

      expect(parsed.topic?.id, 'topic-flower');
      expect(parsed.notes.length, 1);
      expect(parsed.notes.first.chapterId, 'chap-flower');
      expect(parsed.notes.first.subjectId, 'sub-bio');
      expect(parsed.notes.first.gradeLevel, 10);
    });

    test('NotesBloc passes topicId and isolates cache per topic', () async {
      final service = _TopicFilteringFakeNotesService();
      final bloc = NotesBloc(service);

      bloc.add(
        const LoadSubjectNotesDetail(
          'sub-bio',
          gradeLevel: 10,
          topicId: 'topic-flower',
          forceRefresh: true,
        ),
      );
      await expectLater(
        bloc.stream,
        emitsThrough(
          isA<SubjectNotesDetailLoaded>().having(
            (s) => s.topicId,
            'topicId',
            'topic-flower',
          ),
        ),
      );

      expect(
        (bloc.state as SubjectNotesDetailLoaded).detail.chapters.first.id,
        'chap-flower',
      );
      expect(service.calls.last, ('sub-bio', 10, 'topic-flower'));

      bloc.add(
        const LoadSubjectNotesDetail(
          'sub-bio',
          gradeLevel: 10,
          topicId: 'topic-cell',
          forceRefresh: true,
        ),
      );
      await expectLater(
        bloc.stream,
        emitsThrough(
          isA<SubjectNotesDetailLoaded>().having(
            (s) => s.topicId,
            'topicId',
            'topic-cell',
          ),
        ),
      );
      expect(
        (bloc.state as SubjectNotesDetailLoaded).detail.chapters.first.id,
        'chap-cell',
      );
      expect(
        bloc.getCachedDetail('sub-bio', gradeLevel: 10, topicId: 'topic-flower')?.chapters.first.id,
        'chap-flower',
      );

      await bloc.close();
    });
  });
}
