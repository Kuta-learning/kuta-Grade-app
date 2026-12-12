import 'dart:convert';
import 'package:flutter/material.dart';

/// Top-level model representing response from GET /national-exams/dashboard.
class NationalExamDashboardModel {
  final StudentInfo student;
  final BannerExamInfo? bannerExam;
  final int subjectsCount;
  final List<NationalExamSubjectModel> subjects;

  const NationalExamDashboardModel({
    required this.student,
    this.bannerExam,
    required this.subjectsCount,
    required this.subjects,
  });

  factory NationalExamDashboardModel.fromJson(Map<String, dynamic> json) {
    final rawSubjects = json['subjects'];
    final subjects = rawSubjects is List
        ? rawSubjects
              .map((item) {
                if (item is Map<String, dynamic>) return item;
                if (item is Map) {
                  return item.map(
                    (key, value) => MapEntry(key.toString(), value),
                  );
                }
                return null;
              })
              .whereType<Map<String, dynamic>>()
              .map(NationalExamSubjectModel.fromJson)
              .toList()
        : <NationalExamSubjectModel>[];
    final student = json['student'] ?? json['profile'] ?? json['user'];
    final banner =
        json['bannerExam'] ?? json['activeExam'] ?? json['currentExam'];
    return NationalExamDashboardModel(
      student: StudentInfo.fromJson(
        student is Map<String, dynamic> ? student : const {},
      ),
      bannerExam: banner is Map<String, dynamic>
          ? BannerExamInfo.fromJson(banner)
          : null,
      subjectsCount: _asInt(json['subjectsCount']) ?? subjects.length,
      subjects: subjects,
    );
  }

  Map<String, dynamic> toJson() => {
    'student': student.toJson(),
    if (bannerExam != null) 'bannerExam': bannerExam!.toJson(),
    'subjectsCount': subjectsCount,
    'subjects': subjects.map((s) => s.toJson()).toList(),
  };

  String toJsonString() => jsonEncode(toJson());

  static NationalExamDashboardModel? fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return NationalExamDashboardModel.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }
}

class StudentInfo {
  final String name;
  final int gradeLevel;
  final String stream;
  final bool isPremium;

  const StudentInfo({
    required this.name,
    required this.gradeLevel,
    required this.stream,
    required this.isPremium,
  });

  factory StudentInfo.fromJson(Map<String, dynamic> json) {
    return StudentInfo(
      name: json['name']?.toString() ?? 'Student',
      gradeLevel: _asInt(json['gradeLevel']) ?? 0,
      stream: json['stream'] as String? ?? 'NATURAL',
      isPremium: _asBool(json['isPremium']) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'gradeLevel': gradeLevel,
    'stream': stream,
    'isPremium': isPremium,
  };
}

class BannerExamInfo {
  final String? attemptId;
  final String? examId;
  final String title;
  final String subjectName;
  final int? year;
  final String? status;
  final String action;
  final int timeRemainingSeconds;
  final int? answeredQuestions;
  final int? totalQuestions;
  final double? progress;

  const BannerExamInfo({
    this.attemptId,
    this.examId,
    required this.title,
    required this.subjectName,
    this.year,
    this.status,
    required this.action,
    required this.timeRemainingSeconds,
    this.answeredQuestions,
    this.totalQuestions,
    this.progress,
  });

  factory BannerExamInfo.fromJson(Map<String, dynamic> json) {
    final rawProgress = json['progress'] ?? json['progressPercentage'];
    final double? prog = rawProgress is num
        ? rawProgress.toDouble()
        : double.tryParse(rawProgress?.toString() ?? '');

    final answered =
        _asInt(json['answeredQuestions']) ??
        _asInt(json['currentQuestion']) ??
        _asInt(json['answeredCount']);
    final total =
        _asInt(json['totalQuestions']) ??
        _asInt(json['questionsCount']) ??
        _asInt(json['totalCount']);

    return BannerExamInfo(
      attemptId: json['attemptId']?.toString(),
      examId: json['examId']?.toString() ?? json['id']?.toString(),
      title:
          json['title']?.toString() ??
          json['examTitle']?.toString() ??
          'National Exam',
      subjectName:
          json['subjectName']?.toString() ??
          json['subject']?.toString() ??
          'Subject',
      year: _asInt(json['year']),
      status: json['status']?.toString(),
      action: json['action']?.toString() ?? 'Start Exam',
      timeRemainingSeconds: _asInt(json['timeRemainingSeconds']) ?? 0,
      answeredQuestions: answered,
      totalQuestions: total,
      progress: prog,
    );
  }

