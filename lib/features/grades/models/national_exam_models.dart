// Models representing National Exam papers, attempts, questions, and grading results.

import 'content_access.dart';
import 'curriculum_topic.dart';

int? _examInt(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

double? _examDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}

String? _examString(dynamic value) {
  if (value == null || value is Map || value is List) return null;
  final s = value.toString();
  return s.isEmpty ? null : s;
}

bool? _examNullableBool(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value > 0;
  if (value is String) {
    final s = value.trim().toLowerCase();
    if (s == 'true' ||
        s == '1' ||
        s == 'correct' ||
        s == 'right' ||
        s == 'passed') {
      return true;
    }
    if (s == 'false' ||
        s == '0' ||
        s == 'incorrect' ||
        s == 'wrong' ||
        s == 'failed') {
      return false;
    }
  }
  return null;
}

bool _examBool(dynamic value) {
  if (value is bool) return value;
  return value?.toString().toLowerCase() == 'true';
}

Map<String, dynamic>? _examMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, value) => MapEntry(key.toString(), value));
  }
  return null;
}

enum ExamUserStatus {
  notStarted,
  inProgress,
  paused,
  submitted;

  static ExamUserStatus fromString(String? status) {
    switch (status?.toUpperCase()) {
      case 'IN_PROGRESS':
        return ExamUserStatus.inProgress;
      case 'PAUSED':
        return ExamUserStatus.paused;
      case 'SUBMITTED':
      case 'COMPLETED':
        return ExamUserStatus.submitted;
      default:
        return ExamUserStatus.notStarted;
    }
  }
}

class ExamPaperItem {
  final String id;
  final String title;
  final int? year;
  final int? gradeLevel;
  final String? subjectId;
  final String? subjectName;
  final String? topicId;
  final String? topicName;
  final List<CurriculumTopic> topics;
  final int? durationMinutes;
  final int? totalQuestions;
  final ExamUserStatus userStatus;
  final String? actionLabel;
  final int? latestScore;
  final String? attemptId;
  final ContentAccess access;

  const ExamPaperItem({
    required this.id,
    required this.title,
    required this.year,
    this.gradeLevel,
    this.subjectId,
    this.subjectName,
    this.topicId,
    this.topicName,
    this.topics = const [],
    required this.durationMinutes,
    required this.totalQuestions,
    required this.userStatus,
    this.actionLabel,
    this.latestScore,
    this.attemptId,
    this.access = const ContentAccess.free(),
  });

  factory ExamPaperItem.fromJson(Map<String, dynamic> json) {
    // Attempt ID can be direct string or nested object/array from various Prisma conventions
    String? attemptId =
        json['attemptId'] as String? ??
        json['latestAttemptId'] as String? ??
        json['lastAttemptId'] as String?;

    if (attemptId == null || attemptId.isEmpty) {
      final attemptObj =
          json['attempt'] ??
          json['latestAttempt'] ??
          json['lastAttempt'] ??
          json['userAttempt'];
      if (attemptObj is Map) {
        attemptId =
            attemptObj['id'] as String? ?? attemptObj['attemptId'] as String?;
      }
    }

    if (attemptId == null || attemptId.isEmpty) {
      final attemptsList = json['attempts'] ?? json['userAttempts'];
      if (attemptsList is List &&
          attemptsList.isNotEmpty &&
          attemptsList.first is Map) {
        final first = attemptsList.first as Map;
        attemptId = first['id'] as String? ?? first['attemptId'] as String?;
      }
    }

    final rawStatus =
        json['userStatus'] as String? ??
        (json['latestAttempt'] is Map
            ? (json['latestAttempt'] as Map)['status'] as String?
            : null) ??
        (json['attempt'] is Map
            ? (json['attempt'] as Map)['status'] as String?
            : null);

    final actionLabel = json['actionLabel'] as String?;

    var userStatus = ExamUserStatus.fromString(rawStatus);
    if (userStatus == ExamUserStatus.notStarted && actionLabel != null) {
      if (actionLabel.toUpperCase() == 'RESUME') {
        userStatus = ExamUserStatus.paused;
      } else if (actionLabel.toUpperCase() == 'REVIEW') {
        userStatus = ExamUserStatus.submitted;
      }
    }

    final latestScore =
        json['latestScore'] as int? ??
        (json['latestAttempt'] is Map
            ? (json['latestAttempt'] as Map)['score'] as int?
            : null);

    final effectiveScore = latestScore ?? _examInt(json['latestScore']);
    final effectiveStatus = userStatus != ExamUserStatus.notStarted
        ? userStatus
        : ExamUserStatus.fromString(json['status']?.toString());

    final subjectObj = _examMap(json['subject']);
    final topicObj = _examMap(json['topic']);
    final subjectId =
        json['subjectId']?.toString() ?? subjectObj?['id']?.toString();
    final subjectName =
        json['subjectName']?.toString() ?? subjectObj?['name']?.toString();
    final topics = CurriculumTopic.parseTopicList(
      json,
      fallbackSubjectId: subjectId,
      fallbackSubjectName: subjectName,
    );

    return ExamPaperItem(
      id: json['id']?.toString() ?? json['examId']?.toString() ?? '',
      title: json['title']?.toString() ?? json['name']?.toString() ?? '',
      year: _examInt(json['year']),
      gradeLevel: _examInt(json['gradeLevel'] ?? json['grade']),
      subjectId: subjectId,
      subjectName: subjectName,
      topicId:
          json['topicId']?.toString() ??
          topicObj?['id']?.toString() ??
          (topics.isNotEmpty && topics.first.id.isNotEmpty
              ? topics.first.id
              : null),
      topicName:
          json['topicName']?.toString() ??
          topicObj?['name']?.toString() ??
          (topics.isNotEmpty && topics.first.name.isNotEmpty
              ? topics.first.name
              : null),
      topics: topics,
      durationMinutes: _examInt(json['durationMinutes']),
      totalQuestions: _examInt(json['totalQuestions']),
      userStatus: effectiveStatus,
      actionLabel: actionLabel,
      latestScore: effectiveScore,
      attemptId: attemptId,
      access: ContentAccess.fromJson(json),
    );
  }
}

