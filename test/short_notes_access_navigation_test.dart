import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kuta_grade/core/router/route_names.dart';
import 'package:kuta_grade/features/grades/models/content_access.dart';
import 'package:kuta_grade/features/grades/models/topic_alignment_models.dart';
import 'package:kuta_grade/features/grades/widgets/topic_alignment_widgets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'PREVIEW Short Note recommendations remain locked and do not navigate',
    (tester) async {
      var navigatedToLesson = false;
      final router = GoRouter(
        initialLocation: '/source',
        routes: [
          GoRoute(
            path: '/source',
            builder: (context, state) => Scaffold(
              body: ElevatedButton(
                onPressed: () => openRecommendedShortNote(
                  context,
                  RecommendedShortNoteItem(
                    id: 'note-preview',
                    chapterId: 'chapter-preview',
                    title: 'Preview Note',
                    access: ContentAccess.fromJson({'accessType': 'PREVIEW'}),
                  ),
                ),
                child: const Text('Open note'),
              ),
            ),
          ),
          GoRoute(
            path: RouteNames.lessonDetail,
            builder: (context, state) {
              navigatedToLesson = true;
              return const Scaffold(body: Text('Lesson content'));
            },
          ),
          GoRoute(
            path: RouteNames.noteDetail,
            builder: (context, state) =>
                const Scaffold(body: Text('Note detail')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.tap(find.text('Open note'));
      await tester.pumpAndSettle();

      expect(find.text('Unlock Content'), findsOneWidget);
      expect(navigatedToLesson, isFalse);
    },
  );
}
