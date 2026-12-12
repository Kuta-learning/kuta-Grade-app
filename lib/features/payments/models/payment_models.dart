// Models for National Exam bundle purchases, Short Notes pricing/purchases,
// School activation keys, and student purchase history.

import 'dart:convert';

enum ExamPurchaseScope {
  allSubjects('ALL_SUBJECTS', 'All Subjects'),
  subject('SUBJECT', 'By Subject(s)'),
  year('YEAR', 'By Exam Year'),
  multiExam('MULTI_EXAM', 'Specific Exams');

  final String apiValue;
  final String label;

  const ExamPurchaseScope(this.apiValue, this.label);
}

double? _toDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString().trim());
}

int? _toInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString().trim());
}

bool _toBool(dynamic value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is String) {
    final lower = value.toLowerCase().trim();
    if (lower == 'true' || lower == '1') return true;
    if (lower == 'false' || lower == '0') return false;
  }
  if (value is num) return value != 0;
  return fallback;
}

class PaymentYearBundle {
  final int year;
  final String label;
  final double? price;
  final double? shortNotesPrice;
  final String currency;
  final int? examCount;
  final bool isUnlocked;
  final String? accessStatus;

  const PaymentYearBundle({
    required this.year,
    required this.label,
    this.price,
    this.shortNotesPrice,
    this.currency = 'ETB',
    this.examCount,
    this.isUnlocked = false,
    this.accessStatus,
  });

  factory PaymentYearBundle.fromJson(Map<String, dynamic> json) {
    final year = _toInt(json['year'] ?? json['examYear']) ?? 0;
    final accessStatus =
        (json['accessStatus'] ?? json['accessMode'] ?? json['status'])
            ?.toString();
    final isUnlocked = _toBool(
      json['isUnlocked'] ?? json['unlocked'] ?? json['hasAccess'],
      fallback: accessStatus?.toUpperCase() == 'UNLOCKED' ||
          accessStatus?.toUpperCase() == 'FREE',
    );
    return PaymentYearBundle(
      year: year,
      label: (json['label'] ?? json['title'] ?? '$year National Exams')
          .toString(),
      price: _toDouble(
        json['bundlePrice'] ??
            json['yearBundlePrice'] ??
            json['price'] ??
            json['amount'],
      ),
      shortNotesPrice: _toDouble(json['shortNotesPrice'] ?? json['notesPrice']),
      currency: (json['currency'] ?? 'ETB').toString(),
      examCount: _toInt(
        json['examCount'] ?? json['totalExams'] ?? json['examsCount'],
      ),
      isUnlocked: isUnlocked,
      accessStatus: accessStatus,
    );
  }

  Map<String, dynamic> toJson() => {
        'year': year,
        'label': label,
        if (price != null) 'bundlePrice': price,
        if (shortNotesPrice != null) 'shortNotesPrice': shortNotesPrice,
        'currency': currency,
        if (examCount != null) 'examCount': examCount,
        'isUnlocked': isUnlocked,
        if (accessStatus != null) 'accessStatus': accessStatus,
      };
}

class PaymentSubjectOption {
  final String id;
  final String name;
  final String? code;
  final String? stream;
  final int examCount;
  final double? price;
  final double? shortNotesPrice;
  final String currency;
  final bool isExamsUnlocked;
  final bool isShortNotesUnlocked;
  final String? accessStatus;

  const PaymentSubjectOption({
    required this.id,
    required this.name,
    this.code,
    this.stream,
    this.examCount = 0,
    this.price,
    this.shortNotesPrice,
    this.currency = 'ETB',
    this.isExamsUnlocked = false,
    this.isShortNotesUnlocked = false,
    this.accessStatus,
  });

