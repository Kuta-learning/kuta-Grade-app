/// Access information returned by the backend for exams and short notes.
///
/// The backend remains the source of truth. This model only translates the
/// response into a small set of UI states so the Flutter screens do not need
/// to know the backend's exact casing or field aliases.
enum ContentAccessState { free, preview, locked, purchased }

class ContentAccess {
  final ContentAccessState state;
  final num? price;
  final String currency;
  final int previewQuestionLimit;

  /// False when the backend did not send access metadata. This lets an older
  /// response continue behaving as it did before access control was added.
  final bool isSpecified;

  const ContentAccess({
    required this.state,
    this.price,
    this.currency = '',
    this.previewQuestionLimit = 0,
    this.isSpecified = true,
  });

  const ContentAccess.free({
    this.price,
    this.currency = '',
    this.previewQuestionLimit = 0,
    this.isSpecified = false,
  }) : state = ContentAccessState.free;

  bool get isFree => state == ContentAccessState.free;
  bool get isPreview => state == ContentAccessState.preview;
  bool get isLocked => state == ContentAccessState.locked;
  bool get isPurchased => state == ContentAccessState.purchased;
  bool get canViewFullContent => isFree || isPurchased;
  bool get requiresPurchase => isLocked;

  String get label {
    switch (state) {
      case ContentAccessState.free:
        return 'Free';
      case ContentAccessState.preview:
        return 'Preview';
      case ContentAccessState.locked:
        return 'Locked';
      case ContentAccessState.purchased:
        return 'Purchased';
    }
  }

  ContentAccess copyWith({
    ContentAccessState? state,
    num? price,
    String? currency,
    int? previewQuestionLimit,
    bool? isSpecified,
  }) {
    return ContentAccess(
      state: state ?? this.state,
      price: price ?? this.price,
      currency: currency ?? this.currency,
      previewQuestionLimit: previewQuestionLimit ?? this.previewQuestionLimit,
      isSpecified: isSpecified ?? this.isSpecified,
    );
  }

  factory ContentAccess.fromJson(
    Map<String, dynamic> json, {
    ContentAccess? fallback,
    bool forShortNotes = false,
  }) {
    final nested =
        _asMap(json['access']) ??
        _asMap(json['accessInfo']) ??
        _asMap(json['entitlement']);
    final source = <String, dynamic>{...?nested, ...json};

    final hasMetadata =
        _accessKeys.any(source.containsKey) ||
        _knownAccessState(source['status']);
    if (!hasMetadata) return fallback ?? const ContentAccess.free();

    final rawState =
        (source['accessType'] ??
                source['accessStatus'] ??
                source['purchaseStatus'] ??
                source['accessLevel'] ??
                source['contentAccess'] ??
                (source['access'] is String ? source['access'] : null) ??
                (source['entitlement'] is String
                    ? source['entitlement']
                    : null) ??
                source['status'])
            ?.toString()
            .trim()
            .toUpperCase();

    final individualPurchase =
        _asBool(source['isPurchased']) == true ||
        _asBool(source['purchased']) == true ||
        rawState == 'PURCHASED';

    final genericUnlock =
        _asBool(source['hasAccess']) == true ||
        _asBool(source['isUnlocked']) == true ||
        _asBool(source['unlocked']) == true ||
        rawState == 'UNLOCKED' ||
        rawState == 'FULL_ACCESS';

    final explicitFree =
        _asBool(source['isFree']) == true ||
        rawState == 'FREE' ||
        rawState == 'OPEN' ||
        rawState == 'PUBLIC';

    final purchased =
        individualPurchase || (!forShortNotes && genericUnlock);

    final isFree = explicitFree || (forShortNotes && genericUnlock);

    final isPreview =
        rawState == 'PREVIEW' || rawState == 'LIMITED' || rawState == 'SAMPLE';

    final explicitlyLocked =
        _asBool(source['isLocked']) == true ||
        _asBool(source['requiresPurchase']) == true ||
        _asBool(source['isPurchaseRequired']) == true ||
        _asBool(source['isShortNotesPurchaseRequired']) == true ||
        _asBool(source['requiresPayment']) == true ||
        _asBool(source['isPaid']) == true ||
        _asBool(source['paid']) == true ||
        (source.containsKey('isUnlocked') &&
            _asBool(source['isUnlocked']) == false) ||
        (source.containsKey('unlocked') &&
            _asBool(source['unlocked']) == false) ||
        (source.containsKey('hasAccess') &&
            _asBool(source['hasAccess']) == false) ||
        rawState == 'PAID' ||
        rawState == 'LOCKED' ||
        rawState == 'REQUIRES_PURCHASE';

    final price = _asNum(source['price'] ?? source['amount']);
    final state = (forShortNotes && explicitFree)
        ? ContentAccessState.free
        : purchased
        ? ContentAccessState.purchased
        : isFree
        ? ContentAccessState.free
        : isPreview
        ? ContentAccessState.preview
        : explicitlyLocked || (price != null && price > 0)
        ? ContentAccessState.locked
        : (fallback?.state ?? ContentAccessState.free);

    return ContentAccess(
      state: state,
      price: price ?? fallback?.price,
      currency:
          (source['currency'] ??
                  source['currencyCode'] ??
                  fallback?.currency ??
                  '')
              .toString(),
      previewQuestionLimit:
          _asInt(
            source['previewQuestionLimit'] ??
                source['previewQuestions'] ??
                source['sampleQuestionLimit'],
          ) ??
          fallback?.previewQuestionLimit ??
          0,
      isSpecified: true,
    );
  }

