import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kuta_grade/core/cache/cache_manager.dart';
import 'package:kuta_grade/core/constants/academic_stream.dart';
import 'package:kuta_grade/core/constants/grade_level.dart';
import 'package:kuta_grade/core/network/api_client.dart';
import 'package:kuta_grade/core/network/api_endpoints.dart';
import 'package:kuta_grade/core/storage/shared_prefs_storage.dart';
import 'package:kuta_grade/core/storage/storage_keys.dart';
import 'package:kuta_grade/features/authentication/bloc/auth_bloc.dart';
import 'package:kuta_grade/features/authentication/models/register_request.dart';
import 'package:kuta_grade/features/authentication/models/user_model.dart';
import 'package:kuta_grade/features/authentication/services/auth_service.dart';
import 'package:kuta_grade/features/grades/models/bookmark_model.dart';
import 'package:kuta_grade/features/grades/models/national_exam_dashboard_model.dart';
import 'package:kuta_grade/features/grades/models/national_exam_models.dart';
import 'package:kuta_grade/features/grades/models/note_models.dart';
import 'package:kuta_grade/features/grades/screens/bookmarks_screen.dart';
import 'package:kuta_grade/features/grades/screens/exam_simulator_screen.dart';
import 'package:kuta_grade/features/grades/screens/national_exam_attempt_screen.dart';
import 'package:kuta_grade/features/grades/screens/national_exam_result_screen.dart';
import 'package:kuta_grade/features/grades/screens/subject_exams_screen.dart';
import 'package:kuta_grade/features/grades/services/bookmark_service.dart';
import 'package:kuta_grade/features/grades/services/national_exam_service.dart';
import 'package:kuta_grade/features/grades/services/notes_service.dart';
import 'package:kuta_grade/features/grades/services/topic_alignment_service.dart';

class _StubAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) responder;
  final List<RequestOptions> requests = [];

  _StubAdapter(this.responder);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return responder(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, [int statusCode = 200]) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

class _FakeAuthService implements AuthService {
  final UserModel user;
  _FakeAuthService(this.user);

  @override
  Future<UserModel?> getCurrentUser() async => user;
  @override
  Future<UserModel> login({
    required String email,
    required String password,
  }) async => user;
  @override
  Future<UserModel> register(RegisterRequest request) async => user;
  @override
  Future<UserModel> signInWithGoogle() async => user;
  @override
  Future<UserModel> updateAcademicProfile({
    required GradeLevel gradeLevel,
    AcademicStream? stream,
  }) async => user;
  @override
  Future<void> requestPasswordReset(String email) async {}
  @override
  Future<String> verifyOtp({
    required String email,
    required String otp,
  }) async => '';
  @override
  Future<void> resetPassword({
    required String email,
    required String resetToken,
    required String newPassword,
  }) async {}
  @override
  Future<void> logout() async {}
}

class _FakeNotesService implements NotesService {
  @override
  Future<List<NoteSubjectItem>> getShortNotesSubjects() async => const [];
  @override
  Future<SubjectNotesDetail> getSubjectNotesDetails(
    String subjectId, {
    int? gradeLevel,
    String? topicId,
  }) async => const SubjectNotesDetail(
    subjectId: '',
    subjectTitle: '',
    gradeLevel: '',
    totalChapters: 0,
    totalFileSize: '',
    downloadAllUrl: '',
    chapters: [],
  );
  @override
  Future<LessonDetail> getChapterNoteDetail(String chapterId) async =>
      LessonDetail.fromJson({'chapterId': chapterId, 'title': 'Note'});
  @override
  Future<void> updateChapterReadingProgress(
    String chapterId, {
    required bool isRead,
  }) async {}
  @override
  Future<String> downloadChapterPdf(String chapterId) async => '';
}

class _FakeBookmarkService extends BookmarkService {
  final List<BookmarkItem> items;
  String? lastDeletedType;

  _FakeBookmarkService(this.items);

  @override
  Future<List<BookmarkItem>> getBookmarks({
    String? type,
    String? subjectId,
    int page = 1,
    int limit = 50,
  }) async => items;

