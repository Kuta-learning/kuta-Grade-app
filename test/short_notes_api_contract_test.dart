import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kuta_grade/core/network/api_client.dart';
import 'package:kuta_grade/core/cache/cache_manager.dart';
import 'package:kuta_grade/core/storage/shared_prefs_storage.dart';
import 'package:kuta_grade/features/grades/bloc/notes/notes_bloc.dart';
import 'package:kuta_grade/features/grades/models/note_models.dart';
import 'package:kuta_grade/features/grades/services/api_notes_service.dart';
import 'package:kuta_grade/features/grades/services/notes_service.dart';
import 'package:kuta_grade/features/grades/services/topic_alignment_service.dart';

class _ShortNotesAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _ShortNotesAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object body, {int statusCode = 200}) =>
    ResponseBody.fromString(
      jsonEncode(body),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

class _FilteredNotesService implements NotesService, FilteredNotesService {
  final List<(String?, String?, int?, int?)> filteredCalls = [];

  @override
  Future<List<NoteSubjectItem>> getShortNotesSubjects() async => const [];

  @override
  Future<SubjectNotesDetail> getSubjectNotesDetails(
    String subjectId, {
    int? gradeLevel,
    String? topicId,
  }) async {
    return SubjectNotesDetail.fromJson({
      'subjectId': subjectId,
      'subjectTitle': 'Biology',
      'selectedGrade': gradeLevel,
      'chapters': const [],
    });
  }

  @override
  Future<List<ChapterNoteItem>> getFilteredShortNotes({
    String? subjectId,
    String? topicId,
    int? gradeLevel,
    int? year,
  }) async {
    filteredCalls.add((subjectId, topicId, gradeLevel, year));
    return [
      ChapterNoteItem.fromJson({
        'id': 'chapter-$year-$topicId',
        'title': 'Filtered $topicId Notes',
        'subjectId': subjectId,
        'topicId': topicId,
        'gradeLevel': gradeLevel,
        'year': year,
      }),
    ];
  }

  @override
  Future<LessonDetail> getChapterNoteDetail(String chapterId) async {
    return LessonDetail.fromJson({'chapterId': chapterId});
  }

  @override
  Future<String> downloadChapterPdf(String chapterId) async => '';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'grade-aware subject requests preserve metadata and query filters',
    () async {
      late RequestOptions request;
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'));
      dio.httpClientAdapter = _ShortNotesAdapter((options) async {
        request = options;
        return _jsonResponse({
          'data': {
            'studentGrade': '10',
            'curriculumType': 'HIGH_SCHOOL',
            'subjects': [
              {
                'id': 'sub-biology',
                'name': 'Biology',
                'availableGrades': ['9', '10'],
              },
            ],
          },
        });
      });

      final service = ApiNotesService(apiClient: ApiClient(customDio: dio));
      final subjects = await service.getShortNotesSubjectsForGrade(
        gradeLevel: 10,
      );

      expect(request.queryParameters['gradeLevel'], 10);
      expect(subjects.single.name, 'Biology');
      expect(subjects.single.studentGrade, 10);
      expect(subjects.single.availableGrades, [9, 10]);
    },
  );

  test('subject and chapter envelopes retain sibling content fields', () async {
    late RequestOptions subjectRequest;
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'));
    dio.httpClientAdapter = _ShortNotesAdapter((options) async {
      if (options.path.endsWith('/subjects/sub-biology')) {
        subjectRequest = options;
        return _jsonResponse({
          'data': {
            'subject': {'id': 'sub-biology', 'name': 'Biology'},
            'selectedGrade': '10',
            'chapters': [
              {
                'id': 'chapter-cell',
                'title': 'Cell Biology',
                'gradeLevel': '10',
              },
            ],
          },
        });
      }
      return _jsonResponse({
        'data': {
          'chapter': {
            'chapterId': 'chapter-cell',
            'title': 'Cell Biology',
            'subject': {'id': 'sub-biology', 'name': 'Biology'},
          },
          'content': 'Cells are the basic unit of life.',
          'steps': [
            {
              'stepNumber': 1,
              'title': 'Identify the cell',
              'description': 'Read the cell diagram.',
            },
          ],
        },
      });
    });

    final service = ApiNotesService(apiClient: ApiClient(customDio: dio));
    final detail = await service.getSubjectNotesDetails(
      'sub-biology',
      gradeLevel: 10,
      topicId: 'topic-cell',
    );
    final chapter = await service.getChapterNoteDetail('chapter-cell');

    expect(subjectRequest.queryParameters['grade'], 10);
    expect(subjectRequest.queryParameters['topicId'], 'topic-cell');
    expect(detail.subjectTitle, 'Biology');
    expect(detail.chapters.single.title, 'Cell Biology');
    expect(chapter.chapterId, 'chapter-cell');
    expect(chapter.bodyText, contains('basic unit'));
    expect(chapter.steps.single.title, 'Identify the cell');
    expect(chapter.steps.single.text, 'Read the cell diagram.');
  });

  test(
    'filtered notes send all alignment filters and preserve topic metadata',
    () async {
      late RequestOptions request;
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'));
      dio.httpClientAdapter = _ShortNotesAdapter((options) async {
        request = options;
        return _jsonResponse({
          'data': {
            'notes': [
              {
                'id': 'chapter-cell',
                'title': 'Cell Biology',
                'subjectId': 'sub-biology',
                'subjectName': 'Biology',
                'topicId': 'topic-cell',
                'topicName': 'Cell Biology',
                'topic': {'id': 'topic-cell', 'name': 'Cell Biology'},
                'gradeLevel': 10,
                'year': 2024,
              },
            ],
          },
        });
      });

      final service = ApiNotesService(apiClient: ApiClient(customDio: dio));
      final chapters = await service.getFilteredShortNotes(
        subjectId: 'sub-biology',
        topicId: 'topic-cell',
        gradeLevel: 10,
        year: 2024,
      );

      expect(request.queryParameters['subjectId'], 'sub-biology');
      expect(request.queryParameters['topicId'], 'topic-cell');
      expect(request.queryParameters['gradeLevel'], 10);
      expect(request.queryParameters['year'], 2024);
      expect(chapters.single.subjectId, 'sub-biology');
      expect(chapters.single.topicId, 'topic-cell');
      expect(chapters.single.topics.single.id, 'topic-cell');
      expect(chapters.single.gradeLevel, 10);
      expect(chapters.single.year, 2024);
    },
  );

  test(
    'a missing filtered endpoint is an error, not an empty result',
    () async {
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'));
      dio.httpClientAdapter = _ShortNotesAdapter(
        (_) async => _jsonResponse({'message': 'Not found'}, statusCode: 404),
      );
      final service = ApiNotesService(apiClient: ApiClient(customDio: dio));

      await expectLater(
        service.getFilteredShortNotes(subjectId: 'sub-biology'),
        throwsA(isA<Exception>()),
      );
    },
  );

  test('an empty filtered response remains an empty result', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'));
    dio.httpClientAdapter = _ShortNotesAdapter(
      (_) async => _jsonResponse({
        'data': {'notes': []},
      }),
    );
    final service = ApiNotesService(apiClient: ApiClient(customDio: dio));

    final chapters = await service.getFilteredShortNotes(
      subjectId: 'sub-biology',
      topicId: 'topic-missing',
      gradeLevel: 10,
      year: 2024,
    );

    expect(chapters, isEmpty);
  });

  test('server errors from filtered notes are surfaced', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'));
    dio.httpClientAdapter = _ShortNotesAdapter(
      (_) async =>
          _jsonResponse({'message': 'Unable to load notes'}, statusCode: 500),
    );
    final service = ApiNotesService(apiClient: ApiClient(customDio: dio));

    await expectLater(
      service.getFilteredShortNotes(subjectId: 'sub-biology'),
      throwsA(
        predicate<Object>(
          (error) => error.toString().contains('Unable to load notes'),
        ),
      ),
    );
  });

  test('Short Notes recommendations request the selected topic ID', () async {
    SharedPreferences.setMockInitialValues({});
    SharedPrefsStorage.resetForTesting();
    await SharedPrefsStorage.getInstance();
    CacheManager.instance.clearMemoryCache();

    late RequestOptions request;
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'));
    dio.httpClientAdapter = _ShortNotesAdapter((options) async {
      request = options;
      return _jsonResponse({
        'topic': {'id': 'topic-cell', 'name': 'Cell Biology'},
        'exams': [
          {
            'id': 'exam-biology-2024',
            'title': 'Biology 2024 Entrance',
            'subjectId': 'sub-biology',
            'topicId': 'topic-cell',
          },
        ],
        'sampleQuestions': [
          {
            'id': 'question-cell-1',
            'text': 'Which organelle contains DNA?',
            'subjectId': 'sub-biology',
            'topicId': 'topic-cell',
            'examId': 'exam-biology-2024',
          },
        ],
      });
    });

    final service = TopicAlignmentService(
      apiClient: ApiClient(customDio: dio),
      notesService: _FilteredNotesService(),
    );
    final recommendations = await service.getRelatedExamsForNote(
      topicId: 'topic-cell',
      subjectId: 'sub-biology',
      forceRefresh: true,
    );

    expect(request.path, '/national-exams/recommendations');
    expect(request.queryParameters['topicId'], 'topic-cell');
    expect(recommendations.exams.single.topicId, 'topic-cell');
    expect(recommendations.sampleQuestions.single.topicId, 'topic-cell');
  });

  test('NotesBloc refreshes when the combined filters change', () async {
    final service = _FilteredNotesService();
    final bloc = NotesBloc(service);

    bloc.add(
      const LoadSubjectNotesDetail(
        'sub-biology',
        gradeLevel: 10,
        topicId: 'topic-cell',
        year: 2024,
        forceRefresh: true,
      ),
    );
    await expectLater(
      bloc.stream,
      emitsThrough(
        isA<SubjectNotesDetailLoaded>()
            .having((state) => state.topicId, 'topicId', 'topic-cell')
            .having((state) => state.year, 'year', 2024),
      ),
    );
    expect(
      (bloc.state as SubjectNotesDetailLoaded).detail.chapters.single.id,
      'chapter-2024-topic-cell',
    );

    bloc.add(
      const LoadSubjectNotesDetail(
        'sub-biology',
        gradeLevel: 11,
        topicId: 'topic-genetics',
        year: 2023,
        forceRefresh: true,
      ),
    );
    await expectLater(
      bloc.stream,
      emitsThrough(
        isA<SubjectNotesDetailLoaded>()
            .having((state) => state.gradeLevel, 'gradeLevel', 11)
            .having((state) => state.topicId, 'topicId', 'topic-genetics')
            .having((state) => state.year, 'year', 2023),
      ),
    );

    expect(service.filteredCalls, [
      ('sub-biology', 'topic-cell', 10, 2024),
      ('sub-biology', 'topic-genetics', 11, 2023),
    ]);
    expect(
      (bloc.state as SubjectNotesDetailLoaded).detail.chapters.single.id,
      'chapter-2023-topic-genetics',
    );
    await bloc.close();
  });
}
