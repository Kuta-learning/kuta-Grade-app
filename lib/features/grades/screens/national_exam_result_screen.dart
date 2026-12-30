import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/app_failure.dart';
import '../../../core/router/route_names.dart';
import '../../../core/widgets/app_error_state.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/dot_lottie_loading_widget.dart';
import '../models/national_exam_models.dart';
import '../services/national_exam_service.dart';
import '../services/topic_alignment_service.dart';
import '../widgets/topic_alignment_widgets.dart';

/// Displays the server-graded result for a submitted national-exam attempt.
/// Matches the Results screen design: header card, score/accuracy card,
/// 3-column stats, question breakdown list, and a sticky "Done" button.
class NationalExamResultScreen extends StatefulWidget {
  final String attemptId;
  final String title;
  final String? examId;
  final bool isCustomExam;
  final String? subjectId;
  final String? subjectName;
  final int? gradeLevel;

  /// Passed directly from the submit response so the screen renders instantly.
  final ExamResultReview? initialReview;

  /// Original question list from the attempt (used for breakdown fallback).
  final List<ExamQuestion>? fallbackQuestions;

  /// User's selected answers keyed by questionId (used for breakdown fallback).
  final Map<String, String>? fallbackAnswers;

  /// Injectable service for testing.
  final NationalExamService? service;

  /// Injectable alignment service for testing custom exam review/retake.
  final TopicAlignmentService? alignmentService;

  const NationalExamResultScreen({
    super.key,
    required this.attemptId,
    required this.title,
    this.examId,
    this.isCustomExam = false,
    this.subjectId,
    this.subjectName,
    this.gradeLevel,
    this.initialReview,
    this.fallbackQuestions,
    this.fallbackAnswers,
    this.service,
    this.alignmentService,
  });

  @override
  State<NationalExamResultScreen> createState() =>
      _NationalExamResultScreenState();
}

class _NationalExamResultScreenState extends State<NationalExamResultScreen> {
  late final NationalExamService _service;
  late final TopicAlignmentService _alignmentService;
  ExamResultReview? _result;
  Object? _error;
  bool _isLoading = true;
  bool _isLoadingBreakdown = false;
  bool _isRetaking = false;

  // ── Design tokens ──────────────────────────────────────────────────────────
  static const _cardBg = Colors.white;
  static const _statsBg = Color(0xFFF8FAFC);
  static const _borderColor = Color(0xFFE2E8F0);
  static const _correctGreen = Color(0xFF22C55E);
  static const _wrongRed = Color(0xFFEF4444);
  static const _correctBg = Color(0xFFDCFCE7);
  static const _wrongBg = Color(0xFFFEE2E2);
  static const _passedGreen = Color(0xFF16A34A);
  static const _passedBg = Color(0xFFDCFCE7);
  static const _failedRed = Color(0xFFDC2626);
  static const _failedBg = Color(0xFFFEE2E2);

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? NationalExamService();
    _alignmentService = widget.alignmentService ?? TopicAlignmentService();

