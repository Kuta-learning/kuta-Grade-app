// Models representing National Exam papers, attempts, questions, and grading results.

import 'content_access.dart';
import 'curriculum_topic.dart';

int? _examInt(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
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

class ExamOption {
  final String id;
  final String text;
  final String? label; // A, B, C, D

  const ExamOption({required this.id, required this.text, this.label});

  factory ExamOption.fromJson(Map<String, dynamic> json) {
    return ExamOption(
      id: json['id']?.toString() ?? '',
      text: json['text']?.toString() ?? json['optionText']?.toString() ?? '',
      label: json['label']?.toString(),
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

    // Parse savedAnswers if present (e.g. from resume or start)
    final savedAnswers = (json['savedAnswers'] as List<dynamic>?) ?? const [];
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

class AttemptStateResponse {
  final String message;
  final String attemptId;
  final String status;
  final int timeRemainingSeconds;

  const AttemptStateResponse({
    required this.message,
    required this.attemptId,
    required this.status,
    required this.timeRemainingSeconds,
  });

  bool get isPaused => status.toUpperCase() == 'PAUSED';
  bool get isInProgress => status.toUpperCase() == 'IN_PROGRESS';

  factory AttemptStateResponse.fromJson(Map<String, dynamic> json) {
    return AttemptStateResponse(
      message: json['message']?.toString() ?? '',
      attemptId: json['attemptId']?.toString() ?? json['id']?.toString() ?? '',
      status: json['status']?.toString() ?? 'IN_PROGRESS',
      timeRemainingSeconds: _examInt(json['timeRemainingSeconds']) ?? 0,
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
  final String? correctOptionId;
  final String? correctOptionText;
  final String? correctOptionLabel;
  final bool isCorrect;
  final String? explanation;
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
    this.correctOptionId,
    this.correctOptionText,
    this.correctOptionLabel,
    required this.isCorrect,
    this.explanation,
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
    final qRaw = json['question'];
    final Map<String, dynamic>? qObj = qRaw is Map
        ? (qRaw is Map<String, dynamic>
              ? qRaw
              : qRaw.map((k, v) => MapEntry(k.toString(), v)))
        : null;

    final questionId =
        json['questionId'] as String? ??
        qObj?['id'] as String? ??
        json['id'] as String? ??
        '';

    final order = json['order'] as int? ?? qObj?['order'] as int?;

    final questionText =
        json['questionText'] as String? ??
        qObj?['text'] as String? ??
        qObj?['prompt'] as String? ??
        json['text'] as String? ??
        json['prompt'] as String? ??
        '';

    final imageUrl =
        json['resourceUrl'] as String? ??
        json['imageUrl'] as String? ??
        json['image'] as String? ??
        qObj?['resourceUrl'] as String? ??
        qObj?['imageUrl'] as String? ??
        qObj?['image'] as String?;

    String? selectedOptId =
        json['selectedOptionId'] as String? ?? json['userOptionId'] as String?;
    String? selectedOptText =
        json['selectedOptionText'] as String? ??
        json['userOptionText'] as String?;
    String? selectedOptLabel =
        json['selectedOptionLabel'] as String? ??
        json['userOptionLabel'] as String?;

    // Check userAnswer object (OpenAPI contract)
    if (json['userAnswer'] is Map) {
      final uaRaw = json['userAnswer'] as Map;
      final ua = uaRaw is Map<String, dynamic>
          ? uaRaw
          : uaRaw.map((k, v) => MapEntry(k.toString(), v));
      selectedOptId ??=
          ua['selectedOptionId'] as String? ?? ua['id'] as String?;
      selectedOptText ??=
          ua['selectedOptionText'] as String? ?? ua['text'] as String?;
      selectedOptLabel ??= ua['label'] as String?;
    } else if (json['selectedOption'] is Map) {
      final soRaw = json['selectedOption'] as Map;
      final so = soRaw is Map<String, dynamic>
          ? soRaw
          : soRaw.map((k, v) => MapEntry(k.toString(), v));
      selectedOptId ??= so['id'] as String?;
      selectedOptText ??= so['text'] as String?;
      selectedOptLabel ??= so['label'] as String?;
    } else if (json['userOption'] is Map) {
      final uoRaw = json['userOption'] as Map;
      final uo = uoRaw is Map<String, dynamic>
          ? uoRaw
          : uoRaw.map((k, v) => MapEntry(k.toString(), v));
      selectedOptId ??= uo['id'] as String?;
      selectedOptText ??= uo['text'] as String?;
      selectedOptLabel ??= uo['label'] as String?;
    }

    String? correctOptId =
        json['correctOptionId'] as String? ??
        qObj?['correctOptionId'] as String?;
    String? correctOptText =
        json['correctOptionText'] as String? ??
        json['correctAnswer'] as String? ??
        json['answer'] as String? ??
        json['correct_answer'] as String?;
    String? correctOptLabel = json['correctOptionLabel'] as String?;

    // Check correctAnswer object (OpenAPI contract)
    if (json['correctAnswer'] is Map) {
      final caRaw = json['correctAnswer'] as Map;
      final ca = caRaw is Map<String, dynamic>
          ? caRaw
          : caRaw.map((k, v) => MapEntry(k.toString(), v));
      correctOptId ??= ca['optionId'] as String? ?? ca['id'] as String?;
      correctOptText ??=
          ca['text'] as String? ?? ca['correctAnswer'] as String?;
      correctOptLabel ??= ca['label'] as String?;
    } else if (json['correctAnswer'] is String) {
      correctOptText ??= json['correctAnswer'] as String;
    } else if (json['answer'] is String) {
      correctOptText ??= json['answer'] as String;
    }

    if (json['correctOption'] is Map) {
      final coRaw = json['correctOption'] as Map;
      final co = coRaw is Map<String, dynamic>
          ? coRaw
          : coRaw.map((k, v) => MapEntry(k.toString(), v));
      correctOptId ??= co['id'] as String?;
      correctOptText ??= co['text'] as String?;
      correctOptLabel ??= co['label'] as String?;
    } else if (json['correctOption'] is String) {
      correctOptText ??= json['correctOption'] as String;
    }

    if (correctOptId == null &&
        json['correctOptionIds'] is List &&
        (json['correctOptionIds'] as List).isNotEmpty) {
      correctOptId = (json['correctOptionIds'] as List).first?.toString();
    }

    // Inspect nested options array if present (in json or in qObj)
    final rawOptions = (json['options'] ?? qObj?['options']);
    if (rawOptions is List) {
      for (final opt in rawOptions) {
        if (opt is Map) {
          final optMap = opt is Map<String, dynamic>
              ? opt
              : opt.map((k, v) => MapEntry(k.toString(), v));
          final optId = optMap['id'] as String?;
          final optText = optMap['text'] as String?;
          final optLabel = optMap['label'] as String?;
          final optIsCorrect = optMap['isCorrect'] == true;

          if (optIsCorrect || (correctOptId != null && optId == correctOptId)) {
            correctOptId ??= optId;
            correctOptText ??= optText;
            correctOptLabel ??= optLabel;
          }
          if (selectedOptId != null && optId == selectedOptId) {
            selectedOptText ??= optText;
            selectedOptLabel ??= optLabel;
          }
        }
      }
    }

    // Robust evaluation of correctness across all possible API conventions
    final dynamic rawCorrect =
        json['isCorrect'] ??
        json['wasCorrect'] ??
        json['is_correct'] ??
        json['correct'] ??
        json['isAnswerCorrect'] ??
        qObj?['isCorrect'] ??
        qObj?['wasCorrect'] ??
        qObj?['is_correct'] ??
        qObj?['correct'];

    bool isCorrect = false;
    if (rawCorrect is bool) {
      isCorrect = rawCorrect;
    } else if (rawCorrect is num) {
      isCorrect = rawCorrect > 0;
    } else if (rawCorrect is String) {
      final s = rawCorrect.trim().toLowerCase();
      isCorrect =
          (s == 'true' ||
          s == '1' ||
          s == 'correct' ||
          s == 'right' ||
          s == 'passed');
    }

    if (!isCorrect) {
      final status = (json['status'] ?? qObj?['status'])
          ?.toString()
          .toUpperCase();
      if (status == 'CORRECT' || status == 'RIGHT' || status == 'PASSED') {
        isCorrect = true;
      }
    }

    if (!isCorrect) {
      final scoreVal =
          json['score'] ??
          json['points'] ??
          json['earnedPoints'] ??
          qObj?['score'];
      if (scoreVal is num && scoreVal > 0) {
        isCorrect = true;
      }
    }

    // If selected and correct match by ID, label, or text
    if (!isCorrect) {
      if (selectedOptId != null &&
          correctOptId != null &&
          selectedOptId.isNotEmpty &&
          selectedOptId == correctOptId) {
        isCorrect = true;
      } else if (selectedOptLabel != null &&
          correctOptLabel != null &&
          selectedOptLabel.isNotEmpty &&
          selectedOptLabel.toUpperCase() == correctOptLabel.toUpperCase()) {
        isCorrect = true;
      } else if (selectedOptText != null &&
          correctOptText != null &&
          selectedOptText.trim().isNotEmpty &&
          selectedOptText.trim().toLowerCase() ==
              correctOptText.trim().toLowerCase()) {
        isCorrect = true;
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
      correctOptionId: correctOptId,
      correctOptionText: correctOptText,
      correctOptionLabel: correctOptLabel,
      isCorrect: isCorrect,
      explanation:
          json['explanation'] as String? ?? qObj?['explanation'] as String?,
      topicId:
          json['topicId']?.toString() ??
          qObj?['topicId']?.toString() ??
          topicObj?['id']?.toString(),
      topicName:
          json['topicName']?.toString() ??
          qObj?['topicName']?.toString() ??
          topicObj?['name']?.toString(),
      subjectId:
          json['subjectId']?.toString() ??
          qObj?['subjectId']?.toString() ??
          subjectObj?['id']?.toString() ??
          examObj?['subjectId']?.toString(),
      subjectName:
          json['subjectName']?.toString() ??
          qObj?['subjectName']?.toString() ??
          subjectObj?['name']?.toString() ??
          examObj?['subjectName']?.toString(),
      examId:
          json['examId']?.toString() ??
          qObj?['examId']?.toString() ??
          examObj?['id']?.toString(),
      examTitle: json['examTitle']?.toString() ?? examObj?['title']?.toString(),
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
    Map<String, dynamic> target = json;
    if (json['data'] is Map) {
      final m = json['data'] as Map;
      target = m is Map<String, dynamic>
          ? m
          : m.map((k, v) => MapEntry(k.toString(), v));
    } else if (json['attempt'] is Map) {
      final m = json['attempt'] as Map;
      target = m is Map<String, dynamic>
          ? m
          : m.map((k, v) => MapEntry(k.toString(), v));
    } else if (json['result'] is Map) {
      final m = json['result'] as Map;
      target = m is Map<String, dynamic>
          ? m
          : m.map((k, v) => MapEntry(k.toString(), v));
    }

    final rawQuestions =
        (target['questions'] ??
                target['questionBreakdown'] ??
                target['breakdown'] ??
                target['answers'] ??
                target['results'] ??
                target['review'] ??
                target['items'] ??
                target['gradedAnswers'] ??
                json['questions'] ??
                json['results'] ??
                json['review'])
            as List<dynamic>? ??
        [];

    final parsedQuestions = rawQuestions
        .whereType<Map>()
        .map(
          (q) => ExamQuestionReviewItem.fromJson(
            q is Map<String, dynamic>
                ? q
                : q.map((k, v) => MapEntry(k.toString(), v)),
          ),
        )
        .toList();

    final examMap = target['exam'] is Map
        ? target['exam'] as Map
        : (json['exam'] is Map ? json['exam'] as Map : null);
    final subjectMap = examMap?['subject'] is Map
        ? examMap!['subject'] as Map
        : null;

    final examId =
        target['examId'] as String? ??
        examMap?['id'] as String? ??
        json['examId'] as String?;

    final examTitle =
        target['examTitle'] as String? ??
        target['title'] as String? ??
        examMap?['title'] as String? ??
        json['title'] as String?;

    final category =
        target['category'] as String? ??
        (target['subject'] is String ? target['subject'] as String : null) ??
        subjectMap?['name'] as String? ??
        json['category'] as String?;

    final correctAnswers =
        target['correctAnswers'] as int? ?? json['correctAnswers'] as int?;
    final incorrectAnswers =
        target['incorrectAnswers'] as int? ?? json['incorrectAnswers'] as int?;
    final maxScore = target['maxScore'] as int? ?? json['maxScore'] as int?;

    final score = target['score'] as int? ?? correctAnswers ?? 0;

    final totalQuestions =
        target['totalQuestions'] as int? ??
        maxScore ??
        (parsedQuestions.isNotEmpty ? parsedQuestions.length : 0);

    double accuracy =
        (target['accuracy'] as num?)?.toDouble() ??
        (target['accuracyPercentage'] as num?)?.toDouble() ??
        (json['accuracy'] as num?)?.toDouble() ??
        (json['accuracyPercentage'] as num?)?.toDouble() ??
        0.0;
    if (accuracy == 0.0 && totalQuestions > 0 && score > 0) {
      accuracy = (score / totalQuestions) * 100.0;
    }

    final passed = target['passed'] as bool? ?? json['passed'] as bool?;

    final startedAt = target['startedAt'] != null
        ? DateTime.tryParse(target['startedAt'] as String)
        : (json['startedAt'] != null
              ? DateTime.tryParse(json['startedAt'] as String)
              : null);

    final submittedAt = target['submittedAt'] != null
        ? DateTime.tryParse(target['submittedAt'] as String)
        : (json['submittedAt'] != null
              ? DateTime.tryParse(json['submittedAt'] as String)
              : null);

    final examObj = _examMap(target['exam']) ?? _examMap(json['exam']);
    final subjectObj =
        _examMap(target['subject']) ??
        _examMap(json['subject']) ??
        _examMap(examObj?['subject']);
    final topicObj = _examMap(target['topic']) ?? _examMap(json['topic']);

    final rawSubjectStr = target['subject'] is String
        ? target['subject'] as String
        : (target['subjectName']?.toString() ??
              subjectObj?['name']?.toString());

    return ExamResultReview(
      attemptId:
          target['attemptId'] as String? ??
          target['id'] as String? ??
          json['attemptId'] as String? ??
          '',
      examId: examId,
      examTitle: examTitle ?? examObj?['title']?.toString(),
      category: category ?? rawSubjectStr,
      score: score,
      totalQuestions: totalQuestions,
      accuracy: accuracy,
      timeSpentSeconds: target['timeSpentSeconds'] as int? ?? 0,
      totalDurationSeconds:
          target['totalDurationSeconds'] as int? ??
          target['durationSeconds'] as int?,
      passed: passed,
      correctAnswers: correctAnswers,
      incorrectAnswers: incorrectAnswers,
      maxScore: maxScore,
      startedAt: startedAt,
      submittedAt: submittedAt,
      questions: parsedQuestions,
      subjectId:
          target['subjectId']?.toString() ??
          subjectObj?['id']?.toString() ??
          examObj?['subjectId']?.toString(),
      subjectName: rawSubjectStr,
      year: _examInt(target['year'] ?? examObj?['year']),
      gradeLevel: _examInt(
        target['gradeLevel'] ?? target['grade'] ?? examObj?['gradeLevel'],
      ),
      topicId: target['topicId']?.toString() ?? topicObj?['id']?.toString(),
      topicName:
          target['topicName']?.toString() ?? topicObj?['name']?.toString(),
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
