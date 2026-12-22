import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/cache/cache_response.dart';
import '../../../core/constants/academic_stream.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/utils/responsive_layout.dart';
import '../../../core/widgets/app_loading_indicator.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../authentication/bloc/auth_bloc.dart';
import '../../profile/bloc/profile_bloc.dart';
import '../models/payment_models.dart';
import '../services/payment_service.dart';

const Color _paymentOutlineBlue = Color(0xFF1E5BB0);

/// Payments & Access screen backed by the Kuta API:
/// - National Exam bundles (`ALL_SUBJECTS`, `SUBJECT`, `YEAR`, `MULTI_EXAM`)
/// - Short Notes packages (`SUBJECT`, `ALL_SUBJECTS`)
/// - School Activation Key redemption (`/student/redeem-key`)
/// - Combined Purchase History (`/national-exams/purchases` & `/short-notes/purchases`)
class PaymentsScreen extends StatefulWidget {
  final PaymentService? paymentService;
  final int initialTabIndex;

  const PaymentsScreen({
    super.key,
    this.paymentService,
    this.initialTabIndex = 0,
  });

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen>
    with SingleTickerProviderStateMixin {
  late final PaymentService _service;
  late final TabController _tabController;

  // Student grade & stream context for pricing filters
  int _gradeLevel = 12;
  String? _stream = 'NATURAL';

  // Loaded catalog & history state
  StreamSubscription<CacheResponse<PaymentCatalogSnapshot>>? _catalogSub;
  bool _hasLoadedOnce = false;
  bool _isLoading = true;
  String? _loadError;
  List<PaymentYearBundle> _years = [];
  List<PaymentSubjectOption> _examSubjects = [];
  ShortNotesPricingSummary _shortNotesPricing = const ShortNotesPricingSummary();
  List<PurchaseRecord> _purchases = [];

  // Exam Bundles selection state
  ExamPurchaseScope _examScope = ExamPurchaseScope.allSubjects;
  final Set<String> _selectedExamSubjectIds = {};
  int? _selectedYear;
  String? _multiExamFilterSubjectId;
  bool _isLoadingExams = false;
  List<PaymentExamOption> _subjectExams = [];
  final Set<String> _selectedExamIds = {};
  bool _includeShortNotesWithExams = false;
  bool _isSubmittingExamPurchase = false;

  // Short Notes selection state
  bool _shortNotesAllSubjects = true;
  final Set<String> _selectedNoteSubjectIds = {};
  bool _isSubmittingNotesPurchase = false;

  // School Activation Code state
  final _keyController = TextEditingController();
  bool _isRedeemingKey = false;
  RedeemKeyResult? _redeemResult;

  @override
  void initState() {
    super.initState();
    _service = widget.paymentService ?? PaymentService();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
    );
    _hydrateAcademicContext();
    _loadData();
  }

  void _hydrateAcademicContext() {
    try {
      final profileState = context.read<ProfileBloc>().state;
      if (profileState is ProfileLoaded) {
        final grade = profileState.profile.gradeLevel?.numericValue;
        if (grade != null && grade > 0) _gradeLevel = grade;
        _stream = profileState.profile.academicStream?.name.toUpperCase();
        return;
      }
    } catch (_) {}

    try {
      final authState = context.read<AuthBloc>().state;
      if (authState is AuthAuthenticated) {
        final grade = authState.user.gradeLevel?.numericValue;
        if (grade != null && grade > 0) _gradeLevel = grade;
        _stream = authState.user.academicStream?.name.toUpperCase();
      }
    } catch (_) {}

    if (_gradeLevel != 12) {
      _stream = null;
    } else {
      _stream ??= 'NATURAL';
    }
  }

  @override
  void dispose() {
    _catalogSub?.cancel();
    _tabController.dispose();
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    _catalogSub?.cancel();
    _catalogSub = null;

    setState(() {
      if (!_hasLoadedOnce) _isLoading = true;
      _loadError = null;
    });

    final completer = Completer<void>();

    _catalogSub = _service
        .watchPaymentCatalog(
          gradeLevel: _gradeLevel,
          stream: _stream,
          forceRefresh: forceRefresh,
        )
        .listen(
      (event) {
        if (!mounted) {
          if (!completer.isCompleted) completer.complete();
          return;
        }
        final snap = event.data;
        setState(() {
          _years = snap.years;
          _examSubjects = snap.examSubjects;
          _shortNotesPricing = snap.shortNotesPricing;
          _purchases = snap.purchases;
          _hasLoadedOnce = true;
          _isLoading = false;
          _loadError = null;

          if (_selectedYear != null &&
              !snap.years.any((y) => y.year == _selectedYear)) {
            _selectedYear = null;
          }
          _selectedExamSubjectIds.removeWhere(
            (id) => !snap.examSubjects.any((s) => s.id == id),
          );
          if (_multiExamFilterSubjectId != null &&
              !snap.examSubjects.any((s) => s.id == _multiExamFilterSubjectId)) {
            _multiExamFilterSubjectId = null;
            _subjectExams = [];
            _selectedExamIds.clear();
          }
          if (_multiExamFilterSubjectId == null &&
              snap.examSubjects.isNotEmpty) {
            _multiExamFilterSubjectId = snap.examSubjects.first.id;
          }
        });

        if (_examScope == ExamPurchaseScope.multiExam &&
            _multiExamFilterSubjectId != null) {
          _loadExamsForSubject(
            _multiExamFilterSubjectId!,
            forceRefresh: forceRefresh,
          );
        }

        if (!completer.isCompleted) completer.complete();
      },
      onDone: () {
        _catalogSub = null;
        if (!completer.isCompleted) completer.complete();
      },
      onError: (Object error) {
        if (!mounted) {
          if (!completer.isCompleted) completer.complete();
          return;
        }
        if (_hasLoadedOnce) {
          AppSnackBar.showError(context, error.toString());
        } else {
          setState(() {
            _isLoading = false;
            _loadError = error.toString();
          });
        }
        if (!completer.isCompleted) completer.complete();
      },
    );

    return completer.future;
  }

