import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kuta_grade/core/network/api_client.dart';
import 'package:kuta_grade/core/router/route_names.dart';
import 'package:kuta_grade/features/grades/bloc/grades_bloc.dart';
import 'package:kuta_grade/features/grades/screens/high_school_notes_screen.dart';
import 'package:kuta_grade/features/grades/screens/lesson_detail_screen.dart';
import 'package:kuta_grade/features/grades/screens/note_detail_screen.dart';
import 'package:kuta_grade/features/grades/services/api_notes_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NavStubAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    Object payload = {};
    if (options.path == '/short-notes/subjects') {
      payload = {
        'studentGrade': 12,
        'subjects': [
          {
            'id': 'sub-math',
            'name': 'Mathematics',
            'totalChapters': 1,
            'availableGrades': [9, 10, 11, 12],
          },
        ],
      };
    } else if (options.path == '/short-notes/subjects/sub-math') {
      payload = {
        'subjectId': 'sub-math',
        'subjectTitle': 'Mathematics',
        'selectedGrade': 12,
        'availableGrades': [9, 10, 11, 12],
        'chapters': [
          {
            'id': 'chap-math-1',
            'chapterNumber': '1',
            'title': 'Limits and Continuity',
            'gradeLevel': 12,
            'isRead': true,
            'readPercentage': 100,
          },
        ],
      };
    } else if (options.path == '/short-notes/chapters/chap-math-1') {
      payload = {
        'chapterId': 'chap-math-1',
        'title': 'Limits and Continuity',
        'subjectId': 'sub-math',
        'subject': {'id': 'sub-math', 'name': 'Mathematics'},
        'gradeLevel': 12,
        'content': 'Introduction to limits and continuous functions.',
        'learningObjectives': ['Understand one-sided limits'],
        'steps': [
          {
            'stepNumber': 1,
            'title': 'Evaluate Limit',
            'description': 'Substitute the target value.',
          },
        ],
        'readPercentage': 100,
      };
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Notes flow: Notes -> Note Detail (Grade 12) -> Lesson Detail -> Back navigation',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'));
      dio.httpClientAdapter = _NavStubAdapter();
      final notesBloc = NotesBloc(
        ApiNotesService(apiClient: ApiClient(customDio: dio)),
      );
      addTearDown(notesBloc.close);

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
                initialTopicId: qp['topicId'],
                initialTopicName: qp['topicName'],
                initialYear: qp['year'] != null
                    ? int.tryParse(qp['year']!)
                    : null,
              );
            },
          ),
          GoRoute(
            path: RouteNames.lessonDetail,
            builder: (context, state) {
              final qp = state.uri.queryParameters;
              return LessonDetailScreen(
                subject: qp['subject'] ?? '',
                subjectId: qp['subjectId'] ?? '',
                gradeLevel: qp['gradeLevel'] ?? '',
                chapterTitle: qp['chapterTitle'] ?? '',
                chapterNumber: qp['chapterNumber'] ?? '',
                chapterId: qp['chapterId'] ?? '',
                topicId: qp['topicId'] ?? '',
                topicName: qp['topicName'] ?? '',
                year: qp['year'] != null ? int.tryParse(qp['year']!) : null,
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
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // 1. Verify HighSchoolNotesScreen
      expect(find.text('High School Curriculum'), findsOneWidget);
      expect(find.text('1 Subjects'), findsOneWidget);
      expect(find.text('Mathematics'), findsOneWidget);
      expect(find.text('Grade 12'), findsOneWidget);

      // 2. Tap Grade 12 tile to navigate to NoteDetailScreen
      await tester.tap(find.text('Grade 12').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      // 3. Verify NoteDetailScreen
      expect(find.text('Note Detail'), findsOneWidget);
      expect(find.textContaining('Mathematics - Grade 12'), findsOneWidget);
      expect(find.text('Limits and Continuity'), findsOneWidget);

      // 4. Tap Completed button on the chapter to navigate to LessonDetailScreen
      await tester.tap(find.text('Completed').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      // 5. Verify LessonDetailScreen
      expect(find.text('Learning Objectives'), findsOneWidget);
      expect(find.text('Evaluate Limit'), findsOneWidget);

      // 6. Tap Back button on LessonDetailScreen
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      // 7. Verify back on NoteDetailScreen
      expect(find.text('Note Detail'), findsOneWidget);
      expect(find.textContaining('Mathematics - Grade 12'), findsOneWidget);

      // 8. Tap Back button on NoteDetailScreen
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      // 9. Verify back on HighSchoolNotesScreen
      expect(find.text('High School Curriculum'), findsOneWidget);
    },
  );
}
