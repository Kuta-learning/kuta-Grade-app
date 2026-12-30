import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/network/api_endpoints.dart';
import 'content_access.dart';
import 'curriculum_topic.dart';

/// Helper to resolve relative backend URLs (e.g. /uploads/...) against the API base URL.
String resolveBackendUrl(String? rawUrl) {
  if (rawUrl == null || rawUrl.trim().isEmpty) return '';
  final trimmed = rawUrl.trim();
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  final base = ApiEndpoints.baseUrl.trimRight().replaceAll(
    RegExp(r'/api$'),
    '',
  );
  final path = trimmed.startsWith('/') ? trimmed : '/$trimmed';
  return '$base$path';
}

int? _parseNoteInt(dynamic value) {
  if (value is num) return value.toInt();
  final match = RegExp(r'\d+').firstMatch(value?.toString() ?? '');
  return match == null ? null : int.tryParse(match.group(0)!);
}

Map<String, dynamic>? _asNoteMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((key, value) => MapEntry(key.toString(), value));
  }
  return null;
}

/// Individual note item inside a chapter.
class NoteItem {
  final String id;
  final String title;
  final String content;
  final String? pdfUrl;
  final String? imageUrl;
  final String? topicId;
  final String? topicName;
  final String? subjectId;
  final int? gradeLevel;
  final int? year;
  final ContentAccess access;

  const NoteItem({
    required this.id,
    required this.title,
    required this.content,
    this.pdfUrl,
    this.imageUrl,
    this.topicId,
    this.topicName,
    this.subjectId,
    this.gradeLevel,
    this.year,
    this.access = const ContentAccess.free(),
  });

  factory NoteItem.fromJson(Map<String, dynamic> json) {
    final rawPdf =
        json['pdfUrl'] as String? ??
        json['downloadUrl'] as String? ??
        json['fileUrl'] as String?;
    final rawImg =
        json['imageUrl'] as String? ??
        json['image'] as String? ??
        json['diagramUrl'] as String?;
    final topicMap = json['topic'] is Map
        ? Map<String, dynamic>.from(json['topic'] as Map)
        : null;
    final subjectMap = json['subject'] is Map
        ? Map<String, dynamic>.from(json['subject'] as Map)
        : null;
    final rawGrade = json['gradeLevel'] ?? json['grade'];
    final grade = rawGrade is num
        ? rawGrade.toInt()
        : int.tryParse(
            RegExp(r'\d+').firstMatch(rawGrade?.toString() ?? '')?.group(0) ??
                '',
          );
    final rawYear = json['year'];
    final year = rawYear is num
        ? rawYear.toInt()
        : int.tryParse(rawYear?.toString() ?? '');

    return NoteItem(
      id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
      title: json['title'] as String? ?? json['name'] as String? ?? '',
      content:
          json['content'] as String? ??
          json['body'] as String? ??
          json['text'] as String? ??
          '',
      pdfUrl: rawPdf != null && rawPdf.isNotEmpty
          ? resolveBackendUrl(rawPdf)
          : null,
      imageUrl: rawImg != null && rawImg.isNotEmpty
          ? resolveBackendUrl(rawImg)
          : null,
      topicId: json['topicId']?.toString() ?? topicMap?['id']?.toString(),
      topicName: json['topicName']?.toString() ?? topicMap?['name']?.toString(),
      subjectId: json['subjectId']?.toString() ?? subjectMap?['id']?.toString(),
      gradeLevel: grade,
      year: year,
      access: shortNoteAccessFromJson(json),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'content': content,
    if (pdfUrl != null) 'pdfUrl': pdfUrl,
    if (imageUrl != null) 'imageUrl': imageUrl,
    if (topicId != null) 'topicId': topicId,
    if (topicName != null) 'topicName': topicName,
    if (subjectId != null) 'subjectId': subjectId,
    if (gradeLevel != null) 'gradeLevel': gradeLevel,
    if (year != null) 'year': year,
    if (access.isSpecified) 'access': access.toJson(),
  };
}

/// Grade level option under an expandable subject card.
class NoteGradeOption {
  final String name;
  final String chapters;
  final int gradeLevel;

  const NoteGradeOption({
    required this.name,
    required this.chapters,
    required this.gradeLevel,
  });

  factory NoteGradeOption.fromJson(Map<String, dynamic> json) {
    return NoteGradeOption(
      name: json['name']?.toString() ?? 'Grade 12',
      chapters:
          json['chapters']?.toString() ??
          (json['chapterCount'] != null
              ? '${json['chapterCount']} Chapters'
              : '0 Chapters'),
      gradeLevel: _parseNoteInt(json['gradeLevel']) ?? 12,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'chapters': chapters,
    'gradeLevel': gradeLevel,
  };
}

/// A subject item displayed on HighSchoolNotesScreen.
class NoteSubjectItem {
  final String id;
  final String name;
  final Color iconBgColor;
  final Color iconColor;
  final String? iconDataName;
  final bool isSymbol;
  final String? symbol;
  final List<NoteGradeOption> grades;
  final int? studentGrade;
  final String? curriculumType;
  final String? gradeBadge;
  final int totalChapters;
  final List<int> availableGrades;
  final ContentAccess access;

