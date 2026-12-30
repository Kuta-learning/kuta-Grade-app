import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/route_names.dart';
import '../../../core/widgets/app_error_state.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../bloc/grades_bloc.dart';
import '../models/content_access.dart';
import '../models/note_models.dart';
import '../models/topic_alignment_models.dart';
import '../services/topic_alignment_service.dart';

import '../widgets/learning_objectives_card.dart';
import '../widgets/lesson_resource_card.dart';
import '../widgets/lesson_step_card.dart';
import '../widgets/markdown_content_view.dart';
import '../widgets/notes_loading_skeleton.dart';
import '../widgets/content_access_badge.dart';
import '../widgets/topic_alignment_widgets.dart';

/// Lesson Detail screen — displays interactive lesson content (objectives, body text,
/// visual diagrams, steps, resources, and reading progress) for a selected chapter.
class LessonDetailScreen extends StatefulWidget {
  final String chapterTitle;
  final String chapterNumber;
  final String subject;
  final String subjectId;
  final String gradeLevel;
  final String chapterId;
  final String topicId;
  final String topicName;
  final int? year;
  final TopicAlignmentService? alignmentService;

  const LessonDetailScreen({
    super.key,
    this.chapterTitle = '',
    this.chapterNumber = '',
    this.subject = '',
    this.subjectId = '',
    this.gradeLevel = '',
    this.chapterId = '',
    this.topicId = '',
    this.topicName = '',
    this.year,
    this.alignmentService,
  });

  @override
  State<LessonDetailScreen> createState() => _LessonDetailScreenState();
}

class _LessonDetailScreenState extends State<LessonDetailScreen> {
  LessonDetail? _lesson;
  late final TopicAlignmentService _alignmentService;
  ExamRecommendationsResponse? _examRecommendations;
  String? _loadedRecommendationsKey;
  bool _isLoadingRecommendations = false;
  int _recommendationRequestId = 0;
  String? _recommendationsError;
  String? _recommendationsErrorKey;
  String? _progressMarkedChapterId;
  String? _lastActionMessage;
  String? _lastActionError;
  String? _lastProgressError;

  @override
  void initState() {
    super.initState();
    _alignmentService = widget.alignmentService ?? TopicAlignmentService();
    try {
      final bloc = context.read<NotesBloc>();
      // Do not render cached lesson content while the backend revalidates
      // entitlement. A cached purchase or institutional grant may have
      // expired since it was persisted.
      _lesson = null;
      if (widget.topicId.isNotEmpty) {
        _fetchExamRecommendations(
          topicId: widget.topicId,
          subjectId: widget.subjectId,
          gradeLevel: _parseGradeLevel(widget.gradeLevel),
          year: widget.year,
        );
      }
      // Always forceRefresh to fetch fresh backend content, diagrams, resources
      bloc.add(LoadChapterLessonDetail(widget.chapterId, forceRefresh: true));
    } catch (_) {
      // BlocProvider unavailable — error shown via NotesError state
      if (widget.topicId.isNotEmpty) {
        _fetchExamRecommendations(
          topicId: widget.topicId,
          subjectId: widget.subjectId,
          gradeLevel: _parseGradeLevel(widget.gradeLevel),
          year: widget.year,
        );
      }
    }
  }

  String _resolveSubjectId(LessonDetail? lesson) {
    if (lesson?.subjectId != null && lesson!.subjectId!.isNotEmpty) {
      return lesson.subjectId!;
    }
    return widget.subjectId;
  }

  String _resolveSubjectName(LessonDetail? lesson) {
    if (lesson != null && lesson.subject.isNotEmpty) {
      return lesson.subject;
    }
    return widget.subject;
  }

  String? _resolveTopicId(LessonDetail? lesson) {
    if (lesson?.topicId != null && lesson!.topicId!.isNotEmpty) {
      return lesson.topicId;
    }
    // The route topic is the selected Short Note topic. Prefer it over the
    // first topic in a lesson payload, which may contain several topics.
    if (widget.topicId.isNotEmpty) return widget.topicId;
    if (lesson != null) {
      for (final t in lesson.topics) {
        if (t.id.isNotEmpty) return t.id;
      }
    }
    return null;
  }