  Future<void> _loadExamsForSubject(
    String subjectId, {
    bool forceRefresh = false,
  }) async {
    setState(() {
      _multiExamFilterSubjectId = subjectId;
      _isLoadingExams = true;
    });
    try {
      final exams = await _service.getCachedExamsBySubject(
        subjectId,
        gradeLevel: _gradeLevel,
        stream: _stream,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _subjectExams = exams;
        _isLoadingExams = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingExams = false);
      AppSnackBar.showError(context, e.toString());
    }
  }

  Future<void> _submitExamPurchase() async {
    switch (_examScope) {
      case ExamPurchaseScope.subject:
        if (_selectedExamSubjectIds.isEmpty) {
          AppSnackBar.showError(
            context,
            'Select at least one subject to bundle.',
          );
          return;
        }
        break;
      case ExamPurchaseScope.year:
        if (_selectedYear == null) {
          AppSnackBar.showError(context, 'Select an exam year bundle.');
          return;
        }
        break;
      case ExamPurchaseScope.multiExam:
        if (_selectedExamIds.isEmpty) {
          AppSnackBar.showError(
            context,
            'Select at least one specific exam paper.',
          );
          return;
        }
        break;
      case ExamPurchaseScope.allSubjects:
        break;
    }

    setState(() => _isSubmittingExamPurchase = true);
    try {
      final result = await _service.createExamPurchase(
        scope: _examScope,
        subjectIds: _selectedExamSubjectIds.toList(),
        year: _selectedYear,
        examIds: _selectedExamIds.toList(),
        gradeLevel: _gradeLevel,
        includesExams: true,
        includesShortNotes: _includeShortNotesWithExams,
      );
      if (!mounted) return;
      if (result.isConflictPending) {
        AppSnackBar.showInfo(
          context,
          result.message,
          title: 'Pending Request Exists',
        );
        _tabController.animateTo(2);
      } else {
        AppSnackBar.showSuccess(
          context,
          result.message,
          title: 'Chapa Payment Request',
        );
      }
      await _loadData(forceRefresh: true);
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _isSubmittingExamPurchase = false);
    }
  }

  Future<void> _submitShortNotesPurchase() async {
    if (!_shortNotesAllSubjects && _selectedNoteSubjectIds.isEmpty) {
      AppSnackBar.showError(
        context,
        'Select at least one Short Notes subject.',
      );
      return;
    }

    setState(() => _isSubmittingNotesPurchase = true);
    try {
      final result = await _service.createShortNotesPurchase(
        allSubjects: _shortNotesAllSubjects,
        subjectIds: _selectedNoteSubjectIds.toList(),
        gradeLevel: _gradeLevel,
      );
      if (!mounted) return;
      if (result.isConflictPending) {
        AppSnackBar.showInfo(
          context,
          result.message,
          title: 'Pending Request Exists',
        );
        _tabController.animateTo(2);
      } else {
        AppSnackBar.showSuccess(
          context,
          result.message,
          title: 'Chapa Payment Request',
        );
      }
      await _loadData(forceRefresh: true);
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _isSubmittingNotesPurchase = false);
    }
  }

  Future<void> _redeemActivationKey() async {
    final code = _keyController.text.trim();
    if (code.isEmpty) {
      AppSnackBar.showError(context, 'Enter your school activation code.');
      return;
    }

    setState(() => _isRedeemingKey = true);
    try {
      final result = await _service.redeemActivationKey(code);
      if (!mounted) return;
      _keyController.clear();
      setState(() => _redeemResult = result);
      AppSnackBar.showSuccess(
        context,
        result.message,
        title: 'Access Unlocked',
      );
      await _loadData(forceRefresh: true);
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _isRedeemingKey = false);
    }
  }

  double? _estimateExamBundlePrice() {
    switch (_examScope) {
      case ExamPurchaseScope.allSubjects:
        return null;
      case ExamPurchaseScope.subject:
        double total = 0;
        var hasPrice = false;
        for (final s in _examSubjects) {
          if (_selectedExamSubjectIds.contains(s.id) && s.price != null) {
            total += s.price!;
            hasPrice = true;
          }
        }
        return hasPrice ? total : null;
      case ExamPurchaseScope.year:
        final match = _years.where((y) => y.year == _selectedYear).firstOrNull;
        return match?.price;
      case ExamPurchaseScope.multiExam:
        double total = 0;
        var hasPrice = false;
        for (final e in _subjectExams) {
          if (_selectedExamIds.contains(e.id) && e.price != null) {
            total += e.price!;
            hasPrice = true;
          }
        }
        return hasPrice ? total : null;
    }
  }

  double? _estimateShortNotesPrice() {
    if (_shortNotesAllSubjects) {
      return _shortNotesPricing.allSubjectsPrice;
    }
    final subjects = _shortNotesSubjectsList;
    double total = 0;
    var hasPrice = false;
    for (final s in subjects) {
      if (_selectedNoteSubjectIds.contains(s.id) && s.shortNotesPrice != null) {
        total += s.shortNotesPrice!;
        hasPrice = true;
      }
    }
    return hasPrice ? total : null;
  }

  List<PaymentSubjectOption> get _shortNotesSubjectsList {
    if (_shortNotesPricing.subjects.isNotEmpty) {
      return _shortNotesPricing.subjects;
    }
    return _examSubjects;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: AppColors.brandPrimary,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Payments & Bundles',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.headlineMd
              .copyWith(
                fontWeight: FontWeight.w600,
                color: Colors.white,
              )
              .responsive(context),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.orange500,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelPadding: ResponsiveLayout.symmetric(context, horizontal: 6),
          labelStyle: AppTypography.labelMdSemiBold
              .copyWith(
                fontFamily: AppTypography.fontFamilyPoppins,
              )
              .responsive(context),
          unselectedLabelStyle: AppTypography.labelMdMedium
              .copyWith(
                fontFamily: AppTypography.fontFamilyPoppins,
              )
              .responsive(context),
          tabs: const [
            Tab(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Exam Bundles', maxLines: 1),
              ),
            ),
            Tab(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Short Notes', maxLines: 1),
              ),
            ),
            Tab(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Code & History', maxLines: 1),
              ),
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(
              child: AppLoadingIndicator(color: AppColors.orange500),
            )
          : _loadError != null
              ? _ErrorRetryView(
                  message: _loadError!,
                  onRetry: () => _loadData(forceRefresh: true),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildExamBundlesTab(),
                    _buildShortNotesTab(),
                    _buildCodeAndHistoryTab(),
                  ],
                ),
    );
  }

  Widget _buildTabScroll({required List<Widget> children}) {
    final contentMaxWidth =
        ResponsiveLayout.isTablet(context) ? 560.0 : double.infinity;
    return RefreshIndicator(
      onRefresh: () => _loadData(forceRefresh: true),
      color: AppColors.brandPrimary,
      child: ListView(
        padding: ResponsiveLayout.only(
          context,
          left: 16,
          top: 16,
          right: 16,
          bottom: 32,
        ),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: contentMaxWidth),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGradeSummaryCard() {
    final streamLabel =
        _gradeLevel == 12 ? AcademicStream.fromString(_stream)?.displayName : null;
    final isLargeText = MediaQuery.textScalerOf(context).scale(10) > 11.5;

    final iconBox = Container(
      padding: ResponsiveLayout.all(context, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(
          ResponsiveLayout.size(context, 12.0, min: 10.0),
        ),
      ),
      child: Icon(
        Icons.school_outlined,
        color: _paymentOutlineBlue,
        size: ResponsiveLayout.size(context, 20.0, min: 18.0),
      ),
    );
    final planText = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Your Academic Plan',
          style: AppTypography.labelSm
              .copyWith(
                fontFamily: AppTypography.fontFamilyPoppins,
                color: AppColors.textSecondary,
              )
              .responsive(context),
        ),
        ResponsiveLayout.vGap(context, 2),
        Text(
          streamLabel != null
              ? 'Grade $_gradeLevel • $streamLabel'
              : 'Grade $_gradeLevel',
          style: AppTypography.titleMd
              .copyWith(
                fontSize: 15,
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              )
              .responsive(context),
        ),
      ],
    );
    final planBadge = Container(
      padding: ResponsiveLayout.symmetric(context, horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(
          ResponsiveLayout.size(context, 8.0, min: 6.0),
        ),
        border: Border.all(color: _paymentOutlineBlue, width: 1.2),
      ),
      child: Text(
        'Active Profile',
        style: AppTypography.labelSm
            .copyWith(
              fontFamily: AppTypography.fontFamilyPoppins,
              color: _paymentOutlineBlue,
              fontWeight: FontWeight.w600,
            )
            .responsive(context),
      ),
    );

    return _PaymentCard(
      child: isLargeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    iconBox,
                    ResponsiveLayout.hGap(context, 12),
                    Expanded(child: planText),
                  ],
                ),
                ResponsiveLayout.vGap(context, 8),
                planBadge,
              ],
            )
          : Row(
              children: [
                iconBox,
                ResponsiveLayout.hGap(context, 12),
                Expanded(child: planText),
                ResponsiveLayout.hGap(context, 8),
                planBadge,
              ],
            ),
    );
  }

  Widget _buildExamBundlesTab() {
    final estimated = _estimateExamBundlePrice();
    return _buildTabScroll(
      children: [
        _buildGradeSummaryCard(),
        ResponsiveLayout.vGap(context, 12),
        _PaymentCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Choose Bundle Type',
                style: AppTypography.titleMd
                    .copyWith(
                      fontSize: 15,
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    )
                    .responsive(context),
              ),
              ResponsiveLayout.vGap(context, 10),
              Wrap(
                spacing: ResponsiveLayout.size(context, 8),
                runSpacing: ResponsiveLayout.size(context, 8),
                children: ExamPurchaseScope.values.map((scope) {
                  final selected = _examScope == scope;
                  return _BlueOutlineChip(
                    label: scope.label,
                    selected: selected,
                    onTap: () {
                      setState(() => _examScope = scope);
                      if (scope == ExamPurchaseScope.multiExam &&
                          _subjectExams.isEmpty &&
                          _multiExamFilterSubjectId != null) {
                        _loadExamsForSubject(_multiExamFilterSubjectId!);
                      }
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        ResponsiveLayout.vGap(context, 12),
        _buildScopeSelectionCard(),
        ResponsiveLayout.vGap(context, 12),
        _PaymentCard(
          child: SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            activeTrackColor: AppColors.orange500,
            value: _includeShortNotesWithExams,
            onChanged: (value) =>
                setState(() => _includeShortNotesWithExams = value),
            title: Text(
              'Bundle Short Notes with Exams',
              style: AppTypography.labelMd
                  .copyWith(
                    fontFamily: AppTypography.fontFamilyPoppins,
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w500,
                  )
                  .responsive(context),
            ),
            subtitle: Text(
              'Unlock curriculum Short Notes alongside the selected exam bundle.',
              style: AppTypography.labelMdMedium
                  .copyWith(color: AppColors.textSecondary)
                  .responsive(context),
            ),
          ),
        ),
        ResponsiveLayout.vGap(context, 16),
        _SubmitPaymentButton(
          label: estimated != null
              ? 'Pay ${estimated.toStringAsFixed(0)} ETB via Chapa'
              : 'Submit Chapa Payment Request',
          isLoading: _isSubmittingExamPurchase,
          onPressed: _submitExamPurchase,
        ),
      ],
    );
  }

  Widget _buildScopeSelectionCard() {
    switch (_examScope) {
      case ExamPurchaseScope.allSubjects:
        return _PaymentCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: ResponsiveLayout.all(context, 10),
                decoration: BoxDecoration(
                  color: AppColors.brandPrimary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(
                    ResponsiveLayout.size(context, 12.0, min: 10.0),
                  ),
                ),
                child: Icon(
                  Icons.all_inclusive_rounded,
                  color: AppColors.brandPrimary,
                  size: ResponsiveLayout.size(context, 24.0, min: 22.0),
                ),
              ),
              ResponsiveLayout.hGap(context, 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'All Subjects & All Exam Years (Grade $_gradeLevel)',
                      style: AppTypography.titleMd
                          .copyWith(
                            fontSize: 15,
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          )
                          .responsive(context),
                    ),
                    ResponsiveLayout.vGap(context, 4),
                    Text(
                      'Unlocks full access across ${_examSubjects.length} subjects '
                      'and ${_years.length} available exam years for your grade.',
                      style: AppTypography.labelMdMedium
                          .copyWith(
                            color: AppColors.textSecondary,
                            height: 1.4,
                          )
                          .responsive(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

      case ExamPurchaseScope.subject:
        return _PaymentCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Select Subjects (All Years Included)',
                style: AppTypography.titleMd
                    .copyWith(
                      fontSize: 15,
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    )
                    .responsive(context),
              ),
              ResponsiveLayout.vGap(context, 8),
              if (_examSubjects.isEmpty)
                const _EmptyNotice('No subjects found for this grade.')
              else
                ..._examSubjects.map((subject) {
                  final selected = _selectedExamSubjectIds.contains(subject.id);
                  return _SelectableItemTile(
                    title: subject.name,
                    subtitle: '${subject.examCount} exam papers',
                    priceLabel: subject.price != null
                        ? '${subject.price!.toStringAsFixed(0)} ${subject.currency}'
                        : null,
                    isUnlocked: subject.isExamsUnlocked,
                    isSelected: selected,
                    onTap: () {
                      setState(() {
                        if (selected) {
                          _selectedExamSubjectIds.remove(subject.id);
                        } else {
                          _selectedExamSubjectIds.add(subject.id);
                        }
                      });
                    },
                  );
                }),
            ],
          ),
        );

      case ExamPurchaseScope.year:
        return _PaymentCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Select Exam Year (All Subjects)',
                style: AppTypography.titleMd
                    .copyWith(
                      fontSize: 15,
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    )
                    .responsive(context),
              ),
              ResponsiveLayout.vGap(context, 8),
              if (_years.isEmpty)
                const _EmptyNotice('No exam years available for this grade.')
              else
                ..._years.map((yearBundle) {
                  final selected = _selectedYear == yearBundle.year;
                  return _SelectableItemTile(
                    title: yearBundle.label,
                    subtitle: yearBundle.examCount != null
                        ? '${yearBundle.examCount} exams across subjects'
                        : 'Year ${yearBundle.year} bundle',
                    priceLabel: yearBundle.price != null
                        ? '${yearBundle.price!.toStringAsFixed(0)} ${yearBundle.currency}'
                        : null,
                    isUnlocked: yearBundle.isUnlocked,
                    isSelected: selected,
                    onTap: () =>
                        setState(() => _selectedYear = yearBundle.year),
                  );
                }),
            ],
          ),
        );

      case ExamPurchaseScope.multiExam:
        return _PaymentCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Select Individual Exam Papers',
                style: AppTypography.titleMd
                    .copyWith(
                      fontSize: 15,
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    )
                    .responsive(context),
              ),
              ResponsiveLayout.vGap(context, 10),
              if (_examSubjects.isNotEmpty) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _examSubjects.map((s) {
                      final active = _multiExamFilterSubjectId == s.id;
                      return Padding(
                        padding: EdgeInsets.only(
                          right: ResponsiveLayout.size(context, 8),
                        ),
                        child: _BlueOutlineChip(
                          label: s.name,
                          selected: active,
                          onTap: () => _loadExamsForSubject(s.id),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                ResponsiveLayout.vGap(context, 12),
              ],
              if (_isLoadingExams)
                Padding(
                  padding: ResponsiveLayout.symmetric(context, vertical: 20),
                  child: const Center(
                    child: AppLoadingIndicator(color: AppColors.orange500),
                  ),
                )
              else if (_subjectExams.isEmpty)
                const _EmptyNotice('No exams available for this subject.')
              else
                ..._subjectExams.map((exam) {
                  final selected = _selectedExamIds.contains(exam.id);
                  return _SelectableItemTile(
                    title: exam.title,
                    subtitle: exam.year != null ? 'Year ${exam.year}' : null,
                    priceLabel: exam.price != null
                        ? '${exam.price!.toStringAsFixed(0)} ${exam.currency}'
                        : null,
                    isUnlocked: exam.isUnlocked,
                    isSelected: selected,
                    onTap: () {
                      setState(() {
                        if (selected) {
                          _selectedExamIds.remove(exam.id);
                        } else {
                          _selectedExamIds.add(exam.id);
                        }
                      });
                    },
                  );
                }),
            ],
          ),
        );
    }
  }

  Widget _buildShortNotesTab() {
    final subjects = _shortNotesSubjectsList;
    final estimated = _estimateShortNotesPrice();

    return _buildTabScroll(
      children: [
        _buildGradeSummaryCard(),
        ResponsiveLayout.vGap(context, 12),
        _PaymentCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Short Notes Package',
                style: AppTypography.titleMd
                    .copyWith(
                      fontSize: 15,
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    )
                    .responsive(context),
              ),
              ResponsiveLayout.vGap(context, 10),
              Wrap(
                spacing: ResponsiveLayout.size(context, 8),
                runSpacing: ResponsiveLayout.size(context, 8),
                children: [
                  _BlueOutlineChip(
                    label: 'All Subjects',
                    selected: _shortNotesAllSubjects,
                    onTap: () =>
                        setState(() => _shortNotesAllSubjects = true),
                  ),
                  _BlueOutlineChip(
                    label: 'Select Subject(s)',
                    selected: !_shortNotesAllSubjects,
                    onTap: () =>
                        setState(() => _shortNotesAllSubjects = false),
                  ),
                ],
              ),
              ResponsiveLayout.vGap(context, 12),
              if (_shortNotesAllSubjects)
                _SelectableItemTile(
                  title: 'All Short Notes (Grade $_gradeLevel)',
                  subtitle: 'Covers ${subjects.length} subjects',
                  priceLabel: _shortNotesPricing.allSubjectsPrice != null
                      ? '${_shortNotesPricing.allSubjectsPrice!.toStringAsFixed(0)} ${_shortNotesPricing.currency}'
                      : null,
                  isUnlocked: _shortNotesPricing.isAllUnlocked,
                  isSelected: true,
                  onTap: () {},
                )
              else if (subjects.isEmpty)
                const _EmptyNotice('No Short Notes subjects found.')
              else
                ...subjects.map((subject) {
                  final selected =
                      _selectedNoteSubjectIds.contains(subject.id);
                  return _SelectableItemTile(
                    title: subject.name,
                    subtitle: subject.code,
                    priceLabel: subject.shortNotesPrice != null
                        ? '${subject.shortNotesPrice!.toStringAsFixed(0)} ${subject.currency}'
                        : null,
                    isUnlocked: subject.isShortNotesUnlocked,
                    isSelected: selected,
                    onTap: () {
                      setState(() {
                        if (selected) {
                          _selectedNoteSubjectIds.remove(subject.id);
                        } else {
                          _selectedNoteSubjectIds.add(subject.id);
                        }
                      });
                    },
                  );
                }),
            ],
          ),
        ),
        ResponsiveLayout.vGap(context, 16),
        _SubmitPaymentButton(
          label: estimated != null
              ? 'Pay ${estimated.toStringAsFixed(0)} ETB via Chapa'
              : 'Request Short Notes Access',
          isLoading: _isSubmittingNotesPurchase,
          onPressed: _submitShortNotesPurchase,
        ),
      ],
    );
  }

  Widget _buildCodeAndHistoryTab() {
    final fieldRadius = BorderRadius.circular(
      ResponsiveLayout.size(context, 12.0, min: 10.0),
    );
    return _buildTabScroll(
      children: [
        _PaymentCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.vpn_key_rounded,
                    color: AppColors.brandPrimary,
                    size: ResponsiveLayout.size(context, 20.0, min: 18.0),
                  ),
                  ResponsiveLayout.hGap(context, 8),
                  Expanded(
                    child: Text(
                      'Redeem School Activation Code',
                      style: AppTypography.titleMd
                          .copyWith(
                            fontSize: 15,
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          )
                          .responsive(context),
                    ),
                  ),
                ],
              ),
              ResponsiveLayout.vGap(context, 6),
              Text(
                'Have an institutional license code from your school? Enter it below to unlock covered subjects and notes immediately.',
                style: AppTypography.labelMdMedium
                    .copyWith(
                      color: AppColors.textSecondary,
                      height: 1.4,
                    )
                    .responsive(context),
              ),
              ResponsiveLayout.vGap(context, 12),
              TextField(
                controller: _keyController,
                textCapitalization: TextCapitalization.characters,
                style: AppTypography.bodyMdMedium
                    .copyWith(color: AppColors.textPrimary)
                    .responsive(context),
                decoration: InputDecoration(
                  hintText: 'KUTA-XXXX-XXXX',
                  hintStyle: AppTypography.bodyMd
                      .copyWith(color: const Color(0xFF94A3B8))
                      .responsive(context),
                  prefixIcon: Icon(
                    Icons.confirmation_number_outlined,
                    color: AppColors.brandPrimary,
                    size: ResponsiveLayout.size(context, 20.0, min: 18.0),
                  ),
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  contentPadding: ResponsiveLayout.symmetric(
                    context,
                    horizontal: 14,
                    vertical: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: fieldRadius,
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: fieldRadius,
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: fieldRadius,
                    borderSide: const BorderSide(
                      color: AppColors.brandPrimary,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              ResponsiveLayout.vGap(context, 12),
              SizedBox(
                width: double.infinity,
                height: ResponsiveLayout.size(context, 50.0, min: 48.0),
                child: ElevatedButton(
                  onPressed: _isRedeemingKey ? null : _redeemActivationKey,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.orange500,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 48),
                    padding: ResponsiveLayout.symmetric(
                      context,
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: fieldRadius,
                    ),
                  ),
                  child: _isRedeemingKey
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Activate School License',
                            maxLines: 1,
                            style: AppTypography.labelMd
                                .copyWith(
                                  fontFamily: AppTypography.fontFamilyPoppins,
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                )
                                .responsive(context),
                          ),
                        ),
                ),
              ),
              if (_redeemResult != null) ...[
                ResponsiveLayout.vGap(context, 12),
                Container(
                  width: double.infinity,
                  padding: ResponsiveLayout.all(context, 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: fieldRadius,
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _redeemResult!.message,
                        style: AppTypography.labelMdSemiBold
                            .copyWith(color: const Color(0xFF065F46))
                            .responsive(context),
                      ),
                      if (_redeemResult!.schoolName != null)
                        Text(
                          'School: ${_redeemResult!.schoolName}',
                          style: AppTypography.labelMdMedium
                              .copyWith(color: const Color(0xFF047857))
                              .responsive(context),
                        ),
                      if (_redeemResult!.summary != null)
                        Text(
                          'Package: ${_redeemResult!.summary}',
                          style: AppTypography.labelMdMedium
                              .copyWith(color: const Color(0xFF047857))
                              .responsive(context),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        ResponsiveLayout.vGap(context, 16),
        Text(
          'My Purchase Requests',
          style: AppTypography.titleMd
              .copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              )
              .responsive(context),
        ),
        ResponsiveLayout.vGap(context, 8),
        if (_purchases.isEmpty)
          const _PaymentCard(
            child: _EmptyNotice(
              'No payment requests yet. Choose an Exam or Short Notes bundle to get started.',
            ),
          )
        else
          ..._purchases.map(
            (record) => Padding(
              padding: EdgeInsets.only(
                bottom: ResponsiveLayout.size(context, 10),
              ),
              child: _PurchaseHistoryCard(record: record),
            ),
          ),
      ],
    );
  }
}

