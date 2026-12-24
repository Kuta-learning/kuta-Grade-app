import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/route_names.dart';
import '../../../core/storage/shared_prefs_storage.dart';
import '../../../core/storage/storage_keys.dart';
import '../../../core/widgets/app_error_state.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/dot_lottie_loading_widget.dart';
import '../../authentication/bloc/auth_bloc.dart';
import '../models/national_exam_models.dart';
import '../models/content_access.dart';
import '../models/curriculum_topic.dart';
import '../models/topic_alignment_models.dart';
import '../services/bookmark_service.dart';
import '../services/national_exam_service.dart';
import '../services/topic_alignment_service.dart';
import '../widgets/content_access_badge.dart';
import '../widgets/grade_screen_shell.dart';
import '../widgets/topic_alignment_widgets.dart';

/// Exam status enum indicating student progress for a national exam paper.
enum ExamPaperStatus { notStarted, inProgress, paused, completed }

/// Unified Subject Exam Papers Screen for all Grades (6, 8, 12).
/// Displays past official national exam papers matching the exact Figma reference design.
/// Includes bookmarking functionality with custom [AppSnackBar] notifications.
class SubjectExamsScreen extends StatefulWidget {
  final String? subjectId;
  final String subjectTitle;
  final String streamTitle;
  final String subtitle;
  final String? initialTopicId;
  final String? initialTopicName;
  final int? initialYear;
  final int? initialGradeLevel;
  final BookmarkService? bookmarkService;

  const SubjectExamsScreen({
    super.key,
    this.subjectId,
    this.subjectTitle = 'Mathematics',
    this.streamTitle = 'NATURAL SCIENCE STREAM',
    this.subtitle = 'Official National University Entrance Papers',
    this.initialTopicId,
    this.initialTopicName,
    this.initialYear,
    this.initialGradeLevel,
    this.bookmarkService,
  });

  @override
  State<SubjectExamsScreen> createState() => _SubjectExamsScreenState();
}

/// Backward compatibility alias for Grade 12 references
typedef Grade12SubjectExamsScreen = SubjectExamsScreen;

class _SubjectExamsScreenState extends State<SubjectExamsScreen> {
  late final BookmarkService _bookmarkService;
  final TopicAlignmentService _alignmentService = TopicAlignmentService();
  final NationalExamService _examService = NationalExamService();

  bool _isLoading = true;
  Object? _error;
  List<_ExamPaperModel> _papers = [];
  final Set<String> _bookmarkedExamIds = {};

  // Multi-criteria filters
  String? _selectedTopicId;
  String? _selectedTopicName;
  List<int> _selectedYears = [];
  int? _selectedGradeLevel;
  int? _selectedLimit;
  bool _shuffleQuestions = false;
  List<CurriculumTopic> _topics = [];
  List<int> _years = [];
  FilteredQuestionsPage? _filteredPage;
  List<FilteredExamQuestionItem>? get _filteredQuestions =>
      _filteredPage?.questions;
  bool _isFilteringQuestions = false;
  bool _isStartingCustomExam = false;
  Object? _filterError;
  int _filterRequestId = 0;
  StreamSubscription? _bookmarkSub;

  @override
  void initState() {
    super.initState();
    _bookmarkService = widget.bookmarkService ?? BookmarkService();
    _selectedTopicId =
        (widget.initialTopicId != null && widget.initialTopicId!.isNotEmpty)
        ? widget.initialTopicId
        : null;
    _selectedTopicName =
        (widget.initialTopicName != null && widget.initialTopicName!.isNotEmpty)
        ? widget.initialTopicName
        : null;
    _selectedYears = widget.initialYear != null
        ? <int>[widget.initialYear!]
        : <int>[];
    _selectedGradeLevel = widget.initialGradeLevel ?? _resolveUserGradeLevel();

    NationalExamService.examStateVersion.addListener(_onExamStateChanged);
    BookmarkService.bookmarkStateVersion.addListener(_onBookmarkStateChanged);

    _fetchPapers();
    _loadBookmarkedExams();
    _loadFilterMetadata();
    if (_selectedTopicId != null || _selectedYears.isNotEmpty) {
      _fetchFilteredQuestions();
    }
  }