    // If we already have a full graded review, render immediately.
    // Otherwise show what we have and fetch the full attempt review from GET.
    if (widget.initialReview != null &&
        widget.initialReview!.questions.isNotEmpty &&
        _hasPerQuestionGrading(widget.initialReview!)) {
      _result = widget.initialReview;
      _isLoading = false;
    } else if (widget.initialReview != null) {
      _result = widget.initialReview!.questions.isNotEmpty
          ? widget.initialReview
          : _populateWithFallbackQuestions(widget.initialReview!);
      _isLoading = false;
      _fetchFullReview();
    } else {
      _loadResult();
    }
  }

  bool _hasPerQuestionGrading(ExamResultReview review) {
    return review.questions.any(
      (q) =>
          q.gradedCorrect != null ||
          q.isCorrect ||
          (q.correctOptionId != null && q.correctOptionId!.trim().isNotEmpty) ||
          (q.correctOptionText != null &&
              q.correctOptionText!.trim().isNotEmpty) ||
          (q.correctOptionLabel != null &&
              q.correctOptionLabel!.trim().isNotEmpty) ||
          (q.correctOptionImageUrl != null &&
              q.correctOptionImageUrl!.trim().isNotEmpty),
    );
  }

  ExamResultReview _populateWithFallbackQuestions(ExamResultReview review) {
    if (review.questions.isNotEmpty) return review;
    final fallback = widget.fallbackQuestions;
    if (fallback == null || fallback.isEmpty) return review;

    final generated = <ExamQuestionReviewItem>[];
    for (var i = 0; i < fallback.length; i++) {
      final q = fallback[i];
      final selectedId = widget.fallbackAnswers?[q.id] ?? q.selectedOptionId;

      String? selectedText;
      String? selectedLabel;
      String? selectedImageUrl;
      String? correctId;
      String? correctText;
      String? correctLabel;

      for (final opt in q.options) {
        if (opt.id == selectedId) {
          selectedText = opt.text;
          selectedLabel = opt.label;
          selectedImageUrl = opt.imageUrl;
        }
      }

      generated.add(
        ExamQuestionReviewItem(
          questionId: q.id,
          order: q.order ?? (i + 1),
          questionText: q.text,
          imageUrl: q.imageUrl,
          selectedOptionId: selectedId,
          selectedOptionText: selectedText,
          selectedOptionLabel: selectedLabel,
          selectedOptionImageUrl: selectedImageUrl,
          correctOptionId: correctId,
          correctOptionText: correctText,
          correctOptionLabel: correctLabel,
          isCorrect: false, // will be resolved via _resolveItem if needed
          topicId: q.topicId ?? review.topicId,
          topicName: q.topicName ?? review.topicName,
          subjectId: q.subjectId ?? review.subjectId ?? widget.subjectId,
          subjectName:
              q.subjectName ?? review.subjectName ?? widget.subjectName,
          examId: q.examId ?? review.examId,
          examTitle: q.examTitle ?? review.examTitle,
          year: q.year ?? review.year,
          gradeLevel: q.gradeLevel ?? review.gradeLevel ?? widget.gradeLevel,
        ),
      );
    }

    return review.copyWith(questions: generated);
  }

  Future<void> _loadResult() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      var result = widget.isCustomExam
          ? await _alignmentService.getCustomExamAttempt(widget.attemptId)
          : await _service.getExamAttemptResult(widget.attemptId);
      if (result.questions.isEmpty) {
        result = _populateWithFallbackQuestions(result);
      }
      if (!mounted) return;
      setState(() {
        _result = result;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _isLoading = false;
      });
    }
  }

  /// Silently fetches the full review (with question breakdown) and merges it
  /// with the already-displayed basic result.
  Future<void> _fetchFullReview() async {
    setState(() => _isLoadingBreakdown = true);
    try {
      final full = widget.isCustomExam
          ? await _alignmentService.getCustomExamAttempt(widget.attemptId)
          : await _service.getExamAttemptResult(widget.attemptId);
      if (!mounted) return;
      if (full.questions.isNotEmpty &&
          (_hasPerQuestionGrading(full) ||
              _result == null ||
              _result!.questions.isEmpty)) {
        setState(() => _result = full);
      } else if (_result != null && _result!.questions.isEmpty) {
        setState(() => _result = _populateWithFallbackQuestions(_result!));
      }
      if (!widget.isCustomExam && !_hasPerQuestionGrading(full)) {
        debugPrint(
          '[RESULTS] Full review returned ${full.questions.length} questions '
          'with score=${full.score}/${full.totalQuestions} but NO per-question '
          'isCorrect/correctOption fields parsed.',
        );
      }
    } catch (e) {
      debugPrint('[RESULTS] _fetchFullReview failed: $e');
      // Swallow — the basic result is already shown; breakdown is optional.
    } finally {
      if (mounted) {
        setState(() => _isLoadingBreakdown = false);
      }
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  String _formatDuration(int totalSeconds) {
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  String _submittedLabel(DateTime? dt) {
    if (dt == null) return 'Submitted';
    final now = DateTime.now();
    final isToday =
        dt.year == now.year && dt.month == now.month && dt.day == now.day;
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour < 12 ? 'AM' : 'PM';
    final timeStr = '$hour:$minute $period';
    if (isToday) return 'Submitted today at $timeStr';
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
    return 'Submitted on ${months[dt.month - 1]} ${dt.day} at $timeStr';
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceApp,
      appBar: _buildAppBar(),
      body: _isLoading
          ? const Center(
              child: DotLottieLoadingWidget(),
            )
          : _result != null
          ? _buildBody(_result!)
          : _buildError(),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: AppColors.brandPrimary,
      foregroundColor: Colors.white,
      leading: const BackButton(),
      title: Text(
        'Results',
        style: TextStyle(
          fontFamily: AppTypography.fontFamilyPoppins,
          fontWeight: FontWeight.w700,
          fontSize: 18,
        ).responsive(context),
      ),
    );
  }

  Widget _buildError() {
    return AppErrorState(
      title: 'Unable to load exam results',
      error: _error,
      onRetry: _loadResult,
    );
  }

  Widget _buildBody(ExamResultReview result) {
    final totalCount = result.totalQuestions > 0
        ? result.totalQuestions
        : (result.questions.isNotEmpty
              ? result.questions.length
              : (widget.fallbackQuestions?.length ?? 0));

    double accuracy = result.accuracy;
    if ((accuracy == 0.0 || accuracy.isNaN) &&
        totalCount > 0 &&
        result.score > 0) {
      accuracy = (result.score / totalCount) * 100;
    } else if (accuracy <= 1.0 && accuracy > 0.0) {
      accuracy = accuracy * 100;
    }

    final hasAnyQuestionsMarkedCorrect = result.questions.any(
      (q) => q.isCorrect,
    );
    final correctCount = hasAnyQuestionsMarkedCorrect
        ? result.questions.where((q) => q.isCorrect).length
        : result.score;
    final wrongCount = hasAnyQuestionsMarkedCorrect
        ? result.questions.where((q) => !q.isCorrect).length
        : (totalCount - result.score).clamp(0, totalCount);

    final passed = result.passed ?? (accuracy >= 50);
    final effectiveExamId = widget.examId ?? result.examId;

    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header Card ──────────────────────────────────────────────
              _buildHeaderCard(result, passed),
              const SizedBox(height: 12),

              // ── Score & Accuracy Card ────────────────────────────────────
              _buildScoreCard(
                result,
                accuracy,
                passed,
                totalCount,
                correctCount,
                wrongCount,
              ),
              const SizedBox(height: 16),

              // ── Topic-Aligned Short Notes Summary Section ────────────────
              _buildRecommendedTopicsSection(result),

              // ── Question Breakdown ───────────────────────────────────────
              Text(
                'Question Breakdown',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.headlineDark,
                ).responsive(context),
              ),
              const SizedBox(height: 10),
              if (result.questions.isNotEmpty) ...[
                ...result.questions.asMap().entries.map(
                  (entry) => _buildQuestionBreakdownCard(
                    entry.value,
                    entry.key,
                    totalCount: totalCount,
                    correctCount: correctCount,
                    wrongCount: wrongCount,
                  ),
                ),
              ] else if (_isLoadingBreakdown) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  decoration: BoxDecoration(
                    color: _cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _borderColor),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              AppColors.brandPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Loading question breakdown…',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ).responsive(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ] else ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _borderColor),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        color: AppColors.textSecondary,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Detailed question breakdown is not available for this exam attempt.',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ).responsive(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        // ── Sticky Action Buttons (Retake & Done) ─────────────────────────────
        Positioned(
          left: 16,
          right: 16,
          bottom: 24,
          child: Row(
            children: [
              if ((widget.isCustomExam &&
                      (result.attemptId.isNotEmpty ||
                          widget.attemptId.isNotEmpty)) ||
                  (!widget.isCustomExam &&
                      effectiveExamId != null &&
                      effectiveExamId.isNotEmpty)) ...[
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: _isRetaking
                          ? null
                          : () => _handleRetake(
                              examId: effectiveExamId ?? '',
                              attemptId: result.attemptId.isNotEmpty
                                  ? result.attemptId
                                  : widget.attemptId,
                              examTitle: result.examTitle ?? widget.title,
                              subjectId: result.subjectId ?? widget.subjectId,
                              subjectName:
                                  result.subjectName ?? widget.subjectName,
                              gradeLevel:
                                  result.gradeLevel ?? widget.gradeLevel,
                            ),
                      icon: _isRetaking
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Color(0xFF1E5BB0),
                                ),
                              ),
                            )
                          : const Icon(Icons.replay_rounded, size: 20),
                      label: Text(
                        'Retake',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ).responsive(context),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF1E5BB0),
                        side: const BorderSide(
                          color: Color(0xFF1E5BB0),
                          width: 1.4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(32),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: () => context.go(RouteNames.examSimulator),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.orange500,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(32),
                      ),
                      elevation: 2,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.done_all_rounded, size: 20),
                        SizedBox(width: 6),
                        Text(
                          'Done',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ).responsive(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _handleRetake({
    required String examId,
    required String attemptId,
    required String examTitle,
    String? subjectId,
    String? subjectName,
    int? gradeLevel,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.orange500.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.replay_rounded,
                color: AppColors.orange500,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Retake Exam?',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  color: AppColors.headlineDark,
                ).responsive(context),
              ),
            ),
          ],
        ),
        content: Text(
          'This will start a fresh attempt with reset timer and answers. Your current score will remain saved in your history.',
          style: TextStyle(
            fontFamily: AppTypography.fontFamilyOpenSans,
            fontSize: 14,
            height: 1.5,
            color: AppColors.textSecondary,
          ).responsive(context),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF1E5BB0),
              side: const BorderSide(color: Color(0xFF1E5BB0), width: 1.4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            ),
            child: Text(
              'Cancel',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ).responsive(context),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.orange500,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            ),
            child: Text(
              'Start Fresh',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: Colors.white,
              ).responsive(context),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isRetaking = true);
    try {
      if (widget.isCustomExam) {
        final newAttempt = await _alignmentService.retakeCustomExamAttempt(
          attemptId,
        );
        if (!mounted) return;
        final resolvedTitle = (newAttempt.title?.isNotEmpty == true)
            ? newAttempt.title!
            : examTitle;
        final resolvedSubjectId = newAttempt.subjectId ?? subjectId;
        final resolvedSubjectName = newAttempt.subjectName ?? subjectName;
        final resolvedGrade = newAttempt.gradeLevel ?? gradeLevel;
        context.pushReplacement(
          '${RouteNames.nationalExamAttempt}'
          '?examId=${Uri.encodeComponent(newAttempt.examId)}'
          '&title=${Uri.encodeComponent(resolvedTitle)}'
          '&custom=true'
          '${resolvedSubjectId != null && resolvedSubjectId.isNotEmpty ? '&subjectId=${Uri.encodeComponent(resolvedSubjectId)}' : ''}'
          '${resolvedSubjectName != null && resolvedSubjectName.isNotEmpty ? '&subjectName=${Uri.encodeComponent(resolvedSubjectName)}' : ''}'
          '${resolvedGrade != null ? '&gradeLevel=$resolvedGrade' : ''}',
          extra: {
            'attempt': newAttempt,
            'isCustomExam': true,
            'subjectId': ?resolvedSubjectId,
            'subjectName': ?resolvedSubjectName,
            'gradeLevel': ?resolvedGrade,
          },
        );
        return;
      }

      await _service.retakeExam(examId);
      if (!mounted) return;
      context.pushReplacement(
        '${RouteNames.nationalExamAttempt}?examId=${Uri.encodeComponent(examId)}&title=${Uri.encodeComponent(examTitle)}',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isRetaking = false);
      if (e is AppFailure && e.statusCode == 409) {
        AppSnackBar.showInfo(
          context,
          e.message.isNotEmpty
              ? e.message
              : 'You already have an active custom exam attempt. Resume or submit it first.',
          title: 'Attempt Already Active',
        );
      } else {
        AppSnackBar.showError(
          context,
          AppErrorState.friendlyMessage(
            e,
            fallbackMessage: 'Unable to retake exam. Please try again.',
          ),
        );
      }
    }
  }

  String? _resolveImageUrl(String? url) => ApiEndpoints.resolveMediaUrl(url);

  void _showImageZoom(BuildContext context, String imageUrl) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.all(12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: InteractiveViewer(
                  maxScale: 4.0,
                  child: Image.network(imageUrl),
                ),
              ),
            ),
            IconButton(
              icon: const CircleAvatar(
                backgroundColor: Colors.black54,
                radius: 16,
                child: Icon(Icons.close, color: Colors.white, size: 18),
              ),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );
  }

  // ── Header Card ─────────────────────────────────────────────────────────────

  Widget _buildHeaderCard(ExamResultReview result, bool passed) {
    final examTitle = result.examTitle ?? widget.title;
    final category = result.category ?? '';
    final submittedLabel = _submittedLabel(result.submittedAt);
    final durationLabel = result.totalDurationSeconds != null
        ? _formatDuration(result.totalDurationSeconds!)
        : null;
    final spentLabel = _formatDuration(result.timeSpentSeconds);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Category label
          if (category.isNotEmpty)
            Text(
              category,
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 12,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w500,
              ).responsive(context),
            ),
          if (category.isNotEmpty) const SizedBox(height: 6),

          // Exam title + Passed/Failed badge on the same row
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  examTitle,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyPoppins,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.headlineDark,
                    height: 1.25,
                  ).responsive(context),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: passed ? _passedBg : _failedBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      passed
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      size: 13,
                      color: passed ? _passedGreen : _failedRed,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      passed ? 'PASSED' : 'FAILED',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: passed ? _passedGreen : _failedRed,
                      ).responsive(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Submitted label (wraps cleanly on compact phones / 2x text scale)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 2,
            children: [
              const Icon(
                Icons.access_time_rounded,
                size: 13,
                color: AppColors.textSecondary,
              ),
              Text(
                submittedLabel,
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ).responsive(context),
              ),
              Text('•', style: TextStyle(color: AppColors.textSecondary).responsive(context)),
              Text(
                durationLabel != null
                    ? 'Duration: $spentLabel / $durationLabel'
                    : 'Time spent: $spentLabel',
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ).responsive(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Score & Accuracy Card ───────────────────────────────────────────────────

  Widget _buildScoreCard(
    ExamResultReview result,
    double accuracy,
    bool passed,
    int totalCount,
    int correctCount,
    int wrongCount,
  ) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Top row: Total Score | Overall Accuracy
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              children: [
                // Total Score
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total Score',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ).responsive(context),
                      ),
                      const SizedBox(height: 4),
                      RichText(
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text: '${result.score}',
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamilyOpenSans,
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                color: AppColors.headlineDark,
                              ).responsive(context),
                            ),
                            TextSpan(
                              text: ' / $totalCount',
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamilyOpenSans,
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ).responsive(context),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Vertical divider
                Container(
                  width: 1,
                  height: 52,
                  color: _borderColor,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                ),

                // Overall Accuracy
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Overall Accuracy',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w500,
                        ).responsive(context),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${accuracy.round()}%',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: AppColors.orange500,
                        ).responsive(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Divider
          const Divider(height: 1, color: _borderColor),

          // Bottom row: Total | Correct | Wrong
          Container(
            color: _statsBg,
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              children: [
                _buildStatColumn(
                  'Total',
                  '$totalCount',
                  AppColors.headlineDark,
                ),
                _buildStatDivider(),
                _buildStatColumn('Correct', '$correctCount', _correctGreen),
                _buildStatDivider(),
                _buildStatColumn('Wrong', '$wrongCount', _wrongRed),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatColumn(String label, String value, Color valueColor) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ).responsive(context),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ).responsive(context),
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendedTopicsSection(ExamResultReview result) {
    final topicEntries = <String, ({String name, bool hasMissed})>{};

    void recordTopic(String? id, String? name, {required bool missed}) {
      final cleanId = id?.trim() ?? '';
      if (cleanId.isEmpty) return;
      final existing = topicEntries[cleanId];
      final cleanName = (name != null && name.trim().isNotEmpty)
          ? name.trim()
          : (existing?.name ?? 'Topic');
      topicEntries[cleanId] = (
        name: cleanName,
        hasMissed: (existing?.hasMissed ?? false) || missed,
      );
    }

    for (final q in result.questions) {
      recordTopic(q.topicId, q.topicName, missed: !q.isCorrect);
    }
    if (topicEntries.isEmpty) {
      recordTopic(result.topicId, result.topicName, missed: false);
    }

    if (topicEntries.isEmpty) return const SizedBox.shrink();

    final sortedTopics = topicEntries.entries.toList()
      ..sort((a, b) {
        if (a.value.hasMissed == b.value.hasMissed) return 0;
        return a.value.hasMissed ? -1 : 1;
      });

    final subjectId = result.subjectId ?? widget.subjectId;
    final subjectName = result.subjectName ?? widget.subjectName;
    final gradeLevel = result.gradeLevel ?? widget.gradeLevel;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.menu_book_rounded,
                size: 16,
                color: AppColors.orange500,
              ),
              SizedBox(width: 6),
              Text(
                'Related Short Notes by Topic',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.headlineDark,
                ).responsive(context),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in sortedTopics)
                InkWell(
                  onTap: () => showRelatedShortNotesSheet(
                    context,
                    topicId: entry.key,
                    topicName: entry.value.name,
                    subjectId: subjectId,
                    subjectName: subjectName,
                    gradeLevel: gradeLevel,
                    service: _alignmentService,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: entry.value.hasMissed
                          ? const Color(0xFFFFF7ED)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: entry.value.hasMissed
                            ? const Color(0xFFFDBA74)
                            : _borderColor,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          entry.value.name,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: entry.value.hasMissed
                                ? AppColors.orange900
                                : AppColors.headlineDark,
                          ).responsive(context),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 10,
                          color: entry.value.hasMissed
                              ? AppColors.orange900
                              : AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatDivider() {
    return Container(width: 1, height: 36, color: _borderColor);
  }

  // ── Question Breakdown Card ─────────────────────────────────────────────────

  ExamQuestionReviewItem _resolveItem(
    ExamQuestionReviewItem item,
    int index, {
    required int totalCount,
    required int correctCount,
    required int wrongCount,
  }) {
    ExamQuestion? originalQ;
    if (widget.fallbackQuestions != null) {
      try {
        originalQ = widget.fallbackQuestions!.firstWhere(
          (q) =>
              q.id == item.questionId ||
              (item.order != null && q.order == item.order),
        );
      } catch (_) {}
    }

    String? selectedId = item.selectedOptionId;
    if ((selectedId == null || selectedId.isEmpty) &&
        widget.fallbackAnswers != null) {
      selectedId = widget.fallbackAnswers![item.questionId];
    }
    selectedId ??= originalQ?.selectedOptionId;

    String? selectedText = item.selectedOptionText;
    String? selectedLabel = item.selectedOptionLabel;
    String? selectedImageUrl = item.selectedOptionImageUrl;
    String? correctId = item.correctOptionId;
    String? correctText = item.correctOptionText;
    String? correctLabel = item.correctOptionLabel;
    String? correctImageUrl = item.correctOptionImageUrl;

    if (originalQ != null && originalQ.options.isNotEmpty) {
      // Look up user selected option details
      if (selectedId != null && selectedId.isNotEmpty) {
        for (final opt in originalQ.options) {
          if (opt.id == selectedId) {
            selectedText ??= opt.text;
            selectedLabel ??= opt.label;
            selectedImageUrl ??= opt.imageUrl;
            break;
          }
        }
      }

      // Look up correct option details
      if (correctId != null && correctId.isNotEmpty) {
        for (final opt in originalQ.options) {
          if (opt.id == correctId) {
            correctText ??= opt.text;
            correctLabel ??= opt.label;
            correctImageUrl ??= opt.imageUrl;
            break;
          }
        }
      }
    }

    bool isCorrect = item.isCorrect;
    bool? gradedCorrect = item.gradedCorrect;

    // 1. Reconcile with exam summary: if 0 wrong answers and >= 1 correct,
    // or correctCount >= totalCount, this question is definitely correct!
    if (!isCorrect) {
      if ((wrongCount == 0 && correctCount > 0) ||
          (totalCount > 0 && correctCount >= totalCount)) {
        isCorrect = true;
        gradedCorrect = true;
      }
    }

    // 2. Check equivalence of selected vs correct by ID, label, or text
    if (!isCorrect) {
      if (selectedId != null &&
          correctId != null &&
          selectedId.isNotEmpty &&
          selectedId == correctId) {
        isCorrect = true;
        gradedCorrect = true;
      } else if (selectedLabel != null &&
          correctLabel != null &&
          selectedLabel.isNotEmpty &&
          selectedLabel.toUpperCase() == correctLabel.toUpperCase()) {
        isCorrect = true;
        gradedCorrect = true;
      } else if (selectedText != null &&
          correctText != null &&
          selectedText.trim().isNotEmpty &&
          selectedText.trim().toLowerCase() ==
              correctText.trim().toLowerCase()) {
        isCorrect = true;
        gradedCorrect = true;
      }
    }

    // When verified correct, populate the correct answer details from the verified choice
    if (isCorrect) {
      gradedCorrect ??= true;
      correctId ??= selectedId;
      correctText = (correctText != null && correctText.trim().isNotEmpty)
          ? correctText
          : selectedText;
      correctLabel = (correctLabel != null && correctLabel.isNotEmpty)
          ? correctLabel
          : selectedLabel;
      correctImageUrl ??= selectedImageUrl;
    }

    return ExamQuestionReviewItem(
      questionId: item.questionId.isNotEmpty
          ? item.questionId
          : (originalQ?.id ?? ''),
      order: item.order ?? originalQ?.order ?? (index + 1),
      questionText: item.questionText.isNotEmpty
          ? item.questionText
          : (originalQ?.text ?? ''),
      imageUrl: item.imageUrl ?? originalQ?.imageUrl,
      selectedOptionId: selectedId,
      selectedOptionText: selectedText,
      selectedOptionLabel: selectedLabel,
      selectedOptionImageUrl: selectedImageUrl,
      correctOptionId: correctId,
      correctOptionText: correctText,
      correctOptionLabel: correctLabel,
      correctOptionImageUrl: correctImageUrl,
      isCorrect: isCorrect,
      gradedCorrect: gradedCorrect,
      explanation: item.explanation,
      explanationImageUrl: item.explanationImageUrl,
      topicId: item.topicId ?? originalQ?.topicId ?? _result?.topicId,
      topicName: item.topicName ?? originalQ?.topicName ?? _result?.topicName,
      subjectId:
          item.subjectId ??
          originalQ?.subjectId ??
          _result?.subjectId ??
          widget.subjectId,
      subjectName:
          item.subjectName ??
          originalQ?.subjectName ??
          _result?.subjectName ??
          widget.subjectName,
      examId: item.examId ?? originalQ?.examId,
      examTitle: item.examTitle ?? originalQ?.examTitle,
      year: item.year ?? originalQ?.year ?? _result?.year,
      gradeLevel:
          item.gradeLevel ??
          originalQ?.gradeLevel ??
          _result?.gradeLevel ??
          widget.gradeLevel,
    );
  }

  Widget _buildQuestionBreakdownCard(
    ExamQuestionReviewItem rawQuestion,
    int index, {
    required int totalCount,
    required int correctCount,
    required int wrongCount,
  }) {
    final question = _resolveItem(
      rawQuestion,
      index,
      totalCount: totalCount,
      correctCount: correctCount,
      wrongCount: wrongCount,
    );
    final qNumber = question.order ?? (index + 1);
    final hasSelectedAnswer =
        (question.selectedOptionText != null &&
            question.selectedOptionText!.trim().isNotEmpty) ||
        (question.selectedOptionLabel != null &&
            question.selectedOptionLabel!.trim().isNotEmpty) ||
        (question.selectedOptionImageUrl != null &&
            question.selectedOptionImageUrl!.trim().isNotEmpty);

    final hasKnownCorrectAnswer =
        (question.correctOptionId != null &&
            question.correctOptionId!.trim().isNotEmpty) ||
        (question.correctOptionText != null &&
            question.correctOptionText!.trim().isNotEmpty) ||
        (question.correctOptionLabel != null &&
            question.correctOptionLabel!.trim().isNotEmpty) ||
        (question.correctOptionImageUrl != null &&
            question.correctOptionImageUrl!.trim().isNotEmpty);

    final isSelectedSameAsCorrect =
        (question.selectedOptionText != null &&
            question.correctOptionText != null &&
            question.selectedOptionText!.trim().isNotEmpty &&
            question.selectedOptionText!.trim().toLowerCase() ==
                question.correctOptionText!.trim().toLowerCase()) ||
        (question.selectedOptionLabel != null &&
            question.correctOptionLabel != null &&
            question.selectedOptionLabel!.trim().isNotEmpty &&
            question.selectedOptionLabel!.trim().toUpperCase() ==
                question.correctOptionLabel!.trim().toUpperCase()) ||
        (question.selectedOptionId != null &&
            question.correctOptionId != null &&
            question.selectedOptionId!.isNotEmpty &&
            question.selectedOptionId == question.correctOptionId);

    final isExplicitlyWrong =
        !question.isCorrect && question.gradedCorrect == false;

    final showWrongOnly =
        isExplicitlyWrong && !hasKnownCorrectAnswer;

    final showNeutralAnswerOnly =
        !question.isCorrect && !hasKnownCorrectAnswer && !isExplicitlyWrong;

    // Red wrong row ONLY appears if question is genuinely wrong,
    // a different correct answer is known, AND user selected a different option.
    final showWrongRow =
        !question.isCorrect &&
        hasKnownCorrectAnswer &&
        !isSelectedSameAsCorrect &&
        wrongCount > 0 &&
        hasSelectedAnswer;

    final resolvedImg = _resolveImageUrl(question.imageUrl);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Q number label
          Text(
            'Q$qNumber',
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ).responsive(context),
          ),
          const SizedBox(height: 6),

          // Question text
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _statsBg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: _borderColor),
            ),
            child: Text(
              question.questionText,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 13.5,
                color: AppColors.textPrimary,
                height: 1.5,
              ).responsive(context),
            ),
          ),

          // Question Image if available
          if (resolvedImg != null) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => _showImageZoom(context, resolvedImg),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 220),
                  decoration: BoxDecoration(
                    color: _statsBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _borderColor),
                  ),
                  child: Image.network(
                    resolvedImg,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Container(
                        height: 120,
                        alignment: Alignment.center,
                        child: const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) =>
                        const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),

          if (showWrongOnly) ...[
            _buildAnswerRow(
              isCorrect: false,
              label: question.selectedOptionLabel,
              text: hasSelectedAnswer
                  ? (question.selectedOptionText ?? '')
                  : 'Not answered',
              imageUrl: question.selectedOptionImageUrl,
            ),
          ] else if (showNeutralAnswerOnly) ...[
            _buildNeutralAnswerRow(
              label: question.selectedOptionLabel,
              text: question.selectedOptionText ?? '',
              imageUrl: question.selectedOptionImageUrl,
              hasAnswer: hasSelectedAnswer,
            ),
          ] else ...[
            // Wrong answer row (ONLY rendered if user actually got it wrong and selected a different option)
            if (showWrongRow) ...[
              _buildAnswerRow(
                isCorrect: false,
                label: question.selectedOptionLabel,
                text: question.selectedOptionText ?? '',
                imageUrl: question.selectedOptionImageUrl,
              ),
              const SizedBox(height: 6),
            ],

            // Correct answer row (always shows the verified correct answer in green)
            _buildAnswerRow(
              isCorrect: true,
              label: question.correctOptionLabel ?? question.selectedOptionLabel,
              text:
                  (question.correctOptionText != null &&
                      question.correctOptionText!.trim().isNotEmpty)
                  ? question.correctOptionText!
                  : (question.selectedOptionText ?? ''),
              imageUrl:
                  question.correctOptionImageUrl ??
                  (question.isCorrect ? question.selectedOptionImageUrl : null),
            ),
          ],

          // Optional explanation (and explanation image from API v2.2.0)
          if ((question.explanation != null &&
                  question.explanation!.trim().isNotEmpty) ||
              _resolveImageUrl(question.explanationImageUrl) != null) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (question.explanation != null &&
                      question.explanation!.trim().isNotEmpty)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.lightbulb_outline_rounded,
                          size: 16,
                          color: AppColors.orange500,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: RichText(
                            text: TextSpan(
                              children: [
                                TextSpan(
                                  text: 'Explanation: ',
                                  style: TextStyle(
                                    fontFamily:
                                        AppTypography.fontFamilyOpenSans,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.headlineDark,
                                  ).responsive(context),
                                ),
                                TextSpan(
                                  text: question.explanation!.trim(),
                                  style: TextStyle(
                                    fontFamily:
                                        AppTypography.fontFamilyOpenSans,
                                    fontSize: 12.5,
                                    color: AppColors.textPrimary,
                                    height: 1.45,
                                  ).responsive(context),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (_resolveImageUrl(question.explanationImageUrl)
                      case final explanationImg?) ...[
                    if (question.explanation != null &&
                        question.explanation!.trim().isNotEmpty)
                      const SizedBox(height: 8),
                    _buildOptionAnswerImage(explanationImg),
                  ],
                ],
              ),
            ),
          ],

          if (question.topicId != null && question.topicId!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (question.topicName != null &&
                    question.topicName!.isNotEmpty)
                  Expanded(
                    child: Text(
                      'Topic: ${question.topicName}',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ).responsive(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  )
                else
                  const Spacer(),
                InkWell(
                  onTap: () => showRelatedShortNotesSheet(
                    context,
                    topicId: question.topicId!,
                    topicName: question.topicName,
                    subjectId:
                        question.subjectId ??
                        _result?.subjectId ??
                        widget.subjectId,
                    subjectName:
                        question.subjectName ??
                        _result?.subjectName ??
                        widget.subjectName,
                    gradeLevel:
                        question.gradeLevel ??
                        _result?.gradeLevel ??
                        widget.gradeLevel,
                    service: _alignmentService,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.menu_book_rounded,
                          size: 13,
                          color: AppColors.orange900,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Study Short Note',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.orange900,
                          ).responsive(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNeutralAnswerRow({
    String? label,
    required String text,
    String? imageUrl,
    required bool hasAnswer,
  }) {
    final resolvedImg = _resolveImageUrl(imageUrl);
    String answerText;
    if (!hasAnswer) {
      answerText = 'Not answered';
    } else if (label != null && label.isNotEmpty && text.trim().isNotEmpty) {
      answerText = '$label. $text';
    } else if (label != null && label.isNotEmpty) {
      answerText = 'Option $label';
    } else {
      answerText = text;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _statsBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            hasAnswer
                ? Icons.radio_button_checked_rounded
                : Icons.remove_circle_outline_rounded,
            size: 17,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: 'Your answer: ',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.headlineDark,
                        ).responsive(context),
                      ),
                      TextSpan(
                        text: answerText,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 13,
                          color: AppColors.textPrimary,
                        ).responsive(context),
                      ),
                    ],
                  ),
                ),
                if (resolvedImg != null) ...[
                  const SizedBox(height: 8),
                  _buildOptionAnswerImage(resolvedImg),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnswerRow({
    required bool isCorrect,
    String? label,
    required String text,
    String? imageUrl,
  }) {
    final bg = isCorrect ? _correctBg : _wrongBg;
    final textColor = isCorrect ? _correctGreen : _wrongRed;
    final icon = isCorrect ? Icons.check_circle_rounded : Icons.cancel_rounded;
    final prefix = isCorrect ? 'Correct answer' : 'Your answer';
    final resolvedImg = _resolveImageUrl(imageUrl);

    String answerText;
    if (label != null && label.isNotEmpty && text.trim().isNotEmpty) {
      answerText = '$label. $text';
    } else if (label != null && label.isNotEmpty) {
      answerText = 'Option $label';
    } else if (text.trim().isNotEmpty) {
      answerText = text;
    } else {
      answerText = isCorrect ? 'Correct answer verified' : 'Selected';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: textColor),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: '$prefix: ',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                        ).responsive(context),
                      ),
                      TextSpan(
                        text: answerText,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 13,
                          color: textColor,
                        ).responsive(context),
                      ),
                    ],
                  ),
                ),
                if (resolvedImg != null) ...[
                  const SizedBox(height: 8),
                  _buildOptionAnswerImage(resolvedImg),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOptionAnswerImage(String imageUrl) {
    return GestureDetector(
      onTap: () => _showImageZoom(context, imageUrl),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxHeight: 160),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _borderColor),
          ),
          child: Image.network(
            imageUrl,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Container(
                height: 100,
                alignment: Alignment.center,
                child: const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              );
            },
            errorBuilder: (context, error, stackTrace) => Container(
              height: 64,
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.broken_image_outlined,
                    size: 18,
                    color: Color(0xFF94A3B8),
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Image unavailable',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF64748B),
                    ).responsive(context),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
