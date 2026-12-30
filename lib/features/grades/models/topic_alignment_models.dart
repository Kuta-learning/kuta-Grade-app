import '../../../core/network/api_response.dart';
import 'content_access.dart';
import 'curriculum_topic.dart';
import 'national_exam_models.dart';
import 'note_models.dart';

int? _toInt(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) {
    final match = RegExp(r'\d+').firstMatch(value);
    if (match != null) return int.tryParse(match.group(0)!);
  }
  return null;
}

/// Exam paper item returned from topic recommendations (/national-exams/recommendations).
class RecommendedExamItem {
  final String id;
  final String title;
  final String? subjectId;
  final String? subjectName;
  final String? topicId;
  final String? topicName;
  final int? year;
  final int? gradeLevel;
  final int? durationMinutes;
  final int? totalQuestions;
  final int? matchingQuestionsCount;
  final ExamUserStatus userStatus;
  final String? attemptId;
  final ContentAccess access;

  const RecommendedExamItem({
    required this.id,
    required this.title,
    this.subjectId,
    this.subjectName,
    this.topicId,
    this.topicName,
    this.year,
    this.gradeLevel,
    this.durationMinutes,
    this.totalQuestions,
    this.matchingQuestionsCount,
    this.userStatus = ExamUserStatus.notStarted,
    this.attemptId,
    this.access = const ContentAccess.free(),
  });

  factory RecommendedExamItem.fromJson(
    Map<String, dynamic> json, {
    CurriculumTopic? fallbackTopic,
  }) {
    final examObj = ApiResponse.asMap(json['exam']) ?? json;
    final subjectObj =
        ApiResponse.asMap(json['subject']) ??
        ApiResponse.asMap(examObj['subject']);
    final topicObj =
        ApiResponse.asMap(json['topic']) ?? ApiResponse.asMap(examObj['topic']);

    return RecommendedExamItem(
      id:
          examObj['id']?.toString() ??
          json['examId']?.toString() ??
          json['id']?.toString() ??
          '',
      title:
          examObj['title']?.toString() ??
          json['title']?.toString() ??
          examObj['name']?.toString() ??
          'National Exam',
      subjectId:
          json['subjectId']?.toString() ??
          examObj['subjectId']?.toString() ??
          subjectObj?['id']?.toString() ??
          fallbackTopic?.subjectId,
      subjectName:
          json['subjectName']?.toString() ??
          examObj['subjectName']?.toString() ??
          subjectObj?['name']?.toString() ??
          fallbackTopic?.subjectName,
      topicId:
          json['topicId']?.toString() ??
          topicObj?['id']?.toString() ??
          fallbackTopic?.id,
      topicName:
          json['topicName']?.toString() ??
          topicObj?['name']?.toString() ??
          fallbackTopic?.name,
      year: _toInt(json['year'] ?? examObj['year']),
      gradeLevel: _toInt(
        json['gradeLevel'] ??
            json['grade'] ??
            examObj['gradeLevel'] ??
            examObj['grade'],
      ),
      durationMinutes: _toInt(
        json['durationMinutes'] ?? examObj['durationMinutes'],
      ),
      totalQuestions: _toInt(
        json['totalQuestions'] ?? examObj['totalQuestions'],
      ),
      matchingQuestionsCount: _toInt(
        json['matchingQuestionsCount'] ??
            json['questionCount'] ??
            json['topicQuestionCount'],
      ),
      userStatus: ExamUserStatus.fromString(
        json['userStatus']?.toString() ??
            json['status']?.toString() ??
            examObj['userStatus']?.toString(),
      ),
      attemptId:
          json['attemptId']?.toString() ?? examObj['attemptId']?.toString(),
      access: ContentAccess.fromJson(examObj),
    );
  }
}

/// Question item returned by /student/questions or /national-exams/recommendations.
class FilteredExamQuestionItem {
  final String id;
  final String text;
  final String? resourceUrl;
  final int? order;
  final String? topicId;
  final String? topicName;
  final String? subjectId;
  final String? subjectName;
  final String? examId;
  final String? examTitle;
  final int? year;
  final int? gradeLevel;
  final List<ExamOption> options;
  final String? explanation;
  final ContentAccess access;

