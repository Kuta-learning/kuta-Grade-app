import 'package:flutter_test/flutter_test.dart';
import 'package:kuta_grade/features/grades/models/content_access.dart';
import 'package:kuta_grade/features/grades/models/national_exam_models.dart';
import 'package:kuta_grade/features/grades/models/note_models.dart';

void main() {
  group('ContentAccess', () {
    test('keeps legacy responses open when no access metadata exists', () {
      final access = ContentAccess.fromJson({'id': 'content-1'});

      expect(access.state, ContentAccessState.free);
      expect(access.isSpecified, isFalse);
      expect(access.canViewFullContent, isTrue);
    });

    test('does not treat a publication status as a purchase status', () {
      final access = ContentAccess.fromJson({'status': 'PUBLISHED'});

      expect(access.state, ContentAccessState.free);
      expect(access.isSpecified, isFalse);
    });

    test('parses a paid exam as preview when the backend says preview', () {
      final access = ContentAccess.fromJson({
        'accessType': 'PREVIEW',
        'price': '25',
        'currency': 'ETB',
        'previewQuestionLimit': 5,
      });

      expect(access.state, ContentAccessState.preview);
      expect(access.price, 25);
      expect(access.previewQuestionLimit, 5);
      expect(access.canViewFullContent, isFalse);
    });

    test('purchased overrides a paid access state', () {
      final access = ContentAccess.fromJson({
        'accessType': 'PAID',
        'isPurchased': true,
      });

      expect(access.state, ContentAccessState.purchased);
      expect(access.canViewFullContent, isTrue);
    });

    test('short notes never expose preview mode', () {
      final access = shortNoteAccess(
        ContentAccess.fromJson({'accessType': 'PREVIEW'}),
      );

      expect(access.state, ContentAccessState.locked);
      expect(access.requiresPurchase, isTrue);
    });

    test('inherits subject access when chapter has no own metadata', () {
      final subject = SubjectNotesDetail.fromJson({
        'subjectId': 'math',
        'accessType': 'PAID',
        'chapters': [
          {'id': 'chapter-1', 'title': 'Algebra'},
        ],
      });

      final chapter = subject.chapters.single;
      expect(chapter.access.isSpecified, isFalse);
      expect(
        resolveContentAccess(chapter.access, subject.access).state,
        ContentAccessState.locked,
      );
    });

    test('exam and note models expose parsed access metadata', () {
      final exam = ExamPaperItem.fromJson({
        'id': 'exam-1',
        'title': 'Mock Exam',
        'access': {'status': 'PURCHASED'},
      });
      final note = NoteItem.fromJson({
        'id': 'note-1',
        'title': 'Summary',
        'accessStatus': 'LOCKED',
      });

      expect(exam.access.state, ContentAccessState.purchased);
      expect(note.access.state, ContentAccessState.locked);
    });

    test(
      'Short Note models preserve free and purchased access and lock preview',
      () {
        final free = NoteItem.fromJson({
          'id': 'note-free',
          'title': 'Free Note',
          'accessType': 'FREE',
        });
        final purchased = NoteItem.fromJson({
          'id': 'note-purchased',
          'title': 'Purchased Note',
          'accessType': 'PURCHASED',
        });
        final locked = NoteItem.fromJson({
          'id': 'note-locked',
          'title': 'Locked Note',
          'accessType': 'PAID',
        });
        final unexpectedPreview = NoteItem.fromJson({
          'id': 'note-preview',
          'title': 'Unexpected Preview',
          'accessType': 'PREVIEW',
          'content': 'This must not be treated as partial note access.',
        });

        expect(free.access.state, ContentAccessState.free);
        expect(free.access.canViewFullContent, isTrue);
        expect(purchased.access.state, ContentAccessState.purchased);
        expect(purchased.access.canViewFullContent, isTrue);
        expect(locked.access.state, ContentAccessState.locked);
        expect(locked.access.canViewFullContent, isFalse);
        expect(unexpectedPreview.access.state, ContentAccessState.locked);
        expect(unexpectedPreview.access.canViewFullContent, isFalse);
      },
    );
  });
}
