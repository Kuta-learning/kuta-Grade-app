import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/router/route_names.dart';
import '../../../core/storage/shared_prefs_storage.dart';
import '../../../core/storage/storage_keys.dart';
import '../../../core/widgets/app_error_state.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/dot_lottie_loading_widget.dart';
import '../models/content_access.dart';
import '../models/national_exam_models.dart';
import '../services/national_exam_service.dart';
import '../services/topic_alignment_service.dart';
import '../widgets/content_access_badge.dart';
import '../widgets/topic_alignment_widgets.dart';

/// Takes a national-exam attempt using the authenticated national-exam API.
/// Matches the live reference screenshot:
/// - Top timer card (remaining bold countdown + elapsed clock).
/// - Progress indicator ("Question X of N", "% Complete", rounded orange progress bar).
/// - Flagged and Pause action pills.
/// - Option cards with peach/orange selection, checkmark, and circular badge.
/// - "Clear Selection" action.
/// - Next & Previous pill navigation.
/// - Question Palette grid with real-time status (Answered green, Flagged peach with flag icon,
///   Current orange, Unanswered grey) and jump-to-question navigation.
class NationalExamAttemptScreen extends StatefulWidget {
  final String examId;
  final String title;
  final bool preview;
  final ExamAttempt? initialAttempt;
  final bool isCustomExam;
  final String? subjectId;
  final String? subjectName;
  final int? gradeLevel;
  final NationalExamService? service;
  final TopicAlignmentService? alignmentService;

  const NationalExamAttemptScreen({
    super.key,
    required this.examId,
    required this.title,
    this.preview = false,
    this.initialAttempt,
    this.isCustomExam = false,
    this.subjectId,
    this.subjectName,
    this.gradeLevel,
    this.service,
    this.alignmentService,
  });

  @override
  State<NationalExamAttemptScreen> createState() =>
      _NationalExamAttemptScreenState();
}