  const NoteSubjectItem({
    required this.id,
    required this.name,
    required this.iconBgColor,
    required this.iconColor,
    this.iconDataName,
    this.isSymbol = false,
    this.symbol,
    required this.grades,
    this.studentGrade,
    this.curriculumType,
    this.gradeBadge,
    this.totalChapters = 0,
    this.availableGrades = const [],
    this.access = const ContentAccess.free(),
  });

  factory NoteSubjectItem.fromJson(
    Map<String, dynamic> json, {
    int? parentStudentGrade,
    String? parentCurriculumType,
  }) {
    Color parseColor(dynamic value, Color fallback) {
      if (value is int) return Color(value);
      if (value is String) {
        final hex = value.replaceAll('#', '');
        if (hex.length == 6) {
          return Color(int.parse('FF$hex', radix: 16));
        } else if (hex.length == 8) {
          return Color(int.parse(hex, radix: 16));
        }
      }
      return fallback;
    }

    final name = json['name'] as String? ?? json['title'] as String? ?? '';
    final norm = name.toLowerCase();

    final availableGrades = (json['availableGrades'] is List)
        ? (json['availableGrades'] as List)
              .map(_parseNoteInt)
              .whereType<int>()
              .toList()
        : const <int>[];
    final totalChapters = _parseNoteInt(json['totalChapters']) ?? 0;
    final gradeBadge = json['gradeBadge']?.toString();
    final studentGrade =
        _parseNoteInt(json['studentGrade']) ?? parentStudentGrade;
    final curriculumType =
        json['curriculumType'] as String? ?? parentCurriculumType;

    Color defaultBg = const Color(0xFFFFDBCA);
    Color defaultColor = const Color(0xFF341100);
    String? defaultIcon = json['iconDataName'] as String?;
    bool defaultIsSymbol = json['isSymbol'] as bool? ?? false;
    String? defaultSymbol = json['symbol'] as String?;

    if (norm.contains('math')) {
      defaultBg = const Color(0xFFFFDBCA);
      defaultColor = const Color(0xFF341100);
      defaultIsSymbol = true;
      defaultSymbol = 'Σ';
    } else if (norm.contains('physic')) {
      defaultBg = const Color(0xFFDBE9FF);
      defaultColor = const Color(0xFF1A56DB);
      defaultIcon = 'offline_bolt_outlined';
      defaultIsSymbol = false;
    } else if (norm.contains('chem')) {
      defaultBg = const Color(0xFF6BFF8F);
      defaultColor = const Color(0xFF003914);
      defaultIcon = 'science_outlined';
      defaultIsSymbol = false;
    } else if (norm.contains('bio')) {
      defaultBg = const Color(0xFFE8ECEF);
      defaultColor = const Color(0xFF9D4300);
      defaultIcon = 'psychology_outlined';
      defaultIsSymbol = false;
    } else if (norm.contains('eng')) {
      defaultBg = const Color(0xFFDBE9FF);
      defaultColor = const Color(0xFF1A56DB);
      defaultIcon = 'menu_book_rounded';
      defaultIsSymbol = false;
    } else if (norm.contains('civic') || norm.contains('ethic')) {
      defaultBg = const Color(0xFFE0C0B1);
      defaultColor = const Color(0xFF584237);
      defaultIcon = 'balance_rounded';
      defaultIsSymbol = false;
    }

    final rawGrades = json['grades'] is List
        ? json['grades'] as List
        : const [];
    List<NoteGradeOption> grades;
    if (rawGrades.isNotEmpty) {
      grades = rawGrades
          .map(_asNoteMap)
          .whereType<Map<String, dynamic>>()
          .map(NoteGradeOption.fromJson)
          .toList();
    } else if (availableGrades.isNotEmpty &&
        !availableGrades.any((g) => g >= 9)) {
      // Primary grades (e.g. Grade 6 or Grade 8): show real chapter count from API
      grades = availableGrades
          .map(
            (g) => NoteGradeOption(
              name: 'Grade $g',
              chapters: totalChapters > 0 ? '$totalChapters Chapters' : '',
              gradeLevel: g,
            ),
          )
          .toList();
    } else if (studentGrade != null && studentGrade <= 8) {
      // Single primary grade fallback
      grades = [
        NoteGradeOption(
          name: 'Grade $studentGrade',
          chapters: totalChapters > 0 ? '$totalChapters Chapters' : '',
          gradeLevel: studentGrade,
        ),
      ];
    } else if (availableGrades.isNotEmpty) {
      // High school: build from actual availableGrades returned by backend
      grades = availableGrades
          .map(
            (g) =>
                NoteGradeOption(name: 'Grade $g', chapters: '', gradeLevel: g),
          )
          .toList();
    } else {
      // High school fallback without hardcoded mock chapter numbers
      grades = const [
        NoteGradeOption(name: 'Grade 9', chapters: '', gradeLevel: 9),
        NoteGradeOption(name: 'Grade 10', chapters: '', gradeLevel: 10),
        NoteGradeOption(name: 'Grade 11', chapters: '', gradeLevel: 11),
        NoteGradeOption(name: 'Grade 12', chapters: '', gradeLevel: 12),
      ];
    }

    return NoteSubjectItem(
      id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
      name: name,
      iconBgColor: parseColor(json['iconBgColor'], defaultBg),
      iconColor: parseColor(json['iconColor'], defaultColor),
      iconDataName: defaultIcon,
      isSymbol: defaultIsSymbol,
      symbol: defaultSymbol,
      grades: grades,
      studentGrade: studentGrade,
      curriculumType: curriculumType,
      gradeBadge: gradeBadge,
      totalChapters: totalChapters,
      availableGrades: availableGrades,
      access: shortNoteAccessFromJson(json),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'iconBgColor': iconBgColor.toARGB32(),
    'iconColor': iconColor.toARGB32(),
    'iconDataName': iconDataName,
    'isSymbol': isSymbol,
    'symbol': symbol,
    'grades': grades.map((g) => g.toJson()).toList(),
    if (studentGrade != null) 'studentGrade': studentGrade,
    if (curriculumType != null) 'curriculumType': curriculumType,
    if (gradeBadge != null) 'gradeBadge': gradeBadge,
    'totalChapters': totalChapters,
    'availableGrades': availableGrades,
    if (access.isSpecified) 'access': access.toJson(),
  };

  String toJsonString() => jsonEncode(toJson());

  static NoteSubjectItem fromJsonString(String raw) =>
      NoteSubjectItem.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  static String listToJsonString(List<NoteSubjectItem> list) =>
      jsonEncode(list.map((item) => item.toJson()).toList());

  static List<NoteSubjectItem> listFromJsonString(String raw) =>
      (jsonDecode(raw) as List)
          .map((item) => NoteSubjectItem.fromJson(item as Map<String, dynamic>))
          .toList();
}

/// Chapter note row item under NoteDetailScreen.
class ChapterNoteItem {
  final String id;
  final String chapterNumber;
  final String title;
  final String description;
  final String pageCount;
  final String fileSize;
  final String? pdfUrl;
  final bool isCompleted;
  final int? gradeLevel;
  final int? year;
  final String? subjectId;
  final String? subjectName;
  final String? topicId;
  final String? topicName;
  final List<CurriculumTopic> topics;
  final String? content;
  final List<NoteItem> notes;
  final ContentAccess access;

