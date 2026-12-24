import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuta_grade/core/network/api_client.dart';
import 'package:kuta_grade/features/grades/services/api_notes_service.dart';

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
}
