import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/route_names.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../bloc/grades_bloc.dart';
import '../models/content_access.dart';
import '../models/curriculum_topic.dart';
import '../models/note_models.dart';
import '../services/national_exam_service.dart';
import '../services/topic_alignment_service.dart';

import '../widgets/grade_screen_shell.dart';
import '../widgets/note_chapter_card.dart';
import '../widgets/notes_loading_skeleton.dart';
import '../widgets/content_access_badge.dart';
import '../widgets/topic_alignment_widgets.dart';

/// Screen presenting individual chapter notes, study summaries, and downloadable PDFs
/// for a selected subject and grade level, integrated with [NotesBloc].
class NoteDetailScreen extends StatefulWidget {
  final String subjectTitle;
  final String gradeLevel;
  final String? subjectId;
  final String? initialTopicId;
  final String? initialTopicName;
  final int? initialYear;

  const NoteDetailScreen({
    super.key,
    this.subjectTitle = 'Mathematics',
    this.gradeLevel = 'Grade 12',
    this.subjectId,
    this.initialTopicId,
    this.initialTopicName,
    this.initialYear,
  });

  @override
  State<NoteDetailScreen> createState() => _NoteDetailScreenState();
}

class _NoteDetailScreenState extends State<NoteDetailScreen> {
  late String _selectedGrade;
  SubjectNotesDetail? _detail;
  String? _selectedTopicId;
  String? _selectedTopicName;
  int? _selectedYear;

  final TopicAlignmentService _alignmentService = TopicAlignmentService();
  final NationalExamService _examService = NationalExamService();
  List<CurriculumTopic> _subjectTopics = [];
  List<int> _availableYears = [];
  String? _lastDownloadMessage;

  /// Parses the numeric grade from a string like "Grade 10" → 10.
  /// Returns null if the string doesn't contain a recognisable integer.
  int? _parseGradeNumber(String gradeLabel) {
    final match = RegExp(r'\d+').firstMatch(gradeLabel);
    if (match == null) return null;
    return int.tryParse(match.group(0)!);
  }

  String get _lookupId =>
      widget.subjectId != null && widget.subjectId!.isNotEmpty
      ? widget.subjectId!
      : widget.subjectTitle;

  bool _isStateForCurrentScreen(
    SubjectNotesDetailLoaded state,
    String lookupId,
    int? gradeNumber,
  ) {
    final matchesSubject =
        state.subjectId.isEmpty ||
        state.subjectId == lookupId ||
        state.subjectId == widget.subjectTitle ||
        state.detail.subjectId == lookupId ||
        state.detail.subjectTitle.toLowerCase() ==
            widget.subjectTitle.toLowerCase();

    final stateGradeNum =
        state.gradeLevel ??
        state.detail.selectedGrade ??
        _parseGradeNumber(state.detail.gradeLevel);

    final matchesGrade =
        gradeNumber == null ||
        stateGradeNum == null ||
        stateGradeNum == gradeNumber;

    final matchesTopic =
        (_selectedTopicId == null && state.topicId == null) ||
        state.topicId == _selectedTopicId;

    final matchesYear = state.year == _selectedYear;

    return matchesSubject && matchesGrade && matchesTopic && matchesYear;
  }