  const FilteredExamQuestionItem({
    required this.id,
    required this.text,
    this.resourceUrl,
    this.order,
    this.topicId,
    this.topicName,
    this.subjectId,
    this.subjectName,
    this.examId,
    this.examTitle,
    this.year,
    this.gradeLevel,
    this.options = const [],
    this.explanation,
    this.access = const ContentAccess.free(),
  });

  factory FilteredExamQuestionItem.fromJson(
    Map<String, dynamic> json, {
    CurriculumTopic? fallbackTopic,
  }) {
    final topicObj = ApiResponse.asMap(json['topic']);
    final examObj = ApiResponse.asMap(json['exam']);
    final subjectObj =
        ApiResponse.asMap(json['subject']) ??
        ApiResponse.asMap(examObj?['subject']);
    final rawOptions = json['options'];

    return FilteredExamQuestionItem(
      id: json['id']?.toString() ?? json['questionId']?.toString() ?? '',
      text:
          json['text']?.toString() ??
          json['questionText']?.toString() ??
          json['prompt']?.toString() ??
          '',
      resourceUrl:
          json['resourceUrl']?.toString() ?? json['imageUrl']?.toString(),
      order: _toInt(json['order']),
      topicId:
          json['topicId']?.toString() ??
          topicObj?['id']?.toString() ??
          fallbackTopic?.id,
      topicName:
          json['topicName']?.toString() ??
          topicObj?['name']?.toString() ??
          fallbackTopic?.name,
      subjectId:
          json['subjectId']?.toString() ??
          subjectObj?['id']?.toString() ??
          examObj?['subjectId']?.toString() ??
          fallbackTopic?.subjectId,
      subjectName:
          json['subjectName']?.toString() ??
          subjectObj?['name']?.toString() ??
          examObj?['subjectName']?.toString() ??
          fallbackTopic?.subjectName,
      examId: json['examId']?.toString() ?? examObj?['id']?.toString(),
      examTitle: json['examTitle']?.toString() ?? examObj?['title']?.toString(),
      year: _toInt(json['year'] ?? examObj?['year']),
      gradeLevel: _toInt(
        json['gradeLevel'] ??
            json['grade'] ??
            examObj?['gradeLevel'] ??
            examObj?['grade'],
      ),
      options: (rawOptions is List ? rawOptions : const <dynamic>[])
          .map(ApiResponse.asMap)
          .whereType<Map<String, dynamic>>()
          .map(ExamOption.fromJson)
          .toList(),
      explanation: json['explanation']?.toString(),
      access: ContentAccess.fromJson(
        examObj != null ? {...examObj, ...json} : json,
      ),
    );
  }
}

/// Response from GET /national-exams/recommendations?topicId=...
class ExamRecommendationsResponse {
  final CurriculumTopic? topic;
  final List<RecommendedExamItem> exams;
  final List<FilteredExamQuestionItem> sampleQuestions;

  const ExamRecommendationsResponse({
    this.topic,
    this.exams = const [],
    this.sampleQuestions = const [],
  });

  bool get isEmpty => exams.isEmpty && sampleQuestions.isEmpty;

  factory ExamRecommendationsResponse.fromDynamic(dynamic raw) {
    final map = ApiResponse.resourceMap(
      raw,
      keys: const ['recommendations', 'data'],
    );
    if (map == null) {
      final list = ApiResponse.resourceList(
        raw,
        keys: const ['exams', 'recommendations', 'items', 'results'],
      );
      return ExamRecommendationsResponse(
        exams: list
            .map(ApiResponse.asMap)
            .whereType<Map<String, dynamic>>()
            .map(RecommendedExamItem.fromJson)
            .toList(),
      );
    }

    final topicMap = ApiResponse.asMap(map['topic']);
    final topic = topicMap != null ? CurriculumTopic.fromJson(topicMap) : null;

    final rawExams =
        map['exams'] ??
        map['recommendedExams'] ??
        map['examRecommendations'] ??
        map['items'];
    final rawQuestions =
        map['sampleQuestions'] ?? map['questions'] ?? map['recommendedQuestions'];

    var exams = <RecommendedExamItem>[];
    if (rawExams is List) {
      exams = rawExams
          .map(ApiResponse.asMap)
          .whereType<Map<String, dynamic>>()
          .map((e) => RecommendedExamItem.fromJson(e, fallbackTopic: topic))
          .toList();
    }

    var questions = <FilteredExamQuestionItem>[];
    if (rawQuestions is List) {
      questions = rawQuestions
          .map(ApiResponse.asMap)
          .whereType<Map<String, dynamic>>()
          .map(
            (q) => FilteredExamQuestionItem.fromJson(q, fallbackTopic: topic),
          )
          .toList();
    }

    // Some deployments return a flat `recommendations` list containing exams or questions.
    if (exams.isEmpty && questions.isEmpty && map['recommendations'] is List) {
      final recs = (map['recommendations'] as List)
          .map(ApiResponse.asMap)
          .whereType<Map<String, dynamic>>();
      for (final item in recs) {
        if (item.containsKey('options') || item.containsKey('questionText')) {
          questions.add(
            FilteredExamQuestionItem.fromJson(item, fallbackTopic: topic),
          );
        } else {
          exams.add(RecommendedExamItem.fromJson(item, fallbackTopic: topic));
        }
      }
    }

    return ExamRecommendationsResponse(
      topic: topic,
      exams: exams,
      sampleQuestions: questions,
    );
  }
}

