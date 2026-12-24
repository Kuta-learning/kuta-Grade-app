import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/route_names.dart';
import '../../../core/widgets/app_error_state.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/dot_lottie_loading_widget.dart';
import '../models/national_exam_models.dart';
import '../models/topic_alignment_models.dart';
import '../services/topic_alignment_service.dart';
import '../widgets/grade_screen_shell.dart';

/// Displays the student's saved custom filtered exam attempts from
/// `GET /student/custom-exams/history` (API v2.2.0), supporting resuming
/// `IN_PROGRESS` attempts and reviewing `SUBMITTED` attempts.
class CustomExamHistoryScreen extends StatefulWidget {
  final String? subjectId;
  final String? subjectName;
  final int? gradeLevel;
  final TopicAlignmentService? service;

  const CustomExamHistoryScreen({
    super.key,
    this.subjectId,
    this.subjectName,
    this.gradeLevel,
    this.service,
  });

  @override
  State<CustomExamHistoryScreen> createState() =>
      _CustomExamHistoryScreenState();
}

class _CustomExamHistoryScreenState extends State<CustomExamHistoryScreen> {
  static const Color _outlineBlue = Color(0xFF1E5BB0);

  late final TopicAlignmentService _service;
  bool _isLoading = true;
  Object? _error;
  String? _statusFilter; // null = All, 'SUBMITTED', 'IN_PROGRESS'
  String? _openingAttemptId;
  List<CustomExamHistoryItem> _attempts = const [];

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? TopicAlignmentService();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final response = await _service.getCustomExamHistory(
        subjectId: widget.subjectId,
        gradeLevel: widget.gradeLevel,
        status: _statusFilter,
      );
      if (!mounted) return;
      setState(() {
        _attempts = response.attempts;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _isLoading = false;
      });
    }
  }

  Future<void> _onTapAttempt(CustomExamHistoryItem item) async {
    if (item.id.isEmpty || _openingAttemptId != null) return;

    if (item.status == ExamUserStatus.submitted) {
      await context.push(
        '${RouteNames.nationalExamResult}'
        '?attemptId=${Uri.encodeComponent(item.id)}'
        '&title=${Uri.encodeComponent(item.title)}'
        '&custom=true'
        '${item.subjectId != null && item.subjectId!.isNotEmpty ? '&subjectId=${Uri.encodeComponent(item.subjectId!)}' : ''}'
        '${item.subjectName != null && item.subjectName!.isNotEmpty ? '&subjectName=${Uri.encodeComponent(item.subjectName!)}' : ''}'
        '${item.gradeLevel != null ? '&gradeLevel=${item.gradeLevel}' : ''}',
        extra: {
          'isCustomExam': true,
          if (item.subjectId != null) 'subjectId': item.subjectId,
          if (item.subjectName != null) 'subjectName': item.subjectName,
          if (item.gradeLevel != null) 'gradeLevel': item.gradeLevel,
        },
      );
      if (mounted) _loadHistory();
      return;
    }

    setState(() => _openingAttemptId = item.id);
    try {
      final attempt = await _service.getCustomExamAttemptForResume(item.id);
      if (!mounted) return;
      if (attempt.questions.isEmpty) {
        AppSnackBar.showError(
          context,
          'No questions were returned for this custom exam attempt.',
        );
        return;
      }
      await context.push(
        '${RouteNames.nationalExamAttempt}'
        '?examId=${Uri.encodeComponent(attempt.examId)}'
        '&title=${Uri.encodeComponent(attempt.title?.isNotEmpty == true ? attempt.title! : item.title)}'
        '&custom=true'
        '${(attempt.subjectId ?? item.subjectId)?.isNotEmpty == true ? '&subjectId=${Uri.encodeComponent(attempt.subjectId ?? item.subjectId!)}' : ''}'
        '${(attempt.subjectName ?? item.subjectName)?.isNotEmpty == true ? '&subjectName=${Uri.encodeComponent(attempt.subjectName ?? item.subjectName!)}' : ''}'
        '${(attempt.gradeLevel ?? item.gradeLevel) != null ? '&gradeLevel=${attempt.gradeLevel ?? item.gradeLevel}' : ''}',
        extra: {
          'attempt': attempt,
          'isCustomExam': true,
          if ((attempt.subjectId ?? item.subjectId) != null)
            'subjectId': attempt.subjectId ?? item.subjectId,
          if ((attempt.subjectName ?? item.subjectName) != null)
            'subjectName': attempt.subjectName ?? item.subjectName,
          if ((attempt.gradeLevel ?? item.gradeLevel) != null)
            'gradeLevel': attempt.gradeLevel ?? item.gradeLevel,
        },
      );
      if (mounted) _loadHistory();
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(
        context,
        AppErrorState.friendlyMessage(
          e,
          fallbackMessage: 'Unable to open this custom exam attempt. Please try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _openingAttemptId = null);
    }
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = (widget.subjectName != null &&
            widget.subjectName!.trim().isNotEmpty)
        ? '${widget.subjectName!.trim()} custom filtered practice attempts'
        : 'Your saved custom filtered exam attempts';

    return GradeScreenShell(
      title: 'Custom Exam History',
      subtitle: subtitle,
      showBottomNav: false,
      onBackPressed: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(RouteNames.examSimulator);
        }
      },
      body: Column(
        children: [
          _buildFilterTabs(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildFilterTabs() {
    final tabs = <(String?, String)>[
      (null, 'All'),
      ('SUBMITTED', 'Submitted'),
      ('IN_PROGRESS', 'In Progress'),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (value, label) in tabs)
            ChoiceChip(
              label: Text(label),
              selected: _statusFilter == value,
              onSelected: (selected) {
                if (!selected && _statusFilter == value) return;
                setState(() => _statusFilter = value);
                _loadHistory();
              },
              selectedColor: AppColors.orange500.withValues(alpha: 0.14),
              backgroundColor: Colors.white,
              side: BorderSide(
                color: _statusFilter == value
                    ? AppColors.orange500
                    : AppColors.containerHigh,
              ),
              labelStyle: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: _statusFilter == value
                    ? AppColors.orange900
                    : AppColors.textSecondary,
              ).responsive(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              showCheckmark: false,
            ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _attempts.isEmpty) {
      return Center(
        child: Transform.translate(
          offset: const Offset(0, -40),
          child: const DotLottieLoadingWidget(),
        ),
      );
    }

    if (_error != null && _attempts.isEmpty) {
      return AppErrorState(
        title: 'Unable to load history',
        error: _error,
        onRetry: _loadHistory,
      );
    }

    if (_attempts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.history_rounded,
                size: 48,
                color: AppColors.textSecondary.withValues(alpha: 0.45),
              ),
              const SizedBox(height: 12),
              Text(
                'No custom exam attempts yet',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.headlineDark,
                ).responsive(context),
              ),
              const SizedBox(height: 6),
              Text(
                'Filter questions by topic or year inside any subject to start a custom practice exam.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 13,
                  height: 1.45,
                  color: AppColors.textSecondary,
                ).responsive(context),
              ),
            ],
          ),
        ),
      );
    }

    final isScopedToSubject =
        widget.subjectId != null && widget.subjectId!.trim().isNotEmpty;

    if (isScopedToSubject) {
      return RefreshIndicator(
        color: AppColors.brandPrimary,
        onRefresh: _loadHistory,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(
            parent: ClampingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          itemCount: _attempts.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) => _buildAttemptCard(_attempts[index]),
        ),
      );
    }

    // Group attempts by subject when viewing all subjects' history.
    final grouped = <String, List<CustomExamHistoryItem>>{};
    for (final attempt in _attempts) {
      final rawName = attempt.subjectName?.trim();
      final key = (rawName != null && rawName.isNotEmpty)
          ? rawName
          : 'Other Subjects';
      grouped.putIfAbsent(key, () => []).add(attempt);
    }
    final sortedSubjects = grouped.keys.toList()..sort();

    return RefreshIndicator(
      color: AppColors.brandPrimary,
      onRefresh: _loadHistory,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          for (var s = 0; s < sortedSubjects.length; s++) ...[
            if (s > 0) const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      sortedSubjects[s],
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyPoppins,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.headlineDark,
                      ).responsive(context),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${grouped[sortedSubjects[s]]!.length}',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _outlineBlue,
                      ).responsive(context),
                    ),
                  ),
                ],
              ),
            ),
            for (var i = 0; i < grouped[sortedSubjects[s]]!.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              _buildAttemptCard(grouped[sortedSubjects[s]]![i]),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildAttemptCard(CustomExamHistoryItem item) {
    final isSubmitted = item.status == ExamUserStatus.submitted;
    final isBusy = _openingAttemptId == item.id;
    final metaParts = [
      if (item.subjectName != null && item.subjectName!.isNotEmpty)
        item.subjectName!,
      if (item.topicName != null && item.topicName!.isNotEmpty) item.topicName!,
      if (item.year != null) '${item.year}',
      if (item.gradeLevel != null) 'Grade ${item.gradeLevel}',
    ];
    final dateLabel = _formatDate(item.submittedAt ?? item.startedAt);
    final total = item.maxScore ?? item.totalQuestions;
    final accuracy = item.accuracyPercentage?.round();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.title,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamilyPoppins,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.headlineDark,
                    height: 1.25,
                  ).responsive(context),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: isSubmitted
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isSubmitted ? 'Submitted' : 'In Progress',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isSubmitted
                        ? const Color(0xFF15803D)
                        : _outlineBlue,
                  ).responsive(context),
                ),
              ),
            ],
          ),
          if (metaParts.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              metaParts.join(' • '),
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 12,
                color: AppColors.textSecondary,
              ).responsive(context),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (isSubmitted && item.score != null && total > 0)
                      Text(
                        'Score: ${item.score}/$total${accuracy != null ? ' ($accuracy%)' : ''}',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.headlineDark,
                        ).responsive(context),
                      )
                    else if (item.totalQuestions > 0)
                      Text(
                        '${item.totalQuestions} Qs',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ).responsive(context),
                      ),
                    if (dateLabel.isNotEmpty)
                      Text(
                        dateLabel,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ).responsive(context),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: isBusy ? null : () => _onTapAttempt(item),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: _outlineBlue,
                  side: const BorderSide(color: _outlineBlue, width: 1.4),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 36),
                ),
                child: isBusy
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            _outlineBlue,
                          ),
                        ),
                      )
                    : Text(
                        isSubmitted ? 'Review' : 'Resume',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ).responsive(context),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