  SubjectNotesDetail? _getActiveDetail(
    NotesState? state,
    String lookupId,
    int? gradeNumber,
  ) {
    if (state is SubjectNotesDetailLoaded &&
        _isStateForCurrentScreen(state, lookupId, gradeNumber)) {
      return state.detail;
    }
    if (_detail != null) {
      final detailGradeNum =
          _detail!.selectedGrade ?? _parseGradeNumber(_detail!.gradeLevel);
      if (gradeNumber == null ||
          detailGradeNum == null ||
          detailGradeNum == gradeNumber) {
        return _detail;
      }
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _selectedGrade = widget.gradeLevel;
    _selectedTopicId =
        (widget.initialTopicId != null && widget.initialTopicId!.isNotEmpty)
        ? widget.initialTopicId
        : null;
    _selectedTopicName =
        (widget.initialTopicName != null && widget.initialTopicName!.isNotEmpty)
        ? widget.initialTopicName
        : null;
    _selectedYear = widget.initialYear;

    final lookupId = _lookupId;
    final gradeNumber = _parseGradeNumber(widget.gradeLevel);

    try {
      final bloc = context.read<NotesBloc>();
      final cached = bloc.getCachedDetail(
        lookupId,
        gradeLevel: gradeNumber,
        topicId: _selectedTopicId,
        year: _selectedYear,
      );
      if (cached != null) {
        final cachedGrade =
            cached.selectedGrade ?? _parseGradeNumber(cached.gradeLevel);
        if (gradeNumber == null ||
            cachedGrade == null ||
            cachedGrade == gradeNumber) {
          _detail = cached;
        }
      }
      bloc.add(
        LoadSubjectNotesDetail(
          lookupId,
          gradeLevel: gradeNumber,
          topicId: _selectedTopicId,
          year: _selectedYear,
          forceRefresh: true,
        ),
      );
    } catch (_) {
      // BlocProvider unavailable — error shown via error state
    }

    _loadFilterMetadata();
  }

  Future<void> _loadFilterMetadata() async {
    final subjectId = widget.subjectId;
    final gradeNumber = _parseGradeNumber(_selectedGrade);

    if (subjectId != null && subjectId.isNotEmpty) {
      try {
        final topics = await _alignmentService.getSubjectTopics(
          subjectId,
          gradeLevel: gradeNumber,
          year: _selectedYear,
        );
        if (mounted && topics.isNotEmpty) {
          setState(() => _subjectTopics = topics);
        }
      } catch (_) {}
    }

    try {
      final rawYears = await _examService.getAvailableYears(
        gradeLevel: gradeNumber,
      );
      final parsed =
          rawYears
              .map((m) => ExamYearOption.fromDynamic(m).year)
              .where((y) => y > 0)
              .toSet()
              .toList()
            ..sort((a, b) => b.compareTo(a));
      if (mounted && parsed.isNotEmpty) {
        setState(() => _availableYears = parsed);
      }
    } catch (_) {}
  }

  List<CurriculumTopic> _mergedTopics(SubjectNotesDetail? detail) {
    final merged = <CurriculumTopic>[];
    final seen = <String>{};
    for (final t in _subjectTopics) {
      final key = t.id.isNotEmpty ? t.id : t.name.toLowerCase();
      if (key.isNotEmpty && seen.add(key)) merged.add(t);
    }
    if (detail != null) {
      for (final t in detail.availableTopics) {
        final key = t.id.isNotEmpty ? t.id : t.name.toLowerCase();
        if (key.isNotEmpty && seen.add(key)) merged.add(t);
      }
    }
    return merged;
  }

  void _applyFilters({
    String? topicId,
    String? topicName,
    int? year,
    int? gradeLevel,
  }) {
    final newGradeLabel = gradeLevel != null
        ? 'Grade $gradeLevel'
        : _selectedGrade;
    final newGradeNum = _parseGradeNumber(newGradeLabel);
    final gradeChanged = newGradeLabel != _selectedGrade;
    final topicChanged = topicId != _selectedTopicId;
    final yearChanged = year != _selectedYear;

    setState(() {
      _selectedGrade = newGradeLabel;
      _selectedTopicId = topicId;
      _selectedTopicName = topicName;
      _selectedYear = year;
      if (gradeChanged || topicChanged || yearChanged) {
        _detail = null;
      }
    });

    try {
      context.read<NotesBloc>().add(
        LoadSubjectNotesDetail(
          _lookupId,
          gradeLevel: newGradeNum,
          topicId: _selectedTopicId,
          year: _selectedYear,
          forceRefresh: true,
        ),
      );
    } catch (_) {}

    if (gradeChanged) {
      _loadFilterMetadata();
    }
  }

  Future<void> _openFilterSheet(SubjectNotesDetail? activeDetail) async {
    final gradeNumber = _parseGradeNumber(_selectedGrade);
    final canSwitchGrade =
        !_selectedGrade.contains('Grade 6') &&
        !_selectedGrade.contains('Grade 8') &&
        activeDetail?.requiresGradeSelection != false;
    final availableGrades = activeDetail?.availableGrades ?? const <int>[];

    final result = await showMultiCriteriaFilterSheet(
      context,
      topics: _mergedTopics(activeDetail),
      years: _availableYears,
      grades: availableGrades,
      selectedTopicId: _selectedTopicId,
      selectedYear: _selectedYear,
      selectedGradeLevel: gradeNumber,
      showGrades: canSwitchGrade,
      showYears: _availableYears.isNotEmpty,
    );

    if (result == null || !mounted) return;
    _applyFilters(
      topicId: result.topicId,
      topicName: result.topicName,
      year: result.year,
      gradeLevel: result.gradeLevel,
    );
  }

  Future<void> _openGradeQuickSelector(SubjectNotesDetail? activeDetail) async {
    final canSwitchGrade =
        !_selectedGrade.contains('Grade 6') &&
        !_selectedGrade.contains('Grade 8') &&
        activeDetail?.requiresGradeSelection != false;
    if (!canSwitchGrade) return;

    final availableGrades = activeDetail?.availableGrades ?? const <int>[];

    final selected = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Select Grade Level',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyPoppins,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.headlineDark,
                ),
              ),
              const SizedBox(height: 12),
              for (final g in availableGrades)
                ListTile(
                  dense: true,
                  title: Text(
                    'Grade $g',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  trailing: _parseGradeNumber(_selectedGrade) == g
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.orange500,
                        )
                      : null,
                  onTap: () => Navigator.of(ctx).pop(g),
                ),
            ],
          ),
        ),
      ),
    );

    if (selected != null && mounted) {
      _applyFilters(
        topicId: _selectedTopicId,
        topicName: _selectedTopicName,
        year: _selectedYear,
        gradeLevel: selected,
      );
    }
  }

  void _onDownloadAll(SubjectNotesDetail? activeDetail) {
    final url = activeDetail?.downloadAllUrl.trim() ?? '';
    if (url.isEmpty) {
      AppSnackBar.showInfo(
        context,
        'Bulk PDF download is not available for this subject yet.',
      );
      return;
    }
    AppSnackBar.showInfo(
      context,
      'Opening $_selectedGrade ${widget.subjectTitle} notes PDF...',
    );
    try {
      context.read<NotesBloc>().add(
        DownloadChapterPdfEvent(
          'all_${_lookupId}_$_selectedGrade',
          pdfUrl: url,
        ),
      );
    } catch (_) {
      AppSnackBar.showError(context, 'Unable to open this PDF right now.');
    }
  }

  Future<void> _onReadChapter(ChapterNoteItem chapter) async {
    final topicId = chapter.topicId ?? _selectedTopicId ?? '';
    final topicName = chapter.topicName ?? _selectedTopicName ?? '';
    final subjectId = chapter.subjectId ?? widget.subjectId ?? '';
    final year = chapter.year ?? _selectedYear;

    await context.push(
      '${RouteNames.lessonDetail}'
      '?subject=${Uri.encodeComponent(widget.subjectTitle)}'
      '&subjectId=${Uri.encodeComponent(subjectId)}'
      '&gradeLevel=${Uri.encodeComponent(_selectedGrade)}'
      '&chapterTitle=${Uri.encodeComponent(chapter.title)}'
      '&chapterNumber=${Uri.encodeComponent(chapter.chapterNumber)}'
      '&chapterId=${Uri.encodeComponent(chapter.id)}'
      '${topicId.isNotEmpty ? '&topicId=${Uri.encodeComponent(topicId)}' : ''}'
      '${topicName.isNotEmpty ? '&topicName=${Uri.encodeComponent(topicName)}' : ''}'
      '${year != null ? '&year=$year' : ''}',
    );
  }

  void _onDownloadChapter(ChapterNoteItem chapter) {
    if (chapter.pdfUrl == null || chapter.pdfUrl!.trim().isEmpty) {
      AppSnackBar.showInfo(context, 'Getting PDF link...');
    } else {
      AppSnackBar.showInfo(
        context,
        'Opening Chapter ${chapter.chapterNumber} PDF...',
      );
    }
    try {
      context.read<NotesBloc>().add(
        DownloadChapterPdfEvent(chapter.id, pdfUrl: chapter.pdfUrl),
      );
    } catch (_) {
      AppSnackBar.showError(context, 'Unable to open this PDF right now.');
    }
  }

  void _retry() {
    final lookupId = _lookupId;
    final gradeNumber = _parseGradeNumber(_selectedGrade);
    try {
      context.read<NotesBloc>().add(
        LoadSubjectNotesDetail(
          lookupId,
          gradeLevel: gradeNumber,
          topicId: _selectedTopicId,
          year: _selectedYear,
          forceRefresh: true,
        ),
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    NotesBloc? bloc;
    try {
      bloc = context.read<NotesBloc>();
    } catch (_) {
      bloc = null;
    }

    final lookupId = widget.subjectId != null && widget.subjectId!.isNotEmpty
        ? widget.subjectId!
        : widget.subjectTitle;

    return Scaffold(
      backgroundColor: AppColors.surfaceApp,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(52),
        child: Container(
          color: AppColors.brandBlue,
          child: SafeArea(
            bottom: false,
            child: GradeExamAppBar(
              title: 'Note Detail',
              onBackPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go(RouteNames.highSchoolNotes);
                }
              },
            ),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Breadcrumb and Grade Selector Pill Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Breadcrumb trail (wrapped in Expanded + Flexible to prevent overflow on long subject names)
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Notes',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 11,
                            fontWeight: FontWeight.w400,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            '>',
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 10,
                              fontWeight: FontWeight.w400,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        Flexible(
                          child: Text(
                            widget.subjectTitle,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 11,
                              fontWeight: FontWeight.w400,
                              color: AppColors.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            '>',
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 10,
                              fontWeight: FontWeight.w400,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        Text(
                          _selectedGrade,
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.orange900,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Grade Selector Pill
                  InkWell(
                    onTap: () => _openGradeQuickSelector(
                      _getActiveDetail(
                        bloc?.state,
                        lookupId,
                        _parseGradeNumber(_selectedGrade),
                      ),
                    ),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.inputFill,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.borderVariant.withValues(alpha: 0.6),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppColors.orange500,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _selectedGrade,
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.headlineDark,
                            ),
                          ),
                          if (!_selectedGrade.contains('Grade 6') &&
                              !_selectedGrade.contains('Grade 8') &&
                              _detail?.requiresGradeSelection != false) ...[
                            const SizedBox(width: 2),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 14,
                              color: AppColors.textSecondary,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 2. Hero Subject Card
              Builder(
                builder: (context) {
                  final gradeNumber = _parseGradeNumber(_selectedGrade);
                  final activeDetail = _getActiveDetail(
                    bloc?.state,
                    lookupId,
                    gradeNumber,
                  );
                  final totalCount =
                      activeDetail?.totalChapters ??
                      activeDetail?.chapters.length ??
                      0;
                  final subtitle = totalCount > 0
                      ? '$totalCount Chapters Available • PDF & Interactive Reader'
                      : 'Study Guides & Interactive Reader';
                  final sizeText = activeDetail?.totalFileSize ?? '';
                  final access = shortNoteAccess(
                    activeDetail?.access ?? const ContentAccess.free(),
                  );

                  return _SubjectHeroCard(
                    title: '${widget.subjectTitle} - $_selectedGrade',
                    subtitle: subtitle,
                    downloadButtonText: sizeText.isNotEmpty
                        ? 'Download All Notes ($sizeText)'
                        : 'Download All Notes',
                    access: access,
                    onDownloadAll: access.requiresPurchase
                        ? () => showPurchasePrompt(
                            context,
                            contentTitle:
                                '${widget.subjectTitle} - $_selectedGrade',
                            access: access,
                          )
                        : () => _onDownloadAll(activeDetail),
                  );
                },
              ),
              const SizedBox(height: 20),

              // 3. Section Title & Filter Icon Row
              Builder(
                builder: (context) {
                  final gradeNumber = _parseGradeNumber(_selectedGrade);
                  final activeDetail = _getActiveDetail(
                    bloc?.state,
                    lookupId,
                    gradeNumber,
                  );
                  final showing = activeDetail?.chapters.length ?? 0;
                  final total = activeDetail?.totalChapters ?? showing;
                  final hasFilters =
                      _selectedTopicId != null || _selectedYear != null;

                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Chapter Notes',
                            style: const TextStyle(
                              fontFamily: AppTypography.fontFamilyPoppins,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.headlineDark,
                              letterSpacing: -0.2,
                            ),
                          ),
                          if (showing > 0) ...[
                            const SizedBox(width: 6),
                            Text(
                              '(Showing $showing of $total)',
                              style: const TextStyle(
                                fontFamily: AppTypography.fontFamilyOpenSans,
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                      InkWell(
                        onTap: () => _openFilterSheet(activeDetail),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.tune_rounded,
                            size: 18,
                            color: hasFilters
                                ? AppColors.orange500
                                : AppColors.headlineDark,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              ActiveFilterChipsBar(
                topicName: _selectedTopicName ?? _selectedTopicId,
                year: _selectedYear,
                onClearTopic: () => _applyFilters(
                  topicId: null,
                  topicName: null,
                  year: _selectedYear,
                  gradeLevel: _parseGradeNumber(_selectedGrade),
                ),
                onClearYear: () => _applyFilters(
                  topicId: _selectedTopicId,
                  topicName: _selectedTopicName,
                  year: null,
                  gradeLevel: _parseGradeNumber(_selectedGrade),
                ),
                onClearAll: () => _applyFilters(
                  topicId: null,
                  topicName: null,
                  year: null,
                  gradeLevel: _parseGradeNumber(_selectedGrade),
                ),
              ),
              const SizedBox(height: 4),
              if (_selectedTopicId != null &&
                  _selectedTopicId!.isNotEmpty &&
                  widget.subjectId != null &&
                  widget.subjectId!.isNotEmpty)
                CustomTopicExamPracticeCard(
                  service: _alignmentService,
                  subjectId: widget.subjectId!,
                  subjectName: widget.subjectTitle,
                  topicId: _selectedTopicId!,
                  topicName: _selectedTopicName ?? '',
                  gradeLevel: _parseGradeNumber(_selectedGrade),
                  year: _selectedYear,
                ),

              // 4. Chapter Notes List (routed consistently through NotesBloc)
              if (bloc != null)
                BlocConsumer<NotesBloc, NotesState>(
                  listener: (context, state) {
                    final gradeNumber = _parseGradeNumber(_selectedGrade);
                    if (state is SubjectNotesDetailLoaded &&
                        _isStateForCurrentScreen(
                          state,
                          lookupId,
                          gradeNumber,
                        )) {
                      setState(() {
                        _detail = state.detail;
                        if (state.detail.gradeLevel.isNotEmpty) {
                          _selectedGrade = state.detail.gradeLevel;
                        }
                      });
                      final msg = state.activeDownloadMessage;
                      if (msg != null &&
                          msg.isNotEmpty &&
                          msg != _lastDownloadMessage) {
                        _lastDownloadMessage = msg;
                        if (msg.toLowerCase().startsWith('download failed')) {
                          AppSnackBar.showError(
                            context,
                            msg.replaceFirst('Download failed: ', ''),
                          );
                        } else {
                          AppSnackBar.showSuccess(context, msg);
                        }
                      } else if (msg == null || msg.isEmpty) {
                        _lastDownloadMessage = null;
                      }
                    }
                  },
                  builder: (context, state) {
                    final gradeNumber = _parseGradeNumber(_selectedGrade);
                    final detail = _getActiveDetail(
                      state,
                      lookupId,
                      gradeNumber,
                    );

                    if (state is NotesLocked &&
                        (state.subjectId == null ||
                            state.subjectId == lookupId)) {
                      return _buildLockedState(state);
                    }
                    if (detail != null && detail.chapters.isNotEmpty) {
                      return _buildChaptersList(
                        detail.chapters,
                        inheritedAccess: detail.access,
                      );
                    }
                    if (state is NotesError && detail == null) {
                      return _buildErrorState(state.message);
                    }
                    if (detail != null && detail.chapters.isEmpty) {
                      return _buildEmptyState();
                    }
                    return const NotesLoadingSkeleton(itemCount: 4);
                  },
                )
              else if (_detail != null)
                _buildChaptersList(
                  _detail!.chapters,
                  inheritedAccess: _detail!.access,
                )
              else
                const NotesLoadingSkeleton(itemCount: 4),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLockedState(NotesLocked locked) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderVariant),
      ),
      child: Column(
        children: [
          ContentAccessBadge(access: shortNoteAccess(locked.access)),
          const SizedBox(height: 14),
          Text(
            '${widget.subjectTitle} - $_selectedGrade',
            style: const TextStyle(
              fontFamily: AppTypography.fontFamilyPoppins,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.headlineDark,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            locked.message,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 12.5,
              color: AppColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () => showPurchasePrompt(
              context,
              contentTitle: '${widget.subjectTitle} - $_selectedGrade',
              access: shortNoteAccess(locked.access),
            ),
            icon: const Icon(Icons.shopping_bag_outlined, size: 18),
            label: const Text('Purchase to unlock'),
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
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.borderVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.menu_book_outlined,
            size: 40,
            color: Color(0xFF94A3B8),
          ),
          const SizedBox(height: 12),
          Text(
            'No notes uploaded yet for $_selectedGrade',
            style: const TextStyle(
              fontFamily: AppTypography.fontFamilyPoppins,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.headlineDark,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Check back soon or choose another grade level.',
            style: const TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(String message) {
    final cleanMessage = message.replaceFirst('Exception: ', '');
    return Container(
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
            'Unable to load notes',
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
    );
  }

  Widget _buildChaptersList(
    List<ChapterNoteItem> chapters, {
    ContentAccess inheritedAccess = const ContentAccess.free(),
  }) {
    return ListView.separated(
      itemCount: chapters.length,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final chapter = chapters[index];
        final access = shortNoteAccess(
          resolveContentAccess(chapter.access, inheritedAccess),
        );
        return NoteChapterCard(
          chapter: chapter,
          access: access,
          onRead: () {
            if (access.requiresPurchase) {
              showPurchasePrompt(
                context,
                contentTitle: chapter.title,
                access: access,
              );
            } else {
              _onReadChapter(chapter);
            }
          },
          onDownload: () {
            if (access.requiresPurchase) {
              showPurchasePrompt(
                context,
                contentTitle: chapter.title,
                access: access,
              );
            } else {
              _onDownloadChapter(chapter);
            }
          },
        );
      },
    );
  }
}

/// Hero card at top of NoteDetailScreen
class _SubjectHeroCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final String downloadButtonText;
  final VoidCallback onDownloadAll;
  final ContentAccess access;

  const _SubjectHeroCard({
    required this.title,
    required this.subtitle,
    this.downloadButtonText = 'Download All Notes',
    required this.onDownloadAll,
    this.access = const ContentAccess.free(),
  });

  @override
  Widget build(BuildContext context) {
    final norm = title.toLowerCase();
    Widget? watermarkWidget;

    if (norm.contains('math')) {
      watermarkWidget = Text(
        'Σ',
        style: const TextStyle(
          fontFamily: AppTypography.fontFamilyOpenSans,
          fontSize: 60,
          fontWeight: FontWeight.w700,
          color: Color(0xFFFDE8DE),
        ),
      );
    } else if (norm.contains('civic') || norm.contains('ethic')) {
      watermarkWidget = const Icon(
        Icons.balance_rounded,
        size: 55,
        color: Color(0xFFF2E6DF),
      );
    } else if (norm.contains('physic')) {
      watermarkWidget = const Icon(
        Icons.offline_bolt_outlined,
        size: 55,
        color: Color(0xFFE0EDFF),
      );
    } else if (norm.contains('chem')) {
      watermarkWidget = const Icon(
        Icons.science_outlined,
        size: 55,
        color: Color(0xFFD6F5E3),
      );
    } else if (norm.contains('bio')) {
      watermarkWidget = const Icon(
        Icons.psychology_outlined,
        size: 55,
        color: Color(0xFFFCECDD),
      );
    } else if (norm.contains('eng')) {
      watermarkWidget = const Icon(
        Icons.menu_book_rounded,
        size: 55,
        color: Color(0xFFE0EDFF),
      );
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderVariant, width: 1),
        boxShadow: AppElevation.cardLow,
      ),
      child: Stack(
        children: [
          // Background soft orange gradient aura on the top right
          Positioned(
            top: 0,
            right: 0,
            child: Container(
              width: 130,
              height: 110,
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

          // Dynamic subject watermark (symbol or icon)
          if (watermarkWidget != null)
            Positioned(right: 15, top: 15, child: watermarkWidget),

          // Content
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamilyPoppins,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.headlineDark,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ContentAccessBadge(access: access),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w400,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: ElevatedButton(
                    onPressed: onDownloadAll,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.orange500,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.file_download_outlined,
                          size: 18,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          downloadButtonText,
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ],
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
}