/// Short note or chapter card returned by /short-notes/recommendations or /short-notes/notes.
class RecommendedShortNoteItem {
  final String id;
  final String chapterId;
  final String chapterNumber;
  final String title;
  final String description;
  final String? subjectId;
  final String? subjectName;
  final String? topicId;
  final String? topicName;
  final int? gradeLevel;
  final int? year;
  final String pageCount;
  final String fileSize;
  final String? pdfUrl;
  final ContentAccess access;

  const RecommendedShortNoteItem({
    required this.id,
    required this.chapterId,
    this.chapterNumber = '',
    required this.title,
    this.description = '',
    this.subjectId,
    this.subjectName,
    this.topicId,
    this.topicName,
    this.gradeLevel,
    this.year,
    this.pageCount = '',
    this.fileSize = '',
    this.pdfUrl,
    this.access = const ContentAccess.free(),
  });

  factory RecommendedShortNoteItem.fromJson(
    Map<String, dynamic> json, {
    CurriculumTopic? fallbackTopic,
  }) {
    final chapterMap = ApiResponse.asMap(json['chapter']);
    final subjectMap =
        ApiResponse.asMap(json['subject']) ??
        ApiResponse.asMap(chapterMap?['subject']);
    final topicMap =
        ApiResponse.asMap(json['topic']) ??
        ApiResponse.asMap(chapterMap?['topic']);
    final rawPdf =
        json['pdfUrl']?.toString() ??
        chapterMap?['pdfUrl']?.toString() ??
        json['downloadUrl']?.toString();

    final rawChapterId =
        json['chapterId']?.toString() ??
        chapterMap?['id']?.toString() ??
        json['id']?.toString() ??
        '';
    final rawPages = json['pageCount'] ?? chapterMap?['pageCount'];

    return RecommendedShortNoteItem(
      id: json['id']?.toString() ?? rawChapterId,
      chapterId: rawChapterId,
      chapterNumber:
          json['chapterNumber']?.toString() ??
          chapterMap?['chapterNumber']?.toString() ??
          json['order']?.toString() ??
          '',
      title:
          json['title']?.toString() ??
          chapterMap?['title']?.toString() ??
          json['name']?.toString() ??
          'Short Note',
      description:
          json['description']?.toString() ??
          json['subtitle']?.toString() ??
          chapterMap?['description']?.toString() ??
          '',
      subjectId:
          json['subjectId']?.toString() ??
          chapterMap?['subjectId']?.toString() ??
          subjectMap?['id']?.toString() ??
          fallbackTopic?.subjectId,
      subjectName:
          json['subjectName']?.toString() ??
          chapterMap?['subjectName']?.toString() ??
          subjectMap?['name']?.toString() ??
          fallbackTopic?.subjectName,
      topicId:
          json['topicId']?.toString() ??
          chapterMap?['topicId']?.toString() ??
          topicMap?['id']?.toString() ??
          fallbackTopic?.id,
      topicName:
          json['topicName']?.toString() ??
          chapterMap?['topicName']?.toString() ??
          topicMap?['name']?.toString() ??
          fallbackTopic?.name,
      gradeLevel: _toInt(
        json['gradeLevel'] ??
            json['grade'] ??
            chapterMap?['gradeLevel'] ??
            chapterMap?['grade'],
      ),
      year: _toInt(json['year'] ?? chapterMap?['year']),
      pageCount: rawPages != null
          ? (rawPages.toString().contains('Pages')
                ? rawPages.toString()
                : '$rawPages Pages')
          : '',
      fileSize:
          json['fileSize']?.toString() ??
          chapterMap?['fileSize']?.toString() ??
          '',
      pdfUrl: rawPdf != null && rawPdf.isNotEmpty
          ? resolveBackendUrl(rawPdf)
          : null,
      access: shortNoteAccessFromJson(
        chapterMap != null ? {...chapterMap, ...json} : json,
      ),
    );
  }
}