class _PaymentCard extends StatelessWidget {
  final Widget child;

  const _PaymentCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(
      ResponsiveLayout.size(context, 16.0, min: 12.0),
    );
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: ResponsiveLayout.all(context, 16),
          child: child,
        ),
      ),
    );
  }
}

class _SelectableItemTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? priceLabel;
  final bool isUnlocked;
  final bool isSelected;
  final VoidCallback onTap;

  const _SelectableItemTile({
    required this.title,
    this.subtitle,
    this.priceLabel,
    required this.isUnlocked,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(
      ResponsiveLayout.size(context, 12.0, min: 10.0),
    );
    final stackedTrailing = MediaQuery.textScalerOf(context).scale(13) > 15;
    final Widget? trailing = isUnlocked
        ? Container(
            padding: ResponsiveLayout.symmetric(
              context,
              horizontal: 8,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(
                ResponsiveLayout.size(context, 8.0, min: 6.0),
              ),
            ),
            child: Text(
              'Unlocked',
              style: AppTypography.labelSm
                  .copyWith(
                    fontFamily: AppTypography.fontFamilyPoppins,
                    color: const Color(0xFF047857),
                  )
                  .responsive(context),
            ),
          )
        : (priceLabel != null
            ? Text(
                priceLabel!,
                style: AppTypography.labelMdSemiBold
                    .copyWith(
                      fontFamily: AppTypography.fontFamilyPoppins,
                      color: AppColors.brandPrimary,
                    )
                    .responsive(context),
              )
            : null);

    return Padding(
      padding: EdgeInsets.only(bottom: ResponsiveLayout.size(context, 8)),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: ResponsiveLayout.symmetric(
            context,
            horizontal: 12,
            vertical: 12,
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.brandPrimary.withValues(alpha: 0.06)
                : const Color(0xFFF8FAFC),
            borderRadius: radius,
            border: Border.all(
              color: isSelected
                  ? AppColors.brandPrimary
                  : const Color(0xFFE2E8F0),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isSelected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: isSelected
                    ? AppColors.brandPrimary
                    : const Color(0xFF94A3B8),
                size: ResponsiveLayout.size(context, 22.0, min: 20.0),
              ),
              ResponsiveLayout.hGap(context, 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.labelMd
                          .copyWith(
                            fontFamily: AppTypography.fontFamilyPoppins,
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w500,
                          )
                          .responsive(context),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      ResponsiveLayout.vGap(context, 2),
                      Text(
                        subtitle!,
                        style: AppTypography.labelMdMedium
                            .copyWith(color: AppColors.textSecondary)
                            .responsive(context),
                      ),
                    ],
                    if (stackedTrailing && trailing != null) ...[
                      ResponsiveLayout.vGap(context, 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: trailing,
                      ),
                    ],
                  ],
                ),
              ),
              if (!stackedTrailing && trailing != null) ...[
                ResponsiveLayout.hGap(context, 8),
                trailing,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PurchaseHistoryCard extends StatelessWidget {
  final PurchaseRecord record;

  const _PurchaseHistoryCard({required this.record});

  @override
  Widget build(BuildContext context) {
    final upperStatus = record.status.toUpperCase();
    final (Color bg, Color fg) = switch (upperStatus) {
      'APPROVED' || 'CONFIRMED' || 'COMPLETED' => (
          const Color(0xFFECFDF5),
          const Color(0xFF047857),
        ),
      'REJECTED' || 'FAILED' || 'CANCELLED' => (
          const Color(0xFFFEF2F2),
          const Color(0xFFB91C1C),
        ),
      _ => (const Color(0xFFFFF7ED), const Color(0xFFC2410C)),
    };

    return _PaymentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: ResponsiveLayout.size(context, 8),
              runSpacing: ResponsiveLayout.size(context, 6),
              children: [
                Container(
                  padding: ResponsiveLayout.symmetric(
                    context,
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.brandPrimary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(
                      ResponsiveLayout.size(context, 6.0, min: 5.0),
                    ),
                  ),
                  child: Text(
                    record.category,
                    style: AppTypography.labelSm
                        .copyWith(
                          fontFamily: AppTypography.fontFamilyPoppins,
                          color: AppColors.brandPrimary,
                        )
                        .responsive(context),
                  ),
                ),
                Container(
                  padding: ResponsiveLayout.symmetric(
                    context,
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(
                      ResponsiveLayout.size(context, 8.0, min: 6.0),
                    ),
                  ),
                  child: Text(
                    upperStatus,
                    style: AppTypography.labelSm
                        .copyWith(
                          fontFamily: AppTypography.fontFamilyPoppins,
                          color: fg,
                        )
                        .responsive(context),
                  ),
                ),
              ],
            ),
          ),
          ResponsiveLayout.vGap(context, 8),
          Text(
            record.description,
            style: AppTypography.labelMd
                .copyWith(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                )
                .responsive(context),
          ),
          ResponsiveLayout.vGap(context, 4),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: ResponsiveLayout.size(context, 8),
              runSpacing: ResponsiveLayout.size(context, 4),
              children: [
                Text(
                  [
                    if (record.includesExams) 'Exams',
                    if (record.includesShortNotes) 'Short Notes',
                  ].join(' + '),
                  style: AppTypography.labelMdMedium
                      .copyWith(color: AppColors.textSecondary)
                      .responsive(context),
                ),
                if (record.amount != null)
                  Text(
                    '${record.amount!.toStringAsFixed(0)} ${record.currency}',
                    style: AppTypography.labelMdSemiBold
                        .copyWith(
                          fontFamily: AppTypography.fontFamilyPoppins,
                          color: AppColors.textPrimary,
                        )
                        .responsive(context),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SubmitPaymentButton extends StatelessWidget {
  final String label;
  final bool isLoading;
  final VoidCallback onPressed;

  const _SubmitPaymentButton({
    required this.label,
    required this.isLoading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: ResponsiveLayout.size(context, 50.0, min: 48.0),
      width: double.infinity,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.orange500,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 48),
          padding: ResponsiveLayout.symmetric(
            context,
            horizontal: 16,
            vertical: 12,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              ResponsiveLayout.size(context, 12.0, min: 10.0),
            ),
          ),
        ),
        child: isLoading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: Colors.white,
                ),
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: AppTypography.labelMd
                      .copyWith(
                        fontFamily: AppTypography.fontFamilyPoppins,
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      )
                      .responsive(context),
                ),
              ),
      ),
    );
  }
}

