// Models representing National Exam papers, attempts, questions, and grading results.

import 'content_access.dart';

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
  submitted;

  static ExamUserStatus fromString(String? status) {
    switch (status?.toUpperCase()) {
      case 'IN_PROGRESS':
        return ExamUserStatus.inProgress;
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
  final int? durationMinutes;
  final int? totalQuestions;
  final ExamUserStatus userStatus;
  final int? latestScore;
  final String? attemptId;
  final ContentAccess access;

  const ExamPaperItem({
    required this.id,
    required this.title,
    required this.year,
    required this.durationMinutes,
    required this.totalQuestions,
    required this.userStatus,
    this.latestScore,
    this.attemptId,
    this.access = const ContentAccess.free(),
  });

  factory ExamPaperItem.fromJson(Map<String, dynamic> json) {
    return ExamPaperItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? json['name']?.toString() ?? '',
      year: _examInt(json['year']),
      durationMinutes: _examInt(json['durationMinutes']),
      totalQuestions: _examInt(json['totalQuestions']),
      userStatus: ExamUserStatus.fromString(
        json['userStatus']?.toString() ?? json['status']?.toString(),
      ),
      latestScore: _examInt(json['latestScore']),
      attemptId: json['attemptId']?.toString(),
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

  const ExamQuestion({
    required this.id,
    required this.order,
    required this.text,
    this.imageUrl,
    required this.options,
    this.selectedOptionId,
    this.isFlagged = false,
  });

  factory ExamQuestion.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    return ExamQuestion(
      id: json['id']?.toString() ?? json['questionId']?.toString() ?? '',
      order: _examInt(json['order']),
      text:
          json['text']?.toString() ??
          json['questionText']?.toString() ??
          json['prompt']?.toString() ??
          '',
      imageUrl: json['imageUrl']?.toString(),
      options: (rawOptions is List ? rawOptions : const <dynamic>[])
          .map(_examMap)
          .whereType<Map<String, dynamic>>()
          .map(ExamOption.fromJson)
          .toList(),
      selectedOptionId: json['selectedOptionId']?.toString(),
      isFlagged: _examBool(json['isFlagged']),
    );
  }
}

class ExamAttempt {
  final String attemptId;
  final String examId;
  final int timeRemainingSeconds;
  final List<ExamQuestion> questions;
  final int? currentQuestionIndex;

  const ExamAttempt({
    required this.attemptId,
    required this.examId,
    required this.timeRemainingSeconds,
    required this.questions,
    this.currentQuestionIndex,
  });

  factory ExamAttempt.fromJson(Map<String, dynamic> json) {
    final rawQuestions = json['questions'];
    return ExamAttempt(
      attemptId: json['attemptId']?.toString() ?? json['id']?.toString() ?? '',
      examId: json['examId']?.toString() ?? json['exam']?.toString() ?? '',
      timeRemainingSeconds: _examInt(json['timeRemainingSeconds']) ?? 0,
      currentQuestionIndex:
          _examInt(json['currentQuestionIndex']) ??
          _examInt(json['lastQuestionIndex']),
      questions: (rawQuestions is List ? rawQuestions : const <dynamic>[])
          .map(_examMap)
          .whereType<Map<String, dynamic>>()
          .map(ExamQuestion.fromJson)
          .toList(),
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
    'isFlagged': isFlagged,
  };

  /// Payload used only by POST /national-exams/attempts/{attemptId}/submit.
  /// The Postman contract for submission intentionally does not include
  /// progress-only fields such as `isFlagged`.
  Map<String, dynamic> toSubmitJson() => {
    'questionId': questionId,
    'selectedOptionId': selectedOptionId,
  };
}

class ExamQuestionReviewItem {
  final String questionId;
  final int? order;
  final String questionText;
  final String? selectedOptionId;
  final String? selectedOptionText;
  final String? selectedOptionLabel;
  final String? correctOptionId;
  final String? correctOptionText;
  final String? correctOptionLabel;
  final bool isCorrect;
  final String? explanation;

  const ExamQuestionReviewItem({
    required this.questionId,
    this.order,
    required this.questionText,
    this.selectedOptionId,
    this.selectedOptionText,
    this.selectedOptionLabel,
    this.correctOptionId,
    this.correctOptionText,
    this.correctOptionLabel,
    required this.isCorrect,
    this.explanation,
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

    String? selectedOptId =
        json['selectedOptionId'] as String? ?? json['userOptionId'] as String?;
    String? selectedOptText =
        json['selectedOptionText'] as String? ??
        json['userOptionText'] as String?;
    String? selectedOptLabel =
        json['selectedOptionLabel'] as String? ??
        json['userOptionLabel'] as String?;

    if (json['selectedOption'] is Map) {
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

    String? correctOptId = json['correctOptionId'] as String?;
    String? correctOptText =
        json['correctOptionText'] as String? ??
        json['correctAnswer'] as String? ??
        json['answer'] as String? ??
        json['correct_answer'] as String?;
    String? correctOptLabel = json['correctOptionLabel'] as String?;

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
        json['is_correct'] ??
        json['correct'] ??
        json['isAnswerCorrect'] ??
        qObj?['isCorrect'] ??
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

    return ExamQuestionReviewItem(
      questionId: questionId,
      order: order,
      questionText: questionText,
      selectedOptionId: selectedOptId,
      selectedOptionText: selectedOptText,
      selectedOptionLabel: selectedOptLabel,
      correctOptionId: correctOptId,
      correctOptionText: correctOptText,
      correctOptionLabel: correctOptLabel,
      isCorrect: isCorrect,
      explanation:
          json['explanation'] as String? ?? qObj?['explanation'] as String?,
    );
  }
}

class ExamResultReview {
  final String attemptId;
  final String? examTitle;
  final String? category;
  final int score;
  final int totalQuestions;
  final double accuracy;
  final int timeSpentSeconds;
  final int? totalDurationSeconds;
  final DateTime? submittedAt;
  final List<ExamQuestionReviewItem> questions;

  const ExamResultReview({
    required this.attemptId,
    this.examTitle,
    this.category,
    required this.score,
    required this.totalQuestions,
    required this.accuracy,
    required this.timeSpentSeconds,
    this.totalDurationSeconds,
    this.submittedAt,
    this.questions = const [],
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

    final score = target['score'] as int? ?? 0;
    final totalQuestions =
        target['totalQuestions'] as int? ??
        (parsedQuestions.isNotEmpty ? parsedQuestions.length : 0);

    double accuracy = (target['accuracy'] as num?)?.toDouble() ?? 0.0;
    if (accuracy == 0.0 && totalQuestions > 0 && score > 0) {
      accuracy = (score / totalQuestions) * 100.0;
    }

    return ExamResultReview(
      attemptId:
          target['attemptId'] as String? ??
          target['id'] as String? ??
          json['attemptId'] as String? ??
          '',
      examTitle:
          target['examTitle'] as String? ??
          target['title'] as String? ??
          json['title'] as String?,
      category:
          target['category'] as String? ??
          target['subject'] as String? ??
          json['category'] as String?,
      score: score,
      totalQuestions: totalQuestions,
      accuracy: accuracy,
      timeSpentSeconds: target['timeSpentSeconds'] as int? ?? 0,
      totalDurationSeconds:
          target['totalDurationSeconds'] as int? ??
          target['durationSeconds'] as int?,
      submittedAt: target['submittedAt'] != null
          ? DateTime.tryParse(target['submittedAt'] as String)
          : null,
      questions: parsedQuestions,
    );
  }

  ExamResultReview copyWith({
    String? attemptId,
    String? examTitle,
    String? category,
    int? score,
    int? totalQuestions,
    double? accuracy,
    int? timeSpentSeconds,
    int? totalDurationSeconds,
    DateTime? submittedAt,
    List<ExamQuestionReviewItem>? questions,
  }) {
    return ExamResultReview(
      attemptId: attemptId ?? this.attemptId,
      examTitle: examTitle ?? this.examTitle,
      category: category ?? this.category,
      score: score ?? this.score,
      totalQuestions: totalQuestions ?? this.totalQuestions,
      accuracy: accuracy ?? this.accuracy,
      timeSpentSeconds: timeSpentSeconds ?? this.timeSpentSeconds,
      totalDurationSeconds: totalDurationSeconds ?? this.totalDurationSeconds,
      submittedAt: submittedAt ?? this.submittedAt,
      questions: questions ?? this.questions,
    );
  }
}