/// Response from GET /short-notes/recommendations?topicId=...
class ShortNotesRecommendationsResponse {
  final CurriculumTopic? topic;
  final List<RecommendedShortNoteItem> notes;

  const ShortNotesRecommendationsResponse({
    this.topic,
    this.notes = const [],
  });

  bool get isEmpty => notes.isEmpty;

  factory ShortNotesRecommendationsResponse.fromDynamic(dynamic raw) {
    final map = ApiResponse.asMap(raw);
    final topicMap = ApiResponse.asMap(map?['topic']);
    final topic = topicMap != null ? CurriculumTopic.fromJson(topicMap) : null;

    final list = ApiResponse.resourceList(
      raw,
      keys: const ['notes', 'chapters', 'shortNotes', 'recommendations', 'items', 'results'],
    );

    final notes = list
        .map(ApiResponse.asMap)
        .whereType<Map<String, dynamic>>()
        .map((n) => RecommendedShortNoteItem.fromJson(n, fallbackTopic: topic))
        .toList();

    return ShortNotesRecommendationsResponse(topic: topic, notes: notes);
  }
}

/// Paginated result returned by `GET /student/questions` (supporting `page`,
/// `limit`, `totalCount`, `totalPages`, `hasMore`, and `lockedExamsCount`).
class FilteredQuestionsPage {
  final List<FilteredExamQuestionItem> questions;
  final int page;
  final int limit;
  final int totalCount;
  final int totalPages;
  final bool hasMore;
  final int lockedExamsCount;

  const FilteredQuestionsPage({
    this.questions = const [],
    this.page = 1,
    this.limit = 10,
    this.totalCount = 0,
    this.totalPages = 1,
    this.hasMore = false,
    this.lockedExamsCount = 0,
  });

  factory FilteredQuestionsPage.fromDynamic(dynamic raw) {
    final map = ApiResponse.resourceMap(raw, keys: const ['data']);
    final pagination = ApiResponse.asMap(map?['pagination']);
    final list = ApiResponse.resourceList(
      raw,
      keys: const ['questions', 'items', 'results'],
    );
    final questions = list
        .map(ApiResponse.asMap)
        .whereType<Map<String, dynamic>>()
        .map(FilteredExamQuestionItem.fromJson)
        .toList();

    final page = _toInt(pagination?['page'] ?? map?['page']) ?? 1;
    final limit =
        _toInt(pagination?['limit'] ?? map?['limit']) ??
        (questions.isNotEmpty ? questions.length : 10);
    final totalCount =
        _toInt(
          pagination?['totalCount'] ??
              map?['totalCount'] ??
              pagination?['total'] ??
              map?['total'],
        ) ??
        questions.length;
    final totalPages =
        _toInt(pagination?['totalPages'] ?? map?['totalPages']) ?? 1;
    final rawHasMore = pagination?['hasMore'] ?? map?['hasMore'];
    final hasMore = rawHasMore is bool ? rawHasMore : page < totalPages;
    final lockedExamsCount =
        _toInt(map?['lockedExamsCount'] ?? pagination?['lockedExamsCount']) ??
        0;

    return FilteredQuestionsPage(
      questions: questions,
      page: page,
      limit: limit,
      totalCount: totalCount,
      totalPages: totalPages,
      hasMore: hasMore,
      lockedExamsCount: lockedExamsCount,
    );
  }
}