  String _resolveTopicName(LessonDetail? lesson) {
    if (lesson?.topicName != null && lesson!.topicName!.isNotEmpty) {
      return lesson.topicName!;
    }
    if (widget.topicName.isNotEmpty && widget.topicId.isNotEmpty) {
      return widget.topicName;
    }
    if (lesson != null && widget.topicId.isNotEmpty) {
      for (final t in lesson.topics) {
        if (t.id == widget.topicId && t.name.isNotEmpty) return t.name;
      }
    }
    if (lesson != null) {
      for (final t in lesson.topics) {
        if (t.name.isNotEmpty) return t.name;
      }
    }
    if (_examRecommendations?.topic?.name.isNotEmpty == true) {
      return _examRecommendations!.topic!.name;
    }
    return widget.topicName;
  }

  int? _parseGradeLevel(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final match = RegExp(r'\d+').firstMatch(raw);
    return match != null ? int.tryParse(match.group(0)!) : null;
  }

  String _recKey(
    String topicId,
    String subjectId,
    int? gradeLevel,
    int? year,
  ) => '$topicId|$subjectId|${gradeLevel ?? ''}|${year ?? ''}';

  void _maybeLoadExamRecommendations(LessonDetail lesson) {
    if (!shortNoteAccess(lesson.access).canViewFullContent) return;
    final topicId = _resolveTopicId(lesson);
    if (topicId == null || topicId.isEmpty) return;
    final subjectId = _resolveSubjectId(lesson);
    final gradeLevel =
        _parseGradeLevel(lesson.gradeLevel) ??
        _parseGradeLevel(widget.gradeLevel);
    final year = lesson.year ?? widget.year;
    final key = _recKey(topicId, subjectId, gradeLevel, year);
    if (_loadedRecommendationsKey == key && _examRecommendations != null) {
      return;
    }
    _fetchExamRecommendations(
      topicId: topicId,
      subjectId: subjectId,
      gradeLevel: gradeLevel,
      year: year,
    );
  }

  Future<void> _fetchExamRecommendations({
    required String topicId,
    String subjectId = '',
    int? gradeLevel,
    int? year,
    bool forceRefresh = false,
  }) async {
    final key = _recKey(topicId, subjectId, gradeLevel, year);
    final reqId = ++_recommendationRequestId;
    setState(() {
      _isLoadingRecommendations = true;
      _recommendationsError = null;
      _recommendationsErrorKey = null;
      if (_loadedRecommendationsKey != key) {
        _examRecommendations = null;
      }
    });

    try {
      final res = await _alignmentService.getRelatedExamsForNote(
        topicId: topicId,
        subjectId: subjectId,
        gradeLevel: gradeLevel,
        year: year,
        forceRefresh: forceRefresh,
      );
      if (!mounted || reqId != _recommendationRequestId) return;
      setState(() {
        _examRecommendations = res;
        _loadedRecommendationsKey = key;
        _isLoadingRecommendations = false;
        _recommendationsError = null;
        _recommendationsErrorKey = null;
      });
    } catch (error) {
      if (!mounted || reqId != _recommendationRequestId) return;
      setState(() {
        _isLoadingRecommendations = false;
        _recommendationsError = AppErrorState.friendlyMessage(
          error,
          fallbackMessage: 'Unable to load related exams. Please try again.',
        );
        _recommendationsErrorKey = key;
      });
    }
  }