  factory PaymentSubjectOption.fromJson(
    Map<String, dynamic> json, {
    bool isShortNotesEndpoint = false,
  }) {
    final subjectObj = json['subject'] is Map<String, dynamic>
        ? json['subject'] as Map<String, dynamic>
        : null;
    final id = (json['subjectId'] ??
            json['id'] ??
            json['_id'] ??
            subjectObj?['id'] ??
            '')
        .toString();
    final name = (json['name'] ??
            json['subjectName'] ??
            json['title'] ??
            subjectObj?['name'] ??
            'Subject')
        .toString();
    final accessStatus =
        (json['accessStatus'] ?? json['access'] ?? json['status'])?.toString();

    final examPrice = _toDouble(
      json['bundlePrice'] ??
          json['subjectBundlePrice'] ??
          json['examsPrice'] ??
          (!isShortNotesEndpoint ? (json['price'] ?? json['amount']) : null),
    );
    final notesPrice = _toDouble(
      json['shortNotesPrice'] ??
          json['notesPrice'] ??
          (isShortNotesEndpoint ? (json['price'] ?? json['amount']) : null),
    );

    final generalUnlocked = _toBool(
      json['isUnlocked'] ?? json['unlocked'] ?? json['hasAccess'],
      fallback: accessStatus?.toUpperCase() == 'UNLOCKED' ||
          accessStatus?.toUpperCase() == 'FREE',
    );

    return PaymentSubjectOption(
      id: id,
      name: name,
      code: (json['code'] ?? subjectObj?['code'])?.toString(),
      stream: (json['stream'] ?? subjectObj?['stream'])?.toString(),
      examCount:
          _toInt(json['totalExams'] ?? json['examCount'] ?? json['count']) ?? 0,
      price: examPrice,
      shortNotesPrice: notesPrice,
      currency: (json['currency'] ?? 'ETB').toString(),
      isExamsUnlocked: _toBool(
        json['isExamsUnlocked'] ?? json['examsUnlocked'],
        fallback: !isShortNotesEndpoint && generalUnlocked,
      ),
      isShortNotesUnlocked: _toBool(
        json['isShortNotesUnlocked'] ?? json['shortNotesUnlocked'],
        fallback: isShortNotesEndpoint && generalUnlocked,
      ),
      accessStatus: accessStatus,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (code != null) 'code': code,
        if (stream != null) 'stream': stream,
        'examCount': examCount,
        if (price != null) 'bundlePrice': price,
        if (shortNotesPrice != null) 'shortNotesPrice': shortNotesPrice,
        'currency': currency,
        'isExamsUnlocked': isExamsUnlocked,
        'isShortNotesUnlocked': isShortNotesUnlocked,
        if (accessStatus != null) 'accessStatus': accessStatus,
      };
}

class PaymentExamOption {
  final String id;
  final String title;
  final String? subjectName;
  final int? year;
  final double? price;
  final double? shortNotesPrice;
  final String currency;
  final bool isUnlocked;
  final String? accessStatus;

  const PaymentExamOption({
    required this.id,
    required this.title,
    this.subjectName,
    this.year,
    this.price,
    this.shortNotesPrice,
    this.currency = 'ETB',
    this.isUnlocked = false,
    this.accessStatus,
  });

  factory PaymentExamOption.fromJson(Map<String, dynamic> json) {
    final subjectObj = json['subject'] is Map<String, dynamic>
        ? json['subject'] as Map<String, dynamic>
        : null;
    final accessStatus =
        (json['accessStatus'] ?? json['effectiveAccess'] ?? json['accessType'])
            ?.toString();
    final isUnlocked = _toBool(
      json['isUnlocked'] ?? json['unlocked'] ?? json['hasAccess'],
      fallback: accessStatus?.toUpperCase() == 'UNLOCKED' ||
          accessStatus?.toUpperCase() == 'FREE' ||
          accessStatus?.toUpperCase() == 'FULL',
    );
    return PaymentExamOption(
      id: (json['id'] ?? json['examId'] ?? json['_id'] ?? '').toString(),
      title: (json['title'] ?? json['name'] ?? 'National Exam').toString(),
      subjectName:
          (json['subjectName'] ?? subjectObj?['name'])?.toString(),
      year: _toInt(json['year'] ?? json['examYear']),
      price: _toDouble(
        json['perExamPrice'] ??
            json['examPrice'] ??
            json['price'] ??
            json['amount'],
      ),
      shortNotesPrice: _toDouble(json['shortNotesPrice'] ?? json['notesPrice']),
      currency: (json['currency'] ?? 'ETB').toString(),
      isUnlocked: isUnlocked,
      accessStatus: accessStatus,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (subjectName != null) 'subjectName': subjectName,
        if (year != null) 'year': year,
        if (price != null) 'perExamPrice': price,
        if (shortNotesPrice != null) 'shortNotesPrice': shortNotesPrice,
        'currency': currency,
        'isUnlocked': isUnlocked,
        if (accessStatus != null) 'accessStatus': accessStatus,
      };
}

class ShortNotesPricingSummary {
  final double? allSubjectsPrice;
  final String currency;
  final bool isAllUnlocked;
  final List<PaymentSubjectOption> subjects;