String? _examImageUrl(Map<String, dynamic>? json) {
  if (json == null) return null;
  for (final key in const [
    'imageUrl',
    'optionImageUrl',
    'resourceUrl',
    'image',
  ]) {
    final value = json[key]?.toString().trim();
    if (value != null && value.isNotEmpty) return value;
  }
  return null;
}

class ExamOption {
  final String id;
  final String text;
  final String? label; // A, B, C, D
  final String? imageUrl;

  const ExamOption({
    required this.id,
    required this.text,
    this.label,
    this.imageUrl,
  });

  factory ExamOption.fromJson(Map<String, dynamic> json) {
    return ExamOption(
      id: json['id']?.toString() ?? '',
      text: json['text']?.toString() ?? json['optionText']?.toString() ?? '',
      label: json['label']?.toString(),
      imageUrl: _examImageUrl(json),
    );
  }
}

class ExamQuestion {
  final String id;
  final int? order;
  final String text;
  final String? imageUrl;
  final List<ExamOption> options;
  final String? selectedOptionId;
  final bool isFlagged;
  final String? topicId;
  final String? topicName;
  final String? subjectId;
  final String? subjectName;
  final String? examId;
  final String? examTitle;
  final int? year;
  final int? gradeLevel;

  const ExamQuestion({
    required this.id,
    required this.order,
    required this.text,
    this.imageUrl,
    required this.options,
    this.selectedOptionId,
    this.isFlagged = false,
    this.topicId,
    this.topicName,
    this.subjectId,
    this.subjectName,
    this.examId,
    this.examTitle,
    this.year,
    this.gradeLevel,
  });

  factory ExamQuestion.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    final topicObj = _examMap(json['topic']);
    final examObj = _examMap(json['exam']);
    final subjectObj =
        _examMap(json['subject']) ?? _examMap(examObj?['subject']);

    return ExamQuestion(
      id: json['id']?.toString() ?? json['questionId']?.toString() ?? '',
      order: _examInt(json['order']),
      text:
          json['text']?.toString() ??
          json['questionText']?.toString() ??
          json['prompt']?.toString() ??
          '',
      imageUrl:
          json['imageUrl']?.toString() ??
          json['resourceUrl']?.toString() ??
          json['image']?.toString(),
      options: (rawOptions is List ? rawOptions : const <dynamic>[])
          .map(_examMap)
          .whereType<Map<String, dynamic>>()
          .map(ExamOption.fromJson)
          .toList(),
      selectedOptionId: json['selectedOptionId']?.toString(),
      isFlagged: _examBool(json['isFlagged']),
      topicId: json['topicId']?.toString() ?? topicObj?['id']?.toString(),
      topicName: json['topicName']?.toString() ?? topicObj?['name']?.toString(),
      subjectId:
          json['subjectId']?.toString() ??
          subjectObj?['id']?.toString() ??
          examObj?['subjectId']?.toString(),
      subjectName:
          json['subjectName']?.toString() ??
          subjectObj?['name']?.toString() ??
          examObj?['subjectName']?.toString(),
      examId: json['examId']?.toString() ?? examObj?['id']?.toString(),
      examTitle: json['examTitle']?.toString() ?? examObj?['title']?.toString(),
      year: _examInt(json['year'] ?? examObj?['year']),
      gradeLevel: _examInt(
        json['gradeLevel'] ?? json['grade'] ?? examObj?['gradeLevel'],
      ),
    );
  }
}