  void _openRecommendedExam(RecommendedExamItem exam, LessonDetail lesson) {
    if (exam.id.isEmpty) return;
    if (exam.access.requiresPurchase) {
      showPurchasePrompt(
        context,
        contentTitle: exam.title,
        access: exam.access,
      );
      return;
    }
    final isPreview = exam.access.isPreview;
    final subjectId = (exam.subjectId != null && exam.subjectId!.isNotEmpty)
        ? exam.subjectId!
        : _resolveSubjectId(lesson);
    final subjectName =
        (exam.subjectName != null && exam.subjectName!.isNotEmpty)
        ? exam.subjectName!
        : _resolveSubjectName(lesson);
    final gradeLevel =
        exam.gradeLevel ??
        _parseGradeLevel(lesson.gradeLevel) ??
        _parseGradeLevel(widget.gradeLevel);

    context.push(
      '${RouteNames.nationalExamAttempt}'
      '?examId=${Uri.encodeComponent(exam.id)}'
      '&title=${Uri.encodeComponent(exam.title)}'
      '&preview=$isPreview'
      '${subjectId.isNotEmpty ? '&subjectId=${Uri.encodeComponent(subjectId)}' : ''}'
      '${subjectName.isNotEmpty ? '&subjectName=${Uri.encodeComponent(subjectName)}' : ''}'
      '${gradeLevel != null ? '&gradeLevel=$gradeLevel' : ''}',
    );
  }

  void _openTopicFilteredExams(LessonDetail lesson) {
    context.go(RouteNames.examSimulator);
  }

  void _onDownloadResource(LessonResource res, ContentAccess access) {
    final url = res.downloadUrl.trim();
    if (url.isEmpty) {
      AppSnackBar.showError(context, 'No PDF is available for this resource.');
      return;
    }
    AppSnackBar.showInfo(context, 'Opening ${res.title}...');
    try {
      context.read<NotesBloc>().add(
        DownloadChapterPdfEvent(
          widget.chapterId,
          access: shortNoteAccess(access),
        ),
      );
    } catch (_) {
      AppSnackBar.showError(context, 'Unable to open this PDF right now.');
    }
  }

  void _retry() {
    try {
      _progressMarkedChapterId = null;
      context.read<NotesBloc>().add(
        LoadChapterLessonDetail(widget.chapterId, forceRefresh: true),
      );
    } catch (_) {}
  }