class _EmptyNotice extends StatelessWidget {
  final String text;

  const _EmptyNotice(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: ResponsiveLayout.symmetric(context, vertical: 12),
      child: Text(
        text,
        style: AppTypography.labelMdMedium
            .copyWith(color: AppColors.textSecondary)
            .responsive(context),
      ),
    );
  }
}

class _ErrorRetryView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorRetryView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final verticalPadding = ResponsiveLayout.size(context, 24.0);
        final minHeight = constraints.maxHeight - verticalPadding * 2;
        return SingleChildScrollView(
          padding: ResponsiveLayout.all(context, 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: minHeight > 0 ? minHeight : 0.0,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: ResponsiveLayout.isTablet(context) ? 560.0 : 420.0,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Unable to load payments',
                      textAlign: TextAlign.center,
                      style: AppTypography.titleMd
                          .copyWith(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          )
                          .responsive(context),
                    ),
                    ResponsiveLayout.vGap(context, 8),
                    Text(
                      message,
                      style: AppTypography.labelMdMedium
                          .copyWith(color: AppColors.textSecondary)
                          .responsive(context),
                      textAlign: TextAlign.center,
                    ),
                    ResponsiveLayout.vGap(context, 16),
                    OutlinedButton.icon(
                      onPressed: onRetry,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _paymentOutlineBlue,
                        minimumSize: const Size(0, 48),
                        padding: ResponsiveLayout.symmetric(
                          context,
                          horizontal: 16,
                          vertical: 10,
                        ),
                        side: const BorderSide(
                          color: _paymentOutlineBlue,
                          width: 1.4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            ResponsiveLayout.size(context, 10.0, min: 8.0),
                          ),
                        ),
                      ),
                      icon: Icon(
                        Icons.refresh,
                        size: ResponsiveLayout.size(context, 18.0, min: 16.0),
                      ),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Retry',
                          maxLines: 1,
                          style: AppTypography.labelMd
                              .copyWith(
                                fontFamily: AppTypography.fontFamilyPoppins,
                                color: _paymentOutlineBlue,
                                fontWeight: FontWeight.w600,
                              )
                              .responsive(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BlueOutlineChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _BlueOutlineChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(
      ResponsiveLayout.size(context, 10.0, min: 8.0),
    );
    return InkWell(
      onTap: onTap,
      borderRadius: radius,
      child: Container(
        padding: ResponsiveLayout.symmetric(
          context,
          horizontal: 13,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFEFF6FF) : Colors.white,
          borderRadius: radius,
          border: Border.all(
            color: selected ? _paymentOutlineBlue : const Color(0xFFE2E8F0),
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32, minWidth: 44),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: AppTypography.labelMdMedium
                  .copyWith(
                    fontFamily: AppTypography.fontFamilyPoppins,
                    color: selected
                        ? _paymentOutlineBlue
                        : AppColors.textPrimary,
                    fontWeight:
                        selected ? FontWeight.w600 : FontWeight.w500,
                  )
                  .responsive(context),
            ),
          ),
        ),
      ),
    );
  }
}