  const ShortNotesPricingSummary({
    this.allSubjectsPrice,
    this.currency = 'ETB',
    this.isAllUnlocked = false,
    this.subjects = const [],
  });

  factory ShortNotesPricingSummary.fromJson(Map<String, dynamic> json) =>
      ShortNotesPricingSummary(
        allSubjectsPrice: _toDouble(json['allSubjectsPrice']),
        currency: (json['currency'] ?? 'ETB').toString(),
        isAllUnlocked: _toBool(json['isAllUnlocked']),
        subjects: (json['subjects'] is List
                ? json['subjects'] as List
                : const <dynamic>[])
            .whereType<Map>()
            .map(
              (e) => PaymentSubjectOption.fromJson(
                Map<String, dynamic>.from(e),
                isShortNotesEndpoint: true,
              ),
            )
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        if (allSubjectsPrice != null) 'allSubjectsPrice': allSubjectsPrice,
        'currency': currency,
        'isAllUnlocked': isAllUnlocked,
        'subjects': subjects.map((s) => s.toJson()).toList(),
      };
}

class PurchaseRecord {
  final String id;
  final String category;
  final String scope;
  final String status;
  final double? amount;
  final String currency;
  final bool includesExams;
  final bool includesShortNotes;
  final String description;
  final DateTime? createdAt;

  const PurchaseRecord({
    required this.id,
    required this.category,
    required this.scope,
    required this.status,
    this.amount,
    this.currency = 'ETB',
    this.includesExams = false,
    this.includesShortNotes = false,
    required this.description,
    this.createdAt,
  });

  factory PurchaseRecord.fromJson(
    Map<String, dynamic> json, {
    required String category,
  }) {
    final scope = (json['scope'] ?? 'BUNDLE').toString();
    final status = (json['status'] ?? 'PENDING').toString().toUpperCase();
    final year = _toInt(json['year']);
    final gradeLevel = _toInt(json['gradeLevel']);
    final subjectNames = <String>[];
    if (json['subject'] is Map<String, dynamic>) {
      final n = (json['subject'] as Map<String, dynamic>)['name'];
      if (n != null) subjectNames.add(n.toString());
    }
    if (json['subjects'] is List) {
      for (final item in json['subjects'] as List) {
        if (item is Map<String, dynamic> && item['name'] != null) {
          subjectNames.add(item['name'].toString());
        } else if (item is String && item.isNotEmpty) {
          subjectNames.add(item);
        }
      }
    }
    final titleField =
        (json['description'] ?? json['title'] ?? json['label'])?.toString();

    String resolvedDesc;
    if (titleField != null && titleField.trim().isNotEmpty) {
      resolvedDesc = titleField.trim();
    } else if (subjectNames.isNotEmpty) {
      resolvedDesc = subjectNames.join(', ');
    } else if (year != null) {
      resolvedDesc = 'Year $year Bundle';
    } else if (scope.toUpperCase() == 'ALL_SUBJECTS') {
      resolvedDesc = gradeLevel != null
          ? 'All Subjects (Grade $gradeLevel)'
          : 'All Subjects Bundle';
    } else {
      resolvedDesc = scope.replaceAll('_', ' ');
    }

    final rawDate =
        (json['createdAt'] ?? json['updatedAt'] ?? json['requestedAt'])
            ?.toString();

    return PurchaseRecord(
      id: (json['id'] ?? json['purchaseId'] ?? '').toString(),
      category: category,
      scope: scope,
      status: status,
      amount: _toDouble(
        json['amount'] ?? json['totalAmount'] ?? json['price'],
      ),
      currency: (json['currency'] ?? 'ETB').toString(),
      includesExams: _toBool(
        json['includesExams'],
        fallback: category == 'Exam Bundle',
      ),
      includesShortNotes: _toBool(
        json['includesShortNotes'],
        fallback: category == 'Short Notes',
      ),
      description: resolvedDesc,
      createdAt: rawDate != null ? DateTime.tryParse(rawDate) : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category,
        'scope': scope,
        'status': status,
        if (amount != null) 'amount': amount,
        'currency': currency,
        'includesExams': includesExams,
        'includesShortNotes': includesShortNotes,
        'description': description,
        if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
      };
}

class PaymentCatalogSnapshot {
  final int gradeLevel;
  final String? stream;
  final List<PaymentYearBundle> years;
  final List<PaymentSubjectOption> examSubjects;
  final ShortNotesPricingSummary shortNotesPricing;
  final List<PurchaseRecord> purchases;