class ExamAttempt {
  final String attemptId;
  final String examId;
  final int timeRemainingSeconds;
  final List<ExamQuestion> questions;
  final int? currentQuestionIndex;
  final String? status;
  final String? subjectId;
  final String? subjectName;
  final int? year;
  final int? gradeLevel;
  final String? topicId;
  final String? topicName;
  final bool isCustomExam;
  final String? title;
  final int? durationMinutes;
  final int? elapsedSeconds;
  final DateTime? startedAt;
  final int? totalQuestions;
  final int? lockedExamsCount;
  final int? passingScore;
  final bool isPreview;
  final int? questionLimit;

  const ExamAttempt({
    required this.attemptId,
    required this.examId,
    required this.timeRemainingSeconds,
    required this.questions,
    this.currentQuestionIndex,
    this.status,
    this.subjectId,
    this.subjectName,
    this.year,
    this.gradeLevel,
    this.topicId,
    this.topicName,
    this.isCustomExam = false,
    this.title,
    this.durationMinutes,
    this.elapsedSeconds,
    this.startedAt,
    this.totalQuestions,
    this.lockedExamsCount,
    this.passingScore,
    this.isPreview = false,
    this.questionLimit,
  });

  bool get isPaused => status?.toUpperCase() == 'PAUSED';
  bool get isInProgress => status?.toUpperCase() == 'IN_PROGRESS';

  factory ExamAttempt.fromJson(
    Map<String, dynamic> json, {
    bool isCustomExam = false,
  }) {
    // Extract examId directly or from nested exam object/string
    final examObj = _examMap(json['exam']);
    final filtersObj = _examMap(json['filters']);
    final examId =
        json['examId']?.toString() ??
        examObj?['id']?.toString() ??
        (json['exam'] is String ? json['exam'] as String : null) ??
        '';

    // Parse savedAnswers if present (e.g. from start, resume, or GET detail)
    final rawSavedAnswers = json['savedAnswers'];
    final rawFallbackAnswers =
        json['status']?.toString().toUpperCase() != 'SUBMITTED'
        ? json['answers']
        : null;
    final savedAnswers = rawSavedAnswers is List && rawSavedAnswers.isNotEmpty
        ? rawSavedAnswers
        : (rawFallbackAnswers is List ? rawFallbackAnswers : const []);
    final savedAnswerMap = <String, Map<String, dynamic>>{};
    for (final a in savedAnswers) {
      final aMap = _examMap(a);
      if (aMap != null) {
        final qId = aMap['questionId']?.toString();
        if (qId != null && qId.isNotEmpty) {
          savedAnswerMap[qId] = aMap;
        }
      }
    }

    final rawQuestions = json['questions'];
    final questions = (rawQuestions is List ? rawQuestions : const <dynamic>[])
        .map(_examMap)
        .whereType<Map<String, dynamic>>()
        .map((qMap) {
          final merged = Map<String, dynamic>.from(qMap);
          final qId =
              merged['id']?.toString() ??
              merged['questionId']?.toString() ??
              '';
          if (savedAnswerMap.containsKey(qId)) {
            final saved = savedAnswerMap[qId]!;
            merged['selectedOptionId'] ??= saved['selectedOptionId'];
            if (merged['isFlagged'] == null && saved['isFlagged'] != null) {
              merged['isFlagged'] = saved['isFlagged'];
            }
          }
          return ExamQuestion.fromJson(merged);
        })
        .toList();

    final subjectObj =
        _examMap(json['subject']) ?? _examMap(examObj?['subject']);
    final topicObj = _examMap(json['topic']);

    return ExamAttempt(
      attemptId: json['attemptId']?.toString() ?? json['id']?.toString() ?? '',
      examId: examId,
      timeRemainingSeconds: _examInt(json['timeRemainingSeconds']) ?? 0,
      currentQuestionIndex:
          _examInt(json['currentQuestionIndex']) ??
          _examInt(json['lastQuestionIndex']),
      status: json['status']?.toString(),
      subjectId:
          json['subjectId']?.toString() ??
          subjectObj?['id']?.toString() ??
          examObj?['subjectId']?.toString() ??
          filtersObj?['subjectId']?.toString(),
      subjectName:
          json['subjectName']?.toString() ??
          subjectObj?['name']?.toString() ??
          examObj?['subjectName']?.toString(),
      year: _examInt(json['year'] ?? examObj?['year'] ?? filtersObj?['year']),
      gradeLevel: _examInt(
        json['gradeLevel'] ??
            json['grade'] ??
            examObj?['gradeLevel'] ??
            filtersObj?['gradeLevel'],
      ),
      topicId:
          json['topicId']?.toString() ??
          topicObj?['id']?.toString() ??
          filtersObj?['topicId']?.toString(),
      topicName: json['topicName']?.toString() ?? topicObj?['name']?.toString(),
      questions: questions,
      isCustomExam: isCustomExam || json['filters'] != null,
      title: json['title']?.toString() ?? examObj?['title']?.toString(),
      durationMinutes:
          _examInt(json['durationMinutes']) ??
          _examInt(examObj?['durationMinutes']),
      elapsedSeconds: _examInt(json['elapsedSeconds']),
      startedAt: json['startedAt'] != null
          ? DateTime.tryParse(json['startedAt'].toString())
          : null,
      totalQuestions:
          _examInt(json['totalQuestions']) ??
          _examInt(examObj?['totalQuestions']) ??
          questions.length,
      lockedExamsCount: _examInt(json['lockedExamsCount']),
      passingScore:
          _examInt(json['passingScore']) ?? _examInt(examObj?['passingScore']),
      isPreview: _examBool(json['isPreview']),
      questionLimit: _examInt(json['questionLimit']),
    );
  }
}

