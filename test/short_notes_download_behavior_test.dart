import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kuta_grade/core/cache/cache_manager.dart';
import 'package:kuta_grade/core/network/api_client.dart';
import 'package:kuta_grade/core/router/route_names.dart';
import 'package:kuta_grade/core/storage/local_storage.dart';
import 'package:kuta_grade/features/grades/bloc/notes/notes_bloc.dart';
import 'package:kuta_grade/features/grades/models/content_access.dart';
import 'package:kuta_grade/features/grades/models/note_models.dart';
import 'package:kuta_grade/features/grades/screens/high_school_notes_screen.dart';
import 'package:kuta_grade/features/grades/screens/note_detail_screen.dart';
import 'package:kuta_grade/features/grades/services/api_notes_service.dart';
import 'package:kuta_grade/features/grades/services/notes_service.dart';
import 'package:kuta_grade/features/grades/widgets/note_chapter_card.dart';

class _MemoryStorage implements LocalStorage {
  final Map<String, String> _values = {};

  @override
  Future<void> setString(String key, String value) async =>
      _values[key] = value;

  @override
  Future<String?> getString(String key) async => _values[key];

  @override
  Future<void> remove(String key) async => _values.remove(key);

  @override
  Future<void> clear() async => _values.clear();
}

class _FakeNotesService implements NotesService {
  final SubjectNotesDetail detail;
  final Future<String> Function(String chapterId)? onDownload;
  final Object? downloadError;
  final List<String> downloadCalls = [];

  _FakeNotesService({
    required this.detail,
    this.onDownload,
    this.downloadError,
  });

  @override
  Future<List<NoteSubjectItem>> getShortNotesSubjects() async => [];

  @override
  Future<SubjectNotesDetail> getSubjectNotesDetails(
    String subjectId, {
    int? gradeLevel,
    String? topicId,
  }) async => detail;

  @override
  Future<List<ChapterNoteItem>> getFilteredShortNotes({
    String? subjectId,
    String? topicId,
    int? gradeLevel,
    int? year,
  }) async => [];

  @override
  Future<LessonDetail> getChapterNoteDetail(String chapterId) async {
    throw UnimplementedError();
  }

  @override
  Future<double?> updateChapterReadingProgress(
    String chapterId, {
    required bool isRead,
  }) async => isRead ? 1.0 : 0.0;

  @override
  Future<String> downloadChapterPdf(String chapterId) async {
    downloadCalls.add(chapterId);
    if (onDownload != null) return onDownload!(chapterId);
    if (downloadError != null) throw downloadError!;
    return '';
  }
}

class _DownloadAdapter implements HttpClientAdapter {
  final String downloadAllUrl;
  final bool isCompleted;

  const _DownloadAdapter({
    required this.downloadAllUrl,
    this.isCompleted = false,
  });

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    Object payload;
    if (options.path == '/short-notes/subjects') {
      payload = {
        'studentGrade': 12,
        'subjects': [
          {
            'id': 'sub-math',
            'name': 'Physics',
            'hasAccess': true,
            'totalChapters': 1,
            'availableGrades': [12],
          },
        ],
      };
    } else if (options.path == '/short-notes/subjects/sub-math') {
      payload = {
        'subjectId': 'sub-math',
        'subjectTitle': 'Physics',
        'selectedGrade': 12,
        'studentGrade': 12,
        'downloadAllUrl': downloadAllUrl,
        'downloadAllSize': '5.2 MB',
        'hasAccess': true,
        'chapters': [
          {
            'id': 'chap-1',
            'chapterNumber': '1',
            'title': 'Chapter 1',
            'gradeLevel': 12,
            'isCompleted': isCompleted,
            'notes': [
              {
                'id': 'note-1',
                'title': 'Chapter 1 PDF',
                'pdfUrl': '/uploads/chapter_one.pdf',
              },
            ],
          },
        ],
      };
    } else {
      payload = {};
    }
    return ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

List<String> _setupLauncherMock() {
  final launched = <String>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/url_launcher'),
        (call) async {
          if (call.method == 'launch') {
            launched.add(call.arguments['url'] as String);
            return true;
          }
          if (call.method == 'canLaunch') return true;
          return null;
        },
      );
  addTearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/url_launcher'),
          null,
        );
  });
  return launched;
}

