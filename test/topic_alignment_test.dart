import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kuta_grade/core/cache/cache_manager.dart';
import 'package:kuta_grade/core/network/api_client.dart';
import 'package:kuta_grade/core/router/route_names.dart';
import 'package:kuta_grade/core/storage/shared_prefs_storage.dart';
import 'package:kuta_grade/features/grades/bloc/grades_bloc.dart';
import 'package:kuta_grade/features/grades/models/curriculum_topic.dart';
import 'package:kuta_grade/features/grades/models/national_exam_models.dart';
import 'package:kuta_grade/features/grades/models/note_models.dart';
import 'package:kuta_grade/features/grades/models/topic_alignment_models.dart';
import 'package:kuta_grade/features/grades/screens/lesson_detail_screen.dart';
import 'package:kuta_grade/features/grades/screens/national_exam_attempt_screen.dart';
import 'package:kuta_grade/features/grades/services/national_exam_service.dart';
import 'package:kuta_grade/features/grades/services/notes_service.dart';
import 'package:kuta_grade/features/grades/services/topic_alignment_service.dart';
import 'package:kuta_grade/features/grades/widgets/markdown_content_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubHttpAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _StubHttpAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object data, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

class _TopicFilteringFakeNotesService
    implements NotesService, NotesProgressService {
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
      'topicId': ?topicId,
      'chapters': [
        {
          'id': topicId == 'topic-flower' ? 'chap-flower' : 'chap-cell',
          'chapterNumber': '1',
          'title': topicId == 'topic-flower'
              ? 'Flower Structure'
              : 'Cell Biology',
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
    test(
      'CurriculumTopic.parseTopicList parses direct topic and topics array',
      () {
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
      },
    );

    test(
      'LessonDetail & ChapterNoteItem preserve subjectId, topicId, topicName, year',
      () {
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
      },
    );

    test(
      'ExamQuestion & ExamQuestionReviewItem preserve topicId and subjectId',
      () {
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
      },
    );

    test(
      'ExamRecommendationsResponse parses exams and sampleQuestions safely',
      () {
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
      },
    );

    test(
      'ShortNotesRecommendationsResponse parses topic and notes cleanly',
      () {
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
      },
    );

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
        bloc
            .getCachedDetail('sub-bio', gradeLevel: 10, topicId: 'topic-flower')
            ?.chapters
            .first
            .id,
        'chap-flower',
      );

      await bloc.close();
    });
  });

  group('Part 4 Topic-Based Recommendations & Custom Exams', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      SharedPrefsStorage.resetForTesting();
      await SharedPrefsStorage.getInstance();
      CacheManager.instance.clearMemoryCache();
    });

    test(
      'ExamAttempt & ExamQuestionReviewItem parse custom exam start/submit contracts',
      () {
        final attempt = ExamAttempt.fromJson({
          'attemptId': 'attempt-uuid',
          'status': 'IN_PROGRESS',
          'title': 'Mathematics · Calculus · 2024 · Grade 12',
          'filters': {
            'subjectId': 'sub-math',
            'topicId': 'topic-calc',
            'year': 2024,
            'gradeLevel': 12,
          },
          'subject': {'id': 'sub-math', 'name': 'Mathematics', 'code': 'MATH'},
          'topic': {'id': 'topic-calc', 'name': 'Calculus'},
          'totalQuestions': 15,
          'lockedExamsCount': 0,
          'durationMinutes': 30,
          'timeRemainingSeconds': 1800,
          'passingScore': 50,
          'questions': [
            {
              'id': 'q-1',
              'examId': 'exam-1',
              'topicId': 'topic-calc',
              'topic': {'id': 'topic-calc', 'name': 'Calculus'},
              'exam': {
                'id': 'exam-1',
                'title': 'Math 2024',
                'year': 2024,
                'gradeLevel': 12,
                'subjectId': 'sub-math',
              },
              'text': 'Find the derivative of x^2',
              'options': [
                {'id': 'opt-1', 'text': '2x', 'order': 1},
              ],
            },
          ],
        }, isCustomExam: true);

        expect(attempt.isCustomExam, isTrue);
        expect(attempt.attemptId, 'attempt-uuid');
        expect(attempt.subjectId, 'sub-math');
        expect(attempt.topicId, 'topic-calc');
        expect(attempt.gradeLevel, 12);
        expect(attempt.timeRemainingSeconds, 1800);
        expect(attempt.questions.length, 1);

        final review = ExamResultReview.fromJson({
          'attemptId': 'attempt-uuid',
          'status': 'SUBMITTED',
          'title': 'Mathematics · Calculus · 2024 · Grade 12',
          'subject': {'id': 'sub-math', 'name': 'Mathematics'},
          'topic': {'id': 'topic-calc', 'name': 'Calculus'},
          'topicId': 'topic-calc',
          'year': 2024,
          'gradeLevel': 12,
          'score': 12,
          'maxScore': 15,
          'correctAnswers': 12,
          'incorrectAnswers': 3,
          'accuracyPercentage': 80,
          'passed': true,
          'review': [
            {
              'questionId': 'q-1',
              'text': 'Find the derivative of x^2',
              'topicId': 'topic-calc',
              'topic': {'id': 'topic-calc', 'name': 'Calculus'},
              'selectedOptionId': 'opt-1',
              'isCorrect': true,
              'correctOptionIds': ['opt-1'],
              'explanation': 'Power rule',
            },
          ],
        });

        expect(review.score, 12);
        expect(review.maxScore, 15);
        expect(review.accuracy, 80);
        expect(review.topicId, 'topic-calc');
        expect(review.questions.single.correctOptionId, 'opt-1');
        expect(review.questions.single.explanation, 'Power rule');
      },
    );

    test(
      'alignExamRecommendations filters by ID/grade, deduplicates, and protects locked questions',
      () {
        final raw = ExamRecommendationsResponse.fromDynamic({
          'topic': {'id': 'topic-calc', 'name': 'Calculus'},
          'exams': [
            {
              'id': 'exam-dup',
              'title': 'Math 2024',
              'subjectId': 'sub-math',
              'topicId': 'topic-calc',
              'gradeLevel': 12,
              'year': 2024,
            },
            {
              'id': 'exam-dup',
              'title': 'Math 2024',
              'subjectId': 'sub-math',
              'topicId': 'topic-calc',
              'gradeLevel': 12,
              'year': 2024,
            },
            {
              'id': 'exam-wrong-sub',
              'title': 'Physics 2024',
              'subjectId': 'sub-phys',
              'topicId': 'topic-calc',
              'gradeLevel': 12,
            },
            {
              'id': 'exam-wrong-grade',
              'title': 'Grade 8 Math',
              'subjectId': 'sub-math',
              'topicId': 'topic-calc',
              'gradeLevel': 8,
            },
          ],
          'sampleQuestions': [
            {
              'id': 'q-locked',
              'text': 'SECRET LOCKED QUESTION TEXT',
              'subjectId': 'sub-math',
              'topicId': 'topic-calc',
              'gradeLevel': 12,
              'isLocked': true,
              'options': [
                {'id': 'o1', 'text': 'Secret Option'},
              ],
            },
            {
              'id': 'q-free',
              'text': 'Public derivative question',
              'subjectId': 'sub-math',
              'topicId': 'topic-calc',
              'gradeLevel': 12,
              'isFree': true,
              'options': const [],
            },
          ],
        });

        final aligned = TopicAlignmentService.alignExamRecommendations(
          raw,
          topicId: 'topic-calc',
          subjectId: 'sub-math',
          gradeLevel: 12,
        );

        expect(aligned.exams.length, 1);
        expect(aligned.exams.single.id, 'exam-dup');

        expect(aligned.sampleQuestions.length, 2);
        final lockedQ = aligned.sampleQuestions.firstWhere(
          (q) => q.id == 'q-locked',
        );
        expect(lockedQ.text, isEmpty);
        expect(lockedQ.options, isEmpty);
        expect(lockedQ.access.requiresPurchase, isTrue);

        final freeQ = aligned.sampleQuestions.firstWhere(
          (q) => q.id == 'q-free',
        );
        expect(freeQ.text, 'Public derivative question');
      },
    );

    test(
      'startCustomTopicExam sends filters and throws typed locked/empty exceptions',
      () async {
        RequestOptions? capturedRequest;
        var nextStatus = 201;

        final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
        dio.httpClientAdapter = _StubHttpAdapter((options) async {
          capturedRequest = options;
          if (nextStatus == 403) {
            return _jsonResponse({
              'message': 'All matching questions belong to locked PAID exams',
              'isPurchaseRequired': true,
              'lockedExamsCount': 2,
            }, statusCode: 403);
          }
          if (nextStatus == 404) {
            return _jsonResponse({
              'message': 'No questions match the filters',
            }, statusCode: 404);
          }
          return _jsonResponse({
            'attemptId': 'custom-attempt-1',
            'status': 'IN_PROGRESS',
            'title': 'Mathematics · Calculus',
            'filters': {
              'subjectId': 'sub-math',
              'topicId': 'topic-calc',
              'gradeLevel': 12,
              'year': 2024,
            },
            'timeRemainingSeconds': 1200,
            'questions': const [],
          }, statusCode: 201);
        });

        final service = TopicAlignmentService(
          apiClient: ApiClient(customDio: dio),
          notesService: _TopicFilteringFakeNotesService(),
        );

        final started = await service.startCustomTopicExam(
          subjectId: 'sub-math',
          topicId: 'topic-calc',
          gradeLevel: 12,
          year: 2024,
        );
        expect(capturedRequest?.path, '/student/custom-exams/start');
        expect(capturedRequest?.data, {
          'subjectId': 'sub-math',
          'topicId': 'topic-calc',
          'year': 2024,
          'gradeLevel': 12,
        });
        expect(started.isCustomExam, isTrue);
        expect(started.attemptId, 'custom-attempt-1');

        nextStatus = 403;
        await expectLater(
          () => service.startCustomTopicExam(
            subjectId: 'sub-math',
            topicId: 'topic-calc',
          ),
          throwsA(
            isA<CustomExamLockedException>().having(
              (e) => e.lockedExamsCount,
              'lockedExamsCount',
              2,
            ),
          ),
        );

        nextStatus = 404;
        await expectLater(
          () => service.startCustomTopicExam(
            subjectId: 'sub-math',
            topicId: 'topic-calc',
          ),
          throwsA(isA<CustomExamEmptyException>()),
        );
      },
    );

    test(
      'getRelatedShortNotesForExam falls back to Short Notes endpoints and deduplicates',
      () async {
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
        dio.httpClientAdapter = _StubHttpAdapter((options) async {
          if (options.path.contains('/short-notes/recommendations')) {
            return _jsonResponse({'notes': const []});
          }
          return _jsonResponse({'notes': const []});
        });

        final fakeNotes = _TopicFilteringFakeNotesService();
        final service = TopicAlignmentService(
          apiClient: ApiClient(customDio: dio),
          notesService: fakeNotes,
        );

        final res = await service.getRelatedShortNotesForExam(
          topicId: 'topic-flower',
          subjectId: 'sub-bio',
          gradeLevel: 10,
        );

        expect(res.notes.length, 1);
        expect(res.notes.single.chapterId, 'chap-flower');
        expect(res.notes.single.topicId, 'topic-flower');
        expect(fakeNotes.calls.last, ('sub-bio', null, 'topic-flower'));

        final missingTopic = await service.getRelatedShortNotesForExam(
          topicId: '',
          subjectId: 'sub-bio',
        );
        expect(missingTopic.isEmpty, isTrue);
      },
    );
  });

  group('Part 4 Two-Way Recommendation Flows (Widget)', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      SharedPrefsStorage.resetForTesting();
      await SharedPrefsStorage.getInstance();
      CacheManager.instance.clearMemoryCache();
    });

    testWidgets(
      'Short Note shows topic-matched exams without auto-starting and opens exam on tap',
      (tester) async {
        var customStartCalls = 0;
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
        dio.httpClientAdapter = _StubHttpAdapter((options) async {
          if (options.path.contains('/national-exams/recommendations')) {
            return _jsonResponse({
              'topic': {'id': 'topic-calc', 'name': 'Calculus'},
              'exams': [
                {
                  'id': 'exam-math-2024',
                  'title': 'Mathematics 2024 Entrance',
                  'subjectId': 'sub-math',
                  'topicId': 'topic-calc',
                  'gradeLevel': 12,
                  'year': 2024,
                  'matchingQuestionsCount': 6,
                },
              ],
              'sampleQuestions': const [],
            });
          }
          if (options.path.contains('/student/questions')) {
            return _jsonResponse({
              'questions': [
                {
                  'id': 'q-calc-1',
                  'text': 'Evaluate d/dx(x^3)',
                  'subjectId': 'sub-math',
                  'topicId': 'topic-calc',
                  'examId': 'exam-math-2024',
                  'examTitle': 'Mathematics 2024 Entrance',
                  'year': 2024,
                  'gradeLevel': 12,
                  'options': const [],
                },
              ],
            });
          }
          if (options.path.contains('/student/custom-exams/start')) {
            customStartCalls++;
            return _jsonResponse({
              'attemptId': 'custom-calc-attempt',
              'status': 'IN_PROGRESS',
              'title': 'Mathematics · Calculus',
              'filters': {
                'subjectId': 'sub-math',
                'topicId': 'topic-calc',
                'gradeLevel': 12,
              },
              'timeRemainingSeconds': 900,
              'questions': [
                {
                  'id': 'q-custom-1',
                  'topicId': 'topic-calc',
                  'topic': {'id': 'topic-calc', 'name': 'Calculus'},
                  'text': 'Custom derivative question',
                  'options': [
                    {'id': 'opt-a', 'text': '3x^2', 'order': 1},
                  ],
                },
              ],
            }, statusCode: 201);
          }
          return _jsonResponse({});
        });

        final alignmentService = TopicAlignmentService(
          apiClient: ApiClient(customDio: dio),
          notesService: _MathNotesFakeService(),
        );
        final notesBloc = NotesBloc(_MathNotesFakeService());
        addTearDown(notesBloc.close);

        final router = GoRouter(
          initialLocation: RouteNames.lessonDetail,
          routes: [
            GoRoute(
              path: RouteNames.lessonDetail,
              builder: (_, __) => LessonDetailScreen(
                chapterId: 'chap-calc',
                subject: 'Mathematics',
                subjectId: 'sub-math',
                gradeLevel: 'Grade 12',
                topicId: 'topic-calc',
                topicName: 'Calculus',
                alignmentService: alignmentService,
              ),
            ),
            GoRoute(
              path: RouteNames.nationalExamAttempt,
              builder: (_, state) {
                final extra = state.extra as Map<String, dynamic>?;
                return NationalExamAttemptScreen(
                  examId: state.uri.queryParameters['examId'] ?? '',
                  title: state.uri.queryParameters['title'] ?? 'Exam',
                  initialAttempt: extra?['attempt'] as ExamAttempt?,
                  isCustomExam: extra?['isCustomExam'] as bool? ?? false,
                  alignmentService: alignmentService,
                );
              },
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          BlocProvider<NotesBloc>.value(
            value: notesBloc,
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Related Exams • Calculus'), findsOneWidget);
        expect(find.text('Mathematics 2024 Entrance'), findsOneWidget);
        expect(find.text('Practice Topic Questions'), findsOneWidget);
        expect(customStartCalls, 0);

        await tester.ensureVisible(find.text('Start Exam'));
        await tester.tap(find.text('Start Exam'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.pump();

        expect(customStartCalls, 1);
        expect(find.text('Custom derivative question'), findsOneWidget);

        // Tear down widget tree before closing bloc so active countdown timer cancels.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets(
      'Short Note Explore Exams navigates to Exams section without a route error',
      (tester) async {
        final notesBloc = NotesBloc(_NoTopicNotesFakeService());
        addTearDown(notesBloc.close);
        final router = GoRouter(
          initialLocation: RouteNames.lessonDetail,
          routes: [
            GoRoute(
              path: RouteNames.lessonDetail,
              builder: (_, __) => LessonDetailScreen(
                chapterId: 'chap-empty',
                subject: 'History',
                subjectId: 'sub-hist',
                gradeLevel: 'Grade 11',
              ),
            ),
            GoRoute(
              path: RouteNames.examSimulator,
              builder: (_, __) =>
                  const Scaffold(body: Text('Exam Simulator Destination')),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          BlocProvider<NotesBloc>.value(
            value: notesBloc,
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('No curriculum topic is linked to this note yet.'),
          findsOneWidget,
        );
        await tester.ensureVisible(find.text('Explore Exams').first);
        await tester.tap(find.text('Explore Exams').first);
        await tester.pumpAndSettle();

        expect(find.text('Exam Simulator Destination'), findsOneWidget);
        expect(
          router.routeInformationProvider.value.uri.path,
          RouteNames.examSimulator,
        );
      },
    );

    testWidgets(
      'Practice Topic Questions is placed in its own section separate from chapter content and progress',
      (tester) async {
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
        dio.httpClientAdapter = _StubHttpAdapter((options) async {
          if (options.path.contains('/national-exams/recommendations')) {
            return _jsonResponse({
              'topic': {'id': 'topic-calc', 'name': 'Calculus'},
              'exams': const [],
              'sampleQuestions': const [],
            });
          }
          return _jsonResponse({});
        });
        final alignmentService = TopicAlignmentService(
          apiClient: ApiClient(customDio: dio),
          notesService: _MathNotesFakeService(),
        );
        final notesBloc = NotesBloc(_MathNotesFakeService());
        addTearDown(notesBloc.close);

        await tester.pumpWidget(
          BlocProvider<NotesBloc>.value(
            value: notesBloc,
            child: MaterialApp(
              home: LessonDetailScreen(
                chapterId: 'chap-calc',
                subject: 'Mathematics',
                subjectId: 'sub-math',
                gradeLevel: 'Grade 12',
                topicId: 'topic-calc',
                topicName: 'Calculus',
                alignmentService: alignmentService,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Practice Topic Questions'), findsOneWidget);
        expect(find.text('Lesson Progress'), findsOneWidget);
        expect(find.byType(MarkdownContentView), findsOneWidget);

        final practiceCenter = tester.getCenter(
          find.text('Practice Topic Questions'),
        );
        final progressCenter = tester.getCenter(find.text('Lesson Progress'));
        final bodyCenter = tester.getCenter(find.byType(MarkdownContentView));
        expect(practiceCenter.dy, greaterThan(progressCenter.dy));
        expect(practiceCenter.dy, greaterThan(bodyCenter.dy));
        expect(
          find.descendant(
            of: find.byType(MarkdownContentView),
            matching: find.text('Practice Topic Questions'),
          ),
          findsNothing,
        );

        final progressColumn = find.ancestor(
          of: find.text('Lesson Progress'),
          matching: find.byType(Column),
        );
        expect(
          find.descendant(
            of: progressColumn.first,
            matching: find.text('Practice Topic Questions'),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Short Note handles missing topic metadata gracefully without crashing',
      (tester) async {
        final notesBloc = NotesBloc(_NoTopicNotesFakeService());
        addTearDown(notesBloc.close);
        final alignmentService = TopicAlignmentService(
          apiClient: ApiClient(
            customDio: Dio(BaseOptions(baseUrl: 'https://example.test/api')),
          ),
          notesService: _NoTopicNotesFakeService(),
        );

        await tester.pumpWidget(
          BlocProvider<NotesBloc>.value(
            value: notesBloc,
            child: MaterialApp(
              home: LessonDetailScreen(
                chapterId: 'chap-empty',
                subject: 'History',
                subjectId: 'sub-hist',
                gradeLevel: 'Grade 11',
                alignmentService: alignmentService,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('No curriculum topic is linked to this note yet.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Exam question displays related Short Notes, preserves progress when studying, and shows empty state for unlinked topics',
      (tester) async {
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
        dio.httpClientAdapter = _StubHttpAdapter((options) async {
          if (options.path.contains('/short-notes/recommendations')) {
            final topic = options.queryParameters['topicId'];
            if (topic == 'topic-calc') {
              return _jsonResponse({
                'topic': {'id': 'topic-calc', 'name': 'Calculus'},
                'notes': [
                  {
                    'id': 'note-calc',
                    'chapterId': 'chap-calc',
                    'chapterNumber': '2',
                    'title': 'Derivatives & Limits',
                    'subjectId': 'sub-math',
                    'subjectName': 'Mathematics',
                    'topicId': 'topic-calc',
                    'topicName': 'Calculus',
                    'gradeLevel': 12,
                  },
                ],
              });
            }
            return _jsonResponse({
              'topic': {'id': 'topic-empty', 'name': 'Geometry'},
              'notes': const [],
            });
          }
          if (options.path.contains('/short-notes/notes')) {
            return _jsonResponse({'notes': const []});
          }
          if (options.path.contains('/national-exams/attempts/') &&
              options.path.contains('/save-progress')) {
            return _jsonResponse({'ok': true});
          }
          return _jsonResponse({'notes': const []});
        });

        final examService = NationalExamService(
          apiClient: ApiClient(customDio: dio),
        );
        final alignmentService = TopicAlignmentService(
          apiClient: ApiClient(customDio: dio),
          notesService: _EmptyTopicNotesFakeService(),
        );
        final notesBloc = NotesBloc(_MathNotesFakeService());
        addTearDown(notesBloc.close);

        final attempt = ExamAttempt(
          attemptId: 'att-1',
          examId: 'exam-math-2024',
          timeRemainingSeconds: 600,
          subjectId: 'sub-math',
          subjectName: 'Mathematics',
          gradeLevel: 12,
          questions: const [
            ExamQuestion(
              id: 'q-1',
              order: 1,
              text: 'Find derivative of x^2',
              topicId: 'topic-calc',
              topicName: 'Calculus',
              subjectId: 'sub-math',
              subjectName: 'Mathematics',
              gradeLevel: 12,
              options: [
                ExamOption(id: 'o-1', text: '2x', label: 'A'),
                ExamOption(id: 'o-2', text: 'x', label: 'B'),
              ],
            ),
            ExamQuestion(
              id: 'q-2',
              order: 2,
              text: 'Geometry area question',
              topicId: 'topic-empty',
              topicName: 'Geometry',
              subjectId: 'sub-math',
              subjectName: 'Mathematics',
              gradeLevel: 12,
              options: [ExamOption(id: 'o-3', text: '10', label: 'A')],
            ),
          ],
        );

        final router = GoRouter(
          initialLocation: RouteNames.nationalExamAttempt,
          routes: [
            GoRoute(
              path: RouteNames.nationalExamAttempt,
              builder: (_, __) => NationalExamAttemptScreen(
                examId: 'exam-math-2024',
                title: 'Math 2024',
                preview: true,
                initialAttempt: attempt,
                service: examService,
                alignmentService: alignmentService,
              ),
            ),
            GoRoute(
              path: RouteNames.lessonDetail,
              builder: (_, state) => LessonDetailScreen(
                chapterId: state.uri.queryParameters['chapterId'] ?? '',
                subject: state.uri.queryParameters['subject'] ?? '',
                subjectId: state.uri.queryParameters['subjectId'] ?? '',
                gradeLevel: state.uri.queryParameters['gradeLevel'] ?? '',
                topicId: state.uri.queryParameters['topicId'] ?? '',
                topicName: state.uri.queryParameters['topicName'] ?? '',
                alignmentService: alignmentService,
              ),
            ),
          ],
        );
        addTearDown(router.dispose);

        await tester.pumpWidget(
          BlocProvider<NotesBloc>.value(
            value: notesBloc,
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Topic: Calculus'), findsOneWidget);
        expect(find.text('Derivatives & Limits'), findsOneWidget);

        // Open recommended Short Note from exam question
        await tester.ensureVisible(find.text('Derivatives & Limits'));
        await tester.tap(find.text('Derivatives & Limits'));
        await tester.pumpAndSettle();

        expect(
          find.text('Power rule note body.', findRichText: true),
          findsOneWidget,
        );

        // Navigate back to exam -> question 1 is preserved
        router.pop();
        await tester.pumpAndSettle();
        expect(find.text('Question 1 of 2'), findsOneWidget);

        // Move to question 2 whose topic has no related short notes
        await tester.ensureVisible(find.text('Next Question'));
        await tester.tap(find.text('Next Question'));
        await tester.pumpAndSettle();

        expect(find.text('Question 2 of 2'), findsOneWidget);
        expect(
          find.text('No related short notes found for this topic yet.'),
          findsOneWidget,
        );
      },
    );
  });
}

class _MathNotesFakeService implements NotesService, NotesProgressService {
  @override
  Future<List<NoteSubjectItem>> getShortNotesSubjects() async => const [];

  @override
  Future<SubjectNotesDetail> getSubjectNotesDetails(
    String subjectId, {
    int? gradeLevel,
    String? topicId,
  }) async {
    return const SubjectNotesDetail(
      subjectId: 'sub-math',
      subjectTitle: 'Mathematics',
      gradeLevel: 'Grade 12',
      totalChapters: 0,
      totalFileSize: '',
      downloadAllUrl: '',
      chapters: [],
    );
  }

  @override
  Future<LessonDetail> getChapterNoteDetail(String chapterId) async {
    return LessonDetail.fromJson({
      'chapterId': chapterId,
      'title': 'Derivatives & Limits',
      'subjectId': 'sub-math',
      'subject': {'id': 'sub-math', 'name': 'Mathematics'},
      'topicId': 'topic-calc',
      'topic': {'id': 'topic-calc', 'name': 'Calculus'},
      'gradeLevel': 12,
      'content': 'Power rule note body.',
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

class _NoTopicNotesFakeService extends _MathNotesFakeService {
  @override
  Future<LessonDetail> getChapterNoteDetail(String chapterId) async {
    return LessonDetail.fromJson({
      'chapterId': chapterId,
      'title': 'Unlinked Chapter',
      'subjectId': 'sub-hist',
      'subject': {'id': 'sub-hist', 'name': 'History'},
      'gradeLevel': 11,
      'content': 'General history summary.',
    });
  }
}

class _EmptyTopicNotesFakeService extends _MathNotesFakeService {
  @override
  Future<SubjectNotesDetail> getSubjectNotesDetails(
    String subjectId, {
    int? gradeLevel,
    String? topicId,
  }) async {
    return SubjectNotesDetail(
      subjectId: subjectId,
      subjectTitle: 'Mathematics',
      gradeLevel: 'Grade 12',
      totalChapters: 0,
      totalFileSize: '',
      downloadAllUrl: '',
      chapters: const [],
    );
  }
}