  const ChapterNoteItem({
    required this.id,
    required this.chapterNumber,
    required this.title,
    required this.description,
    required this.pageCount,
    required this.fileSize,
    this.pdfUrl,
    this.isCompleted = false,
    this.gradeLevel,
    this.year,
    this.subjectId,
    this.subjectName,
    this.topicId,
    this.topicName,
    this.topics = const [],
    this.content,
    this.notes = const [],
    this.access = const ContentAccess.free(),
  });

  factory ChapterNoteItem.fromJson(Map<String, dynamic> json) {
    final rawGrade = json['gradeLevel'] ?? json['grade'];
    int? gradeLevel;
    if (rawGrade is num) {
      gradeLevel = rawGrade.toInt();
    } else if (rawGrade is String) {
      final match = RegExp(r'\d+').firstMatch(rawGrade);
      if (match != null) gradeLevel = int.tryParse(match.group(0)!);
    }

    final rawYear = json['year'];
    final year = rawYear is num
        ? rawYear.toInt()
        : int.tryParse(rawYear?.toString() ?? '');

    final rawPdf =
        json['pdfUrl'] as String? ??
        json['downloadUrl'] as String? ??
        json['fileUrl'] as String?;

    final rawNotes = json['notes'] as List<dynamic>? ?? [];
    final notes = rawNotes
        .whereType<Map>()
        .map((n) => NoteItem.fromJson(Map<String, dynamic>.from(n)))
        .toList();

    final subjectMap = json['subject'] is Map
        ? Map<String, dynamic>.from(json['subject'] as Map)
        : null;
    final subjectId =
        json['subjectId']?.toString() ?? subjectMap?['id']?.toString();
    final subjectName =
        json['subjectName']?.toString() ?? subjectMap?['name']?.toString();

    final topics = CurriculumTopic.parseTopicList(
      json,
      fallbackSubjectId: subjectId,
      fallbackSubjectName: subjectName,
    );
    for (final note in notes) {
      if ((note.topicId != null && note.topicId!.isNotEmpty) ||
          (note.topicName != null && note.topicName!.isNotEmpty)) {
        final exists = topics.any(
          (t) =>
              (note.topicId != null && t.id == note.topicId) ||
              (note.topicName != null &&
                  t.name.toLowerCase() == note.topicName!.toLowerCase()),
        );
        if (!exists) {
          topics.add(
            CurriculumTopic(
              id: note.topicId ?? '',
              name: note.topicName ?? '',
              subjectId: note.subjectId ?? subjectId,
              subjectName: subjectName,
              gradeLevel: note.gradeLevel ?? gradeLevel,
              year: note.year ?? year,
            ),
          );
        }
      }
    }

    final topicMap = json['topic'] is Map
        ? Map<String, dynamic>.from(json['topic'] as Map)
        : null;
    final resolvedTopicId =
        json['topicId']?.toString() ??
        topicMap?['id']?.toString() ??
        (topics.isNotEmpty && topics.first.id.isNotEmpty
            ? topics.first.id
            : null);
    final resolvedTopicName =
        json['topicName']?.toString() ??
        topicMap?['name']?.toString() ??
        (topics.isNotEmpty && topics.first.name.isNotEmpty
            ? topics.first.name
            : null);

    final desc =
        json['description'] as String? ??
        json['subtitle'] as String? ??
        (notes.isNotEmpty ? notes.first.title : '');

    return ChapterNoteItem(
      id:
          json['id']?.toString() ??
          json['chapterId']?.toString() ??
          json['_id']?.toString() ??
          '',
      chapterNumber:
          json['chapterNumber']?.toString() ??
          json['order']?.toString() ??
          json['chapterIndex']?.toString() ??
          '1',
      title: json['title'] as String? ?? json['name'] as String? ?? '',
      description: desc,
      pageCount: json['pageCount']?.toString() != null
          ? (json['pageCount'].toString().contains('Pages')
                ? json['pageCount'].toString()
                : '${json['pageCount']} Pages')
          : (notes.isNotEmpty ? '${notes.length} Notes' : ''),
      fileSize: json['fileSize'] as String? ?? '',
      pdfUrl: rawPdf != null && rawPdf.isNotEmpty
          ? resolveBackendUrl(rawPdf)
          : null,
      isCompleted:
          json['isCompleted'] as bool? ?? json['isRead'] as bool? ?? false,
      gradeLevel: gradeLevel,
      year: year,
      subjectId: subjectId,
      subjectName: subjectName,
      topicId: resolvedTopicId,
      topicName: resolvedTopicName,
      topics: topics,
      content: json['content'] as String?,
      notes: notes,
      access: shortNoteAccessFromJson(json),
    );
  }