SubjectNotesDetail _detail({
  ChapterNoteItem? chapter,
  String downloadAllUrl = '',
}) => SubjectNotesDetail(
  subjectId: 'sub-math',
  subjectTitle: 'Physics',
  gradeLevel: 'Grade 10',
  totalChapters: 1,
  totalFileSize: '',
  downloadAllUrl: downloadAllUrl,
  chapters: [
    chapter ??
        const ChapterNoteItem(
          id: 'chap-1',
          chapterNumber: '1',
          title: 'Chapter 1',
          description: '',
          pageCount: '',
          fileSize: '',
          gradeLevel: 10,
        ),
  ],
  requiresGradeSelection: true,
  studentGrade: 12,
  selectedGrade: 10,
  availableGrades: const [9, 10, 11, 12],
);

Future<NotesBloc> _loadedBloc(_FakeNotesService service) async {
  final bloc = NotesBloc(
    service,
    cacheManager: CacheManager(storage: _MemoryStorage()),
  );
  addTearDown(bloc.close);
  bloc.add(const LoadSubjectNotesDetail('sub-math', gradeLevel: 10));
  await bloc.stream.firstWhere((s) => s is SubjectNotesDetailLoaded);
  return bloc;
}

Future<SubjectNotesDetailLoaded> _emitDownloadAndWait(
  NotesBloc bloc,
  DownloadChapterPdfEvent event,
) async {
  final next = bloc.stream.firstWhere(
    (s) => s is SubjectNotesDetailLoaded && s.activeDownloadMessage != null,
  );
  bloc.add(event);
  return await next as SubjectNotesDetailLoaded;
}