  @override
  Future<void> deleteBookmark(String bookmarkId, {String? type}) async {
    lastDeletedType = type;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    SharedPrefsStorage.resetForTesting();
    await SharedPrefsStorage.getInstance();
    CacheManager.instance.clearMemoryCache();
    await CacheManager.instance.invalidate(StorageKeys.examDashboardCache);
    await CacheManager.instance.invalidate(StorageKeys.bookmarksCache);
    await CacheManager.instance.invalidate(
      '${StorageKeys.bookmarksCache}_EXAM_QUESTION',
    );
  });

  group('NationalExamService cache guards & cross-screen invalidation', () {
    test(
      'invalidates cache when Grade 12 stream changes NATURAL -> SOCIAL',
      () async {
        var networkHits = 0;
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
        dio.httpClientAdapter = _StubAdapter((options) {
          networkHits++;
          final stream = networkHits == 1 ? 'NATURAL' : 'SOCIAL';
          return _json({
            'student': {
              'name': 'Abel',
              'gradeLevel': 12,
              'stream': stream,
              'isPremium': false,
            },
            'subjectsCount': 1,
            'subjects': const [],
          });
        });

        final service = NationalExamService(
          apiClient: ApiClient(customDio: dio),
        );

        final first = await service
            .watchDashboard(expectedGradeLevel: 12, expectedStream: 'NATURAL')
            .first;
        expect(first.data.student.stream, 'NATURAL');
        expect(networkHits, 1);

        // Same stream hits cache (0 extra network calls).
        final cached = await service
            .watchDashboard(expectedGradeLevel: 12, expectedStream: 'NATURAL')
            .first;
        expect(cached.data.student.stream, 'NATURAL');
        expect(networkHits, 1);

        // Switching stream rejects stale NATURAL cache and refetches SOCIAL.
        final switched = await service
            .watchDashboard(expectedGradeLevel: 12, expectedStream: 'SOCIAL')
            .first;
        expect(switched.data.student.stream, 'SOCIAL');
        expect(networkHits, 2);
      },
    );

    test('pause, resume, submit, and retake bump examStateVersion', () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
      dio.httpClientAdapter = _StubAdapter((options) {
        if (options.path.contains('/pause') ||
            options.path.contains('/resume')) {
          return _json({
            'attemptId': 'att-1',
            'status': options.path.contains('/pause')
                ? 'PAUSED'
                : 'IN_PROGRESS',
            'timeRemainingSeconds': 1200,
          });
        }
        if (options.path.contains('/submit')) {
          return _json({
            'attemptId': 'att-1',
            'score': 8,
            'totalQuestions': 10,
            'accuracyPercentage': 80,
          });
        }
        if (options.path.contains('/retake')) {
          return _json({
            'attemptId': 'att-2',
            'examId': 'exam-1',
            'timeRemainingSeconds': 3600,
            'questions': const [],
          });
        }
        return _json({});
      });

      final service = NationalExamService(apiClient: ApiClient(customDio: dio));
      final startVersion = NationalExamService.examStateVersion.value;

      await service.pauseExamAttempt('att-1', timeRemainingSeconds: 1200);
      expect(NationalExamService.examStateVersion.value, startVersion + 1);

      await service.resumeExamAttempt('att-1');
      expect(NationalExamService.examStateVersion.value, startVersion + 2);

      await service.submitExamAttempt('att-1', answers: const []);
      expect(NationalExamService.examStateVersion.value, startVersion + 3);

      await service.retakeExam('exam-1');
      expect(NationalExamService.examStateVersion.value, startVersion + 4);
    });

    test(
      'startExamAttempt parses flat response with nested exam and questions',
      () async {
        const examId = '4b11b2a2-b2f0-42e2-bf7c-dfc25dce31ac';
        const attemptId = 'a1fcb093-a32a-40ac-8d9d-5b303885b823';
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
        dio.httpClientAdapter = _StubAdapter((options) {
          return _json({
            'attemptId': attemptId,
            'status': 'IN_PROGRESS',
            'timeRemainingSeconds': 7117,
            'isPreview': false,
            'questionLimit': null,
            'exam': {
              'id': examId,
              'title': 'English EUEE 2000',
              'year': 2000,
              'gradeLevel': 12,
              'stream': 'COMMON',
              'durationMinutes': 120,
              'passingScore': 50,
              'subject': {
                'id': 'c31d10ad-020a-4d98-b7a5-ce4365cb25b2',
                'name': 'English',
                'color': '#EC4899',
              },
              'totalQuestions': 115,
            },
            'questions': [
              {
                'id': 'q-1',
                'examId': examId,
                'type': 'SINGLE_CHOICE',
                'text': '1. Choose the best answer.',
                'order': 1,
                'options': [
                  {'id': 'o-1', 'text': 'Option A', 'order': 1},
                  {'id': 'o-2', 'text': 'Option B', 'order': 2},
                ],
              },
              {
                'id': 'q-2',
                'examId': examId,
                'type': 'SINGLE_CHOICE',
                'text': '2. Choose the best answer.',
                'order': 2,
                'options': [
                  {'id': 'o-3', 'text': 'Option C', 'order': 1},
                  {'id': 'o-4', 'text': 'Option D', 'order': 2},
                ],
              },
            ],
          });
        });

        final service = NationalExamService(
          apiClient: ApiClient(customDio: dio),
        );
        final attempt = await service.startExamAttempt(examId);

        expect(attempt.attemptId, attemptId);
        expect(attempt.examId, examId);
        expect(attempt.status, 'IN_PROGRESS');
        expect(attempt.timeRemainingSeconds, 7117);
        expect(attempt.questions, hasLength(2));
        expect(attempt.questions.first.id, 'q-1');
        expect(attempt.questions.first.options, hasLength(2));
        expect(attempt.totalQuestions, 115);
        expect(attempt.durationMinutes, 120);
        expect(attempt.passingScore, 50);
        expect(attempt.subjectId, 'c31d10ad-020a-4d98-b7a5-ce4365cb25b2');
        expect(attempt.subjectName, 'English');
        expect(attempt.isPreview, isFalse);
        expect(attempt.questionLimit, isNull);
      },
    );

    test(
      'startExamAttempt keeps legacy envelope and preview metadata support',
      () async {
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
        dio.httpClientAdapter = _StubAdapter((options) {
          return _json({
            'data': {
              'attemptId': 'preview-attempt-1',
              'status': 'IN_PROGRESS',
              'timeRemainingSeconds': 0,
              'isPreview': true,
              'questionLimit': 5,
              'exam': {
                'id': 'exam-preview',
                'title': 'Chemistry Preview',
                'totalQuestions': 80,
              },
              'questions': [
                {
                  'id': 'pq-1',
                  'text': 'Preview question',
                  'order': 1,
                  'options': [
                    {'id': 'po-1', 'text': 'A'},
                  ],
                },
              ],
            },
          });
        });

        final service = NationalExamService(
          apiClient: ApiClient(customDio: dio),
        );
        final attempt = await service.startExamAttempt('exam-preview');

        expect(attempt.attemptId, 'preview-attempt-1');
        expect(attempt.isPreview, isTrue);
        expect(attempt.questionLimit, 5);
        expect(attempt.questions, hasLength(1));
        expect(attempt.totalQuestions, 80);
      },
    );

    test(
      'pause, resume, and retake ignore embedded exam objects when unwrapping',
      () async {
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
        dio.httpClientAdapter = _StubAdapter((options) {
          if (options.path.contains('/pause')) {
            return _json({
              'attemptId': 'att-1',
              'status': 'PAUSED',
              'timeRemainingSeconds': 1200,
              'exam': {'id': 'exam-1', 'title': 'English EUEE 2000'},
              'questions': const [],
            });
          }
          if (options.path.contains('/resume')) {
            return _json({
              'attemptId': 'att-1',
              'status': 'IN_PROGRESS',
              'timeRemainingSeconds': 1190,
              'exam': {'id': 'exam-1', 'title': 'English EUEE 2000'},
              'questions': const [],
            });
          }
          if (options.path.contains('/retake')) {
            return _json({
              'attemptId': 'att-2',
              'examId': 'exam-1',
              'timeRemainingSeconds': 3600,
              'status': 'IN_PROGRESS',
              'exam': {
                'id': 'exam-1',
                'title': 'English EUEE 2000',
                'totalQuestions': 115,
              },
              'questions': [
                {
                  'id': 'rq-1',
                  'text': 'Retake question',
                  'order': 1,
                  'options': [
                    {'id': 'ro-1', 'text': 'A'},
                  ],
                },
              ],
            });
          }
          return _json({});
        });

        final service = NationalExamService(
          apiClient: ApiClient(customDio: dio),
        );
        final paused = await service.pauseExamAttempt('att-1');
        expect(paused.attemptId, 'att-1');
        expect(paused.status, 'PAUSED');
        expect(paused.timeRemainingSeconds, 1200);

        final resumed = await service.resumeExamAttempt('att-1');
        expect(resumed.attemptId, 'att-1');
        expect(resumed.status, 'IN_PROGRESS');
        expect(resumed.timeRemainingSeconds, 1190);

        final retaken = await service.retakeExam('exam-1');
        expect(retaken.attemptId, 'att-2');
        expect(retaken.examId, 'exam-1');
        expect(retaken.timeRemainingSeconds, 3600);
        expect(retaken.questions, hasLength(1));
        expect(retaken.totalQuestions, 115);
      },
    );

    test(
      'save-progress and submit include nullable textResponse for the updated answer contract',
      () async {
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
        final adapter = _StubAdapter((options) {
          if (options.path.contains('/save-progress')) {
            return _json({'message': 'Progress saved successfully'});
          }
          return _json({
            'attemptId': 'att-1',
            'score': 1,
            'totalQuestions': 1,
            'accuracyPercentage': 100,
          });
        });
        dio.httpClientAdapter = adapter;

        final service = NationalExamService(
          apiClient: ApiClient(customDio: dio),
        );
        const answers = [
          ExamAnswerSubmission(
            questionId: 'q-1',
            selectedOptionId: 'o-1',
            isFlagged: true,
          ),
        ];

        final saved = await service.saveExamProgress(
          'att-1',
          timeRemainingSeconds: 5700,
          answers: answers,
        );
        expect(saved, isTrue);

        await service.submitExamAttempt(
          'att-1',
          answers: answers,
          timeRemainingSeconds: 5690,
        );

        expect(adapter.requests, hasLength(2));
        final saveData = adapter.requests[0].data as Map<String, dynamic>;
        expect(saveData['timeRemainingSeconds'], 5700);
        expect(saveData['answers'], [
          {
            'questionId': 'q-1',
            'selectedOptionId': 'o-1',
            'textResponse': null,
            'isFlagged': true,
          },
        ]);

        final submitData = adapter.requests[1].data as Map<String, dynamic>;
        expect(submitData['timeRemainingSeconds'], 5690);
        expect(submitData['answers'], [
          {
            'questionId': 'q-1',
            'selectedOptionId': 'o-1',
            'textResponse': null,
          },
        ]);
      },
    );
  });

  group('BookmarkService typed cache invalidation', () {
    test(
      'deleteBookmark invalidates typed EXAM_QUESTION cache and bumps version',
      () async {
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
        dio.httpClientAdapter = _StubAdapter((options) {
          if (options.method == 'DELETE') {
            return _json({'deleted': true});
          }
          return _json({
            'bookmarks': [
              {
                'id': 'bm-1',
                'type': 'EXAM_QUESTION',
                'itemId': 'exam-1',
                'title': 'Physics 2024',
              },
            ],
          });
        });

        final service = BookmarkService(apiClient: ApiClient(customDio: dio));
        final startVersion = BookmarkService.bookmarkStateVersion.value;

        // Populate typed cache.
        await service.streamBookmarks(type: 'EXAM_QUESTION').last;
        expect(dio.httpClientAdapter, isA<_StubAdapter>());

        await service.deleteBookmark('bm-1', type: 'EXAM_QUESTION');
        expect(BookmarkService.bookmarkStateVersion.value, startVersion + 1);

        // Re-reading typed cache should fetch fresh from network (not stale hit).
        final adapter = dio.httpClientAdapter as _StubAdapter;
        final reqsBefore = adapter.requests.length;
        await service.streamBookmarks(type: 'EXAM_QUESTION').last;
        expect(adapter.requests.length, reqsBefore + 1);
      },
    );
  });

  group(
    'TopicAlignmentService CacheManager & Custom Exam History API v2.2.0',
    () {
      test(
        'caches subject topics via CacheManager and parses custom exam history',
        () async {
          final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
          final adapter = _StubAdapter((options) {
            if (options.path.contains('/topics')) {
              return _json({
                'topics': [
                  {'id': 't-calc', 'name': 'Calculus'},
                ],
              });
            }
            if (options.path == ApiEndpoints.customExamHistory) {
              return _json({
                'totalCount': 1,
                'attempts': [
                  {
                    'id': 'cust-att-1',
                    'title': 'Mathematics · Calculus · 2024 · Grade 12',
                    'subjectId': 'sub-math',
                    'subject': {
                      'id': 'sub-math',
                      'name': 'Mathematics',
                      'code': 'MATH',
                    },
                    'topicId': 't-calc',
                    'topic': {'id': 't-calc', 'name': 'Calculus'},
                    'year': 2024,
                    'gradeLevel': 12,
                    'status': 'SUBMITTED',
                    'totalQuestions': 15,
                    'score': 12,
                    'maxScore': 15,
                    'correctAnswers': 12,
                    'incorrectAnswers': 3,
                    'accuracyPercentage': 80,
                    'passed': true,
                    'startedAt': '2026-12-14T08:15:00.000Z',
                    'submittedAt': '2026-12-14T08:30:00.000Z',
                  },
                ],
              });
            }
            return _json({});
          });
          dio.httpClientAdapter = adapter;

          final service = TopicAlignmentService(
            apiClient: ApiClient(customDio: dio),
            notesService: _FakeNotesService(),
          );

          final topics1 = await service.getSubjectTopics(
            'sub-math',
            gradeLevel: 12,
          );
          final topics2 = await service.getSubjectTopics(
            'sub-math',
            gradeLevel: 12,
          );
          expect(topics1.single.name, 'Calculus');
          expect(topics2.single.name, 'Calculus');
          expect(
            adapter.requests.where((r) => r.path.contains('/topics')).length,
            1,
          );

          final history = await service.getCustomExamHistory(
            subjectId: 'sub-math',
            status: 'SUBMITTED',
          );
          expect(history.totalCount, 1);
          expect(history.attempts.single.id, 'cust-att-1');
          expect(history.attempts.single.status, ExamUserStatus.submitted);
          expect(history.attempts.single.accuracyPercentage, 80);
          expect(history.attempts.single.passed, isTrue);
        },
      );
    },
  );

  group('Cross-screen sync & dynamic header widgets', () {
    testWidgets(
      'BookmarksScreen displays dynamic Social Science stream header',
      (tester) async {
        const socialUser = UserModel(
          id: 'stu-2',
          email: 'social@kuta.app',
          name: 'Sara',
          gradeLevel: GradeLevel.grade12,
          academicStream: AcademicStream.social,
          onboardingCompleted: true,
        );
        final authBloc = AuthBloc(_FakeAuthService(socialUser));
        authBloc.add(const AuthCheckRequested());
        await tester.runAsync(
          () => authBloc.stream.firstWhere((s) => s is AuthAuthenticated),
        );
        final fakeBookmarks = _FakeBookmarkService(const [
          BookmarkItem(
            id: 'bm-1',
            type: 'EXAM_QUESTION',
            itemId: 'exam-hist-1',
            title: 'History - 2024 National Exam',
            subjectId: 'sub-hist',
          ),
        ]);

        final examDio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
        examDio.httpClientAdapter = _StubAdapter(
          (_) => _json({'exams': const []}),
        );
        final fakeExamService = NationalExamService(
          apiClient: ApiClient(customDio: examDio),
        );

        await tester.pumpWidget(
          BlocProvider<AuthBloc>.value(
            value: authBloc,
            child: MaterialApp(
              home: BookmarksScreen(
                service: fakeBookmarks,
                examService: fakeExamService,
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('SOCIAL SCIENCE STREAM'), findsOneWidget);
        expect(find.text('NATURAL SCIENCE STREAM'), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() => authBloc.close());
      },
    );

    testWidgets(
      'ExamSimulatorScreen updates banner automatically on examStateVersion change',
      (tester) async {
        var calls = 0;
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api'));
        dio.httpClientAdapter = _StubAdapter((options) {
          calls++;
          final action = calls == 1 ? 'Start Exam' : 'Resume Exam';
          final status = calls == 1 ? 'NOT_STARTED' : 'IN_PROGRESS';
          return _json({
            'student': {
              'name': 'Ruth',
              'gradeLevel': 12,
              'stream': 'NATURAL',
              'isPremium': false,
            },
            'bannerExam': {
              'examId': 'exam-eng-2024',
              'title': '2024 National Exam',
              'subjectName': 'English',
              'status': status,
              'action': action,
              'timeRemainingSeconds': 1800,
              'answeredQuestions': calls == 1 ? 0 : 12,
              'totalQuestions': 100,
            },
            'subjectsCount': 0,
            'subjects': const [],
          });
        });

        final examService = NationalExamService(
          apiClient: ApiClient(customDio: dio),
        );
        await tester.pumpWidget(
          MaterialApp(home: ExamSimulatorScreen(examService: examService)),
        );
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Start Exam'), findsOneWidget);

        await NationalExamService.notifyExamStateChanged();
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Resume Exam'), findsOneWidget);
        expect(find.text('Q 12/100'), findsOneWidget);
      },
    );
  });

  group('Exam screens stay overflow-free across viewports', () {
    const sizes = <String, Size>{
      'compact 320x568': Size(320, 568),
      'iPhone SE 375x667': Size(375, 667),
      'landscape 667x375': Size(667, 375),
      'iPad 768x1024': Size(768, 1024),
    };

    const sampleDashboard = NationalExamDashboardModel(
      student: StudentInfo(
        name: 'Ruth',
        gradeLevel: 12,
        stream: 'NATURAL',
        isPremium: false,
      ),
      bannerExam: BannerExamInfo(
        examId: 'e-1',
        title: '2024 National Exam',
        subjectName: 'English',
        status: 'IN_PROGRESS',
        action: 'Resume Exam',
        timeRemainingSeconds: 2520,
        answeredQuestions: 34,
        totalQuestions: 100,
      ),
      subjectsCount: 1,
      subjects: [
        NationalExamSubjectModel(
          id: 'sub-1',
          name: 'Physics',
          code: 'PHYS',
          stream: 'NATURAL',
          description: 'Mechanics, Waves & Modern',
          subcategories: 'Mechanics, Waves & Modern',
          iconKey: 'bolt',
          hexColor: '#F59E0B',
          totalExams: 8,
          totalQuestions: 720,
          completedExams: 2,
          progressPercentage: 0.30,
        ),
      ],
    );

    const sampleAttempt = ExamAttempt(
      attemptId: 'att-1',
      examId: 'e-1',
      timeRemainingSeconds: 1800,
      questions: [
        ExamQuestion(
          id: 'q-1',
          order: 1,
          text: 'What is Newton\'s second law of motion?',
          options: [
            ExamOption(id: 'o-1', label: 'A', text: 'F = ma'),
            ExamOption(id: 'o-2', label: 'B', text: 'E = mc^2'),
          ],
        ),
      ],
    );

    final sampleResult = ExamResultReview(
      attemptId: 'att-1',
      examId: 'e-1',
      examTitle: 'Physics 2024 National Exam',
      score: 1,
      totalQuestions: 1,
      accuracy: 100,
      passed: true,
      timeSpentSeconds: 420,
      submittedAt: DateTime(2026, 12, 22, 10, 30),
      questions: const [
        ExamQuestionReviewItem(
          questionId: 'q-1',
          order: 1,
          questionText: 'What is Newton\'s second law of motion?',
          selectedOptionId: 'o-1',
          selectedOptionLabel: 'A',
          selectedOptionText: 'F = ma',
          correctOptionId: 'o-1',
          correctOptionLabel: 'A',
          correctOptionText: 'F = ma',
          isCorrect: true,
        ),
      ],
    );

    for (final entry in sizes.entries) {
      testWidgets('ExamSimulatorScreen renders overflow-free at ${entry.key}', (
        tester,
      ) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: ExamSimulatorScreen(initialDashboardData: sampleDashboard),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets(
        'NationalExamResultScreen renders overflow-free at ${entry.key}',
        (tester) async {
          tester.view.physicalSize = entry.value;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(
            MaterialApp(
              home: NationalExamResultScreen(
                attemptId: 'att-1',
                title: 'Physics 2024 National Exam',
                initialReview: sampleResult,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'NationalExamAttemptScreen preview renders overflow-free at ${entry.key}',
        (tester) async {
          tester.view.physicalSize = entry.value;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          await tester.pumpWidget(
            MaterialApp(
              home: NationalExamAttemptScreen(
                examId: 'e-1',
                title: 'Physics 2024 National Exam',
                preview: true,
                initialAttempt: sampleAttempt,
                alignmentService: TopicAlignmentService(
                  notesService: _FakeNotesService(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets('SubjectExamsScreen renders overflow-free at ${entry.key}', (
        tester,
      ) async {
        tester.view.physicalSize = entry.value;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: SubjectExamsScreen(
              subjectTitle: 'Physics',
              bookmarkService: _FakeBookmarkService(const []),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 200));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