  String? get resolvedPdfUrl {
    final direct = pdfUrl?.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    for (final note in notes) {
      final url = note.pdfUrl?.trim();
      if (url != null && url.isNotEmpty) return url;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'chapterNumber': chapterNumber,
    'title': title,
    'description': description,
    'pageCount': pageCount,
    'fileSize': fileSize,
    'pdfUrl': pdfUrl,
    'isCompleted': isCompleted,
    if (gradeLevel != null) 'gradeLevel': gradeLevel,
    if (year != null) 'year': year,
    if (subjectId != null) 'subjectId': subjectId,
    if (subjectName != null) 'subjectName': subjectName,
    if (topicId != null) 'topicId': topicId,
    if (topicName != null) 'topicName': topicName,
    if (topics.isNotEmpty) 'topics': topics.map((t) => t.toJson()).toList(),
    if (content != null) 'content': content,
    'notes': notes.map((n) => n.toJson()).toList(),
    if (access.isSpecified) 'access': access.toJson(),
  };

  ChapterNoteItem copyWith({bool? isCompleted, ContentAccess? access}) {
    return ChapterNoteItem(
      id: id,
      chapterNumber: chapterNumber,
      title: title,
      description: description,
      pageCount: pageCount,
      fileSize: fileSize,
      pdfUrl: pdfUrl,
      isCompleted: isCompleted ?? this.isCompleted,
      gradeLevel: gradeLevel,
      year: year,
      subjectId: subjectId,
      subjectName: subjectName,
      topicId: topicId,
      topicName: topicName,
      topics: topics,
      content: content,
      notes: notes,
      access: access ?? this.access,
    );
  }
}

/// Complete detail payload for a subject + grade in NoteDetailScreen.
class SubjectNotesDetail {
  final String subjectId;
  final String subjectTitle;
  final String gradeLevel;
  final int totalChapters;
  final String totalFileSize;
  final String downloadAllUrl;
  final List<ChapterNoteItem> chapters;
  final bool requiresGradeSelection;
  final int? studentGrade;
  final int? selectedGrade;
  final List<int> availableGrades;
  final List<CurriculumTopic> availableTopics;
  final String? curriculumType;
  final ContentAccess access;

  const SubjectNotesDetail({
    required this.subjectId,
    required this.subjectTitle,
    required this.gradeLevel,
    required this.totalChapters,
    required this.totalFileSize,
    required this.downloadAllUrl,
    required this.chapters,
    this.requiresGradeSelection = true,
    this.studentGrade,
    this.selectedGrade,
    this.availableGrades = const [],
    this.availableTopics = const [],
    this.curriculumType,
    this.access = const ContentAccess.free(),
  });