  /// Resolves the student's registered grade level implicitly from [AuthBloc].
  int? _resolveUserGradeLevel() {
    try {
      final authState = context.read<AuthBloc>().state;
      if (authState is AuthAuthenticated) {
        return authState.user.gradeLevel?.numericValue;
      }
    } catch (_) {
      // Widget tests may not provide an AuthBloc.
    }
    return null;
  }

  @override
  void dispose() {
    NationalExamService.examStateVersion.removeListener(_onExamStateChanged);
    BookmarkService.bookmarkStateVersion.removeListener(
      _onBookmarkStateChanged,
    );
    _bookmarkSub?.cancel();
    super.dispose();
  }

  void _onExamStateChanged() {
    if (!mounted) return;
    _fetchPapers();
  }

  void _onBookmarkStateChanged() {
    if (!mounted) return;
    _loadBookmarkedExams(forceRefresh: true);
  }

  /// Loads bookmarked exam IDs via CacheManager SWR stream to mark bookmarked cards.
  Future<void> _loadBookmarkedExams({bool forceRefresh = false}) async {
    await _bookmarkSub?.cancel();
    _bookmarkSub = _bookmarkService
        .streamBookmarks(type: 'EXAM_QUESTION', forceRefresh: forceRefresh)
        .listen(
          (response) {
            if (!mounted) return;
            setState(() {
              _bookmarkedExamIds
                ..clear()
                ..addAll(response.data.map((b) => b.itemId));
            });
          },
          onError: (_) {
            // Non-blocking: exam list will still render without prefilled bookmarks
          },
        );
  }

  /// Toggles bookmark state for an exam paper with optimistic UI and AppSnackBar.
  Future<void> _toggleExamBookmark(_ExamPaperModel paper) async {
    final wasBookmarked = _bookmarkedExamIds.contains(paper.id);

    // 1. Optimistic local update
    setState(() {
      if (wasBookmarked) {
        _bookmarkedExamIds.remove(paper.id);
      } else {
        _bookmarkedExamIds.add(paper.id);
      }
    });

    try {
      final result = await _bookmarkService.toggleBookmark(
        type: 'EXAM_QUESTION',
        itemId: paper.id,
        title: '${widget.subjectTitle} - ${paper.displayTitle}',
        subjectId: widget.subjectId,
        metadata: {
          'subject': widget.subjectTitle,
          'stream': widget.streamTitle,
        },
      );

      if (!mounted) return;

      // Sync with server confirmation
      setState(() {
        if (result.isBookmarked) {
          _bookmarkedExamIds.add(paper.id);
        } else {
          _bookmarkedExamIds.remove(paper.id);
        }
      });

      final msg = result.message.isNotEmpty
          ? result.message
          : (result.isBookmarked ? 'Bookmark added' : 'Bookmark removed');
      AppSnackBar.showSuccess(context, msg);
    } catch (e) {
      if (!mounted) return;

      // Rollback optimistic update
      setState(() {
        if (wasBookmarked) {
          _bookmarkedExamIds.add(paper.id);
        } else {
          _bookmarkedExamIds.remove(paper.id);
        }
      });

      AppSnackBar.showError(
        context,
        'Failed to update bookmark: ${AppErrorState.friendlyMessage(e, fallbackMessage: 'Please try again.')}',
      );
    }
  }