/// Typed exception thrown when `POST /national-exams/:examId/start` returns
/// HTTP 403 (`isPurchaseRequired: true`) for a locked PAID exam.
class ExamLockedException implements Exception {
  final String message;
  final double? perExamPrice;
  final double? shortNotesPrice;
  final String currency;

  const ExamLockedException({
    required this.message,
    this.perExamPrice,
    this.shortNotesPrice,
    this.currency = 'ETB',
  });

  @override
  String toString() => message;
}

class AttemptStateResponse {
  final String message;
  final String attemptId;
  final String status;
  final int timeRemainingSeconds;
  final int? elapsedSeconds;
  final int? durationMinutes;
  final DateTime? startedAt;

  const AttemptStateResponse({
    required this.message,
    required this.attemptId,
    required this.status,
    required this.timeRemainingSeconds,
    this.elapsedSeconds,
    this.durationMinutes,
    this.startedAt,
  });

  bool get isPaused => status.toUpperCase() == 'PAUSED';
  bool get isInProgress => status.toUpperCase() == 'IN_PROGRESS';

  factory AttemptStateResponse.fromJson(Map<String, dynamic> json) {
    return AttemptStateResponse(
      message: json['message']?.toString() ?? '',
      attemptId: json['attemptId']?.toString() ?? json['id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'IN_PROGRESS',
      timeRemainingSeconds: _examInt(json['timeRemainingSeconds']) ?? 0,
      elapsedSeconds: _examInt(json['elapsedSeconds']),
      durationMinutes: _examInt(json['durationMinutes']),
      startedAt: json['startedAt'] != null
          ? DateTime.tryParse(json['startedAt'].toString())
          : null,
    );
  }
}

class ExamAnswerSubmission {
  final String questionId;
  final String selectedOptionId;
  final bool isFlagged;

  const ExamAnswerSubmission({
    required this.questionId,
    required this.selectedOptionId,
    this.isFlagged = false,
  });

  /// Payload used only by PUT /national-exams/attempts/{attemptId}/save-progress.
  Map<String, dynamic> toSaveProgressJson() => {
    'questionId': questionId,
    'selectedOptionId': selectedOptionId,
    'textResponse': null,
    'isFlagged': isFlagged,
  };

  /// Payload used only by POST /national-exams/attempts/{attemptId}/submit.
  /// The Postman contract for submission intentionally does not include
  /// progress-only fields such as `isFlagged`.
  Map<String, dynamic> toSubmitJson() => {
    'questionId': questionId,
    'selectedOptionId': selectedOptionId,
    'textResponse': null,
  };
}

class ExamQuestionReviewItem {
  final String questionId;
  final int? order;
  final String questionText;
  final String? imageUrl;
  final String? selectedOptionId;
  final String? selectedOptionText;
  final String? selectedOptionLabel;
  final String? selectedOptionImageUrl;
  final String? correctOptionId;
  final String? correctOptionText;
  final String? correctOptionLabel;
  final String? correctOptionImageUrl;
  final bool isCorrect;

  /// Non-null when the backend explicitly supplied a grading verdict
  /// (e.g. `isCorrect: true/false`, `status: CORRECT/INCORRECT`, or a
  /// matching/mismatching `correctOption`).
  final bool? gradedCorrect;
  final String? explanation;
  final String? explanationImageUrl;
  final String? topicId;
  final String? topicName;
  final String? subjectId;
  final String? subjectName;
  final String? examId;
  final String? examTitle;
  final int? year;
  final int? gradeLevel;

  const ExamQuestionReviewItem({
    required this.questionId,
    this.order,
    required this.questionText,
    this.imageUrl,
    this.selectedOptionId,
    this.selectedOptionText,
    this.selectedOptionLabel,
    this.selectedOptionImageUrl,
    this.correctOptionId,
    this.correctOptionText,
    this.correctOptionLabel,
    this.correctOptionImageUrl,
    required this.isCorrect,
    this.gradedCorrect,
    this.explanation,
    this.explanationImageUrl,
    this.topicId,
    this.topicName,
    this.subjectId,
    this.subjectName,
    this.examId,
    this.examTitle,
    this.year,
    this.gradeLevel,
  });