class _NationalExamAttemptScreenState extends State<NationalExamAttemptScreen>
    with WidgetsBindingObserver {
  late final NationalExamService _service;
  late final TopicAlignmentService _alignmentService;
  final Map<String, String> _selectedAnswers = {};
  final Set<String> _flaggedQuestionIds = {};

  Timer? _timer;
  ExamAttempt? _attempt;
  int _currentQuestionIndex = 0;
  int _remainingSeconds = 0;
  int _elapsedSeconds = 0;
  int _initialSeconds = 0;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isSubmitting = false;
  bool _isSubmitted = false;
  bool _isPaused = false;
  bool _isAutoPausing = false;
  bool _wasPausedBeforeStudy = false;
  int _paletteSection = 0;
  static const int _paletteSectionSize = 25;
  Object? _error;
  String? _saveError;

  // TEMP IMAGE DIAGNOSTIC START
  // Read-only scan + shortcut button; remove this block, the scan call, and the
  // AppBar action after question and option images have been verified.
  List<int> _debugImageQuestionIndices = const [];
  int _debugImageCursor = 0;

  void _debugScanImageQuestions(List<ExamQuestion> questions) {
    final indices = <int>[];
    var questionImageCount = 0;
    var optionImageCount = 0;
    for (var i = 0; i < questions.length; i++) {
      final question = questions[i];
      final questionUrl = question.imageUrl?.trim() ?? '';
      final optionUrls = <String>[];
      for (var o = 0; o < question.options.length; o++) {
        final optionUrl = question.options[o].imageUrl?.trim() ?? '';
        if (optionUrl.isNotEmpty) {
          optionImageCount++;
          optionUrls.add('option#${o + 1}=$optionUrl');
        }
      }
      if (questionUrl.isNotEmpty) questionImageCount++;
      if (questionUrl.isEmpty && optionUrls.isEmpty) continue;

      indices.add(i);
      debugPrint(
        '🖼️ [IMAGE SCAN] #${i + 1} id=${question.id} '
        'question=${questionUrl.isEmpty ? '-' : questionUrl}'
        '${optionUrls.isEmpty ? '' : ' ${optionUrls.join(' ')}'}',
      );
    }
    _debugImageQuestionIndices = indices;
    _debugImageCursor = 0;
    debugPrint(
      '🖼️ [IMAGE SCAN] Found ${indices.length} question(s) with images '
      '($questionImageCount question, $optionImageCount option).',
    );
  }

  void _debugJumpToNextImageQuestion() {
    if (_debugImageQuestionIndices.isEmpty || _attempt == null) return;
    final index = _debugImageQuestionIndices[_debugImageCursor];
    _debugImageCursor =
        (_debugImageCursor + 1) % _debugImageQuestionIndices.length;
    debugPrint(
      '🖼️ [IMAGE SCAN] Opening question #${index + 1} '
      '(${_debugImageQuestionIndices.length} image questions total)',
    );
    _setQuestionIndex(index);
  }
  // TEMP IMAGE DIAGNOSTIC END

  bool get _isCustomExam =>
      widget.isCustomExam || (_attempt?.isCustomExam ?? false);

  bool get _isPreview =>
      widget.preview || (_attempt?.isPreview ?? false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service = widget.service ?? NationalExamService();
    _alignmentService = widget.alignmentService ?? TopicAlignmentService();
    _startOrResumeAttempt();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    if (!_isSubmitted && !_isPreview) {
      unawaited(_saveProgress());
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      unawaited(_autoPauseAttempt());
    }
  }

  Future<void> _startOrResumeAttempt() async {
    _timer?.cancel();
    setState(() {
      _isLoading = true;
      _error = null;
      _saveError = null;
      _currentQuestionIndex = 0;
      _paletteSection = 0;
    });

    try {
      final attempt =
          widget.initialAttempt ??
          await _service.startExamAttempt(widget.examId);
      if (attempt.attemptId.isEmpty && !widget.preview && !attempt.isPreview) {
        throw Exception('The server did not return an exam attempt.');
      }

      final selectedAnswers = <String, String>{};
      final flaggedQuestions = <String>{};
      for (final question in attempt.questions) {
        if (question.id.isEmpty) continue;
        if (question.selectedOptionId != null &&
            question.selectedOptionId!.isNotEmpty) {
          selectedAnswers[question.id] = question.selectedOptionId!;
        }
        if (question.isFlagged) {
          flaggedQuestions.add(question.id);
        }
      }

      // Restore position where the user left off
      int initialIndex = 0;
      if (attempt.currentQuestionIndex != null &&
          attempt.currentQuestionIndex! >= 0 &&
          attempt.currentQuestionIndex! < attempt.questions.length) {
        initialIndex = attempt.currentQuestionIndex!;
      } else {
        try {
          final storage =
              SharedPrefsStorage.instanceOrNull ??
              await SharedPrefsStorage.getInstance();
          final saved = await storage.getInt(
            StorageKeys.examAttemptQuestionIndex(attempt.attemptId),
          );
          if (saved != null && saved >= 0 && saved < attempt.questions.length) {
            initialIndex = saved;
          } else if (selectedAnswers.isNotEmpty) {
            final firstUnanswered = attempt.questions.indexWhere(
              (q) => !selectedAnswers.containsKey(q.id),
            );
            if (firstUnanswered != -1) {
              initialIndex = firstUnanswered;
            }
          }
        } catch (_) {}
      }

      if (!mounted) return;
      // TEMP IMAGE DIAGNOSTIC START
      _debugScanImageQuestions(attempt.questions);
      // TEMP IMAGE DIAGNOSTIC END
      final resolvedTotalSeconds =
          (attempt.durationMinutes != null && attempt.durationMinutes! > 0)
          ? attempt.durationMinutes! * 60
          : (attempt.timeRemainingSeconds > 0
                ? attempt.timeRemainingSeconds + (attempt.elapsedSeconds ?? 0)
                : 0);
      final resolvedElapsedSeconds = attempt.elapsedSeconds ??
          ((attempt.durationMinutes != null && attempt.durationMinutes! > 0)
              ? max(0, resolvedTotalSeconds - attempt.timeRemainingSeconds)
              : (attempt.startedAt != null
                    ? max(
                        0,
                        DateTime.now().difference(attempt.startedAt!).inSeconds,
                      )
                    : 0));
      setState(() {
        _attempt = attempt;
        _remainingSeconds = attempt.timeRemainingSeconds;
        _elapsedSeconds = resolvedElapsedSeconds;
        _initialSeconds = resolvedTotalSeconds;
        _selectedAnswers
          ..clear()
          ..addAll(selectedAnswers);
        _flaggedQuestionIds
          ..clear()
          ..addAll(flaggedQuestions);
        _currentQuestionIndex = initialIndex;
        _paletteSection = initialIndex ~/ _paletteSectionSize;
        _isLoading = false;
        _isPaused = attempt.isPaused;
      });
      // If the attempt was previously paused on the server, resume it now so timer ticks
      if (!_isPreview && attempt.isPaused && attempt.attemptId.isNotEmpty) {
        try {
          final res = _isCustomExam
              ? await _alignmentService.resumeCustomExamAttempt(
                  attempt.attemptId,
                )
              : await _service.resumeExamAttempt(attempt.attemptId);
          if (mounted) {
            _applyAttemptState(res);
          }
        } catch (_) {}
      }

      if (!_isPreview) _startCountdown();
    } on ExamLockedException catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = error;
      });
      await showPurchasePrompt(
        context,
        contentTitle: widget.title,
        access: ContentAccess(
          state: ContentAccessState.locked,
          price: error.perExamPrice,
          currency: error.currency,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = error;
      });
    }
  }

  void _applyAttemptState(AttemptStateResponse state) {
    final totalFromState =
        (state.durationMinutes != null && state.durationMinutes! > 0)
        ? state.durationMinutes! * 60
        : _initialSeconds;
    final nextRemaining = state.timeRemainingSeconds >= 0
        ? state.timeRemainingSeconds
        : _remainingSeconds;
    final nextElapsed = state.elapsedSeconds ??
        (totalFromState > 0
            ? max(0, totalFromState - nextRemaining)
            : _elapsedSeconds);
    setState(() {
      _initialSeconds = totalFromState;
      _remainingSeconds = nextRemaining;
      _elapsedSeconds = nextElapsed;
      _isPaused = state.isPaused;
    });
  }

  void _startCountdown() {
    if (_remainingSeconds <= 0) return;

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _isSubmitting || _isPaused) return;

      setState(() {
        _remainingSeconds = (_remainingSeconds - 1).clamp(0, _remainingSeconds);
        _elapsedSeconds = _elapsedSeconds + 1;
      });

      if (_remainingSeconds == 0) {
        _timer?.cancel();
        _submitAttempt();
      } else if (_remainingSeconds % 15 == 0) {
        unawaited(_saveProgress());
      }
    });
  }

  List<ExamAnswerSubmission> get _answerSubmissions {
    return _selectedAnswers.entries
        .map(
          (entry) => ExamAnswerSubmission(
            questionId: entry.key,
            selectedOptionId: entry.value,
            isFlagged: _flaggedQuestionIds.contains(entry.key),
          ),
        )
        .toList();
  }

  Future<void> _saveProgress() async {
    if (_isPreview) return;
    final attempt = _attempt;
    if (attempt == null ||
        attempt.attemptId.isEmpty ||
        _isSaving ||
        _isPaused) {
      return;
    }

    _isSaving = true;
    final didSave = _isCustomExam
        ? await _alignmentService.saveCustomExamProgress(
            attempt.attemptId,
            timeRemainingSeconds: _remainingSeconds,
            answers: _answerSubmissions,
          )
        : await _service.saveExamProgress(
            attempt.attemptId,
            timeRemainingSeconds: _remainingSeconds,
            answers: _answerSubmissions,
          );
    _isSaving = false;

    if (!mounted) return;
    setState(() {
      _saveError = didSave ? null : 'Progress could not be saved. Retrying…';
    });
  }

  void _showPausedPrompt() {
    AppSnackBar.showError(
      context,
      'The exam is currently paused. Tap "Resume" to continue answering.',
    );
  }

  void _selectOption(String questionId, String optionId) {
    if (_isPreview) return;
    if (_isPaused) {
      _showPausedPrompt();
      return;
    }
    setState(() {
      _selectedAnswers[questionId] = optionId;
      _saveError = null;
    });
    unawaited(_saveProgress());
  }

  void _clearSelection(String questionId) {
    if (_isPreview) return;
    if (_isPaused) {
      _showPausedPrompt();
      return;
    }
    setState(() {
      _selectedAnswers.remove(questionId);
      _saveError = null;
    });
    unawaited(_saveProgress());
  }

  void _toggleFlag(String questionId) {
    if (_isPreview) return;
    if (_isPaused) {
      _showPausedPrompt();
      return;
    }
    setState(() {
      if (_flaggedQuestionIds.contains(questionId)) {
        _flaggedQuestionIds.remove(questionId);
      } else {
        _flaggedQuestionIds.add(questionId);
      }
      _saveError = null;
    });
    unawaited(_saveProgress());
  }

  Future<void> _togglePause() async {
    setState(() {
      _isPaused = true;
    });
    _timer?.cancel();
    await _saveProgress();

    final attemptId = _attempt?.attemptId;
    if (attemptId != null && attemptId.isNotEmpty) {
      try {
        final state = _isCustomExam
            ? await _alignmentService.pauseCustomExamAttempt(
                attemptId,
                timeRemainingSeconds: _remainingSeconds,
                answers: _answerSubmissions,
              )
            : await _service.pauseExamAttempt(attemptId);
        if (mounted) {
          _applyAttemptState(state);
        }
      } catch (_) {
        // Fallback to local pause if backend call fails
      }
    }

    if (!mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => AlertDialog(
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
                color: const Color(0xFF1E5BB0).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.pause_circle_filled_rounded,
                color: Color(0xFF1E5BB0),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Exam Paused',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.headlineDark,
                ).responsive(context),
              ),
            ),
          ],
        ),
        content: Text(
          'Your progress is saved and the timer is paused. Take a break and resume when you\'re ready.',
          style: TextStyle(
            fontFamily: AppTypography.fontFamilyOpenSans,
            fontSize: 14,
            height: 1.5,
            color: AppColors.textSecondary,
          ).responsive(context),
        ),
        actions: [
          OutlinedButton(
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              _confirmSubmit();
            },
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.textPrimary,
              side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            ),
            child: Text(
              'Submit Now',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ).responsive(context),
            ),
          ),
          OutlinedButton(
            onPressed: () async {
              Navigator.of(dialogCtx).pop();
              await _resumeAttempt();
            },
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF1E5BB0),
              side: const BorderSide(color: Color(0xFF1E5BB0), width: 1.4),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            ),
            child: Text(
              'Resume Exam',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ).responsive(context),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _resumeAttempt() async {
    final attemptId = _attempt?.attemptId;
    if (attemptId != null && attemptId.isNotEmpty) {
      try {
        final state = _isCustomExam
            ? await _alignmentService.resumeCustomExamAttempt(attemptId)
            : await _service.resumeExamAttempt(attemptId);
        if (mounted) {
          _applyAttemptState(state);
        }
      } catch (e) {
        if (mounted) {
          AppSnackBar.showError(
            context,
            AppErrorState.friendlyMessage(
              e,
              fallbackMessage: 'Unable to resume exam. Please try again.',
            ),
          );
          return;
        }
      }
    }
    if (mounted) {
      setState(() {
        _isPaused = false;
      });
      _startCountdown();
    }
  }

  Future<void> _confirmSubmit() async {
    final attempt = _attempt;
    if (attempt == null || _isSubmitting) return;

    final unanswered = attempt.questions.length - _selectedAnswers.length;
    final shouldSubmit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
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
                Icons.task_alt_rounded,
                color: AppColors.orange500,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Submit Exam?',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.headlineDark,
                ).responsive(context),
              ),
            ),
          ],
        ),
        content: Text(
          unanswered > 0
              ? '$unanswered of ${attempt.questions.length} questions remain unanswered. Are you sure you want to finalize and grade your attempt?'
              : 'All questions have been answered. Ready to submit?',
          style: TextStyle(
            fontFamily: AppTypography.fontFamilyOpenSans,
            fontSize: 14,
            height: 1.5,
            color: AppColors.textSecondary,
          ).responsive(context),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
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
              'Keep Working',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ).responsive(context),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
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
              'Submit',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ).responsive(context),
            ),
          ),
        ],
      ),
    );

    if (shouldSubmit == true) {
      await _submitAttempt();
    }
  }

  void _setQuestionIndex(int newIndex) {
    if (newIndex < 0 ||
        (_attempt != null && newIndex >= _attempt!.questions.length)) {
      return;
    }
    setState(() {
      _currentQuestionIndex = newIndex;
      _paletteSection = newIndex ~/ _paletteSectionSize;
    });
    if (_attempt != null && _attempt!.attemptId.isNotEmpty) {
      unawaited(_saveQuestionPosition(_attempt!.attemptId, newIndex));
    }
  }

  Future<void> _saveQuestionPosition(String attemptId, int index) async {
    try {
      final storage =
          SharedPrefsStorage.instanceOrNull ??
          await SharedPrefsStorage.getInstance();
      await storage.setInt(
        StorageKeys.examAttemptQuestionIndex(attemptId),
        value: index,
      );
    } catch (_) {}
  }

  Future<bool?> _showLeaveDialog() {
    final pausesOnLeave = !_isCustomExam;
    return showDialog<bool>(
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
                Icons.exit_to_app_rounded,
                color: AppColors.orange500,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Leave Exam?',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.headlineDark,
                ).responsive(context),
              ),
            ),
          ],
        ),
        content: Text(
          pausesOnLeave
              ? 'Your progress will be saved and the exam will be paused. You can resume at any time from Exam Simulator.'
              : 'Your progress will be saved. You can resume at any time from Exam Simulator.',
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
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Stay',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ).responsive(context),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.orange500,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Leave',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ).responsive(context),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submitAttempt() async {
    if (_isPreview) {
      if (mounted) context.pop();
      return;
    }
    final attempt = _attempt;
    if (attempt == null || _isSubmitting) return;

    _timer?.cancel();
    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    await _saveProgress();
    try {
      final result = _isCustomExam
          ? await _alignmentService.submitCustomTopicExam(
              attempt.attemptId,
              answers: _answerSubmissions,
              timeRemainingSeconds: _remainingSeconds,
            )
          : await _service.submitExamAttempt(
              attempt.attemptId,
              answers: _answerSubmissions,
              timeRemainingSeconds: _remainingSeconds,
            );
      if (!_isCustomExam && widget.examId.isNotEmpty) {
        try {
          final storage =
              SharedPrefsStorage.instanceOrNull ??
              await SharedPrefsStorage.getInstance();
          await storage.setString(
            StorageKeys.examLatestAttemptId(widget.examId),
            attempt.attemptId,
          );
        } catch (_) {}
      }
      _isSubmitted = true;
      await _service.invalidateDashboardCache();
      if (!mounted) return;
      final resolvedSubjectId = attempt.subjectId ?? widget.subjectId;
      final resolvedSubjectName = attempt.subjectName ?? widget.subjectName;
      final resolvedGrade = attempt.gradeLevel ?? widget.gradeLevel;
      context.pushReplacement(
        '${RouteNames.nationalExamResult}'
        '?attemptId=${Uri.encodeComponent(attempt.attemptId)}'
        '&title=${Uri.encodeComponent(widget.title)}'
        '&examId=${Uri.encodeComponent(widget.examId)}'
        '&custom=$_isCustomExam'
        '${resolvedSubjectId != null && resolvedSubjectId.isNotEmpty ? '&subjectId=${Uri.encodeComponent(resolvedSubjectId)}' : ''}'
        '${resolvedSubjectName != null && resolvedSubjectName.isNotEmpty ? '&subjectName=${Uri.encodeComponent(resolvedSubjectName)}' : ''}'
        '${resolvedGrade != null ? '&gradeLevel=$resolvedGrade' : ''}',
        extra: {
          'review': result,
          'questions': attempt.questions,
          'answers': _selectedAnswers,
          'examId': widget.examId,
          'isCustomExam': _isCustomExam,
          'subjectId': ?resolvedSubjectId,
          'subjectName': ?resolvedSubjectName,
          'gradeLevel': ?resolvedGrade,
        },
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _error = error;
      });
      _startCountdown();
    }
  }

  /// Pauses locally and on the server before leaving or when the app is
  /// backgrounded so the attempt timer cannot keep running server-side.
  Future<void> _autoPauseAttempt() async {
    if (_isPreview ||
        _isPaused ||
        _isAutoPausing ||
        _isSubmitting ||
        _isSubmitted) {
      return;
    }
    final attempt = _attempt;
    if (attempt == null) return;

    _isAutoPausing = true;
    _timer?.cancel();
    try {
      await _saveProgress();
      if (mounted) {
        setState(() {
          _isPaused = true;
        });
      } else {
        _isPaused = true;
      }

      final attemptId = attempt.attemptId;
      if (attemptId.isNotEmpty) {
        try {
          final state = _isCustomExam
              ? await _alignmentService.pauseCustomExamAttempt(
                  attemptId,
                  timeRemainingSeconds: _remainingSeconds,
                  answers: _answerSubmissions,
                )
              : await _service.pauseExamAttempt(attemptId);
          if (mounted) {
            _applyAttemptState(state);
          }
        } catch (_) {
          // Progress is already saved; leave the exam locally paused if the
          // server pause call fails.
        }
      }
    } finally {
      _isAutoPausing = false;
    }
  }

  Future<void> _handleLeaveRequest() async {
    if (_isPreview) {
      if (mounted) context.pop();
      return;
    }
    final shouldLeave = await _showLeaveDialog();
    if (shouldLeave != true || !mounted) return;
    await _autoPauseAttempt();
    await _service.invalidateDashboardCache();
    if (!mounted) return;
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handleLeaveRequest();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: _buildAppBar(),
        body: _isLoading
            ? Center(
                child: Transform.translate(
                  offset: const Offset(0, -75),
                  child: const DotLottieLoadingWidget(),
                ),
              )
            : _error != null && _attempt == null
            ? _buildErrorState()
            : _buildAttemptContent(),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: AppColors.brandPrimary,
      foregroundColor: Colors.white,
      elevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
        onPressed: _handleLeaveRequest,
      ),
      titleSpacing: 0,
      title: Text(
        widget.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: AppTypography.fontFamilyPoppins,
          fontWeight: FontWeight.w600,
          fontSize: 16.5,
          color: Colors.white,
        ).responsive(context),
      ),
      actions: [
        if (_isSaving)
          const Padding(
            padding: EdgeInsets.only(right: 12),
            child: Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        // TEMP IMAGE DIAGNOSTIC START
        if (_debugImageQuestionIndices.isNotEmpty)
          Tooltip(
            message:
                'Jump to next question with an image '
                '(${_debugImageQuestionIndices.length} found)',
            child: TextButton.icon(
              onPressed: _debugJumpToNextImageQuestion,
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              icon: const Icon(Icons.image_search_rounded, size: 20),
              label: Text(
                'IMG ${_debugImageQuestionIndices.length}',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ).responsive(context),
              ),
            ),
          ),
        // TEMP IMAGE DIAGNOSTIC END
      ],
    );
  }

  Widget _buildErrorState() {
    return AppErrorState(
      title: 'Unable to start this exam',
      error: _error,
      onRetry: _startOrResumeAttempt,
    );
  }

  Widget _buildAttemptContent() {
    final attempt = _attempt;
    if (attempt == null || attempt.questions.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.quiz_outlined,
                size: 48,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: 12),
              Text(
                'No questions are available for this exam.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.headlineDark,
                ).responsive(context),
              ),
            ],
          ),
        ),
      );
    }

    if (_currentQuestionIndex >= attempt.questions.length) {
      _currentQuestionIndex = attempt.questions.length - 1;
      _paletteSection = _currentQuestionIndex ~/ _paletteSectionSize;
    }
    final question = attempt.questions[_currentQuestionIndex];
    final isLastQuestion =
        _currentQuestionIndex == attempt.questions.length - 1;
    final selectedOptionId = _selectedAnswers[question.id];
    final isFlagged = _flaggedQuestionIds.contains(question.id);

    final totalQuestions = attempt.questions.length;
    final answeredCount = _selectedAnswers.length;
    final flaggedCount = _flaggedQuestionIds.length;
    final unansweredCount = max(0, totalQuestions - answeredCount);
    // Real attempts track completion by answered questions, not by the
    // question currently being viewed. Previews are read-only, so they keep
    // browsing progress instead.
    final progress = _isPreview
        ? (_currentQuestionIndex + 1) / totalQuestions
        : answeredCount / totalQuestions;
    final progressValue = progress.clamp(0.0, 1.0).toDouble();
    final percentComplete = (progressValue * 100).round();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Full exams have a timer; previews are read-only samples.
          if (_isPreview) _buildPreviewBanner() else _buildTimerCard(),
          if (_isCustomExam && (attempt.lockedExamsCount ?? 0) > 0) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFDBA74)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 16,
                    color: AppColors.orange900,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${attempt.lockedExamsCount} matching paid ${attempt.lockedExamsCount == 1 ? 'exam was' : 'exams were'} excluded because they are locked.',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                        color: AppColors.orange900,
                      ).responsive(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),

          // 2. Question Indicator & Progress Bar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Question ${_currentQuestionIndex + 1} of $totalQuestions',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1E293B),
                ).responsive(context),
              ),
              Text(
                '$percentComplete% Complete',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF2563EB),
                ).responsive(context),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progressValue,
              minHeight: 7,
              backgroundColor: const Color(0xFFE2E8F0),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFFF97316),
              ),
            ),
          ),
          const SizedBox(height: 14),

          if (!_isPreview) ...[
            // 3. Action Pills (Flagged & Pause/Resume)
            Row(
              children: [
                _buildFlagPill(isFlagged, () => _toggleFlag(question.id)),
                const Spacer(),
                _buildPausePill(),
              ],
            ),
            if (_saveError != null && !_isPaused) ...[
              const SizedBox(height: 10),
              Text(
                _saveError!,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 12,
                  color: AppColors.error,
                ).responsive(context),
              ),
            ],
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              AppErrorState.friendlyMessage(
                _error,
                fallbackMessage: 'Unable to submit exam. Please try again.',
              ),
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 12,
                color: AppColors.error,
              ).responsive(context),
            ),
          ],
          const SizedBox(height: 16),

          // 4. Question & Options Card
          _buildQuestionCard(question, selectedOptionId: selectedOptionId),
          const SizedBox(height: 16),

          // Related Short Notes for the current question's topic
          ExamQuestionRelatedNotesCard(
            topicId: question.topicId ?? attempt.topicId,
            topicName: question.topicName ?? attempt.topicName,
            subjectId:
                question.subjectId ?? attempt.subjectId ?? widget.subjectId,
            subjectName:
                question.subjectName ??
                attempt.subjectName ??
                widget.subjectName,
            gradeLevel:
                question.gradeLevel ?? attempt.gradeLevel ?? widget.gradeLevel,
            service: _alignmentService,
            onBeforeNavigate: () async {
              // Preserve exact exam position and answers before opening Short Note
              _wasPausedBeforeStudy = _isPaused;
              if (attempt.attemptId.isNotEmpty) {
                await _saveQuestionPosition(
                  attempt.attemptId,
                  _currentQuestionIndex,
                );
              }
              await _saveProgress();
              if (mounted) {
                setState(() => _isPaused = true);
              }
            },
            onAfterReturn: () {
              if (mounted) {
                setState(() => _isPaused = _wasPausedBeforeStudy);
              }
            },
          ),
          const SizedBox(height: 12),

          // 7. Navigation Buttons (Previous & Next Question)
          _buildNavigationRow(isLastQuestion),
          const SizedBox(height: 24),

          // 8. Question Palette Component
          if (!_isPreview)
            _buildQuestionPalette(
              totalQuestions: totalQuestions,
              answeredCount: answeredCount,
              flaggedCount: flaggedCount,
              unansweredCount: unansweredCount,
              questions: attempt.questions,
            )
          else ...[
            const SizedBox(height: 8),
            _buildPreviewPurchaseCard(),
          ],
        ],
      ),
    );
  }

  Widget _buildPreviewBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.visibility_outlined, color: Color(0xFF2563EB)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Preview mode: inspect sample questions before purchasing. Answers, explanations, and exam mode are available after purchase.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 13,
                height: 1.45,
                color: Color(0xFF1E40AF),
              ).responsive(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewPurchaseCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: AppElevation.cardLow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ready for the complete exam?',
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyPoppins,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.headlineDark,
            ).responsive(context),
          ),
          const SizedBox(height: 6),
          Text(
            'Purchase this exam to unlock all questions, answers, explanations, and practice mode.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 13,
              height: 1.45,
              color: AppColors.textSecondary,
            ).responsive(context),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => context.go(RouteNames.payments),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1E5BB0),
                side: const BorderSide(color: Color(0xFF1E5BB0), width: 1.4),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              icon: const Icon(Icons.shopping_bag_outlined, size: 17),
              label: Text(
                'View purchase options',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ).responsive(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Top white timer card showing remaining countdown & secondary elapsed time
  Widget _buildTimerCard() {
    final elapsedSeconds = _elapsedSeconds;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: AppElevation.cardLow,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFFFECE5),
                ),
                child: const Icon(
                  Icons.alarm_rounded,
                  color: Color(0xFFEA580C),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Remaining',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF64748B),
                    ).responsive(context),
                  ),
                  Text(
                    _formatRemainingTime(_remainingSeconds),
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF1E293B),
                    ).responsive(context),
                  ),
                ],
              ),
            ],
          ),
          Row(
            children: [
              const Icon(
                Icons.timer_outlined,
                size: 16,
                color: Color(0xFF2563EB),
              ),
              const SizedBox(width: 4),
              Text(
                _formatElapsedTime(elapsedSeconds),
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF2563EB),
                ).responsive(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Outlined Flag button matching the Pause button and design system.
  Widget _buildFlagPill(bool isFlagged, VoidCallback onTap) {
    final borderColor = isFlagged
        ? AppColors.orange500
        : const Color(0xFF1E5BB0);
    final bgColor = isFlagged
        ? AppColors.orange500.withValues(alpha: 0.1)
        : Colors.white;
    final fgColor = isFlagged
        ? AppColors.orange500
        : const Color(0xFF1E5BB0);

    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(
        isFlagged ? Icons.flag_rounded : Icons.outlined_flag_rounded,
        size: 17,
      ),
      label: Text(
        isFlagged ? 'Flagged' : 'Flag Question',
        style: TextStyle(
          fontFamily: AppTypography.fontFamilyOpenSans,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ).responsive(context),
      ),
      style: OutlinedButton.styleFrom(
        backgroundColor: bgColor,
        foregroundColor: fgColor,
        side: BorderSide(color: borderColor, width: 1.4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        minimumSize: const Size(0, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }

  /// Action pill: displays "Pause" when in progress, "Resume" when paused
  Widget _buildPausePill() {
    final isPaused = _isPaused;
    final color = isPaused ? const Color(0xFF16A34A) : const Color(0xFF1E5BB0);
    final icon = isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded;
    final text = isPaused ? 'Resume' : 'Pause';

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: isPaused ? _resumeAttempt : _togglePause,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color, width: 1.4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Text(
                text,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: color,
                ).responsive(context),
              ),
            ],
          ),
        ),
      ),
    );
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

  /// Question card containing the prompt, image and all answer options.
  Widget _buildQuestionCard(
    ExamQuestion question, {
    required String? selectedOptionId,
  }) {
    final resolvedImg = _resolveImageUrl(question.imageUrl);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: AppElevation.cardLow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            question.text,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 15.5,
              height: 1.5,
              fontWeight: FontWeight.w500,
              color: Color(0xFF1E293B),
            ).responsive(context),
          ),
          if (resolvedImg != null) ...[
            const SizedBox(height: 14),
            GestureDetector(
              onTap: () => _showImageZoom(context, resolvedImg),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 260),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Image.network(
                    resolvedImg,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return Container(
                        height: 140,
                        alignment: Alignment.center,
                        child: const SizedBox(
                          width: 24,
                          height: 24,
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
          if (question.options.isNotEmpty) const SizedBox(height: 18),
          for (var index = 0; index < question.options.length; index++) ...[
            _buildOptionCard(
              option: question.options[index],
              fallbackLabel: String.fromCharCode(65 + index),
              isSelected: question.options[index].id == selectedOptionId,
              onTap: _isPreview
                  ? null
                  : () =>
                        _selectOption(question.id, question.options[index].id),
            ),
            if (index != question.options.length - 1)
              const SizedBox(height: 10),
          ],
          if (!_isPreview && selectedOptionId != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _clearSelection(question.id),
                icon: const Icon(
                  Icons.clear_rounded,
                  size: 15,
                  color: Color(0xFF64748B),
                ),
                label: Text(
                  'Clear Selection',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF64748B),
                  ).responsive(context),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Option Card with peach/orange selection, circular badge, and checkmark
  Widget _buildOptionCard({
    required ExamOption option,
    required String fallbackLabel,
    required bool isSelected,
    required VoidCallback? onTap,
  }) {
    final label = option.label ?? fallbackLabel;
    final resolvedImg = _resolveImageUrl(option.imageUrl);
    final hasText = option.text.trim().isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFFFFECE5)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFFB923C)
                  : const Color(0xFFE2E8F0),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected
                      ? const Color(0xFFF97316)
                      : const Color(0xFFE2E8F0),
                ),
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: isSelected
                          ? Colors.white
                          : const Color(0xFF475569),
                    ).responsive(context),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasText)
                      Text(
                        option.text,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 14.5,
                          height: 1.4,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isSelected
                              ? const Color(0xFF1E293B)
                              : const Color(0xFF334155),
                        ).responsive(context),
                      ),
                    if (resolvedImg != null) ...[
                      if (hasText) const SizedBox(height: 10),
                      _buildOptionImage(resolvedImg),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected
                      ? const Color(0xFFF97316)
                      : Colors.transparent,
                  border: isSelected
                      ? null
                      : Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                ),
                child: isSelected
                    ? const Center(
                        child: Icon(Icons.check, size: 16, color: Colors.white),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOptionImage(String imageUrl) {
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
            border: Border.all(color: const Color(0xFFE2E8F0)),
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

  /// Navigation row (Previous & Next/Submit buttons)
  Widget _buildNavigationRow(bool isLastQuestion) {
    return Row(
      children: [
        if (_currentQuestionIndex > 0)
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => _setQuestionIndex(_currentQuestionIndex - 1),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: Text(
                'Previous',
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
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
            ),
          ),
        if (_currentQuestionIndex > 0) const SizedBox(width: 12),
        Expanded(
          flex: _currentQuestionIndex > 0 ? 1 : 2,
          child: ElevatedButton(
            onPressed: _isSubmitting
                ? null
                : _isPreview && isLastQuestion
                ? () => context.pop()
                : isLastQuestion
                ? _confirmSubmit
                : () => _setQuestionIndex(_currentQuestionIndex + 1),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF97316),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _isPreview && isLastQuestion
                            ? 'Back to Exams'
                            : isLastQuestion
                            ? 'Submit Exam'
                            : 'Next Question',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ).responsive(context),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        _isPreview && isLastQuestion
                            ? Icons.arrow_back_rounded
                            : isLastQuestion
                            ? Icons.check_circle_outline_rounded
                            : Icons.arrow_forward_rounded,
                        size: 18,
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  /// Question Palette Component with 5-column grid and real-time color coding
  Widget _buildQuestionPalette({
    required int totalQuestions,
    required int answeredCount,
    required int flaggedCount,
    required int unansweredCount,
    required List<ExamQuestion> questions,
  }) {
    final totalSections = (totalQuestions / _paletteSectionSize).ceil();
    final activeSection = min(
      max(_paletteSection, 0),
      max(0, totalSections - 1),
    );
    final startIndex = activeSection * _paletteSectionSize;
    final displayCount = min(_paletteSectionSize, totalQuestions - startIndex);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: AppElevation.cardLow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Palette Header
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(
                      Icons.apps_rounded,
                      size: 18,
                      color: Color(0xFF2563EB),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Question Palette',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyPoppins,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E293B),
                        ).responsive(context),
                      ),
                    ),
                  ],
                ),
              ),
              if (totalSections > 1)
                Text(
                  'Section ${activeSection + 1} of $totalSections',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF2563EB),
                  ).responsive(context),
                ),
            ],
          ),
          const SizedBox(height: 14),

          // Palette Status Legend Pills
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildLegendPill(
                  dotColor: Colors.white,
                  backgroundColor: const Color(0xFF00C853),
                  textColor: Colors.white,
                  label: '$answeredCount Answered',
                ),
                const SizedBox(width: 8),
                _buildLegendPill(
                  dotColor: const Color(0xFFEA580C),
                  backgroundColor: const Color(0xFFFFECE5),
                  textColor: const Color(0xFFC2410C),
                  label: '$flaggedCount Flagged',
                ),
                const SizedBox(width: 8),
                _buildLegendPill(
                  dotColor: const Color(0xFF94A3B8),
                  backgroundColor: const Color(0xFFF1F5F9),
                  textColor: const Color(0xFF64748B),
                  label: '$unansweredCount Unanswered',
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 5-Column Grid
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: displayCount,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 5,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.15,
            ),
            itemBuilder: (context, index) {
              final questionIndex = startIndex + index;
              final qId = questions[questionIndex].id;
              final isAnswered = _selectedAnswers.containsKey(qId);
              final isFlagged = _flaggedQuestionIds.contains(qId);
              final isCurrent = _currentQuestionIndex == questionIndex;

              Color bgColor;
              Color textColor;
              Border? border;

              if (isCurrent) {
                bgColor = const Color(0xFFF97316);
                textColor = Colors.white;
              } else if (isAnswered) {
                bgColor = const Color(0xFF00C853);
                textColor = Colors.white;
              } else if (isFlagged) {
                bgColor = const Color(0xFFFFECE5);
                textColor = const Color(0xFFC2410C);
                border = Border.all(color: const Color(0xFFFDBA74));
              } else {
                bgColor = const Color(0xFFF1F5F9);
                textColor = const Color(0xFF475569);
              }

              return InkWell(
                onTap: () => _setQuestionIndex(questionIndex),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(8),
                    border: border,
                  ),
                  child: Stack(
                    children: [
                      Center(
                        child: Text(
                          '${questionIndex + 1}',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ).responsive(context),
                        ),
                      ),
                      if (isFlagged && !isCurrent)
                        const Positioned(
                          top: 3,
                          right: 4,
                          child: Icon(
                            Icons.flag_rounded,
                            size: 10,
                            color: Color(0xFFC2410C),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (totalSections > 1) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _buildPaletteSectionButton(
                    label: 'Previous',
                    icon: Icons.chevron_left_rounded,
                    enabled: activeSection > 0,
                    onTap: () =>
                        setState(() => _paletteSection = activeSection - 1),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildPaletteSectionButton(
                    label: 'Next',
                    icon: Icons.chevron_right_rounded,
                    enabled: activeSection < totalSections - 1,
                    onTap: () =>
                        setState(() => _paletteSection = activeSection + 1),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPaletteSectionButton({
    required String label,
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      height: 46,
      child: OutlinedButton.icon(
        onPressed: enabled ? onTap : null,
        icon: Icon(icon, size: 20),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF1E5BB0),
          disabledForegroundColor: const Color(0xFF94A3B8),
          backgroundColor: Colors.white,
          disabledBackgroundColor: const Color(0xFFF8FAFC),
          side: BorderSide(
            color: enabled ? const Color(0xFF1E5BB0) : const Color(0xFFE2E8F0),
            width: enabled ? 1.4 : 1.0,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: TextStyle(
            fontFamily: AppTypography.fontFamilyOpenSans,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ).responsive(context),
        ),
      ),
    );
  }

  Widget _buildLegendPill({
    required Color dotColor,
    required Color backgroundColor,
    required Color textColor,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(shape: BoxShape.circle, color: dotColor),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: textColor,
            ).responsive(context),
          ),
        ],
      ),
    );
  }

  String _formatRemainingTime(int totalSeconds) {
    final safeSeconds = totalSeconds.clamp(0, 1 << 31);
    final hours = safeSeconds ~/ 3600;
    final minutes = (safeSeconds % 3600) ~/ 60;
    final seconds = safeSeconds % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  String _formatElapsedTime(int totalSeconds) {
    final safeSeconds = totalSeconds.clamp(0, 1 << 31);
    final minutes = safeSeconds ~/ 60;
    final seconds = safeSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}