  Map<String, dynamic> toJson() => {
    if (attemptId != null) 'attemptId': attemptId,
    if (examId != null) 'examId': examId,
    'title': title,
    'subjectName': subjectName,
    if (year != null) 'year': year,
    if (status != null) 'status': status,
    'action': action,
    'timeRemainingSeconds': timeRemainingSeconds,
    if (answeredQuestions != null) 'answeredQuestions': answeredQuestions,
    if (totalQuestions != null) 'totalQuestions': totalQuestions,
    if (progress != null) 'progress': progress,
  };

  bool get isInProgress =>
      status == 'IN_PROGRESS' ||
      action.toLowerCase().contains('resume') ||
      (answeredQuestions != null && answeredQuestions! > 0);

  String get badgeText {
    if (answeredQuestions != null &&
        totalQuestions != null &&
        totalQuestions! > 0) {
      return 'Q $answeredQuestions/$totalQuestions';
    }
    if (isInProgress) {
      return 'In Progress';
    }
    return totalQuestions != null && totalQuestions! > 0
        ? '$totalQuestions Qs'
        : 'Full Paper';
  }

  double get progressValue {
    if (progress != null) {
      return progress! > 1.0
          ? (progress! / 100.0).clamp(0.0, 1.0)
          : progress!.clamp(0.0, 1.0);
    }
    if (answeredQuestions != null &&
        totalQuestions != null &&
        totalQuestions! > 0) {
      return (answeredQuestions! / totalQuestions!).clamp(0.0, 1.0);
    }
    return 0.0;
  }

  String get formattedRemainingTime {
    if (timeRemainingSeconds <= 0) {
      return isInProgress ? 'In progress' : 'Ready to start';
    }
    final minutes = (timeRemainingSeconds / 60).round();
    return '$minutes mins remaining';
  }
}

class NationalExamSubjectModel {
  final String id;
  final String name;
  final String code;
  final String stream;
  final String description;
  final String subcategories;
  final String iconKey;
  final String hexColor;
  final int totalExams;
  final int totalQuestions;
  final int completedExams;
  final double progressPercentage;

  const NationalExamSubjectModel({
    required this.id,
    required this.name,
    required this.code,
    required this.stream,
    required this.description,
    required this.subcategories,
    required this.iconKey,
    required this.hexColor,
    required this.totalExams,
    required this.totalQuestions,
    required this.completedExams,
    required this.progressPercentage,
  });

  factory NationalExamSubjectModel.fromJson(Map<String, dynamic> json) {
    final rawProgress = json['progressPercentage'];
    final double progress = rawProgress is num
        ? rawProgress.toDouble()
        : double.tryParse(rawProgress?.toString() ?? '0') ?? 0.0;

    return NationalExamSubjectModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? json['title']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      stream: json['stream']?.toString() ?? 'NATURAL',
      description: json['description']?.toString() ?? '',
      subcategories: json['subcategories']?.toString() ?? '',
      iconKey: json['icon']?.toString() ?? 'book',
      hexColor: json['color']?.toString() ?? '#3B82F6',
      totalExams: _asInt(json['totalExams']) ?? 0,
      totalQuestions: _asInt(json['totalQuestions']) ?? 0,
      completedExams: _asInt(json['completedExams']) ?? 0,
      progressPercentage: progress,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'code': code,
    'stream': stream,
    'description': description,
    'subcategories': subcategories,
    'icon': iconKey,
    'color': hexColor,
    'totalExams': totalExams,
    'totalQuestions': totalQuestions,
    'completedExams': completedExams,
    'progressPercentage': progressPercentage,
  };

  Color get parsedColor {
    try {
      final clean = hexColor.replaceAll('#', '');
      if (clean.length == 6) {
        return Color(int.parse('0xFF$clean'));
      }
    } catch (_) {}
    return const Color(0xFF2563EB);
  }

  IconData get iconData {
    switch (iconKey.toLowerCase()) {
      case 'calculator':
        return Icons.calculate_outlined;
      case 'atom':
      case 'bolt':
        return Icons.bolt_rounded;
      case 'flask':
      case 'chemistry':
        return Icons.science_outlined;
      case 'dna':
      case 'biology':
        return Icons.psychology_outlined;
      case 'book-open':
      case 'book':
        return Icons.translate_rounded;
      case 'shield-check':
      case 'shield':
        return Icons.balance_rounded;
      default:
        return Icons.menu_book_rounded;
    }
  }

  Color get iconBackgroundColor {
    return parsedColor.withValues(alpha: 0.12);
  }
}

int? _asInt(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

bool? _asBool(dynamic value) {
  if (value is bool) return value;
  if (value is String) {
    if (value.toLowerCase() == 'true') return true;
    if (value.toLowerCase() == 'false') return false;
  }
  return null;
}