  factory ExamQuestionReviewItem.fromJson(Map<String, dynamic> json) {
    final qObj = _examMap(json['question']);

    final questionId =
        _examString(json['questionId']) ??
        _examString(qObj?['id']) ??
        _examString(json['id']) ??
        '';

    final order = _examInt(json['order']) ?? _examInt(qObj?['order']);

    final questionText =
        _examString(json['questionText']) ??
        _examString(qObj?['text']) ??
        _examString(qObj?['prompt']) ??
        _examString(json['text']) ??
        _examString(json['prompt']) ??
        '';

    final imageUrl =
        _examString(json['resourceUrl']) ??
        _examString(json['imageUrl']) ??
        _examString(json['image']) ??
        _examString(qObj?['resourceUrl']) ??
        _examString(qObj?['imageUrl']) ??
        _examString(qObj?['image']);

    String? selectedOptId =
        _examString(json['selectedOptionId']) ??
        _examString(json['userOptionId']);
    String? selectedOptText =
        _examString(json['selectedOptionText']) ??
        _examString(json['userOptionText']);
    String? selectedOptLabel =
        _examString(json['selectedOptionLabel']) ??
        _examString(json['userOptionLabel']);
    String? selectedOptImageUrl =
        _examString(json['selectedOptionImageUrl']) ??
        _examString(json['userOptionImageUrl']);

    // Check userAnswer / studentAnswer / selectedOption / userOption object (OpenAPI contract)
    final uaMap = _examMap(json['userAnswer']);
    final saMap = _examMap(json['studentAnswer']);
    final soMap = _examMap(json['selectedOption']);
    final uoMap = _examMap(json['userOption']);
    if (uaMap != null) {
      selectedOptId ??=
          _examString(uaMap['selectedOptionId']) ??
          _examString(uaMap['optionId']) ??
          _examString(uaMap['id']);
      selectedOptText ??=
          _examString(uaMap['selectedOptionText']) ??
          _examString(uaMap['text']) ??
          _examString(uaMap['textResponse']);
      selectedOptLabel ??= _examString(uaMap['label']);
      selectedOptImageUrl ??= _examImageUrl(uaMap);
    }
    if (saMap != null) {
      selectedOptId ??=
          _examString(saMap['selectedOptionId']) ??
          _examString(saMap['optionId']) ??
          _examString(saMap['id']);
      selectedOptText ??=
          _examString(saMap['selectedOptionText']) ??
          _examString(saMap['text']) ??
          _examString(saMap['textResponse']);
      selectedOptLabel ??= _examString(saMap['label']);
      selectedOptImageUrl ??= _examImageUrl(saMap);
    }
    if (soMap != null) {
      selectedOptId ??=
          _examString(soMap['id']) ?? _examString(soMap['optionId']);
      selectedOptText ??= _examString(soMap['text']);
      selectedOptLabel ??= _examString(soMap['label']);
      selectedOptImageUrl ??= _examImageUrl(soMap);
    }
    if (uoMap != null) {
      selectedOptId ??=
          _examString(uoMap['id']) ?? _examString(uoMap['optionId']);
      selectedOptText ??= _examString(uoMap['text']);
      selectedOptLabel ??= _examString(uoMap['label']);
      selectedOptImageUrl ??= _examImageUrl(uoMap);
    }

    String? correctOptId =
        _examString(json['correctOptionId']) ??
        _examString(json['correctAnswerId']) ??
        _examString(json['rightOptionId']) ??
        _examString(qObj?['correctOptionId']) ??
        _examString(qObj?['correctAnswerId']) ??
        _examString(qObj?['rightOptionId']);
    String? correctOptText =
        _examString(json['correctOptionText']) ??
        _examString(json['correctAnswerText']) ??
        _examString(json['correctAnswer']) ??
        _examString(json['answer']) ??
        _examString(json['correct_answer']) ??
        _examString(qObj?['correctOptionText']) ??
        _examString(qObj?['correctAnswerText']) ??
        _examString(qObj?['correctAnswer']);
    String? correctOptLabel =
        _examString(json['correctOptionLabel']) ??
        _examString(qObj?['correctOptionLabel']);
    String? correctOptImageUrl =
        _examString(json['correctOptionImageUrl']) ??
        _examString(json['correctAnswerImageUrl']) ??
        _examString(qObj?['correctOptionImageUrl']);

    // Check correctAnswer / correctOption / answer objects (OpenAPI contract)
    final caMap =
        _examMap(json['correctAnswer']) ?? _examMap(qObj?['correctAnswer']);
    if (caMap != null) {
      correctOptId ??=
          _examString(caMap['optionId']) ?? _examString(caMap['id']);
      correctOptText ??=
          _examString(caMap['text']) ?? _examString(caMap['correctAnswer']);
      correctOptLabel ??= _examString(caMap['label']);
      correctOptImageUrl ??= _examImageUrl(caMap);
    }

    final coMap =
        _examMap(json['correctOption']) ?? _examMap(qObj?['correctOption']);
    if (coMap != null) {
      correctOptId ??=
          _examString(coMap['id']) ?? _examString(coMap['optionId']);
      correctOptText ??= _examString(coMap['text']);
      correctOptLabel ??= _examString(coMap['label']);
      correctOptImageUrl ??= _examImageUrl(coMap);
    } else {
      correctOptText ??=
          _examString(json['correctOption']) ??
          _examString(qObj?['correctOption']);
    }

    final rawCorrectIds = json['correctOptionIds'] ?? qObj?['correctOptionIds'];
    if (correctOptId == null &&
        rawCorrectIds is List &&
        rawCorrectIds.isNotEmpty) {
      correctOptId = _examString(rawCorrectIds.first);
    }

    // Inspect nested options array if present (in json or in qObj)
    final rawOptions = (json['options'] ?? qObj?['options']);
    if (rawOptions is List) {
      for (final opt in rawOptions) {
        final optMap = _examMap(opt);
        if (optMap != null) {
          final optId =
              _examString(optMap['id']) ?? _examString(optMap['optionId']);
          final optText =
              _examString(optMap['text']) ?? _examString(optMap['optionText']);
          final optLabel = _examString(optMap['label']);
          final optImageUrl = _examImageUrl(optMap);
          final optIsCorrect =
              _examNullableBool(
                optMap['isCorrect'] ??
                    optMap['correct'] ??
                    optMap['is_correct'] ??
                    optMap['isRight'],
              ) ==
              true;

          if (optIsCorrect || (correctOptId != null && optId == correctOptId)) {
            correctOptId ??= optId;
            correctOptText ??= optText;
            correctOptLabel ??= optLabel;
            correctOptImageUrl ??= optImageUrl;
          }
          if (selectedOptId != null && optId == selectedOptId) {
            selectedOptText ??= optText;
            selectedOptLabel ??= optLabel;
            selectedOptImageUrl ??= optImageUrl;
          }
        }
      }
    }

    // Robust evaluation of correctness across all possible API conventions
    final gradingMap = _examMap(json['grading']);
    final dynamic rawCorrect =
        json['isCorrect'] ??
        json['wasCorrect'] ??
        json['is_correct'] ??
        json['correct'] ??
        json['isAnswerCorrect'] ??
        saMap?['isCorrect'] ??
        saMap?['wasCorrect'] ??
        saMap?['is_correct'] ??
        uaMap?['isCorrect'] ??
        uaMap?['wasCorrect'] ??
        uaMap?['is_correct'] ??
        gradingMap?['isCorrect'] ??
        qObj?['isCorrect'] ??
        qObj?['wasCorrect'] ??
        qObj?['is_correct'] ??
        qObj?['correct'];

    bool? explicitCorrect = _examNullableBool(rawCorrect);

    if (explicitCorrect == null) {
      final status = (json['status'] ?? qObj?['status'])
          ?.toString()
          .toUpperCase();
      if (status == 'CORRECT' || status == 'RIGHT' || status == 'PASSED') {
        explicitCorrect = true;
      } else if (status == 'INCORRECT' ||
          status == 'WRONG' ||
          status == 'FAILED') {
        explicitCorrect = false;
      }
    }

    if (explicitCorrect == null) {
      final scoreVal =
          json['score'] ??
          json['points'] ??
          json['earnedPoints'] ??
          qObj?['score'];
      if (scoreVal is num) {
        explicitCorrect = scoreVal > 0;
      }
    }

    bool isCorrect = explicitCorrect ?? false;

    // If selected and correct match by ID, label, or text
    if (!isCorrect) {
      if (selectedOptId != null &&
          correctOptId != null &&
          selectedOptId.isNotEmpty &&
          selectedOptId == correctOptId) {
        isCorrect = true;
        explicitCorrect = true;
      } else if (selectedOptLabel != null &&
          correctOptLabel != null &&
          selectedOptLabel.isNotEmpty &&
          selectedOptLabel.toUpperCase() == correctOptLabel.toUpperCase()) {
        isCorrect = true;
        explicitCorrect = true;
      } else if (selectedOptText != null &&
          correctOptText != null &&
          selectedOptText.trim().isNotEmpty &&
          selectedOptText.trim().toLowerCase() ==
              correctOptText.trim().toLowerCase()) {
        isCorrect = true;
        explicitCorrect = true;
      }
    }

    // When verified correct, ensure correct option fields carry over the selected option info
    if (isCorrect) {
      correctOptId ??= selectedOptId;
      correctOptText =
          (correctOptText != null && correctOptText.trim().isNotEmpty)
          ? correctOptText
          : selectedOptText;
      correctOptLabel = (correctOptLabel != null && correctOptLabel.isNotEmpty)
          ? correctOptLabel
          : selectedOptLabel;
      correctOptImageUrl ??= selectedOptImageUrl;
    }

    final topicObj = _examMap(json['topic']) ?? _examMap(qObj?['topic']);
    final examObj = _examMap(json['exam']) ?? _examMap(qObj?['exam']);
    final subjectObj =
        _examMap(json['subject']) ??
        _examMap(qObj?['subject']) ??
        _examMap(examObj?['subject']);

    return ExamQuestionReviewItem(
      questionId: questionId,
      order: order,
      questionText: questionText,
      imageUrl: imageUrl,
      selectedOptionId: selectedOptId,
      selectedOptionText: selectedOptText,
      selectedOptionLabel: selectedOptLabel,
      selectedOptionImageUrl: selectedOptImageUrl,
      correctOptionId: correctOptId,
      correctOptionText: correctOptText,
      correctOptionLabel: correctOptLabel,
      correctOptionImageUrl: correctOptImageUrl,
      isCorrect: isCorrect,
      gradedCorrect: explicitCorrect,
      explanation:
          _examString(json['explanation']) ?? _examString(qObj?['explanation']),
      explanationImageUrl:
          _examString(json['explanationImageUrl']) ??
          _examString(qObj?['explanationImageUrl']),
      topicId:
          _examString(json['topicId']) ??
          _examString(qObj?['topicId']) ??
          _examString(topicObj?['id']),
      topicName:
          _examString(json['topicName']) ??
          _examString(qObj?['topicName']) ??
          _examString(topicObj?['name']),
      subjectId:
          _examString(json['subjectId']) ??
          _examString(qObj?['subjectId']) ??
          _examString(subjectObj?['id']) ??
          _examString(examObj?['subjectId']),
      subjectName:
          _examString(json['subjectName']) ??
          _examString(qObj?['subjectName']) ??
          _examString(subjectObj?['name']) ??
          _examString(examObj?['subjectName']),
      examId:
          _examString(json['examId']) ??
          _examString(qObj?['examId']) ??
          _examString(examObj?['id']),
      examTitle:
          _examString(json['examTitle']) ?? _examString(examObj?['title']),
      year: _examInt(json['year'] ?? qObj?['year'] ?? examObj?['year']),
      gradeLevel: _examInt(
        json['gradeLevel'] ??
            json['grade'] ??
            qObj?['gradeLevel'] ??
            examObj?['gradeLevel'],
      ),
    );
  }
}

class ExamResultReview {
  final String attemptId;
  final String? examId;
  final String? examTitle;
  final String? category;
  final int score;
  final int totalQuestions;
  final double accuracy;
  final int timeSpentSeconds;
  final int? totalDurationSeconds;
  final bool? passed;
  final int? correctAnswers;
  final int? incorrectAnswers;
  final int? maxScore;
  final DateTime? startedAt;
  final DateTime? submittedAt;
  final List<ExamQuestionReviewItem> questions;
  final String? subjectId;
  final String? subjectName;
  final int? year;
  final int? gradeLevel;
  final String? topicId;
  final String? topicName;