  Map<String, dynamic> toJson() => {
    'accessType': state.name == 'locked' ? 'PAID' : state.name.toUpperCase(),
    'isPurchased': isPurchased,
    if (price != null) 'price': price,
    if (currency.isNotEmpty) 'currency': currency,
    if (previewQuestionLimit > 0) 'previewQuestionLimit': previewQuestionLimit,
  };

  static const _accessKeys = <String>{
    'access',
    'accessInfo',
    'accessType',
    'accessStatus',
    'purchaseStatus',
    'accessLevel',
    'contentAccess',
    'entitlement',
    'isFree',
    'isPurchased',
    'purchased',
    'hasAccess',
    'isUnlocked',
    'unlocked',
    'isLocked',
    'requiresPurchase',
    'isPurchaseRequired',
    'isShortNotesPurchaseRequired',
    'requiresPayment',
    'isPaid',
    'paid',
    'price',
    'amount',
    'currency',
    'currencyCode',
    'previewQuestionLimit',
    'previewQuestions',
    'sampleQuestionLimit',
  };

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map((key, value) => MapEntry(key.toString(), value));
    }
    return null;
  }

  static bool _knownAccessState(dynamic value) {
    final normalized = value?.toString().trim().toUpperCase();
    return const {
      'FREE',
      'OPEN',
      'PUBLIC',
      'PREVIEW',
      'LIMITED',
      'SAMPLE',
      'PAID',
      'LOCKED',
      'REQUIRES_PURCHASE',
      'PURCHASED',
      'UNLOCKED',
      'FULL_ACCESS',
    }.contains(normalized);
  }

  static bool? _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is String) {
      if (value.toLowerCase() == 'true') return true;
      if (value.toLowerCase() == 'false') return false;
    }
    return null;
  }

  static num? _asNum(dynamic value) {
    if (value is num) return value;
    if (value is String) return num.tryParse(value);
    return null;
  }

  static int? _asInt(dynamic value) {
    final number = _asNum(value);
    return number?.toInt();
  }
}

/// Uses item-level metadata when present, otherwise inherits the access state
/// of its parent subject/detail response.
ContentAccess resolveContentAccess(
  ContentAccess item,
  ContentAccess inherited,
) => item.isSpecified ? item : inherited;

/// Short notes never support preview access. If a generic backend payload
/// labels a note as PREVIEW, the notes UI must treat it as locked until the
/// backend supplies purchased access.
ContentAccess shortNoteAccess(ContentAccess access) => access.isPreview
    ? access.copyWith(state: ContentAccessState.locked)
    : access;

/// Parses Short Notes access metadata with Short Notes rules: open-access notes
/// stay FREE, generic unlock/entitlement flags (e.g. institutional licenses)
/// grant availability without being labeled an individual purchase, and any
/// preview state is locked.
ContentAccess shortNoteAccessFromJson(
  Map<String, dynamic> json, {
  ContentAccess? fallback,
}) =>
    shortNoteAccess(
      ContentAccess.fromJson(json, fallback: fallback, forShortNotes: true),
    );