  /// Loads exam papers from backend. Supports pull-to-refresh.
  Future<void> _fetchPapers() async {
    if (widget.subjectId == null || widget.subjectId!.isEmpty) {
      setState(() {
        _isLoading = false;
        _error = 'No subject ID provided. Please go back and try again.';
      });
      return;
    }

    // Only show full loading state on initial load (not on refresh)
    if (_papers.isEmpty) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final list = await _examService.getExamsForSubject(
        widget.subjectId!,
        gradeLevel: _selectedGradeLevel,
      );
      if (mounted) {
        final mapped = list.map(_fromBackendPaper).toList();
        final paperYears = mapped.map((p) => p.year).whereType<int>().toSet();
        final mergedYears = {..._years, ...paperYears}.toList()
          ..sort((a, b) => b.compareTo(a));

        setState(() {
          _papers = mapped;
          if (mergedYears.isNotEmpty) _years = mergedYears;
          _isLoading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = e;
        });
      }
    }
  }

  Future<void> _loadFilterMetadata() async {
    final subjectId = widget.subjectId;
    if (subjectId == null || subjectId.isEmpty) return;

    try {
      final topics = await _alignmentService.getSubjectTopics(
        subjectId,
        years: _selectedYears,
        gradeLevel: _selectedGradeLevel,
      );
      if (mounted && topics.isNotEmpty) {
        setState(() => _topics = topics);
      }
    } catch (_) {}

    try {
      final rawYears = await _examService.getAvailableYears(
        gradeLevel: _selectedGradeLevel,
      );
      final yearInts = rawYears
          .map((m) => ExamYearOption.fromDynamic(m).year)
          .where((y) => y > 0);
      final merged = {..._years, ...yearInts}.toList()
        ..sort((a, b) => b.compareTo(a));
      if (mounted && merged.isNotEmpty) {
        setState(() => _years = merged);
      }
    } catch (_) {}
  }

  Future<void> _fetchFilteredQuestions() async {
    final subjectId = widget.subjectId;
    if (subjectId == null || subjectId.isEmpty) return;
    if (_selectedTopicId == null && _selectedYears.isEmpty) {
      ++_filterRequestId;
      setState(() {
        _filteredPage = null;
        _isFilteringQuestions = false;
        _filterError = null;
      });
      return;
    }

    final reqId = ++_filterRequestId;
    setState(() {
      _isFilteringQuestions = true;
      _filterError = null;
      _filteredPage = null;
    });

    try {
      final page = await _alignmentService.filterQuestionsPaginated(
        subjectId: subjectId,
        topicId: _selectedTopicId,
        years: _selectedYears,
        gradeLevel: _selectedGradeLevel,
        page: 1,
        limit: _selectedLimit ?? 10,
      );
      if (!mounted || reqId != _filterRequestId) return;
      setState(() {
        _filteredPage = page;
        _isFilteringQuestions = false;
      });
    } catch (e) {
      if (!mounted || reqId != _filterRequestId) return;
      setState(() {
        _isFilteringQuestions = false;
        _filterError = e;
      });
    }
  }

  void _applyFilters({
    String? topicId,
    String? topicName,
    List<int>? years,
    int? gradeLevel,
    int? limit,
    bool? shuffle,
  }) {
    final nextYears = List<int>.from(years ?? const <int>[])..sort();
    final gradeChanged = gradeLevel != _selectedGradeLevel;
    final yearChanged =
        nextYears.length != _selectedYears.length ||
        !nextYears.every(_selectedYears.contains);

    setState(() {
      _selectedTopicId = topicId;
      _selectedTopicName = topicName;
      _selectedYears = nextYears;
      _selectedGradeLevel = gradeLevel;
      _selectedLimit = limit;
      if (shuffle != null) _shuffleQuestions = shuffle;
      _filteredPage = null;
      _filterError = null;
    });

    if (gradeChanged) {
      _fetchPapers();
    }
    if (gradeChanged || yearChanged) {
      _loadFilterMetadata();
    }
    _fetchFilteredQuestions();
  }

  Future<void> _openFilterSheet() async {
    final effectiveGrade = _selectedGradeLevel ?? _resolveUserGradeLevel();
    final result = await showMultiCriteriaFilterSheet(
      context,
      topics: _topics,
      years: _years,
      grades: const [],
      selectedTopicId: _selectedTopicId,
      selectedYears: _selectedYears,
      selectedGradeLevel: effectiveGrade,
      selectedLimit: _selectedLimit,
      shuffle: _shuffleQuestions,
      allowMultipleYears: true,
      showCustomExamOptions: true,
      showGrades: false,
      showYears: _years.isNotEmpty,
    );
    if (result == null || !mounted) return;
    _applyFilters(
      topicId: result.topicId,
      topicName: result.topicName,
      years: result.years,
      gradeLevel: effectiveGrade,
      limit: result.limit,
      shuffle: result.shuffle,
    );
  }

  _ExamPaperModel _fromBackendPaper(ExamPaperItem paper) {
    final duration = paper.durationMinutes;
    final hours = duration == null ? 0 : duration ~/ 60;
    final minutes = duration == null ? 0 : duration % 60;
    final durationStr = duration == null
        ? ''
        : minutes > 0
        ? '${hours}h ${minutes}m'
        : '${hours}h';

    ExamPaperStatus status;
    switch (paper.userStatus) {
      case ExamUserStatus.notStarted:
        status = ExamPaperStatus.notStarted;
        break;
      case ExamUserStatus.inProgress:
        status = ExamPaperStatus.inProgress;
        break;
      case ExamUserStatus.paused:
        status = ExamPaperStatus.paused;
        break;
      case ExamUserStatus.submitted:
        status = ExamPaperStatus.completed;
        break;
    }

    final displayTitle = paper.title.isNotEmpty
        ? paper.title
        : paper.year != null
        ? '${paper.year} National Exam'
        : 'National Exam';

    return _ExamPaperModel(
      id: paper.id,
      displayTitle: displayTitle,
      duration: durationStr,
      questionsCount: paper.totalQuestions == null
          ? ''
          : '${paper.totalQuestions} Qs',
      status: status,
      actionLabel: paper.actionLabel,
      attemptId: paper.attemptId,
      score: paper.latestScore != null
          ? paper.totalQuestions == null
                ? 'Score: ${paper.latestScore}'
                : 'Score: ${paper.latestScore}/${paper.totalQuestions}'
          : null,
      year: paper.year,
      gradeLevel: paper.gradeLevel,
      topics: paper.topics,
      access: paper.access,
    );
  }

  Future<void> _openExamAttempt(
    _ExamPaperModel paper, {
    bool preview = false,
  }) async {
    if (paper.id.isEmpty) {
      AppSnackBar.showError(
        context,
        'This exam is unavailable. Please refresh and try again.',
      );
      return;
    }

    if (paper.access.requiresPurchase) {
      await showPurchasePrompt(
        context,
        contentTitle: paper.displayTitle,
        access: paper.access,
      );
      return;
    }

    final gradeParam = paper.gradeLevel ?? _selectedGradeLevel;
    await context.push(
      '${RouteNames.nationalExamAttempt}'
      '?examId=${Uri.encodeComponent(paper.id)}'
      '&title=${Uri.encodeComponent(paper.displayTitle)}'
      '&preview=$preview'
      '${widget.subjectId != null && widget.subjectId!.isNotEmpty ? '&subjectId=${Uri.encodeComponent(widget.subjectId!)}' : ''}'
      '&subjectName=${Uri.encodeComponent(widget.subjectTitle)}'
      '${gradeParam != null ? '&gradeLevel=$gradeParam' : ''}',
    );
    if (mounted) {
      _fetchPapers();
    }
  }

  Future<void> _openExamReview(_ExamPaperModel paper) async {
    String? attemptId = paper.attemptId;

    if (attemptId == null || attemptId.isEmpty) {
      // 1. Try local storage for cached latest attempt ID for this exam
      try {
        final storage =
            SharedPrefsStorage.instanceOrNull ??
            await SharedPrefsStorage.getInstance();
        attemptId = await storage.getString(
          StorageKeys.examLatestAttemptId(paper.id),
        );
      } catch (_) {}
    }

    if (attemptId == null || attemptId.isEmpty) {
      // 2. Query backend to recover attempt ID if available
      try {
        final service = NationalExamService();
        final attempt = await service.startExamAttempt(paper.id);
        if (attempt.attemptId.isNotEmpty) {
          attemptId = attempt.attemptId;
        }
      } catch (_) {}
    }

    if (!mounted) return;

    if (attemptId == null || attemptId.isEmpty) {
      AppSnackBar.showError(
        context,
        'The completed exam review is not available yet. Please try refreshing.',
      );
      return;
    }

    final gradeParam = paper.gradeLevel ?? _selectedGradeLevel;
    await context.push(
      '${RouteNames.nationalExamResult}'
      '?attemptId=${Uri.encodeComponent(attemptId)}'
      '&title=${Uri.encodeComponent(paper.displayTitle)}'
      '&examId=${Uri.encodeComponent(paper.id)}'
      '${widget.subjectId != null && widget.subjectId!.isNotEmpty ? '&subjectId=${Uri.encodeComponent(widget.subjectId!)}' : ''}'
      '&subjectName=${Uri.encodeComponent(widget.subjectTitle)}'
      '${gradeParam != null ? '&gradeLevel=$gradeParam' : ''}',
    );
    if (mounted) {
      _fetchPapers();
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveSubtitle =
        (widget.subtitle.isEmpty || widget.subtitle == 'Natural Science Track')
        ? 'Official National University Entrance Papers'
        : widget.subtitle;

    return GradeScreenShell(
      title: widget.subjectTitle,
      streamTitle: widget.streamTitle,
      subtitle: effectiveSubtitle,
      actions: [
        IconButton(
          icon: const Icon(
            Icons.history_rounded,
            color: Colors.white,
            size: 23,
          ),
          splashRadius: 20,
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          tooltip: '${widget.subjectTitle} Custom Exam History',
          onPressed: () {
            final subjectId = widget.subjectId;
            context.push(
              '${RouteNames.customExamHistory}'
              '${subjectId != null && subjectId.isNotEmpty ? '?subjectId=${Uri.encodeComponent(subjectId)}&subjectName=${Uri.encodeComponent(widget.subjectTitle)}' : ''}',
            );
          },
        ),
      ],
      onBackPressed: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(RouteNames.examSimulator);
        }
      },
      showBottomNav: false,
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    // Initial loading state with dotLottie loading animation
    if (_isLoading && _papers.isEmpty) {
      return Center(
        child: Transform.translate(
          offset: const Offset(0, -75),
          child: const DotLottieLoadingWidget(),
        ),
      );
    }

    // Error state with retry
    if (_error != null && _papers.isEmpty) {
      return AppErrorState(
        title: 'Unable to load exam papers',
        error: _error,
        fallbackMessage: 'Please check your connection and try again.',
        onRetry: _fetchPapers,
      );
    }

    final hasActiveFilters =
        _selectedTopicId != null || _selectedYears.isNotEmpty;
    final hasQuestionQuery =
        _selectedTopicId != null || _selectedYears.isNotEmpty;

    // Empty state when there are no papers and no active filters
    if (_papers.isEmpty && !hasActiveFilters) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.quiz_outlined,
              size: 48,
              color: AppColors.textSecondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              'No exam papers found for this subject.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 13,
                color: AppColors.textSecondary,
              ).responsive(context),
            ),
          ],
        ),
      );
    }

    final matchingQuestionExamIds = _filteredQuestions
        ?.map((q) => q.examId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();

    final visiblePapers = _papers.where((p) {
      if (_selectedYears.isNotEmpty &&
          p.year != null &&
          !_selectedYears.contains(p.year)) {
        return false;
      }
      if (_selectedGradeLevel != null &&
          p.gradeLevel != null &&
          p.gradeLevel != _selectedGradeLevel) {
        return false;
      }
      if (_selectedTopicId != null) {
        if (p.topics.isNotEmpty) {
          return p.topics.any((t) => t.id == _selectedTopicId);
        }
        if (matchingQuestionExamIds != null) {
          return matchingQuestionExamIds.contains(p.id);
        }
        if (_isFilteringQuestions) {
          return false;
        }
      }
      return true;
    }).toList();

    // Papers list with optional multi-criteria filtering and pull-to-refresh
    return RefreshIndicator(
      color: AppColors.brandPrimary,
      onRefresh: () async {
        await Future.wait([
          _fetchPapers(),
          _loadBookmarkedExams(forceRefresh: true),
          _loadFilterMetadata(),
          if (hasQuestionQuery) _fetchFilteredQuestions(),
        ]);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
        children: [
          if (_topics.isNotEmpty || _years.isNotEmpty || hasActiveFilters) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    hasQuestionQuery
                        ? 'Filtered Questions & Papers'
                        : 'Exam Papers',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamilyPoppins,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.headlineDark,
                    ).responsive(context),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: _openFilterSheet,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: hasActiveFilters
                          ? const Color(0xFFFFEDE4)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: hasActiveFilters
                            ? AppColors.orange500.withValues(alpha: 0.5)
                            : AppColors.containerHigh,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          size: 15,
                          color: hasActiveFilters
                              ? AppColors.orange900
                              : AppColors.headlineDark,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Filter',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: hasActiveFilters
                                ? AppColors.orange900
                                : AppColors.headlineDark,
                          ).responsive(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ActiveFilterChipsBar(
              topicName: _selectedTopicName ?? _selectedTopicId,
              years: _selectedYears,
              onClearTopic: () => _applyFilters(
                topicId: null,
                topicName: null,
                years: _selectedYears,
                gradeLevel: _selectedGradeLevel,
                limit: _selectedLimit,
                shuffle: _shuffleQuestions,
              ),
              onClearSpecificYear: (y) => _applyFilters(
                topicId: _selectedTopicId,
                topicName: _selectedTopicName,
                years: _selectedYears.where((e) => e != y).toList(),
                gradeLevel: _selectedGradeLevel,
                limit: _selectedLimit,
                shuffle: _shuffleQuestions,
              ),
              onClearAll: () => _applyFilters(
                gradeLevel: _selectedGradeLevel,
              ),
            ),
          ],
          if (_selectedTopicId != null) ...[
            InkWell(
              onTap: () => showRelatedShortNotesSheet(
                context,
                topicId: _selectedTopicId!,
                topicName: _selectedTopicName,
                subjectId: widget.subjectId,
                subjectName: widget.subjectTitle,
                gradeLevel: _selectedGradeLevel,
                service: _alignmentService,
              ),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFED7AA)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.menu_book_rounded,
                      size: 18,
                      color: AppColors.orange500,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Study Short Notes for ${_selectedTopicName ?? 'this topic'}',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.headlineDark,
                        ).responsive(context),
                      ),
                    ),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 13,
                      color: AppColors.orange900,
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (hasQuestionQuery) ...[
            if (widget.subjectId != null && widget.subjectId!.isNotEmpty) ...[
              _buildCustomExamCard(context),
            ],
            if (_filterError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  AppErrorState.friendlyMessage(
                    _filterError,
                    fallbackMessage:
                        'Unable to filter exam questions. Please try again.',
                  ),
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 12,
                    color: AppColors.error,
                  ).responsive(context),
                ),
              ),
          ],
          for (final paper in visiblePapers) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildExamCard(context, paper),
            ),
          ],
          if (visiblePapers.isEmpty &&
              !hasQuestionQuery &&
              !_isFilteringQuestions)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'No matching exam items found for the active filters.',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ).responsive(context),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Displays a single clean card representing the custom filtered exam
  /// (instead of dumping every matching question onto the list screen).
  Widget _buildCustomExamCard(BuildContext context) {
    final effectiveLimit = _selectedLimit ?? 10;
    final topicLabel = (_selectedTopicName != null &&
            _selectedTopicName!.trim().isNotEmpty)
        ? _selectedTopicName!.trim()
        : (_selectedTopicId != null ? 'Selected Topic' : 'All Topics');
    final yearLabel = _selectedYears.isNotEmpty
        ? _selectedYears.join(', ')
        : 'All Years';
    final subtitleParts = <String>[
      yearLabel,
      'Up to $effectiveLimit questions',
      if (_shuffleQuestions) 'Shuffled',
    ];
    final lockedCount = _filteredPage?.lockedExamsCount ?? 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.orange500.withValues(alpha: 0.4),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Custom Filtered Exam',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyPoppins,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.headlineDark,
                    height: 1.22,
                  ).responsive(context),
                ),
                const SizedBox(height: 4),
                Text(
                  'Topic: $topicLabel',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.brandBlue,
                  ).responsive(context),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  subtitleParts.join(' • '),
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ).responsive(context),
                ),
                if (lockedCount > 0) ...[
                  const SizedBox(height: 3),
                  Text(
                    '$lockedCount locked ${lockedCount == 1 ? 'exam' : 'exams'} excluded',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.orange900,
                    ).responsive(context),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            onPressed: _isStartingCustomExam
                ? null
                : () async {
                    setState(() => _isStartingCustomExam = true);
                    try {
                      await startAndOpenCustomTopicExam(
                        context,
                        service: _alignmentService,
                        subjectId: widget.subjectId!,
                        subjectName: widget.subjectTitle,
                        topicId: _selectedTopicId,
                        topicName: _selectedTopicName,
                        years: _selectedYears,
                        gradeLevel: _selectedGradeLevel,
                        limit: _selectedLimit,
                        shuffle: _shuffleQuestions,
                      );
                    } finally {
                      if (mounted) {
                        setState(() => _isStartingCustomExam = false);
                      }
                    }
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.orange500,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              minimumSize: const Size(0, 38),
            ),
            child: _isStartingCustomExam
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    'Start',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ).responsive(context),
                  ),
          ),
        ],
      ),
    );
  }

  /// Individual Exam Year Card matching Figma reference
  Widget _buildExamCard(BuildContext context, _ExamPaperModel paper) {
    final isBookmarked = _bookmarkedExamIds.contains(paper.id);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.containerHigh, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left side: Title and Meta details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        paper.displayTitle,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamilyPoppins,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                          height: 1.22,
                          letterSpacing: -0.3,
                        ).responsive(context),
                      ),
                    ),
                    const SizedBox(width: 6),
                    ContentAccessBadge(access: paper.access, compact: true),
                  ],
                ),
                const SizedBox(height: 8),
                _buildPaperMeta(paper),
              ],
            ),
          ),

          const SizedBox(width: 8),

          // Bookmark Toggle Button
          IconButton(
            icon: Icon(
              isBookmarked
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              color: isBookmarked
                  ? AppColors.orange500
                  : const Color(0xFF94A3B8),
              size: 24,
            ),
            tooltip: isBookmarked ? 'Remove bookmark' : 'Bookmark exam',
            visualDensity: VisualDensity.compact,
            onPressed: () => _toggleExamBookmark(paper),
          ),

          const SizedBox(width: 4),

          // Right side: Action Button
          _buildActionButton(context, paper),
        ],
      ),
    );
  }

  /// Meta details row (Clock / Check + timing / score)
  Widget _buildPaperMeta(_ExamPaperModel paper) {
    final details = [
      paper.duration,
      paper.questionsCount,
    ].where((detail) => detail.isNotEmpty).join(' • ');

    switch (paper.status) {
      case ExamPaperStatus.notStarted:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1.5),
              child: Icon(
                Icons.access_time_rounded,
                size: 14,
                color: AppColors.brandBlue,
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                details,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textSecondary,
                  height: 1.25,
                ).responsive(context),
              ),
            ),
          ],
        );

      case ExamPaperStatus.inProgress:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1.5),
              child: Icon(
                Icons.access_time_rounded,
                size: 14,
                color: AppColors.brandBlue,
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: details.isEmpty ? '' : '$details • ',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                        height: 1.25,
                      ).responsive(context),
                    ),
                    TextSpan(
                      text: 'In Progress',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.brandBlue,
                        height: 1.25,
                      ).responsive(context),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );

      case ExamPaperStatus.paused:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1.5),
              child: Icon(
                Icons.pause_circle_outline_rounded,
                size: 14,
                color: AppColors.orange500,
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: details.isEmpty ? '' : '$details • ',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                        height: 1.25,
                      ).responsive(context),
                    ),
                    TextSpan(
                      text: 'Paused',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.orange500,
                        height: 1.25,
                      ).responsive(context),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );

      case ExamPaperStatus.completed:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 1.5),
              child: Icon(
                Icons.check_circle_outline_rounded,
                size: 14,
                color: AppColors.success,
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${paper.score ?? ''} • ${paper.duration} ',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                        height: 1.25,
                      ).responsive(context),
                    ),
                    TextSpan(
                      text: 'Completed',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.success,
                        height: 1.25,
                      ).responsive(context),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
    }
  }

  /// Right action button based on exam paper status
  Widget _buildActionButton(BuildContext context, _ExamPaperModel paper) {
    if (paper.access.isLocked) {
      return InkWell(
        onTap: () => _openExamAttempt(paper),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF7ED),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFFDBA74)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 15,
                color: Color(0xFFC2410C),
              ),
              SizedBox(width: 5),
              Text(
                'Unlock',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFC2410C),
                ).responsive(context),
              ),
            ],
          ),
        ),
      );
    }

    if (paper.access.isPreview) {
      return InkWell(
        onTap: () => _openExamAttempt(paper, preview: true),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFBFDBFE)),
          ),
          child: Text(
            'Preview',
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF2563EB),
            ).responsive(context),
          ),
        ),
      );
    }

    switch (paper.status) {
      case ExamPaperStatus.notStarted:
        return InkWell(
          onTap: () => _openExamAttempt(paper),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            decoration: BoxDecoration(
              color: AppColors.orange500,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              'Start',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ).responsive(context),
            ),
          ),
        );

      case ExamPaperStatus.inProgress:
      case ExamPaperStatus.paused:
        final label = paper.actionLabel?.isNotEmpty == true
            ? paper.actionLabel!
            : 'Resume';
        return InkWell(
          onTap: () => _openExamAttempt(paper),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFF1E5BB0),
                width: 1.4,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1E5BB0),
              ).responsive(context),
            ),
          ),
        );

      case ExamPaperStatus.completed:
        return InkWell(
          onTap: () => _openExamReview(paper),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFF1E5BB0),
                width: 1.4,
              ),
            ),
            child: Text(
              'Review',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1E5BB0),
              ).responsive(context),
            ),
          ),
        );
    }
  }
}

/// Model representation for an exam paper year
class _ExamPaperModel {
  final String id;
  final String displayTitle;
  final String duration;
  final String questionsCount;
  final ExamPaperStatus status;
  final String? actionLabel;
  final String? attemptId;
  final String? score;
  final int? year;
  final int? gradeLevel;
  final List<CurriculumTopic> topics;
  final ContentAccess access;

  const _ExamPaperModel({
    required this.id,
    required this.displayTitle,
    required this.duration,
    required this.questionsCount,
    required this.status,
    this.actionLabel,
    this.attemptId,
    this.score,
    this.year,
    this.gradeLevel,
    this.topics = const [],
    this.access = const ContentAccess.free(),
  });
}