Future<GoRouter> _pumpDetail(
  WidgetTester tester,
  _DownloadAdapter adapter,
) async {
  final notesBloc = NotesBloc(
    ApiNotesService(
      apiClient: ApiClient(
        customDio: Dio(BaseOptions(baseUrl: 'https://api.example.com/api'))
          ..httpClientAdapter = adapter,
      ),
    ),
    cacheManager: CacheManager(storage: _MemoryStorage()),
  );
  final router = GoRouter(
    initialLocation: RouteNames.highSchoolNotes,
    routes: [
      GoRoute(
        path: RouteNames.highSchoolNotes,
        builder: (context, state) => const HighSchoolNotesScreen(),
      ),
      GoRoute(
        path: RouteNames.noteDetail,
        builder: (context, state) {
          final qp = state.uri.queryParameters;
          return NoteDetailScreen(
            subjectTitle: qp['subject'] ?? '',
            gradeLevel: qp['gradeLevel'] ?? '',
            subjectId: qp['subjectId'],
          );
        },
      ),
      GoRoute(
        path: RouteNames.lessonDetail,
        builder: (context, state) => const Scaffold(body: Text('Lesson')),
      ),
    ],
  );
  addTearDown(() {
    router.dispose();
    notesBloc.close();
  });

  await tester.pumpWidget(
    BlocProvider<NotesBloc>.value(
      value: notesBloc,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Physics').first);
  await tester.pumpAndSettle();
  return router;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Short Notes chapter PDF downloads', () {
    test(
      'chapter-level PDF URL takes precedence over note-level URL',
      () async {
        final launched = _setupLauncherMock();
        final chapter = ChapterNoteItem.fromJson({
          'id': 'chap-1',
          'title': 'Chapter 1',
          'pdfUrl': '/uploads/chapter.pdf',
          'notes': [
            {'id': 'note-1', 'title': 'Note', 'pdfUrl': '/uploads/note.pdf'},
          ],
        });
        final service = _FakeNotesService(detail: _detail(chapter: chapter));
        final bloc = await _loadedBloc(service);

        final state = await _emitDownloadAndWait(
          bloc,
          DownloadChapterPdfEvent(
            chapter.id,
            pdfUrl: chapter.resolvedPdfUrl,
            access: const ContentAccess.free(),
          ),
        );

        expect(state.activeDownloadMessage, 'Opened PDF in your device.');
        expect(launched, ['http://23.88.34.41/uploads/chapter.pdf']);
        expect(service.downloadCalls, isEmpty);
      },
    );

    test('falls back to first non-empty note-level PDF URL', () async {
      final launched = _setupLauncherMock();
      final chapter = ChapterNoteItem.fromJson({
        'id': 'chap-1',
        'title': 'Chapter 1',
        'pdfUrl': null,
        'notes': [
          {'id': 'note-1', 'title': 'No PDF'},
          {'id': 'note-2', 'title': 'With PDF', 'pdfUrl': '/uploads/note.pdf'},
          {
            'id': 'note-3',
            'title': 'Other PDF',
            'pdfUrl': '/uploads/other.pdf',
          },
        ],
      });
      final service = _FakeNotesService(detail: _detail(chapter: chapter));
      final bloc = await _loadedBloc(service);

      final state = await _emitDownloadAndWait(
        bloc,
        DownloadChapterPdfEvent(
          chapter.id,
          pdfUrl: chapter.resolvedPdfUrl,
          access: const ContentAccess.free(),
        ),
      );

      expect(state.activeDownloadMessage, 'Opened PDF in your device.');
      expect(launched, ['http://23.88.34.41/uploads/note.pdf']);
      expect(service.downloadCalls, isEmpty);
    });

    test('no PDF available shows clear message without launching', () async {
      final launched = _setupLauncherMock();
      final chapter = ChapterNoteItem.fromJson({
        'id': 'chap-1',
        'title': 'Chapter 1',
        'notes': [
          {'id': 'note-1', 'title': 'No PDF'},
        ],
      });
      final service = _FakeNotesService(detail: _detail(chapter: chapter));
      final bloc = await _loadedBloc(service);

      final state = await _emitDownloadAndWait(
        bloc,
        DownloadChapterPdfEvent(
          chapter.id,
          pdfUrl: chapter.resolvedPdfUrl,
          access: const ContentAccess.free(),
        ),
      );

      expect(
        state.activeDownloadMessage,
        'Download failed: No PDF is available for this chapter.',
      );
      expect(launched, isEmpty);
      expect(service.downloadCalls, isEmpty);
    });

    test('FREE chapter download uses existing public PDF URL', () async {
      final launched = _setupLauncherMock();
      final chapter = ChapterNoteItem.fromJson({
        'id': 'chap-1',
        'title': 'Chapter 1',
        'notes': [
          {
            'id': 'note-1',
            'title': 'Free PDF',
            'pdfUrl': 'http://23.88.34.41/uploads/free.pdf',
          },
        ],
      });
      final service = _FakeNotesService(detail: _detail(chapter: chapter));
      final bloc = await _loadedBloc(service);

      final state = await _emitDownloadAndWait(
        bloc,
        DownloadChapterPdfEvent(
          chapter.id,
          pdfUrl: chapter.resolvedPdfUrl,
          access: const ContentAccess.free(),
        ),
      );

      expect(state.activeDownloadMessage, 'Opened PDF in your device.');
      expect(launched, ['http://23.88.34.41/uploads/free.pdf']);
      expect(service.downloadCalls, isEmpty);
    });

    test('PURCHASED content requires authorized backend download', () async {
      final launched = _setupLauncherMock();
      final chapter = ChapterNoteItem.fromJson({
        'id': 'chap-1',
        'title': 'Chapter 1',
        'notes': [
          {
            'id': 'note-1',
            'title': 'Purchased PDF',
            'pdfUrl': '/uploads/purchased.pdf',
          },
        ],
      });
      final service = _FakeNotesService(
        detail: _detail(chapter: chapter),
        onDownload: (_) async =>
            'http://23.88.34.41/api/short-notes/chapters/chap-1/authorized-pdf',
      );
      final bloc = await _loadedBloc(service);

      final state = await _emitDownloadAndWait(
        bloc,
        DownloadChapterPdfEvent(
          chapter.id,
          pdfUrl: chapter.resolvedPdfUrl,
          access: const ContentAccess(state: ContentAccessState.purchased),
        ),
      );

      expect(service.downloadCalls, ['chap-1']);
      expect(launched, [
        'http://23.88.34.41/api/short-notes/chapters/chap-1/authorized-pdf',
      ]);
      expect(
        launched,
        isNot(contains('http://23.88.34.41/uploads/purchased.pdf')),
      );
      expect(state.activeDownloadMessage, 'Opened PDF in your device.');
    });

    test(
      'PURCHASED content with unavailable authorized download shows message',
      () async {
        final launched = _setupLauncherMock();
        final chapter = ChapterNoteItem.fromJson({
          'id': 'chap-1',
          'title': 'Chapter 1',
          'notes': [
            {
              'id': 'note-1',
              'title': 'Purchased PDF',
              'pdfUrl': '/uploads/purchased.pdf',
            },
          ],
        });
        final service = _FakeNotesService(
          detail: _detail(chapter: chapter),
          downloadError: Exception('No PDF attached to this chapter.'),
        );
        final bloc = await _loadedBloc(service);

        final state = await _emitDownloadAndWait(
          bloc,
          DownloadChapterPdfEvent(
            chapter.id,
            pdfUrl: chapter.resolvedPdfUrl,
            access: const ContentAccess(state: ContentAccessState.purchased),
          ),
        );

        expect(service.downloadCalls, ['chap-1']);
        expect(launched, isEmpty);
        expect(
          state.activeDownloadMessage,
          'Download failed: No PDF is available for this chapter.',
        );
      },
    );

    test('LOCKED content cannot download', () async {
      final launched = _setupLauncherMock();
      final chapter = ChapterNoteItem.fromJson({
        'id': 'chap-1',
        'title': 'Chapter 1',
        'pdfUrl': '/uploads/locked.pdf',
      });
      final service = _FakeNotesService(detail: _detail(chapter: chapter));
      final bloc = await _loadedBloc(service);

      final state = await _emitDownloadAndWait(
        bloc,
        DownloadChapterPdfEvent(
          chapter.id,
          pdfUrl: chapter.resolvedPdfUrl,
          access: const ContentAccess(state: ContentAccessState.locked),
        ),
      );

      expect(service.downloadCalls, isEmpty);
      expect(launched, isEmpty);
      expect(
        state.activeDownloadMessage,
        contains('This short note is locked'),
      );
    });

    test('duplicate download actions while in progress are ignored', () async {
      final launched = _setupLauncherMock();
      final completer = Completer<String>();
      final chapter = ChapterNoteItem.fromJson({
        'id': 'chap-1',
        'title': 'Chapter 1',
        'notes': [
          {
            'id': 'note-1',
            'title': 'Purchased PDF',
            'pdfUrl': '/uploads/purchased.pdf',
          },
        ],
      });
      final service = _FakeNotesService(
        detail: _detail(chapter: chapter),
        onDownload: (_) => completer.future,
      );
      final bloc = await _loadedBloc(service);
      final event = DownloadChapterPdfEvent(
        chapter.id,
        pdfUrl: chapter.resolvedPdfUrl,
        access: const ContentAccess(state: ContentAccessState.purchased),
      );

      final next = bloc.stream.firstWhere(
        (s) => s is SubjectNotesDetailLoaded && s.activeDownloadMessage != null,
      );
      bloc.add(event);
      bloc.add(event);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(service.downloadCalls, ['chap-1']);

      completer.complete(
        'http://23.88.34.41/api/short-notes/chapters/chap-1/authorized-pdf',
      );
      final state = await next as SubjectNotesDetailLoaded;
      expect(state.activeDownloadMessage, 'Opened PDF in your device.');
      expect(launched, [
        'http://23.88.34.41/api/short-notes/chapters/chap-1/authorized-pdf',
      ]);
    });
  });

  group('Short Notes Download All and chapter actions', () {
    testWidgets('Download All does not open known missing endpoint', (
      tester,
    ) async {
      final launched = _setupLauncherMock();
      await _pumpDetail(
        tester,
        const _DownloadAdapter(
          downloadAllUrl:
              '/api/short-notes/subjects/sub-math/download-all?grade=12',
        ),
      );

      await tester.tap(find.textContaining('Download All Notes'));
      await tester.pump();

      expect(
        find.text('Bulk PDF download is not available for this subject yet.'),
        findsOneWidget,
      );
      expect(find.text('Downloaded'), findsNothing);
      expect(launched, isEmpty);
      await tester.pumpAndSettle();
    });

    testWidgets('Read and Completed behavior remains unchanged', (
      tester,
    ) async {
      _setupLauncherMock();
      await _pumpDetail(
        tester,
        const _DownloadAdapter(downloadAllUrl: '', isCompleted: true),
      );

      final chapterCard = find.byType(NoteChapterCard);
      expect(
        find.descendant(of: chapterCard, matching: find.text('Completed')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: chapterCard, matching: find.text('Read')),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(of: chapterCard, matching: find.text('Completed')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Lesson'), findsOneWidget);
    });

    testWidgets('unread chapter shows Read action', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NoteChapterCard(
              chapter: const ChapterNoteItem(
                id: 'chap-1',
                chapterNumber: '1',
                title: 'Chapter 1',
                description: '',
                pageCount: '',
                fileSize: '',
                isCompleted: false,
              ),
              access: const ContentAccess.free(),
              onRead: () {},
              onDownload: () {},
            ),
          ),
        ),
      );

      expect(find.text('Read'), findsOneWidget);
      expect(find.text('Completed'), findsNothing);
      expect(find.text('Download'), findsOneWidget);
    });
  });
}
