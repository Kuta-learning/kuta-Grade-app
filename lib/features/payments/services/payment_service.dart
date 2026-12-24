import 'dart:convert';

import 'package:dio/dio.dart';

import '../../../core/cache/cache_manager.dart';
import '../../../core/cache/cache_response.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/app_failure.dart';
import '../../../core/storage/storage_keys.dart';
import '../../grades/services/national_exam_service.dart';
import '../models/payment_models.dart';

/// Exception thrown by [PaymentService] with user-friendly messages and
/// structured failure metadata for consistent UI error states.
class PaymentException implements Exception, AppErrorDetails {
  @override
  final String message;
  final String? existingPurchaseId;
  final bool isConflict;

  @override
  final int? statusCode;

  @override
  final AppFailureKind? failureKind;

  const PaymentException(
    this.message, {
    this.existingPurchaseId,
    this.isConflict = false,
    this.statusCode,
    this.failureKind,
  });

  @override
  String toString() => message;
}

/// Service integrating all bundle pricing, purchase creation, purchase history,
/// and school activation key endpoints defined in `mobile_all_apis.json`.
class PaymentService {
  final ApiClient _apiClient;
  final CacheManager? _customCacheManager;

  static const Duration defaultCatalogTtl = Duration(minutes: 15);

  PaymentService({ApiClient? apiClient, CacheManager? cacheManager})
      : _apiClient = apiClient ?? ApiClient(),
        _customCacheManager = cacheManager;

  CacheManager get _cache => _customCacheManager ?? CacheManager.instance;

  /// Invalidates cached payments catalog (e.g. after a purchase or profile change).
  Future<void> invalidateCatalogCache() =>
      _cache.invalidate(StorageKeys.paymentsCatalogCache);

  /// Streams cached payment catalog & history via [CacheManager] (SWR pattern).
  /// Guarded by [gradeLevel] & [stream] so grade changes never show stale pricing.
  Stream<CacheResponse<PaymentCatalogSnapshot>> watchPaymentCatalog({
    required int gradeLevel,
    String? stream,
    Duration ttl = defaultCatalogTtl,
    bool forceRefresh = false,
  }) {
    return _cache.watch<PaymentCatalogSnapshot>(
      key: StorageKeys.paymentsCatalogCache,
      ttl: ttl,
      forceRefresh: forceRefresh,
      guard: (snap) =>
          snap.gradeLevel == gradeLevel && snap.stream == stream,
      fromJson: PaymentCatalogSnapshot.fromJsonString,
      toJson: (snap) => snap.toJsonString(),
      networkFetch: () async {
        final results = await Future.wait([
          getExamYears(gradeLevel: gradeLevel, stream: stream),
          getExamSubjects(gradeLevel: gradeLevel, stream: stream),
          getShortNotesPricing(gradeLevel: gradeLevel, stream: stream),
          getExamPurchases(),
          getShortNotesPurchases(),
        ]);

        final examPurchases = results[3] as List<PurchaseRecord>;
        final notesPurchases = results[4] as List<PurchaseRecord>;
        final combined = [...examPurchases, ...notesPurchases]
          ..sort((a, b) {
            final da = a.createdAt;
            final db = b.createdAt;
            if (da == null && db == null) return 0;
            if (da == null) return 1;
            if (db == null) return -1;
            return db.compareTo(da);
          });

        return PaymentCatalogSnapshot(
          gradeLevel: gradeLevel,
          stream: stream,
          years: results[0] as List<PaymentYearBundle>,
          examSubjects: results[1] as List<PaymentSubjectOption>,
          shortNotesPricing: results[2] as ShortNotesPricingSummary,
          purchases: combined,
        );
      },
    );
  }