  const PaymentCatalogSnapshot({
    required this.gradeLevel,
    this.stream,
    required this.years,
    required this.examSubjects,
    required this.shortNotesPricing,
    required this.purchases,
  });

  factory PaymentCatalogSnapshot.fromJson(Map<String, dynamic> json) {
    final yearsRaw = json['years'] is List ? json['years'] as List : const [];
    final subjectsRaw =
        json['examSubjects'] is List ? json['examSubjects'] as List : const [];
    final purchasesRaw =
        json['purchases'] is List ? json['purchases'] as List : const [];

    return PaymentCatalogSnapshot(
      gradeLevel: _toInt(json['gradeLevel']) ?? 12,
      stream: json['stream']?.toString(),
      years: yearsRaw
          .whereType<Map>()
          .map((e) => PaymentYearBundle.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      examSubjects: subjectsRaw
          .whereType<Map>()
          .map(
            (e) => PaymentSubjectOption.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList(),
      shortNotesPricing: json['shortNotesPricing'] is Map
          ? ShortNotesPricingSummary.fromJson(
              Map<String, dynamic>.from(json['shortNotesPricing'] as Map),
            )
          : const ShortNotesPricingSummary(),
      purchases: purchasesRaw
          .whereType<Map>()
          .map((e) {
            final map = Map<String, dynamic>.from(e);
            return PurchaseRecord.fromJson(
              map,
              category: (map['category'] ?? 'Exam Bundle').toString(),
            );
          })
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'gradeLevel': gradeLevel,
        if (stream != null) 'stream': stream,
        'years': years.map((y) => y.toJson()).toList(),
        'examSubjects': examSubjects.map((s) => s.toJson()).toList(),
        'shortNotesPricing': shortNotesPricing.toJson(),
        'purchases': purchases.map((p) => p.toJson()).toList(),
      };

  String toJsonString() => jsonEncode(toJson());

  static PaymentCatalogSnapshot fromJsonString(String raw) =>
      PaymentCatalogSnapshot.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
}

class PurchaseSubmitResult {
  final String? purchaseId;
  final String status;
  final String message;
  final String? checkoutUrl;
  final bool isConflictPending;

  const PurchaseSubmitResult({
    this.purchaseId,
    required this.status,
    required this.message,
    this.checkoutUrl,
    this.isConflictPending = false,
  });
}

class RedeemKeyResult {
  final String message;
  final String? schoolName;
  final DateTime? expiresAt;
  final String? summary;

  const RedeemKeyResult({
    required this.message,
    this.schoolName,
    this.expiresAt,
    this.summary,
  });

  factory RedeemKeyResult.fromJson(Map<String, dynamic> json) {
    final license = json['license'] is Map<String, dynamic>
        ? json['license'] as Map<String, dynamic>
        : (json['package'] is Map<String, dynamic>
            ? json['package'] as Map<String, dynamic>
            : null);
    final rawExpires =
        (json['expiresAt'] ?? license?['expiresAt'])?.toString();
    return RedeemKeyResult(
      message: (json['message'] ?? 'Activation key redeemed successfully.')
          .toString(),
      schoolName: (json['schoolName'] ??
              (json['school'] is Map<String, dynamic>
                  ? (json['school'] as Map<String, dynamic>)['name']
                  : null) ??
              license?['schoolName'])
          ?.toString(),
      expiresAt: rawExpires != null ? DateTime.tryParse(rawExpires) : null,
      summary: (json['summary'] ?? license?['name'] ?? json['packageName'])
          ?.toString(),
    );
  }
}
