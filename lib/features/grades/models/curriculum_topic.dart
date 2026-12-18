/// Curriculum topic and year metadata shared between Short Notes and Exams
/// for multi-criteria filtering and topic-aligned discovery.
class CurriculumTopic {
  final String id;
  final String name;
  final String? subjectId;
  final String? subjectName;
  final int? gradeLevel;
  final int? year;
  final int? questionCount;
  final int? noteCount;

  const CurriculumTopic({
    required this.id,
    required this.name,
    this.subjectId,
    this.subjectName,
    this.gradeLevel,
    this.year,
    this.questionCount,
    this.noteCount,
  });

  static int? _asInt(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) {
      final match = RegExp(r'\d+').firstMatch(value);
      if (match != null) return int.tryParse(match.group(0)!);
    }
    return null;
  }

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((key, val) => MapEntry(key.toString(), val));
    }
    return null;
  }

  factory CurriculumTopic.fromJson(Map<String, dynamic> json) {
    final subjectMap = _asMap(json['subject']);
    return CurriculumTopic(
      id:
          json['id']?.toString() ??
          json['topicId']?.toString() ??
          json['_id']?.toString() ??
          '',
      name:
          json['name']?.toString() ??
          json['title']?.toString() ??
          json['topicName']?.toString() ??
          '',
      subjectId:
          json['subjectId']?.toString() ?? subjectMap?['id']?.toString(),
      subjectName:
          json['subjectName']?.toString() ?? subjectMap?['name']?.toString(),
      gradeLevel: _asInt(json['gradeLevel'] ?? json['grade']),
      year: _asInt(json['year']),
      questionCount: _asInt(
        json['questionCount'] ?? json['questionsCount'] ?? json['totalQuestions'],
      ),
      noteCount: _asInt(
        json['noteCount'] ?? json['notesCount'] ?? json['chapterCount'],
      ),
    );
  }

  /// Extracts a list of [CurriculumTopic] items from flexible backend JSON payloads.
  static List<CurriculumTopic> parseTopicList(
    Map<String, dynamic> json, {
    String? fallbackSubjectId,
    String? fallbackSubjectName,
  }) {
    final topics = <CurriculumTopic>[];
    final seenIds = <String>{};

    void addTopic(CurriculumTopic topic) {
      if (topic.id.isEmpty && topic.name.isEmpty) return;
      final key = topic.id.isNotEmpty ? topic.id : topic.name.toLowerCase();
      if (seenIds.add(key)) {
        topics.add(
          CurriculumTopic(
            id: topic.id,
            name: topic.name,
            subjectId: topic.subjectId ?? fallbackSubjectId,
            subjectName: topic.subjectName ?? fallbackSubjectName,
            gradeLevel: topic.gradeLevel,
            year: topic.year,
            questionCount: topic.questionCount,
            noteCount: topic.noteCount,
          ),
        );
      }
    }

    final singleTopicMap = _asMap(json['topic']);
    final topTopicId = json['topicId']?.toString() ?? singleTopicMap?['id']?.toString();
    final topTopicName =
        json['topicName']?.toString() ?? singleTopicMap?['name']?.toString();
    if ((topTopicId != null && topTopicId.isNotEmpty) ||
        (topTopicName != null && topTopicName.isNotEmpty)) {
      addTopic(
        CurriculumTopic(
          id: topTopicId ?? '',
          name: topTopicName ?? '',
          subjectId: fallbackSubjectId,
          subjectName: fallbackSubjectName,
        ),
      );
    }

    final rawTopics = json['topics'];
    if (rawTopics is List) {
      for (final item in rawTopics) {
        final map = _asMap(item);
        if (map != null) {
          addTopic(CurriculumTopic.fromJson(map));
        }
      }
    }

    return topics;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    if (subjectId != null) 'subjectId': subjectId,
    if (subjectName != null) 'subjectName': subjectName,
    if (gradeLevel != null) 'gradeLevel': gradeLevel,
    if (year != null) 'year': year,
    if (questionCount != null) 'questionCount': questionCount,
    if (noteCount != null) 'noteCount': noteCount,
  };
}

/// Exam year option returned by GET /national-exams/years.
class ExamYearOption {
  final int year;
  final String label;
  final int? examCount;

  const ExamYearOption({
    required this.year,
    required this.label,
    this.examCount,
  });

  factory ExamYearOption.fromDynamic(dynamic raw) {
    if (raw is num) {
      final yr = raw.toInt();
      return ExamYearOption(year: yr, label: '$yr');
    }
    final map = CurriculumTopic._asMap(raw);
    if (map != null) {
      final yr =
          CurriculumTopic._asInt(
            map['year'] ?? map['examYear'] ?? map['value'] ?? map['id'],
          ) ??
          0;
      final label = map['label']?.toString() ?? map['name']?.toString() ?? '$yr';
      final count = CurriculumTopic._asInt(
        map['examCount'] ?? map['totalExams'] ?? map['count'],
      );
      return ExamYearOption(year: yr, label: label, examCount: count);
    }
    final parsed = int.tryParse(raw?.toString() ?? '') ?? 0;
    return ExamYearOption(year: parsed, label: parsed > 0 ? '$parsed' : '');
  }
}