  const ExamResultReview({
    required this.attemptId,
    this.examId,
    this.examTitle,
    this.category,
    required this.score,
    required this.totalQuestions,
    required this.accuracy,
    required this.timeSpentSeconds,
    this.totalDurationSeconds,
    this.passed,
    this.correctAnswers,
    this.incorrectAnswers,
    this.maxScore,
    this.startedAt,
    this.submittedAt,
    this.questions = const [],
    this.subjectId,
    this.subjectName,
    this.year,
    this.gradeLevel,
    this.topicId,
    this.topicName,
  });

  factory ExamResultReview.fromJson(Map<String, dynamic> json) {
    final target =
        _examMap(json['data']) ??
        _examMap(json['attempt']) ??
        _examMap(json['result']) ??
        json;

    List<dynamic> rawQuestions = const [];
    final listCandidates = <dynamic>[
      target['questions'],
      target['questionBreakdown'],
      target['breakdown'],
      target['answers'],
      target['results'],
      target['review'],
      target['items'],
      target['gradedAnswers'],
      json['questions'],
      json['questionBreakdown'],
      json['answers'],
      json['results'],
      json['review'],
    ];
    for (final candidate in listCandidates) {
      if (candidate is List && candidate.isNotEmpty) {
        rawQuestions = candidate;
        break;
      }
    }

    final parsedQuestions = rawQuestions
        .map(_examMap)
        .whereType<Map<String, dynamic>>()
        .map(ExamQuestionReviewItem.fromJson)
        .toList();

    final examMap = _examMap(target['exam']) ?? _examMap(json['exam']);
    final subjectMap = _examMap(examMap?['subject']);

    final examId =
        _examString(target['examId']) ??
        _examString(examMap?['id']) ??
        _examString(json['examId']);

    final examTitle =
        _examString(target['examTitle']) ??
        _examString(target['title']) ??
        _examString(examMap?['title']) ??
        _examString(json['title']);

    final category =
        _examString(target['category']) ??
        _examString(target['subject']) ??
        _examString(subjectMap?['name']) ??
        _examString(json['category']);

    final correctAnswers =
        _examInt(target['correctAnswers']) ?? _examInt(json['correctAnswers']);
    final incorrectAnswers =
        _examInt(target['incorrectAnswers']) ??
        _examInt(json['incorrectAnswers']);
    final maxScore = _examInt(target['maxScore']) ?? _examInt(json['maxScore']);

    final score =
        _examInt(target['score']) ??
        _examInt(json['score']) ??
        correctAnswers ??
        0;

    final totalQuestions =
        _examInt(target['totalQuestions']) ??
        _examInt(json['totalQuestions']) ??
        maxScore ??
        (parsedQuestions.isNotEmpty ? parsedQuestions.length : 0);

    double accuracy =
        _examDouble(target['accuracy']) ??
        _examDouble(target['accuracyPercentage']) ??
        _examDouble(json['accuracy']) ??
        _examDouble(json['accuracyPercentage']) ??
        0.0;
    if (accuracy == 0.0 && totalQuestions > 0 && score > 0) {
      accuracy = (score / totalQuestions) * 100.0;
    }

    final passed =
        _examNullableBool(target['passed']) ??
        _examNullableBool(json['passed']);

    final startedAtStr =
        _examString(target['startedAt']) ?? _examString(json['startedAt']);
    final startedAt = startedAtStr != null
        ? DateTime.tryParse(startedAtStr)
        : null;

    final submittedAtStr =
        _examString(target['submittedAt']) ?? _examString(json['submittedAt']);
    final submittedAt = submittedAtStr != null
        ? DateTime.tryParse(submittedAtStr)
        : null;

    final examObj = _examMap(target['exam']) ?? _examMap(json['exam']);
    final subjectObj =
        _examMap(target['subject']) ??
        _examMap(json['subject']) ??
        _examMap(examObj?['subject']);
    final topicObj = _examMap(target['topic']) ?? _examMap(json['topic']);

    final rawSubjectStr =
        _examString(target['subject']) ??
        _examString(target['subjectName']) ??
        _examString(subjectObj?['name']);

    return ExamResultReview(
      attemptId:
          _examString(target['attemptId']) ??
          _examString(target['id']) ??
          _examString(json['attemptId']) ??
          '',
      examId: examId,
      examTitle: examTitle ?? _examString(examObj?['title']),
      category: category ?? rawSubjectStr,
      score: score,
      totalQuestions: totalQuestions,
      accuracy: accuracy,
      timeSpentSeconds:
          _examInt(target['timeSpentSeconds']) ??
          _examInt(json['timeSpentSeconds']) ??
          0,
      totalDurationSeconds:
          _examInt(target['totalDurationSeconds']) ??
          _examInt(target['durationSeconds']),
      passed: passed,
      correctAnswers: correctAnswers,
      incorrectAnswers: incorrectAnswers,
      maxScore: maxScore,
      startedAt: startedAt,
      submittedAt: submittedAt,
      questions: parsedQuestions,
      subjectId:
          _examString(target['subjectId']) ??
          _examString(subjectObj?['id']) ??
          _examString(examObj?['subjectId']),
      subjectName: rawSubjectStr,
      year: _examInt(target['year'] ?? examObj?['year']),
      gradeLevel: _examInt(
        target['gradeLevel'] ?? target['grade'] ?? examObj?['gradeLevel'],
      ),
      topicId: _examString(target['topicId']) ?? _examString(topicObj?['id']),
      topicName:
          _examString(target['topicName']) ?? _examString(topicObj?['name']),
    );
  }