  factory SubjectNotesDetail.fromJson(Map<String, dynamic> json) {
    final rawChapters = json['chapters'] is List
        ? json['chapters'] as List
        : (json['notes'] is List ? json['notes'] as List : const []);
    final subjectObj = _asNoteMap(json['subject']);

    final resolvedId =
        json['subjectId']?.toString() ??
        subjectObj?['id']?.toString() ??
        json['id']?.toString() ??
        '';

    final resolvedTitle =
        json['subjectTitle'] as String? ??
        subjectObj?['name'] as String? ??
        json['name'] as String? ??
        json['title'] as String? ??
        'Subject Notes';

    final studentGrade = _parseNoteInt(json['studentGrade']);

    // Parse selectedGrade: can be num or String (e.g. 10 or "10" or "Grade 10")
    int? selectedGradeInt;
    final rawSelectedGrade =
        json['selectedGrade'] ?? json['selectedGradeLevel'] ?? json['grade'];
    selectedGradeInt = _parseNoteInt(rawSelectedGrade);

    final availableGrades = (json['availableGrades'] is List)
        ? (json['availableGrades'] as List)
              .map(_parseNoteInt)
              .whereType<int>()
              .toList()
        : const <int>[];

    final requiresGradeSelection =
        json['requiresGradeSelection'] as bool? ??
        ((studentGrade != null && studentGrade <= 8) ? false : true);
    final curriculumType = json['curriculumType'] as String?;

    // Prioritize selectedGradeInt so when user opens Grade 10, it resolves to "Grade 10"!
    final resolvedGrade =
        (selectedGradeInt != null ? 'Grade $selectedGradeInt' : null) ??
        json['gradeLevel']?.toString() ??
        (studentGrade != null ? 'Grade $studentGrade' : null) ??
        'Grade 12';

    final resolvedSize =
        json['totalFileSize']?.toString() ??
        json['downloadAllSize']?.toString() ??
        '';

    final rawDownloadAll = json['downloadAllUrl']?.toString() ?? '';
    final resolvedDownloadAll = resolveBackendUrl(rawDownloadAll);

    // Parse all chapters
    final allChapters = rawChapters
        .whereType<Map>()
        .map((c) => ChapterNoteItem.fromJson(Map<String, dynamic>.from(c)))
        .toList();

    // Ensure only chapters belonging to selectedGrade are displayed (Requirement 3)
    List<ChapterNoteItem> displayChapters = allChapters;
    if (selectedGradeInt != null) {
      displayChapters = allChapters.where((c) {
        if (c.gradeLevel == null) return true;
        return c.gradeLevel == selectedGradeInt;
      }).toList();
    }

    final availableTopics = CurriculumTopic.parseTopicList(
      json,
      fallbackSubjectId: resolvedId,
      fallbackSubjectName: resolvedTitle,
    );
    for (final chapter in displayChapters) {
      for (final topic in chapter.topics) {
        final exists = availableTopics.any(
          (t) =>
              (topic.id.isNotEmpty && t.id == topic.id) ||
              (topic.name.isNotEmpty &&
                  t.name.toLowerCase() == topic.name.toLowerCase()),
        );
        if (!exists) {
          availableTopics.add(topic);
        }
      }
    }

    return SubjectNotesDetail(
      subjectId: resolvedId,
      subjectTitle: resolvedTitle,
      gradeLevel: resolvedGrade,
      totalChapters: selectedGradeInt != null
          ? displayChapters.length
          : (_parseNoteInt(json['totalChapters']) ?? displayChapters.length),
      totalFileSize: resolvedSize,
      downloadAllUrl: resolvedDownloadAll,
      chapters: displayChapters,
      requiresGradeSelection: requiresGradeSelection,
      studentGrade: studentGrade,
      selectedGrade: selectedGradeInt,
      availableGrades: availableGrades,
      availableTopics: availableTopics,
      curriculumType: curriculumType,
      access: shortNoteAccessFromJson(json),
    );
  }

  Map<String, dynamic> toJson() => {
    'subjectId': subjectId,
    'subjectTitle': subjectTitle,
    'gradeLevel': gradeLevel,
    'totalChapters': totalChapters,
    'totalFileSize': totalFileSize,
    'downloadAllUrl': downloadAllUrl,
    'chapters': chapters.map((c) => c.toJson()).toList(),
    'requiresGradeSelection': requiresGradeSelection,
    if (studentGrade != null) 'studentGrade': studentGrade,
    if (selectedGrade != null) 'selectedGrade': selectedGrade,
    'availableGrades': availableGrades,
    if (availableTopics.isNotEmpty)
      'topics': availableTopics.map((t) => t.toJson()).toList(),
    if (curriculumType != null) 'curriculumType': curriculumType,
    if (access.isSpecified) 'access': access.toJson(),
  };

  String toJsonString() => jsonEncode(toJson());

  static SubjectNotesDetail fromJsonString(String raw) =>
      SubjectNotesDetail.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  SubjectNotesDetail copyWith({
    List<ChapterNoteItem>? chapters,
    int? totalChapters,
    ContentAccess? access,
  }) {
    return SubjectNotesDetail(
      subjectId: subjectId,
      subjectTitle: subjectTitle,
      gradeLevel: gradeLevel,
      totalChapters: totalChapters ?? this.totalChapters,
      totalFileSize: totalFileSize,
      downloadAllUrl: downloadAllUrl,
      chapters: chapters ?? this.chapters,
      requiresGradeSelection: requiresGradeSelection,
      studentGrade: studentGrade,
      selectedGrade: selectedGrade,
      availableGrades: availableGrades,
      availableTopics: availableTopics,
      curriculumType: curriculumType,
      access: access ?? this.access,
    );
  }
}

/// Diagram card in lesson detail.
class LessonDiagram {
  final String title;
  final String imageAssetOrUrl;
  final String caption;
  final String? label;
  final String? subtitle;