  /// Cached subject exam list for Multi-Exam selection.
  Future<List<PaymentExamOption>> getCachedExamsBySubject(
    String subjectId, {
    required int gradeLevel,
    String? stream,
    bool forceRefresh = false,
  }) {
    return _cache.get<List<PaymentExamOption>>(
      key: StorageKeys.paymentSubjectExamsCache(subjectId, gradeLevel, stream),
      ttl: defaultCatalogTtl,
      forceRefresh: forceRefresh,
      networkFetch: () => getExamsBySubject(
        subjectId,
        gradeLevel: gradeLevel,
        stream: stream,
      ),
      fromJson: (raw) => (jsonDecode(raw) as List)
          .whereType<Map>()
          .map(
            (e) => PaymentExamOption.fromJson(Map<String, dynamic>.from(e)),
          )
          .toList(),
      toJson: (items) => jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  Map<String, dynamic>? _queryParams(int? gradeLevel, String? stream) {
    final map = <String, dynamic>{};
    if (gradeLevel != null && gradeLevel > 0) map['gradeLevel'] = gradeLevel;
    if (stream != null && stream.trim().isNotEmpty) {
      map['stream'] = stream.trim().toUpperCase();
    }
    return map.isEmpty ? null : map;
  }

  List<Map<String, dynamic>> _extractList(dynamic data, List<String> keys) {
    if (data is List) {
      return data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      for (final key in keys) {
        final candidate = map[key];
        if (candidate is List) {
          return candidate
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }
      final nested = map['data'];
      if (nested is Map) {
        return _extractList(nested, keys);
      }
      if (nested is List) {
        return nested
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }
    return const [];
  }

  /// `GET /national-exams/years`
  Future<List<PaymentYearBundle>> getExamYears({
    int? gradeLevel,
    String? stream,
  }) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.nationalExamYears,
        queryParameters: _queryParams(gradeLevel, stream),
      );
      final items = _extractList(response.data, ['years', 'yearBundles', 'items']);
      return items
          .map(PaymentYearBundle.fromJson)
          .where((y) => y.year > 0)
          .toList()
        ..sort((a, b) => b.year.compareTo(a.year));
    } on DioException catch (e) {
      throw _paymentExceptionFromDio(e, 'Unable to load exam years.');
    }
  }

  /// `GET /national-exams/subjects`
  Future<List<PaymentSubjectOption>> getExamSubjects({
    int? gradeLevel,
    String? stream,
  }) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.nationalExamsSubjects,
        queryParameters: _queryParams(gradeLevel, stream),
      );
      final items = _extractList(response.data, ['subjects', 'items']);
      return items
          .map((e) => PaymentSubjectOption.fromJson(e))
          .where((s) => s.id.isNotEmpty)
          .toList();
    } on DioException catch (e) {
      throw _paymentExceptionFromDio(e, 'Unable to load exam subjects.');
    }
  }

  /// `GET /national-exams/subjects/:subjectId/exams`
  Future<List<PaymentExamOption>> getExamsBySubject(
    String subjectId, {
    int? gradeLevel,
    String? stream,
  }) async {
    try {
      final params = _queryParams(gradeLevel, stream) ?? {};
      params['order'] = 'desc';
      final response = await _apiClient.client.get(
        ApiEndpoints.nationalExamsBySubject(subjectId),
        queryParameters: params,
      );
      final items = _extractList(response.data, ['exams', 'papers', 'items']);
      return items
          .map(PaymentExamOption.fromJson)
          .where((e) => e.id.isNotEmpty)
          .toList();
    } on DioException catch (e) {
      throw _paymentExceptionFromDio(e, 'Unable to load subject exams.');
    }
  }

  /// `GET /national-exams/years/:year/exams`
  Future<List<PaymentExamOption>> getExamsByYear(
    int year, {
    int? gradeLevel,
    String? stream,
  }) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.nationalExamsByYear(year),
        queryParameters: _queryParams(gradeLevel, stream),
      );
      final items = _extractList(response.data, ['exams', 'papers', 'items']);
      return items
          .map(PaymentExamOption.fromJson)
          .where((e) => e.id.isNotEmpty)
          .toList();
    } on DioException catch (e) {
      throw _paymentExceptionFromDio(e, 'Unable to load exams for $year.');
    }
  }

  /// `POST /national-exams/purchases`
  Future<PurchaseSubmitResult> createExamPurchase({
    required ExamPurchaseScope scope,
    List<String> examIds = const [],
    List<String> subjectIds = const [],
    int? year,
    int? gradeLevel,
    bool includesExams = true,
    bool includesShortNotes = false,
  }) async {
    final body = <String, dynamic>{
      'scope': scope.apiValue,
      'includesExams': includesExams,
      'includesShortNotes': includesShortNotes,
    };

    switch (scope) {
      case ExamPurchaseScope.multiExam:
        body['examIds'] = examIds;
        break;
      case ExamPurchaseScope.subject:
        body['subjectIds'] = subjectIds;
        if (gradeLevel != null && gradeLevel > 0) {
          body['gradeLevel'] = gradeLevel;
        }
        break;
      case ExamPurchaseScope.year:
        if (year != null) body['year'] = year;
        if (gradeLevel != null && gradeLevel > 0) {
          body['gradeLevel'] = gradeLevel;
        }
        break;
      case ExamPurchaseScope.allSubjects:
        body['allSubjects'] = true;
        if (gradeLevel != null && gradeLevel > 0) {
          body['gradeLevel'] = gradeLevel;
        }
        break;
    }

    return _submitPurchase(
      path: ApiEndpoints.nationalExamPurchases,
      body: body,
      fallbackError: 'Unable to create exam purchase request.',
    );
  }

  /// `GET /national-exams/purchases`
  Future<List<PurchaseRecord>> getExamPurchases() async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.nationalExamPurchases,
      );
      final items = _extractList(response.data, ['purchases', 'items']);
      return items
          .map((e) => PurchaseRecord.fromJson(e, category: 'Exam Bundle'))
          .toList();
    } on DioException catch (e) {
      throw _paymentExceptionFromDio(e, 'Unable to load exam purchase history.');
    }
  }

  /// `GET /short-notes/pricing` (falls back/augments cleanly if nested)
  Future<ShortNotesPricingSummary> getShortNotesPricing({
    int? gradeLevel,
    String? stream,
  }) async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.shortNotesPricing,
        queryParameters: _queryParams(gradeLevel, stream),
      );
      final data = response.data;
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        final payload = map['data'] is Map
            ? Map<String, dynamic>.from(map['data'] as Map)
            : map;
        final subjectItems =
            _extractList(payload, ['subjects', 'items', 'pricing']);
        final subjects = subjectItems
            .map(
              (e) => PaymentSubjectOption.fromJson(
                e,
                isShortNotesEndpoint: true,
              ),
            )
            .where((s) => s.id.isNotEmpty)
            .toList();

        double? toDouble(dynamic v) =>
            v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));

        return ShortNotesPricingSummary(
          allSubjectsPrice: toDouble(
            payload['allSubjectsPrice'] ??
                payload['bundlePrice'] ??
                payload['fullPackagePrice'],
          ),
          currency: (payload['currency'] ?? 'ETB').toString(),
          isAllUnlocked: payload['isAllUnlocked'] == true ||
              payload['allUnlocked'] == true,
          subjects: subjects,
        );
      }

      final items = _extractList(data, ['subjects', 'items']);
      return ShortNotesPricingSummary(
        subjects: items
            .map(
              (e) => PaymentSubjectOption.fromJson(
                e,
                isShortNotesEndpoint: true,
              ),
            )
            .where((s) => s.id.isNotEmpty)
            .toList(),
      );
    } on DioException catch (e) {
      throw _paymentExceptionFromDio(e, 'Unable to load Short Notes pricing.');
    }
  }

  /// `POST /short-notes/purchases`
  Future<PurchaseSubmitResult> createShortNotesPurchase({
    required bool allSubjects,
    List<String> subjectIds = const [],
    int? gradeLevel,
  }) async {
    final body = <String, dynamic>{};
    if (allSubjects) {
      body['scope'] = 'ALL_SUBJECTS';
      body['allSubjects'] = true;
    } else if (subjectIds.length == 1) {
      body['scope'] = 'SUBJECT';
      body['subjectId'] = subjectIds.first;
    } else {
      body['scope'] = 'SUBJECT';
      body['subjectIds'] = subjectIds;
    }
    if (gradeLevel != null && gradeLevel > 0) {
      body['gradeLevel'] = gradeLevel;
    }

    return _submitPurchase(
      path: ApiEndpoints.shortNotesPurchases,
      body: body,
      fallbackError: 'Unable to create Short Notes purchase request.',
    );
  }

  /// `GET /short-notes/purchases`
  Future<List<PurchaseRecord>> getShortNotesPurchases() async {
    try {
      final response = await _apiClient.client.get(
        ApiEndpoints.shortNotesPurchases,
      );
      final items = _extractList(response.data, ['purchases', 'items']);
      return items
          .map((e) => PurchaseRecord.fromJson(e, category: 'Short Notes'))
          .toList();
    } on DioException catch (e) {
      throw _paymentExceptionFromDio(
        e,
        'Unable to load Short Notes purchases.',
      );
    }
  }

  /// `POST /student/redeem-key`
  Future<RedeemKeyResult> redeemActivationKey(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      throw const PaymentException('Please enter a school activation code.');
    }
    try {
      final response = await _apiClient.client.post(
        ApiEndpoints.redeemKey,
        data: {'code': trimmed},
      );
      await _cache.clearAll();
      await NationalExamService.notifyExamStateChanged(cache: _cache);
      final data = response.data;
      if (data is Map) {
        return RedeemKeyResult.fromJson(Map<String, dynamic>.from(data));
      }
      return const RedeemKeyResult(
        message: 'Activation key redeemed successfully.',
      );
    } on DioException catch (e) {
      throw _paymentExceptionFromDio(e, 'Invalid or expired activation key.');
    }
  }

  Future<PurchaseSubmitResult> _submitPurchase({
    required String path,
    required Map<String, dynamic> body,
    required String fallbackError,
  }) async {
    try {
      final response = await _apiClient.client.post(path, data: body);
      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
      final purchaseMap = data['purchase'] is Map
          ? Map<String, dynamic>.from(data['purchase'] as Map)
          : data;
      final status =
          (purchaseMap['status'] ?? data['status'] ?? 'PENDING').toString();
      if (status.toUpperCase() == 'APPROVED' ||
          status.toUpperCase() == 'CONFIRMED') {
        await _cache.clearAll();
      await NationalExamService.notifyExamStateChanged(cache: _cache);
      } else {
        await _cache.invalidate(StorageKeys.paymentsCatalogCache);
      }
      return PurchaseSubmitResult(
        purchaseId: (purchaseMap['id'] ??
                purchaseMap['purchaseId'] ??
                data['purchaseId'])
            ?.toString(),
        status: status,
        message: (data['message'] ??
                'Purchase request submitted via Chapa and marked as $status.')
            .toString(),
        checkoutUrl: (data['checkoutUrl'] ??
                data['paymentUrl'] ??
                purchaseMap['checkoutUrl'])
            ?.toString(),
      );
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      final respData = e.response?.data;
      if (statusCode == 409 && respData is Map) {
        final existingId = respData['purchaseId']?.toString();
        final msg = (respData['message'] ??
                'A pending purchase request already exists for this selection.')
            .toString();
        return PurchaseSubmitResult(
          purchaseId: existingId,
          status: 'PENDING',
          message: msg,
          isConflictPending: true,
        );
      }
      throw _paymentExceptionFromDio(e, fallbackError);
    }
  }

  PaymentException _paymentExceptionFromDio(
    DioException error,
    String fallback,
  ) {
    final failure = AppFailure.fromDio(error, fallbackMessage: fallback);
    return PaymentException(
      failure.message,
      statusCode: failure.statusCode,
      failureKind: failure.failureKind,
    );
  }
}
