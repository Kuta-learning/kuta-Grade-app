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
import 'package:kuta_grade/core/storage/local_storage.dart';
import 'package:kuta_grade/features/grades/bloc/notes/notes_bloc.dart';
import 'package:kuta_grade/features/grades/models/content_access.dart';
import 'package:kuta_grade/features/grades/models/note_models.dart';
import 'package:kuta_grade/features/grades/screens/high_school_notes_screen.dart';
import 'package:kuta_grade/features/grades/screens/note_detail_screen.dart';
import 'package:kuta_grade/features/grades/services/api_notes_service.dart';
import 'package:kuta_grade/features/grades/widgets/content_access_badge.dart';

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

class _AccessAdapter implements HttpClientAdapter {
  final Map<String, dynamic> subjectAccess;
  final Map<String, dynamic> detailAccess;
  final Map<String, dynamic>? secondSubjectAccess;

  const _AccessAdapter({
    required this.subjectAccess,
    required this.detailAccess,
    this.secondSubjectAccess,
  });

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    Object payload;
    var statusCode = 200;
    if (options.path == '/short-notes/subjects') {
      final subjects = <Map<String, dynamic>>[
        {
          'id': 'sub-math',
          'name': 'Mathematics',
          'totalChapters': 1,
          'availableGrades': [12],
          ...subjectAccess,
        },
      ];
      if (secondSubjectAccess != null) {
        subjects.add({
          'id': 'sub-biology',
          'name': 'Biology',
          'totalChapters': 1,
          'availableGrades': [12],
          ...secondSubjectAccess!,
        });
      }
      payload = {'studentGrade': 12, 'subjects': subjects};
    } else if (options.path == '/short-notes/subjects/sub-math') {
      payload = {
        'subjectId': 'sub-math',
        'subjectTitle': 'Mathematics',
        'selectedGrade': 12,
        'chapters': [
          {
            'id': 'chap-1',
            'chapterNumber': '1',
            'title': 'Chapter 1',
            'gradeLevel': 12,
          },
        ],
        ...detailAccess,
      };
    } else {
      payload = {};
    }
    return ResponseBody.fromString(
      jsonEncode(payload),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

NotesBloc _makeBloc(_AccessAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'));
  dio.httpClientAdapter = adapter;
  return NotesBloc(
    ApiNotesService(apiClient: ApiClient(customDio: dio)),
    cacheManager: CacheManager(storage: _MemoryStorage()),
  );
}

Future<GoRouter> _pumpListAndDetail(
  WidgetTester tester,
  _AccessAdapter adapter,
) async {
  final notesBloc = _makeBloc(adapter);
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
        path: RouteNames.payments,
        builder: (context, state) =>
            const Scaffold(body: Text('Payments Screen')),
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
  return router;
}

Future<void> _openMathematicsDetail(WidgetTester tester) async {
  await tester.tap(find.text('Mathematics').first);
  await tester.pumpAndSettle();
}

List<String> _badgeLabels(WidgetTester tester, Type screenType) => tester
    .widgetList<ContentAccessBadge>(
      find.descendant(
        of: find.byType(screenType),
        matching: find.byType(ContentAccessBadge),
      ),
    )
    .map((badge) => badge.access.label)
    .toList();

void _expectAllBadges(WidgetTester tester, Type screenType, String label) {
  final labels = _badgeLabels(tester, screenType);
  expect(labels, isNotEmpty);
  expect(labels.toSet(), {label});
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Short Notes access consistency', () {
    testWidgets('FREE list access remains FREE in subject details', (
      tester,
    ) async {
      await _pumpListAndDetail(
        tester,
        const _AccessAdapter(
          subjectAccess: {'accessType': 'FREE'},
          detailAccess: {'accessType': 'FREE'},
        ),
      );

      _expectAllBadges(tester, HighSchoolNotesScreen, 'Free');
      expect(find.text('Purchased'), findsNothing);

      await _openMathematicsDetail(tester);

      expect(_badgeLabels(tester, NoteDetailScreen), isEmpty);
      expect(find.text('Purchased'), findsNothing);
    });

    testWidgets('PURCHASED list access remains PURCHASED in subject details', (
      tester,
    ) async {
      await _pumpListAndDetail(
        tester,
        const _AccessAdapter(
          subjectAccess: {
            'access': {'status': 'PURCHASED'},
          },
          detailAccess: {
            'access': {'status': 'PURCHASED'},
          },
        ),
      );

      _expectAllBadges(tester, HighSchoolNotesScreen, 'Purchased');

      await _openMathematicsDetail(tester);

      expect(_badgeLabels(tester, NoteDetailScreen), isEmpty);
      expect(find.text('Free'), findsNothing);
    });

    testWidgets('LOCKED list access opens payment before grade selection', (
      tester,
    ) async {
      await _pumpListAndDetail(
        tester,
        const _AccessAdapter(
          subjectAccess: {'accessType': 'PAID', 'price': 150},
          detailAccess: {
            'accessType': 'PAID',
            'price': 150,
            'isShortNotesPurchaseRequired': true,
          },
        ),
      );

      _expectAllBadges(tester, HighSchoolNotesScreen, 'Locked');
      expect(find.text('Purchased'), findsNothing);

      await tester.tap(find.text('Mathematics').first);
      await tester.pumpAndSettle();

      expect(find.text('Select grade level'), findsNothing);
      expect(find.text('Unlock Subject'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Unlock Subject'), findsNothing);
    });

    testWidgets('LOCKED subject Unlock Subject opens Payments', (tester) async {
      await _pumpListAndDetail(
        tester,
        const _AccessAdapter(
          subjectAccess: {'accessType': 'PAID', 'price': 150},
          detailAccess: {'accessType': 'PAID', 'price': 150},
        ),
      );

      await tester.tap(find.text('Mathematics').first);
      await tester.pumpAndSettle();

      expect(find.text('Unlock Subject'), findsOneWidget);
      await tester.tap(find.text('Unlock Subject'));
      await tester.pumpAndSettle();

      expect(find.text('Payments Screen'), findsOneWidget);
      expect(find.text('Select grade level'), findsNothing);
    });

    testWidgets('account creation does not make every subject PURCHASED', (
      tester,
    ) async {
      await _pumpListAndDetail(
        tester,
        const _AccessAdapter(
          subjectAccess: {'accessType': 'FREE'},
          secondSubjectAccess: {'accessType': 'PAID', 'price': 150},
          detailAccess: {'accessType': 'FREE'},
        ),
      );

      expect(find.text('Purchased'), findsNothing);
      expect(_badgeLabels(tester, HighSchoolNotesScreen).toSet(), {
        'Free',
        'Locked',
      });
    });

    testWidgets('unexpected PREVIEW responses never expose Short Notes', (
      tester,
    ) async {
      await _pumpListAndDetail(
        tester,
        const _AccessAdapter(
          subjectAccess: {'accessType': 'PREVIEW'},
          detailAccess: {
            'accessType': 'PREVIEW',
            'content': 'This must remain locked.',
          },
        ),
      );

      _expectAllBadges(tester, HighSchoolNotesScreen, 'Locked');
      expect(find.text('Preview'), findsNothing);

      await tester.tap(find.text('Mathematics').first);
      await tester.pumpAndSettle();

      expect(find.text('Select grade level'), findsNothing);
      expect(find.text('Unlock Subject'), findsOneWidget);
      expect(find.text('Preview'), findsNothing);
      expect(find.text('This must remain locked.'), findsNothing);
    });

    testWidgets(
      'generic institutional unlock metadata is not an individual purchase',
      (tester) async {
        await _pumpListAndDetail(
          tester,
          const _AccessAdapter(
            subjectAccess: {'accessStatus': 'UNLOCKED', 'hasAccess': true},
            detailAccess: {'accessType': 'FREE'},
          ),
        );

        expect(find.text('Purchased'), findsNothing);
        _expectAllBadges(tester, HighSchoolNotesScreen, 'Free');

        await _openMathematicsDetail(tester);

        expect(find.text('Purchased'), findsNothing);
        expect(_badgeLabels(tester, NoteDetailScreen), isEmpty);
      },
    );

    testWidgets(
      'open-access FREE wins over conflicting purchase flags on the list',
      (tester) async {
        await _pumpListAndDetail(
          tester,
          const _AccessAdapter(
            subjectAccess: {'accessType': 'FREE', 'isPurchased': true},
            detailAccess: {'accessType': 'FREE'},
          ),
        );

        _expectAllBadges(tester, HighSchoolNotesScreen, 'Free');
        expect(find.text('Purchased'), findsNothing);

        await _openMathematicsDetail(tester);

        expect(_badgeLabels(tester, NoteDetailScreen), isEmpty);
        expect(find.text('Purchased'), findsNothing);
      },
    );
  });

  group('Short Notes access parsing', () {
    test('only explicit purchase flags produce PURCHASED', () {
      const explicitPurchase = {'accessType': 'PURCHASED'};
      final isPurchased = shortNoteAccessFromJson({'isPurchased': true});
      final generic = shortNoteAccessFromJson({
        'isUnlocked': true,
        'unlocked': true,
        'hasAccess': true,
      });
      final fullAccess = shortNoteAccessFromJson({'accessType': 'FULL_ACCESS'});

      expect(
        shortNoteAccessFromJson(explicitPurchase).state,
        ContentAccessState.purchased,
      );
      expect(isPurchased.state, ContentAccessState.purchased);
      expect(generic.state, ContentAccessState.free);
      expect(generic.isPurchased, isFalse);
      expect(generic.canViewFullContent, isTrue);
      expect(fullAccess.state, ContentAccessState.free);
      expect(fullAccess.isPurchased, isFalse);
    });

    test('subject-list and detail models agree on access states', () {
      for (final entry in <Map<String, dynamic>>[
        {'accessType': 'FREE'},
        {'accessType': 'PURCHASED'},
        {'accessType': 'PAID', 'price': 100},
        {'accessType': 'PREVIEW'},
      ]) {
        final subject = NoteSubjectItem.fromJson({
          'id': 's',
          'name': 'S',
          ...entry,
        });
        final detail = SubjectNotesDetail.fromJson({
          'subjectId': 's',
          'chapters': const [],
          ...entry,
        });

        expect(
          shortNoteAccess(subject.access).state,
          shortNoteAccess(detail.access).state,
          reason: 'Mismatch for $entry',
        );
      }
    });
  });
}