  ExamResultReview copyWith({
    String? attemptId,
    String? examId,
    String? examTitle,
    String? category,
    int? score,
    int? totalQuestions,
    double? accuracy,
    int? timeSpentSeconds,
    int? totalDurationSeconds,
    bool? passed,
    int? correctAnswers,
    int? incorrectAnswers,
    int? maxScore,
    DateTime? startedAt,
    DateTime? submittedAt,
    List<ExamQuestionReviewItem>? questions,
    String? subjectId,
    String? subjectName,
    int? year,
    int? gradeLevel,
    String? topicId,
    String? topicName,
  }) {
    return ExamResultReview(
      attemptId: attemptId ?? this.attemptId,
      examId: examId ?? this.examId,
      examTitle: examTitle ?? this.examTitle,
      category: category ?? this.category,
      score: score ?? this.score,
      totalQuestions: totalQuestions ?? this.totalQuestions,
      accuracy: accuracy ?? this.accuracy,
      timeSpentSeconds: timeSpentSeconds ?? this.timeSpentSeconds,
      totalDurationSeconds: totalDurationSeconds ?? this.totalDurationSeconds,
      passed: passed ?? this.passed,
      correctAnswers: correctAnswers ?? this.correctAnswers,
      incorrectAnswers: incorrectAnswers ?? this.incorrectAnswers,
      maxScore: maxScore ?? this.maxScore,
      startedAt: startedAt ?? this.startedAt,
      submittedAt: submittedAt ?? this.submittedAt,
      questions: questions ?? this.questions,
      subjectId: subjectId ?? this.subjectId,
      subjectName: subjectName ?? this.subjectName,
      year: year ?? this.year,
      gradeLevel: gradeLevel ?? this.gradeLevel,
      topicId: topicId ?? this.topicId,
      topicName: topicName ?? this.topicName,
    );
  }
}