  void _markChapterReadIfNeeded(LessonDetail lesson) {
    if (!shortNoteAccess(lesson.access).canViewFullContent) return;
    if (lesson.progressPercent >= 1.0) return;
    final chapterId = widget.chapterId.isNotEmpty
        ? widget.chapterId
        : lesson.chapterId;
    if (chapterId.isEmpty || _progressMarkedChapterId == chapterId) return;
    _progressMarkedChapterId = chapterId;
    try {
      context.read<NotesBloc>().add(
        UpdateChapterProgressEvent(chapterId, isRead: true),
      );
    } catch (_) {
      _progressMarkedChapterId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    NotesBloc? bloc;
    try {
      bloc = context.read<NotesBloc>();
    } catch (_) {
      bloc = null;
    }

    return Scaffold(
      backgroundColor: AppColors.surfaceApp,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(52),
        child: Container(
          color: AppColors.brandBlue,
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: 52,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4.0),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back,
                        color: Colors.white,
                        size: 24,
                      ),
                      tooltip: 'Back',
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go(RouteNames.noteDetail);
                        }
                      },
                    ),
                    const SizedBox(width: 4),
                    Text(
                      widget.subject,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamilyPoppins,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const Spacer(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: SingleChildScrollView(
        child: bloc != null
            ? BlocConsumer<NotesBloc, NotesState>(
                listener: (context, state) {
                  if (state is LessonDetailLoaded &&
                      state.chapterId == widget.chapterId) {
                    setState(() => _lesson = state.lesson);
                    _maybeLoadExamRecommendations(state.lesson);
                    _markChapterReadIfNeeded(state.lesson);

                    final actionMessage = state.actionMessage;
                    if (actionMessage != null &&
                        actionMessage.isNotEmpty &&
                        actionMessage != _lastActionMessage) {
                      _lastActionMessage = actionMessage;
                      AppSnackBar.showSuccess(context, actionMessage);
                    } else if (actionMessage == null) {
                      _lastActionMessage = null;
                    }

                    final actionError = state.actionError;
                    if (actionError != null &&
                        actionError.isNotEmpty &&
                        actionError != _lastActionError) {
                      _lastActionError = actionError;
                      AppSnackBar.showError(context, actionError);
                    } else if (actionError == null) {
                      _lastActionError = null;
                    }

                    final progressError = state.progressError;
                    if (progressError != null &&
                        progressError.isNotEmpty &&
                        progressError != _lastProgressError) {
                      _lastProgressError = progressError;
                      AppSnackBar.showError(
                        context,
                        'Could not update reading progress: $progressError',
                      );
                    } else if (progressError == null) {
                      _lastProgressError = null;
                    }
                  }
                },
                builder: (context, state) {
                  final isMatchingLoaded =
                      state is LessonDetailLoaded &&
                      state.chapterId == widget.chapterId;

                  final lesson = isMatchingLoaded
                      ? state.lesson
                      : ((_lesson?.chapterId == widget.chapterId)
                            ? _lesson
                            : null);

                  if (state is NotesLocked &&
                      (state.chapterId == null ||
                          state.chapterId == widget.chapterId)) {
                    return _buildLockedContent(
                      LessonDetail(
                        chapterId: widget.chapterId,
                        chapterTitle: state.title ?? widget.chapterTitle,
                        chapterNumber: widget.chapterNumber,
                        subject: widget.subject,
                        gradeLevel: widget.gradeLevel,
                        learningObjectives: const [],
                        sectionHeading: '',
                        bodyText: '',
                        diagrams: const [],
                        steps: const [],
                        resources: const [],
                        progressPercent: 0,
                        access: state.access,
                      ),
                    );
                  }
                  if (lesson != null) {
                    return _buildContent(lesson);
                  }
                  if (state is NotesError) {
                    return _buildErrorState(state.message);
                  }
                  return const Padding(
                    padding: EdgeInsets.all(16.0),
                    child: NotesLoadingSkeleton(itemCount: 3),
                  );
                },
              )
            : ((_lesson?.chapterId == widget.chapterId)
                  ? _buildContent(_lesson!)
                  : const Padding(
                      padding: EdgeInsets.all(16.0),
                      child: NotesLoadingSkeleton(itemCount: 3),
                    )),
      ),
    );
  }

  Widget _buildContent(LessonDetail lesson) {
    final access = shortNoteAccess(lesson.access);
    if (!access.canViewFullContent) {
      return _buildLockedContent(lesson);
    }

    // Raw body text — includes markdown image syntax that MarkdownContentView will parse.
    final rawBody = lesson.bodyText.trim();
    final heading = lesson.sectionHeading.isNotEmpty
        ? lesson.sectionHeading
        : 'Chapter Content';
    final progress = lesson.progressPercent.clamp(0.0, 1.0).toDouble();
    final resourceCount = lesson.resources.length;

    // Determine if there is any textual content (excluding embedded images)
    // so we know whether to show the "no content" placeholder.
    final hasContent = rawBody.isNotEmpty || lesson.diagrams.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ChapterHeaderCard(lesson: lesson),

        if (!hasContent)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.borderVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Text(
                'No note content is available for this chapter yet.',
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),

        if (lesson.learningObjectives.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
            child: LearningObjectivesCard(
              objectives: lesson.learningObjectives,
            ),
          ),

        // Main body content — MarkdownContentView renders embedded images
        // and text sections from the same raw string.
        if (hasContent)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 20, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionHeading(text: heading),
                const SizedBox(height: 10),
                MarkdownContentView(content: rawBody),
                // Render any separately provided diagram objects
                // (e.g. top-level imageUrl on the chapter or note-level images).
                if (lesson.diagrams.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  for (final diagram in lesson.diagrams) ...[
                    _DiagramCard(diagram: diagram),
                    const SizedBox(height: 14),
                  ],
                ],
              ],
            ),
          ),

        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (lesson.steps.isNotEmpty) ...[
                Text(
                  lesson.sectionHeading.isNotEmpty
                      ? '${lesson.sectionHeading} Steps'
                      : 'Lesson Steps',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyPoppins,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E5B94),
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 1,
                  width: double.infinity,
                  color: const Color(0xFFFFD8C2).withValues(alpha: 0.8),
                ),
                const SizedBox(height: 16),
                for (final step in lesson.steps) ...[
                  LessonStepCard(step: step),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 20),
              ],

              if (resourceCount > 0) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      'Lesson Resources',
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamilyPoppins,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AppColors.headlineDark,
                        letterSpacing: -0.3,
                      ),
                    ),
                    Text(
                      '$resourceCount ${resourceCount == 1 ? 'File' : 'Files'}',
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.orange900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                for (final res in lesson.resources) ...[
                  LessonResourceCard(
                    resource: res,
                    onDownload: () => _onDownloadResource(res, lesson.access),
                  ),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 24),
              ],

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Lesson Progress',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    progress >= 1.0 ? 'Completed' : 'In progress',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.orange900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  height: 6,
                  width: double.infinity,
                  color: const Color(0xFFE2E8F0),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: progress,
                    child: Container(color: const Color(0xFF00C853)),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 24, 14, 40),
          child: _buildRelatedExamsSection(lesson),
        ),
      ],
    );
  }

  Widget _buildRelatedExamsSection(LessonDetail lesson) {
    final topicId = _resolveTopicId(lesson);
    final topicName = _resolveTopicName(lesson);
    final subjectId = _resolveSubjectId(lesson);
    final subjectName = _resolveSubjectName(lesson);
    final gradeNum =
        _parseGradeLevel(lesson.gradeLevel) ??
        _parseGradeLevel(widget.gradeLevel);
    final year = lesson.year ?? widget.year;

    if (topicId == null || topicId.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Related Exams',
            style: TextStyle(
              fontFamily: AppTypography.fontFamilyPoppins,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.headlineDark,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.borderVariant.withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'No curriculum topic is linked to this note yet.',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                if (subjectId.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => _openTopicFilteredExams(lesson),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.orange500,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: const Text(
                      'Explore Exams',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      );
    }

    final expectedKey = _recKey(topicId, subjectId, gradeNum, year);
    final rec = _loadedRecommendationsKey == expectedKey
        ? _examRecommendations
        : null;
    final recommendationError = _recommendationsErrorKey == expectedKey
        ? _recommendationsError
        : null;
    final exams = rec?.exams ?? const <RecommendedExamItem>[];
    final questions =
        rec?.sampleQuestions ?? const <FilteredExamQuestionItem>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                topicName.isNotEmpty
                    ? 'Related Exams • $topicName'
                    : 'Related Exams',
                style: const TextStyle(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.headlineDark,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            if (subjectId.isNotEmpty)
              TextButton(
                onPressed: () => _openTopicFilteredExams(lesson),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  'Filter All',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.orange900,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (subjectId.isNotEmpty)
          CustomTopicExamPracticeCard(
            service: _alignmentService,
            subjectId: subjectId,
            subjectName: subjectName,
            topicId: topicId,
            topicName: topicName,
            gradeLevel: gradeNum,
            year: year,
          ),
        if (_isLoadingRecommendations && rec == null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.borderVariant.withValues(alpha: 0.6),
              ),
            ),
            child: const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.orange500,
                ),
              ),
            ),
          )
        else if (recommendationError != null)
          _buildRelatedExamsError(
            recommendationError,
            onRetry: () => _fetchExamRecommendations(
              topicId: topicId,
              subjectId: subjectId,
              gradeLevel: gradeNum,
              year: year,
              forceRefresh: true,
            ),
          )
        else ...[
          for (final exam in exams) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.borderVariant.withValues(alpha: 0.6),
                ),
                boxShadow: AppElevation.cardLow,
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => _openRecommendedExam(exam, lesson),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEDE4),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.quiz_outlined,
                          color: AppColors.orange500,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              exam.title,
                              style: const TextStyle(
                                fontFamily: AppTypography.fontFamilyPoppins,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.headlineDark,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                if (exam.year != null) '${exam.year}',
                                if (exam.gradeLevel != null)
                                  'Grade ${exam.gradeLevel}',
                                if (exam.matchingQuestionsCount != null)
                                  '${exam.matchingQuestionsCount} Topic Qs'
                                else if (exam.totalQuestions != null)
                                  '${exam.totalQuestions} Qs',
                              ].join(' • '),
                              style: const TextStyle(
                                fontFamily: AppTypography.fontFamilyOpenSans,
                                fontSize: 11.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (exam.access.isLocked || exam.access.isPreview)
                        ContentAccessBadge(access: exam.access, compact: true)
                      else
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 14,
                          color: AppColors.orange900,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          for (final q in questions.take(3)) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.borderVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          [
                            if (q.examTitle != null && q.examTitle!.isNotEmpty)
                              q.examTitle!
                            else
                              'Sample Question',
                            if (q.year != null) '${q.year}',
                          ].join(' • '),
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.orange900,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (q.access.requiresPurchase)
                        ContentAccessBadge(access: q.access, compact: true)
                      else if (q.examId != null && q.examId!.isNotEmpty)
                        InkWell(
                          onTap: () {
                            final qSubjectId =
                                (q.subjectId != null && q.subjectId!.isNotEmpty)
                                ? q.subjectId!
                                : subjectId;
                            final qSubjectName =
                                (q.subjectName != null &&
                                    q.subjectName!.isNotEmpty)
                                ? q.subjectName!
                                : subjectName;
                            final qGrade = q.gradeLevel ?? gradeNum;
                            context.push(
                              '${RouteNames.nationalExamAttempt}'
                              '?examId=${Uri.encodeComponent(q.examId!)}'
                              '&title=${Uri.encodeComponent(q.examTitle ?? 'National Exam')}'
                              '&preview=${q.access.isPreview}'
                              '${qSubjectId.isNotEmpty ? '&subjectId=${Uri.encodeComponent(qSubjectId)}' : ''}'
                              '${qSubjectName.isNotEmpty ? '&subjectName=${Uri.encodeComponent(qSubjectName)}' : ''}'
                              '${qGrade != null ? '&gradeLevel=$qGrade' : ''}',
                            );
                          },
                          child: const Text(
                            'Open Exam →',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.brandBlue,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (q.access.requiresPurchase)
                    InkWell(
                      onTap: () => showPurchasePrompt(
                        context,
                        contentTitle: q.examTitle ?? 'National Exam',
                        access: q.access,
                      ),
                      child: const Text(
                        'This practice question belongs to a locked exam. Unlock to view and practice.',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    )
                  else
                    Text(
                      q.text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12.5,
                        height: 1.45,
                        color: AppColors.textPrimary,
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (exams.isEmpty && questions.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.borderVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'No related national exams found for this topic yet.',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  if (subjectId.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => _openTopicFilteredExams(lesson),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.orange500,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: const Text(
                        'Explore Exams',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildRelatedExamsError(
    String message, {
    required VoidCallback onRetry,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.borderVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.cloud_off_rounded,
              size: 20,
              color: Color(0xFF94A3B8),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Unable to load related exams',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.headlineDark,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Retry',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.orange900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLockedContent(LessonDetail lesson) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 40),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.borderVariant),
          boxShadow: AppElevation.cardLow,
        ),
        child: Column(
          children: [
            const ContentAccessBadge(
              access: ContentAccess(state: ContentAccessState.locked),
            ),
            const SizedBox(height: 16),
            Text(
              lesson.chapterTitle.isEmpty
                  ? 'Chapter locked'
                  : lesson.chapterTitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamilyPoppins,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.headlineDark,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Purchase this short note to unlock the complete content, explanations, and downloadable resources.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 13,
                height: 1.45,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => showPurchasePrompt(
                  context,
                  contentTitle: lesson.chapterTitle,
                  access: shortNoteAccess(lesson.access),
                ),
                icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                label: const Text('Purchase to unlock'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.orange500,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(String message) {
    final cleanMessage = message.replaceFirst('Exception: ', '');
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.borderVariant.withValues(alpha: 0.6),
          ),
          boxShadow: AppElevation.cardLow,
        ),
        child: Column(
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 40,
              color: Color(0xFF94A3B8),
            ),
            const SizedBox(height: 12),
            Text(
              'Unable to load this chapter',
              style: const TextStyle(
                fontFamily: AppTypography.fontFamilyPoppins,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.headlineDark,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              cleanMessage,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.orange500,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Header card showing the chapter title, number, subject and grade from the API.
class _ChapterHeaderCard extends StatelessWidget {
  final LessonDetail lesson;

  const _ChapterHeaderCard({required this.lesson});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderVariant, width: 1),
        boxShadow: AppElevation.cardLow,
      ),
      child: Stack(
        children: [
          Positioned(
            top: 0,
            right: 0,
            child: Container(
              width: 120,
              height: 100,
              decoration: const BoxDecoration(
                borderRadius: BorderRadius.only(topRight: Radius.circular(20)),
                gradient: RadialGradient(
                  center: Alignment.topRight,
                  radius: 1.2,
                  colors: [Color(0x33FFB68D), Color(0x00FFB68D)],
                ),
              ),
            ),
          ),
          const Positioned(
            right: 16,
            top: 18,
            child: Icon(
              Icons.menu_book_rounded,
              size: 42,
              color: Color(0xFFFDE8DE),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (lesson.chapterNumber.isNotEmpty ||
                    lesson.gradeLevel.isNotEmpty)
                  Row(
                    children: [
                      if (lesson.chapterNumber.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFEDE4),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Chapter ${lesson.chapterNumber}',
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.orange900,
                            ),
                          ),
                        ),
                      if (lesson.chapterNumber.isNotEmpty &&
                          lesson.gradeLevel.isNotEmpty)
                        const SizedBox(width: 8),
                      if (lesson.gradeLevel.isNotEmpty)
                        Text(
                          lesson.gradeLevel,
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 12),
                Text(
                  lesson.chapterTitle,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyPoppins,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.headlineDark,
                    letterSpacing: -0.3,
                  ),
                ),
                if (lesson.chapterSubtitle.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    lesson.chapterSubtitle,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w400,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Section heading with soft peach underline matching screenshot design.
class _SectionHeading extends StatelessWidget {
  final String text;

  const _SectionHeading({required this.text});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: const TextStyle(
            fontFamily: AppTypography.fontFamilyPoppins,
            fontSize: 17.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF1E5B94),
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: 38,
          height: 3,
          decoration: BoxDecoration(
            color: const Color(0xFFFFB68D),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }
}

/// Card presenting a visual fraction diagram item matching screenshot.
class _DiagramCard extends StatelessWidget {
  final LessonDiagram diagram;

  const _DiagramCard({required this.diagram});

  @override
  Widget build(BuildContext context) {
    final imgUrl = diagram.imageAssetOrUrl;
    final isNetwork =
        imgUrl.startsWith('http://') || imgUrl.startsWith('https://');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.borderVariant.withValues(alpha: 0.6),
          width: 1,
        ),
        boxShadow: AppElevation.cardLow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: isNetwork
                ? Image.network(
                    imgUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) =>
                        const SizedBox.shrink(),
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24.0),
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    },
                  )
                : Image.asset(
                    imgUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) =>
                        const SizedBox.shrink(),
                  ),
          ),
          if (diagram.title.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              diagram.title,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamilyPoppins,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Color(0xFF4A3E38),
              ),
              textAlign: TextAlign.center,
            ),
          ],
          if (diagram.caption.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              diagram.caption,
              style: const TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}