  const LessonDiagram({
    required this.title,
    required this.imageAssetOrUrl,
    required this.caption,
    this.label,
    this.subtitle,
  });

  String get displayLabel => label ?? 'Diagram';
  String get displaySubtitle => subtitle ?? caption;

  factory LessonDiagram.fromJson(Map<String, dynamic> json) {
    final rawUrl =
        json['imageAssetOrUrl'] as String? ??
        json['imageUrl'] as String? ??
        json['image'] as String? ??
        json['url'] as String? ??
        json['src'] as String? ??
        '';

    return LessonDiagram(
      title: json['title'] as String? ?? json['name'] as String? ?? '',
      imageAssetOrUrl: resolveBackendUrl(rawUrl),
      caption:
          json['caption'] as String? ?? json['description'] as String? ?? '',
      label: json['label'] as String?,
      subtitle: json['subtitle'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'title': title,
    'imageAssetOrUrl': imageAssetOrUrl,
    'caption': caption,
    'label': label,
    'subtitle': subtitle,
  };
}

/// Numbered step card in lesson detail.
class LessonStep {
  final int number;
  final String title;
  final String text;
  final String? highlightText;

  const LessonStep({
    required this.number,
    required this.title,
    required this.text,
    this.highlightText,
  });

  factory LessonStep.fromJson(Map<String, dynamic> json) {
    return LessonStep(
      number: _parseNoteInt(json['number'] ?? json['stepNumber']) ?? 1,
      title: json['title']?.toString() ?? '',
      text:
          json['text']?.toString() ??
          json['description']?.toString() ??
          json['content']?.toString() ??
          '',
      highlightText: json['highlightText']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'number': number,
    'title': title,
    'text': text,
    'highlightText': highlightText,
  };
}

/// Attached document or worksheet resource.
class LessonResource {
  final String id;
  final String title;
  final String fileSize;
  final String fileType;
  final String downloadUrl;

  const LessonResource({
    required this.id,
    required this.title,
    required this.fileSize,
    required this.fileType,
    required this.downloadUrl,
  });

  factory LessonResource.fromJson(Map<String, dynamic> json) {
    final rawUrl =
        json['downloadUrl'] as String? ??
        json['url'] as String? ??
        json['pdfUrl'] as String? ??
        json['fileUrl'] as String? ??
        '';

    return LessonResource(
      id:
          json['id']?.toString() ??
          json['url']?.toString() ??
          json['name']?.toString() ??
          '',
      title: json['title'] as String? ?? json['name'] as String? ?? 'Document',
      fileSize: json['fileSize'] as String? ?? json['size'] as String? ?? 'PDF',
      fileType: json['fileType'] as String? ?? json['type'] as String? ?? 'PDF',
      downloadUrl: resolveBackendUrl(rawUrl),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'fileSize': fileSize,
    'fileType': fileType,
    'downloadUrl': downloadUrl,
  };
}

/// Complete lesson reader payload for LessonDetailScreen.
class LessonDetail {
  final String chapterId;
  final String chapterTitle;
  final String chapterSubtitle;
  final String chapterNumber;
  final String subject;
  final String? subjectId;
  final String? topicId;
  final String? topicName;
  final int? year;
  final List<CurriculumTopic> topics;
  final String gradeLevel;
  final List<String> learningObjectives;
  final String sectionHeading;
  final String bodyText;
  final List<LessonDiagram> diagrams;
  final List<LessonStep> steps;
  final List<LessonResource> resources;
  final double progressPercent;
  final String? pdfUrl;
  final String? fileSize;
  final List<NoteItem> notes;
  final ContentAccess access;

  const LessonDetail({
    required this.chapterId,
    required this.chapterTitle,
    this.chapterSubtitle = '',
    required this.chapterNumber,
    required this.subject,
    this.subjectId,
    this.topicId,
    this.topicName,
    this.year,
    this.topics = const [],
    required this.gradeLevel,
    required this.learningObjectives,
    required this.sectionHeading,
    required this.bodyText,
    required this.diagrams,
    required this.steps,
    required this.resources,
    required this.progressPercent,
    this.pdfUrl,
    this.fileSize,
    this.notes = const [],
    this.access = const ContentAccess.free(),
  });

  factory LessonDetail.fromJson(Map<String, dynamic> json) {
    final rawObjectives = json['learningObjectives'] as List<dynamic>? ?? [];
    final rawDiagrams = json['diagrams'] as List<dynamic>? ?? [];
    final rawSteps = json['steps'] as List<dynamic>? ?? [];
    final rawResources = json['resources'] as List<dynamic>? ?? [];
    final rawNotes = json['notes'] as List<dynamic>? ?? [];

    final subtitle =
        json['subtitle'] as String? ?? json['chapterSubtitle'] as String? ?? '';

    final rawNumber = json['chapterNumber'] ?? json['order'];
    String chapterNumber;
    if (rawNumber != null) {
      chapterNumber = rawNumber.toString();
    } else {
      final match = RegExp(
        r'chapter\s*(\d+(?:\.\d+)?)',
        caseSensitive: false,
      ).firstMatch(subtitle);
      chapterNumber = match?.group(1) ?? '';
    }

    final rawSubject = json['subject'];
    String subject = '';
    String? subjectId = json['subjectId']?.toString();
    if (rawSubject is Map) {
      subject = rawSubject['name']?.toString() ?? '';
      subjectId ??= rawSubject['id']?.toString();
    } else if (rawSubject is String) {
      subject = rawSubject;
    }

    final rawYear = json['year'];
    final year = rawYear is num
        ? rawYear.toInt()
        : int.tryParse(rawYear?.toString() ?? '');

    final rawGrade = json['gradeLevel'] ?? json['grade'];
    String gradeLevel;
    if (rawGrade is num) {
      gradeLevel = 'Grade $rawGrade';
    } else if (rawGrade is String) {
      gradeLevel = rawGrade.startsWith('Grade') ? rawGrade : 'Grade $rawGrade';
    } else {
      gradeLevel = '';
    }

    final rawProgress = json['progressPercent'] ?? json['readPercentage'];
    final rawReadProgress = json['readProgress'];
    double progressPercent;
    if (rawProgress is num) {
      final p = rawProgress.toDouble();
      progressPercent = (p > 1.0 ? p / 100.0 : p).clamp(0.0, 1.0);
    } else if (rawReadProgress is Map &&
        rawReadProgress['readPercentage'] is num) {
      progressPercent =
          ((rawReadProgress['readPercentage'] as num).toDouble() / 100).clamp(
            0.0,
            1.0,
          );
    } else if (rawReadProgress is Map && rawReadProgress['isRead'] == true) {
      progressPercent = 1.0;
    } else {
      progressPercent = 0.0;
    }

    final parsedNotes = rawNotes
        .map((n) => NoteItem.fromJson(n as Map<String, dynamic>))
        .toList();

    // Body content: fallback to combining notes if bodyText / content is empty
    var body = json['bodyText'] as String? ?? json['content'] as String? ?? '';
    if (body.isEmpty && parsedNotes.isNotEmpty) {
      final buffer = StringBuffer();
      for (final n in parsedNotes) {
        if (n.title.isNotEmpty) buffer.writeln('### ${n.title}\n');
        if (n.content.isNotEmpty) buffer.writeln('${n.content}\n');
      }
      body = buffer.toString().trim();
    }

    // Diagrams / Images: parse diagrams list
    final diagrams = rawDiagrams
        .map((d) => LessonDiagram.fromJson(d as Map<String, dynamic>))
        .toList();

    // Check for top-level image/imageUrl on the chapter
    final topImage =
        json['imageUrl'] as String? ??
        json['image'] as String? ??
        json['diagramUrl'] as String?;
    if (topImage != null && topImage.isNotEmpty) {
      final resolvedTop = resolveBackendUrl(topImage);
      if (!diagrams.any((d) => d.imageAssetOrUrl == resolvedTop)) {
        diagrams.add(
          LessonDiagram(
            title:
                json['chapterTitle'] as String? ??
                json['title'] as String? ??
                'Diagram',
            imageAssetOrUrl: resolvedTop,
            caption: subtitle,
          ),
        );
      }
    }

    // Also add images from notes if not already present
    for (final note in parsedNotes) {
      if (note.imageUrl != null && note.imageUrl!.isNotEmpty) {
        if (!diagrams.any((d) => d.imageAssetOrUrl == note.imageUrl)) {
          diagrams.add(
            LessonDiagram(
              title: note.title.isNotEmpty ? note.title : 'Diagram',
              imageAssetOrUrl: note.imageUrl!,
              caption: note.content,
            ),
          );
        }
      }
    }

    // Resources / Documents / PDFs: parse resources list
    final resources = rawResources
        .map((r) => LessonResource.fromJson(r as Map<String, dynamic>))
        .toList();

    // Check for chapter-level pdfUrl
    final rawPdf =
        json['pdfUrl'] as String? ??
        json['downloadUrl'] as String? ??
        json['fileUrl'] as String?;
    if (rawPdf != null && rawPdf.isNotEmpty) {
      final resolvedPdf = resolveBackendUrl(rawPdf);
      if (!resources.any((r) => r.downloadUrl == resolvedPdf)) {
        final size = json['fileSize'] as String? ?? 'PDF Document';
        resources.add(
          LessonResource(
            id: json['id']?.toString() ?? 'chapter-pdf',
            title: '${json['title'] ?? 'Chapter'} Document',
            fileSize: size,
            fileType: 'PDF',
            downloadUrl: resolvedPdf,
          ),
        );
      }
    }

    // Check for note-level pdfUrls
    for (final note in parsedNotes) {
      if (note.pdfUrl != null && note.pdfUrl!.isNotEmpty) {
        if (!resources.any((r) => r.downloadUrl == note.pdfUrl)) {
          resources.add(
            LessonResource(
              id: note.id.isNotEmpty ? note.id : 'note-pdf',
              title: note.title.isNotEmpty
                  ? '${note.title} (PDF)'
                  : 'Note Document',
              fileSize: 'PDF',
              fileType: 'PDF',
              downloadUrl: note.pdfUrl!,
            ),
          );
        }
      }
    }

    final rawFileSize =
        json['fileSize'] as String? ??
        (resources.isNotEmpty ? resources.first.fileSize : '2.4 MB');

    final topics = CurriculumTopic.parseTopicList(
      json,
      fallbackSubjectId: subjectId,
      fallbackSubjectName: subject,
    );
    for (final note in parsedNotes) {
      if ((note.topicId != null && note.topicId!.isNotEmpty) ||
          (note.topicName != null && note.topicName!.isNotEmpty)) {
        final exists = topics.any(
          (t) =>
              (note.topicId != null && t.id == note.topicId) ||
              (note.topicName != null &&
                  t.name.toLowerCase() == note.topicName!.toLowerCase()),
        );
        if (!exists) {
          topics.add(
            CurriculumTopic(
              id: note.topicId ?? '',
              name: note.topicName ?? '',
              subjectId: note.subjectId ?? subjectId,
              subjectName: subject,
              year: note.year ?? year,
            ),
          );
        }
      }
    }

    final topicMap = json['topic'] is Map
        ? Map<String, dynamic>.from(json['topic'] as Map)
        : null;
    final resolvedTopicId =
        json['topicId']?.toString() ??
        topicMap?['id']?.toString() ??
        (topics.isNotEmpty && topics.first.id.isNotEmpty
            ? topics.first.id
            : null);
    final resolvedTopicName =
        json['topicName']?.toString() ??
        topicMap?['name']?.toString() ??
        (topics.isNotEmpty && topics.first.name.isNotEmpty
            ? topics.first.name
            : null);

    return LessonDetail(
      chapterId: json['chapterId']?.toString() ?? json['id']?.toString() ?? '',
      chapterTitle:
          json['chapterTitle'] as String? ??
          json['title'] as String? ??
          json['name'] as String? ??
          '',
      chapterSubtitle: subtitle,
      chapterNumber: chapterNumber,
      subject: subject,
      subjectId: subjectId,
      topicId: resolvedTopicId,
      topicName: resolvedTopicName,
      year: year,
      topics: topics,
      gradeLevel: gradeLevel,
      learningObjectives: rawObjectives.map((e) => e.toString()).toList(),
      sectionHeading: json['sectionHeading'] as String? ?? '',
      bodyText: body,
      diagrams: diagrams,
      steps: rawSteps
          .map((s) => LessonStep.fromJson(s as Map<String, dynamic>))
          .toList(),
      resources: resources,
      progressPercent: progressPercent,
      pdfUrl: rawPdf != null ? resolveBackendUrl(rawPdf) : null,
      fileSize: rawFileSize,
      notes: parsedNotes,
      access: shortNoteAccessFromJson(json),
    );
  }

  Map<String, dynamic> toJson() => {
    'chapterId': chapterId,
    'chapterTitle': chapterTitle,
    'chapterSubtitle': chapterSubtitle,
    'chapterNumber': chapterNumber,
    'subject': subject,
    if (subjectId != null) 'subjectId': subjectId,
    if (topicId != null) 'topicId': topicId,
    if (topicName != null) 'topicName': topicName,
    if (year != null) 'year': year,
    if (topics.isNotEmpty) 'topics': topics.map((t) => t.toJson()).toList(),
    'gradeLevel': gradeLevel,
    'learningObjectives': learningObjectives,
    'sectionHeading': sectionHeading,
    'bodyText': bodyText,
    'diagrams': diagrams.map((d) => d.toJson()).toList(),
    'steps': steps.map((s) => s.toJson()).toList(),
    'resources': resources.map((r) => r.toJson()).toList(),
    'progressPercent': progressPercent,
    if (pdfUrl != null) 'pdfUrl': pdfUrl,
    if (fileSize != null) 'fileSize': fileSize,
    'notes': notes.map((n) => n.toJson()).toList(),
    if (access.isSpecified) 'access': access.toJson(),
  };

  String toJsonString() => jsonEncode(toJson());

  static LessonDetail fromJsonString(String raw) =>
      LessonDetail.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  LessonDetail copyWith({double? progressPercent, ContentAccess? access}) {
    return LessonDetail(
      chapterId: chapterId,
      chapterTitle: chapterTitle,
      chapterSubtitle: chapterSubtitle,
      chapterNumber: chapterNumber,
      subject: subject,
      subjectId: subjectId,
      topicId: topicId,
      topicName: topicName,
      year: year,
      topics: topics,
      gradeLevel: gradeLevel,
      learningObjectives: learningObjectives,
      sectionHeading: sectionHeading,
      bodyText: bodyText,
      diagrams: diagrams,
      steps: steps,
      resources: resources,
      progressPercent: progressPercent ?? this.progressPercent,
      pdfUrl: pdfUrl,
      fileSize: fileSize,
      notes: notes,
      access: access ?? this.access,
    );
  }
}

/// Typed exception thrown when a Short Notes endpoint returns HTTP 403
/// (e.g. `{ isShortNotesPurchaseRequired: true }`) for locked paid content.
class ShortNotesLockedException implements Exception {
  final String message;
  final String? chapterTitle;
  final ContentAccess access;

  const ShortNotesLockedException({
    required this.message,
    this.chapterTitle,
    this.access = const ContentAccess(state: ContentAccessState.locked),
  });

  @override
  String toString() => message;
}