/// Typed exception thrown when `POST /student/custom-exams/start` fails with 403
/// because all matching questions belong to locked PAID exams.
class CustomExamLockedException implements Exception {
  final String message;
  final int lockedExamsCount;

  const CustomExamLockedException({
    required this.message,
    this.lockedExamsCount = 0,
  });

  @override
  String toString() => message;
}

/// Typed exception thrown when `POST /student/custom-exams/start` finds no
/// questions matching the given topic/subject/grade/year filters (HTTP 404).
class CustomExamEmptyException implements Exception {
  final String message;

  const CustomExamEmptyException(this.message);

  @override
  String toString() => message;
}

/// Summary item returned by `GET /student/custom-exams/history` (API v2.2.0).
class CustomExamHistoryItem {
  final String id;
  final String title;
  final String? subjectId;
  final String? subjectName;
  final String? topicId;
  final String? topicName;
  final int? year;
  final int? gradeLevel;
  final ExamUserStatus status;
  final int totalQuestions;
  final int? score;
  final int? maxScore;
  final int? correctAnswers;
  final int? incorrectAnswers;
  final double? accuracyPercentage;
  final bool? passed;
  final DateTime? startedAt;
  final DateTime? submittedAt;

  const CustomExamHistoryItem({
    required this.id,
    required this.title,
    this.subjectId,
    this.subjectName,
    this.topicId,
    this.topicName,
    this.year,
    this.gradeLevel,
    this.status = ExamUserStatus.notStarted,
    this.totalQuestions = 0,
    this.score,
    this.maxScore,
    this.correctAnswers,
    this.incorrectAnswers,
    this.accuracyPercentage,
    this.passed,
    this.startedAt,
    this.submittedAt,
  });

  factory CustomExamHistoryItem.fromJson(Map<String, dynamic> json) {
    final subjectMap = ApiResponse.asMap(json['subject']);
    final topicMap = ApiResponse.asMap(json['topic']);
    final rawAccuracy = json['accuracyPercentage'];
    final accuracy = rawAccuracy is num
        ? rawAccuracy.toDouble()
        : double.tryParse(rawAccuracy?.toString() ?? '');

    return CustomExamHistoryItem(
      id: json['id']?.toString() ?? json['attemptId']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Custom Practice Exam',
      subjectId:
          json['subjectId']?.toString() ?? subjectMap?['id']?.toString(),
      subjectName:
          json['subjectName']?.toString() ?? subjectMap?['name']?.toString(),
      topicId: json['topicId']?.toString() ?? topicMap?['id']?.toString(),
      topicName:
          json['topicName']?.toString() ?? topicMap?['name']?.toString(),
      year: _toInt(json['year']),
      gradeLevel: _toInt(json['gradeLevel']),
      status: ExamUserStatus.fromString(json['status']?.toString()),
      totalQuestions: _toInt(json['totalQuestions']) ?? 0,
      score: _toInt(json['score']),
      maxScore: _toInt(json['maxScore']),
      correctAnswers: _toInt(json['correctAnswers']),
      incorrectAnswers: _toInt(json['incorrectAnswers']),
      accuracyPercentage: accuracy,
      passed: json['passed'] is bool ? json['passed'] as bool : null,
      startedAt: DateTime.tryParse(json['startedAt']?.toString() ?? ''),
      submittedAt: DateTime.tryParse(json['submittedAt']?.toString() ?? ''),
    );
  }
}

/// Response wrapper for `GET /student/custom-exams/history`.
class CustomExamHistoryResponse {
  final int totalCount;
  final List<CustomExamHistoryItem> attempts;

  const CustomExamHistoryResponse({
    this.totalCount = 0,
    this.attempts = const [],
  });

  factory CustomExamHistoryResponse.fromDynamic(dynamic raw) {
    final map = ApiResponse.resourceMap(raw, keys: const ['data']);
    final list = ApiResponse.resourceList(
      raw,
      keys: const ['attempts', 'items', 'history', 'results'],
    );
    final parsed = list
        .map(ApiResponse.asMap)
        .whereType<Map<String, dynamic>>()
        .map(CustomExamHistoryItem.fromJson)
        .toList();
    return CustomExamHistoryResponse(
      totalCount: _toInt(map?['totalCount']) ?? parsed.length,
      attempts: parsed,
    );
  }
}
