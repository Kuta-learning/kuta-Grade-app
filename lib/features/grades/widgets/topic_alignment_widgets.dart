import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/router/route_names.dart';
import '../models/content_access.dart';
import '../models/curriculum_topic.dart';
import '../models/topic_alignment_models.dart';
import '../services/topic_alignment_service.dart';
import 'content_access_badge.dart';

/// Navigates to a recommended Short Note (direct chapter lesson when [note.chapterId]
/// is present, otherwise the subject note list filtered by [note.topicId]).
Future<void> openRecommendedShortNote(
  BuildContext context,
  RecommendedShortNoteItem note, {
  String? fallbackSubjectId,
  String? fallbackSubjectName,
  String? fallbackGradeLabel,
  String? fallbackTopicId,
  String? fallbackTopicName,
  Future<void> Function()? onBeforeNavigate,
  VoidCallback? onAfterReturn,
}) async {
  if (note.access.requiresPurchase) {
    await showPurchasePrompt(
      context,
      contentTitle: note.title,
      access: shortNoteAccess(note.access),
    );
    return;
  }

  if (onBeforeNavigate != null) {
    await onBeforeNavigate();
  }
  if (!context.mounted) return;

  final subjectName =
      (note.subjectName != null && note.subjectName!.isNotEmpty)
      ? note.subjectName!
      : (fallbackSubjectName ?? '');
  final subjectId = (note.subjectId != null && note.subjectId!.isNotEmpty)
      ? note.subjectId!
      : (fallbackSubjectId ?? '');
  final gradeLabel = note.gradeLevel != null
      ? 'Grade ${note.gradeLevel}'
      : (fallbackGradeLabel ?? '');
  final topicId = (note.topicId != null && note.topicId!.isNotEmpty)
      ? note.topicId!
      : (fallbackTopicId ?? '');
  final topicName = (note.topicName != null && note.topicName!.isNotEmpty)
      ? note.topicName!
      : (fallbackTopicName ?? '');

  if (note.chapterId.isNotEmpty) {
    await context.push(
      '${RouteNames.lessonDetail}'
      '?subject=${Uri.encodeComponent(subjectName)}'
      '&subjectId=${Uri.encodeComponent(subjectId)}'
      '&gradeLevel=${Uri.encodeComponent(gradeLabel)}'
      '&chapterTitle=${Uri.encodeComponent(note.title)}'
      '&chapterNumber=${Uri.encodeComponent(note.chapterNumber)}'
      '&chapterId=${Uri.encodeComponent(note.chapterId)}'
      '&topicId=${Uri.encodeComponent(topicId)}'
      '&topicName=${Uri.encodeComponent(topicName)}'
      '${note.year != null ? '&year=${note.year}' : ''}',
    );
  } else if (subjectId.isNotEmpty || subjectName.isNotEmpty) {
    await context.push(
      '${RouteNames.noteDetail}'
      '?subject=${Uri.encodeComponent(subjectName)}'
      '&gradeLevel=${Uri.encodeComponent(gradeLabel)}'
      '&subjectId=${Uri.encodeComponent(subjectId)}'
      '&topicId=${Uri.encodeComponent(topicId)}'
      '&topicName=${Uri.encodeComponent(topicName)}'
      '${note.year != null ? '&year=${note.year}' : ''}',
    );
  }

  onAfterReturn?.call();
}

/// Active filter summary bar displayed when topic, year, or grade filters are applied.
class ActiveFilterChipsBar extends StatelessWidget {
  final String? topicName;
  final int? year;
  final int? gradeLevel;
  final VoidCallback? onClearTopic;
  final VoidCallback? onClearYear;
  final VoidCallback? onClearGrade;
  final VoidCallback onClearAll;

  const ActiveFilterChipsBar({
    super.key,
    this.topicName,
    this.year,
    this.gradeLevel,
    this.onClearTopic,
    this.onClearYear,
    this.onClearGrade,
    required this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    final hasAny =
        (topicName != null && topicName!.isNotEmpty) ||
        year != null ||
        gradeLevel != null;
    if (!hasAny) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (topicName != null && topicName!.isNotEmpty)
            _FilterBadgeChip(
              label: 'Topic: $topicName',
              onRemove: onClearTopic,
            ),
          if (year != null)
            _FilterBadgeChip(label: 'Year: $year', onRemove: onClearYear),
          if (gradeLevel != null)
            _FilterBadgeChip(
              label: 'Grade $gradeLevel',
              onRemove: onClearGrade,
            ),
          InkWell(
            onTap: onClearAll,
            borderRadius: BorderRadius.circular(12),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: Text(
                'Clear all',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamilyOpenSans,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.orange900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterBadgeChip extends StatelessWidget {
  final String label;
  final VoidCallback? onRemove;

  const _FilterBadgeChip({required this.label, this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEDE4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.orange500.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamilyOpenSans,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.orange900,
            ),
          ),
          if (onRemove != null) ...[
            const SizedBox(width: 4),
            GestureDetector(
              onTap: onRemove,
              child: const Icon(
                Icons.close_rounded,
                size: 13,
                color: AppColors.orange900,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Filter result returned from [showMultiCriteriaFilterSheet].
class TopicFilterSelection {
  final String? topicId;
  final String? topicName;
  final int? year;
  final int? gradeLevel;

  const TopicFilterSelection({
    this.topicId,
    this.topicName,
    this.year,
    this.gradeLevel,
  });
}

/// Opens a clean modal bottom sheet allowing filtering by Curriculum Topic,
/// Exam Year, and Grade Level (using only options returned by backend).
Future<TopicFilterSelection?> showMultiCriteriaFilterSheet(
  BuildContext context, {
  required List<CurriculumTopic> topics,
  required List<int> years,
  required List<int> grades,
  String? selectedTopicId,
  int? selectedYear,
  int? selectedGradeLevel,
  bool showGrades = true,
  bool showYears = true,
}) {
  return showModalBottomSheet<TopicFilterSelection>(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) {
      String? topicId = selectedTopicId;
      String? topicName;
      if (topicId != null) {
        for (final t in topics) {
          if (t.id == topicId) {
            topicName = t.name;
            break;
          }
        }
      }
      int? year = selectedYear;
      int? grade = selectedGradeLevel;

      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Filter Content',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamilyPoppins,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.headlineDark,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.of(sheetCtx).pop(
                              const TopicFilterSelection(),
                            );
                          },
                          child: const Text(
                            'Reset',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.orange900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (showGrades && grades.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      const Text(
                        'Grade Level',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: grades.map((g) {
                          final selected = grade == g;
                          return ChoiceChip(
                            label: Text('Grade $g'),
                            selected: selected,
                            selectedColor: const Color(0xFFFFDBCA),
                            labelStyle: TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selected
                                  ? AppColors.buttonTextBrown
                                  : AppColors.headlineDark,
                            ),
                            onSelected: (val) {
                              setSheetState(() {
                                grade = val ? g : null;
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                    if (showYears && years.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'Exam Year',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: years.map((y) {
                          final selected = year == y;
                          return ChoiceChip(
                            label: Text('$y'),
                            selected: selected,
                            selectedColor: const Color(0xFFFFDBCA),
                            labelStyle: TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selected
                                  ? AppColors.buttonTextBrown
                                  : AppColors.headlineDark,
                            ),
                            onSelected: (val) {
                              setSheetState(() {
                                year = val ? y : null;
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 14),
                    const Text(
                      'Curriculum Topic',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (topics.isEmpty)
                      const Text(
                        'No curriculum topics available for this selection.',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: topics.map((t) {
                          final selected =
                              topicId != null && t.id == topicId;
                          return ChoiceChip(
                            label: Text(t.name),
                            selected: selected,
                            selectedColor: const Color(0xFFFFDBCA),
                            labelStyle: TextStyle(
                              fontFamily: AppTypography.fontFamilyOpenSans,
                              fontSize: 12,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: selected
                                  ? AppColors.buttonTextBrown
                                  : AppColors.headlineDark,
                            ),
                            onSelected: (val) {
                              setSheetState(() {
                                if (val) {
                                  topicId = t.id;
                                  topicName = t.name;
                                } else {
                                  topicId = null;
                                  topicName = null;
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.of(sheetCtx).pop(
                            TopicFilterSelection(
                              topicId: topicId,
                              topicName: topicName,
                              year: year,
                              gradeLevel: grade,
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.orange500,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(22),
                          ),
                        ),
                        child: const Text(
                          'Apply Filters',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

/// Embedded widget shown inside [NationalExamAttemptScreen] to connect the active
/// exam question's [topicId] to relevant Short Notes via
/// `GET /short-notes/recommendations?topicId=...`.
///
/// Preserves the student's current exam position via [onBeforeNavigate] and
/// [onAfterReturn], and discards stale async responses if the student moves
/// to another question before the fetch finishes.
class ExamQuestionRelatedNotesCard extends StatefulWidget {
  final String? topicId;
  final String? topicName;
  final String? subjectId;
  final String? subjectName;
  final int? gradeLevel;
  final TopicAlignmentService service;
  final Future<void> Function()? onBeforeNavigate;
  final VoidCallback? onAfterReturn;

  const ExamQuestionRelatedNotesCard({
    super.key,
    required this.topicId,
    this.topicName,
    this.subjectId,
    this.subjectName,
    this.gradeLevel,
    required this.service,
    this.onBeforeNavigate,
    this.onAfterReturn,
  });

  @override
  State<ExamQuestionRelatedNotesCard> createState() =>
      _ExamQuestionRelatedNotesCardState();
}

class _ExamQuestionRelatedNotesCardState
    extends State<ExamQuestionRelatedNotesCard> {
  int _requestId = 0;
  bool _loading = false;
  ShortNotesRecommendationsResponse? _response;
  String? _loadedTopicId;

  @override
  void initState() {
    super.initState();
    _loadIfNeeded();
  }

  @override
  void didUpdateWidget(covariant ExamQuestionRelatedNotesCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topicId != widget.topicId) {
      _loadIfNeeded();
    }
  }

  Future<void> _loadIfNeeded() async {
    final topicId = widget.topicId?.trim() ?? '';
    if (topicId.isEmpty) {
      setState(() {
        _loading = false;
        _response = null;
        _loadedTopicId = null;
      });
      return;
    }

    final reqId = ++_requestId;
    setState(() {
      _loading = true;
      if (_loadedTopicId != topicId) {
        _response = null;
      }
    });

    try {
      final res = await widget.service.getShortNotesRecommendationsByTopic(
        topicId,
      );
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _response = res;
        _loadedTopicId = topicId;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || reqId != _requestId) return;
      setState(() {
        _loading = false;
        _response = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final topicId = widget.topicId?.trim() ?? '';
    if (topicId.isEmpty) return const SizedBox.shrink();

    final notes = _loadedTopicId == topicId
        ? (_response?.notes ?? const <RecommendedShortNoteItem>[])
        : const <RecommendedShortNoteItem>[];
    final effectiveTopicName =
        (widget.topicName != null && widget.topicName!.trim().isNotEmpty)
        ? widget.topicName!.trim()
        : (_response?.topic?.name ?? '');

    if (!_loading && notes.isEmpty && effectiveTopicName.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: AppElevation.cardLow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.menu_book_rounded,
                size: 16,
                color: AppColors.orange500,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  effectiveTopicName.isNotEmpty
                      ? 'Topic: $effectiveTopicName'
                      : 'Related Short Notes',
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyPoppins,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.headlineDark,
                  ),
                ),
              ),
              if (_loading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.orange500,
                  ),
                ),
            ],
          ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (int i = 0; i < notes.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              _RecommendedShortNoteTile(
                note: notes[i],
                onTap: () => openRecommendedShortNote(
                  context,
                  notes[i],
                  fallbackSubjectId: widget.subjectId,
                  fallbackSubjectName: widget.subjectName,
                  fallbackGradeLabel: widget.gradeLevel != null
                      ? 'Grade ${widget.gradeLevel}'
                      : null,
                  fallbackTopicId: topicId,
                  fallbackTopicName: effectiveTopicName,
                  onBeforeNavigate: widget.onBeforeNavigate,
                  onAfterReturn: widget.onAfterReturn,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _RecommendedShortNoteTile extends StatelessWidget {
  final RecommendedShortNoteItem note;
  final VoidCallback onTap;

  const _RecommendedShortNoteTile({
    required this.note,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final subtitleParts = <String>[
      if (note.chapterNumber.isNotEmpty) 'Chapter ${note.chapterNumber}',
      if (note.gradeLevel != null) 'Grade ${note.gradeLevel}',
      if (note.pageCount.isNotEmpty) note.pageCount,
    ];

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7ED),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFFED7AA)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    note.title,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.headlineDark,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitleParts.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.join(' • '),
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'Study',
              style: TextStyle(
                fontFamily: AppTypography.fontFamilyOpenSans,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.orange900,
              ),
            ),
            const SizedBox(width: 2),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 11,
              color: AppColors.orange900,
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens a bottom sheet showing Short Notes aligned with [topicId] via
/// `GET /short-notes/recommendations?topicId=...`. Used from Exam Results
/// and Question Review cards.
Future<void> showRelatedShortNotesSheet(
  BuildContext context, {
  required String topicId,
  String? topicName,
  String? subjectId,
  String? subjectName,
  int? gradeLevel,
  required TopicAlignmentService service,
}) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) {
      return FutureBuilder<ShortNotesRecommendationsResponse>(
        future: service.getShortNotesRecommendationsByTopic(topicId),
        builder: (ctx, snapshot) {
          final notes = snapshot.data?.notes ?? const [];
          final resolvedTopicName =
              (topicName != null && topicName.isNotEmpty)
              ? topicName
              : (snapshot.data?.topic?.name ?? 'Topic');

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Short Notes • $resolvedTopicName',
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamilyPoppins,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.headlineDark,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (snapshot.connectionState == ConnectionState.waiting)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: AppColors.orange500,
                        ),
                      ),
                    )
                  else if (snapshot.hasError)
                    Text(
                      snapshot.error.toString().replaceFirst('Exception: ', ''),
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12.5,
                        color: AppColors.error,
                      ),
                    )
                  else if (notes.isEmpty) ...[
                    const Text(
                      'No directly linked short notes were returned for this topic.',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if ((subjectId != null && subjectId.isNotEmpty) ||
                        (subjectName != null && subjectName.isNotEmpty)) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.of(sheetCtx).pop();
                            context.push(
                              '${RouteNames.noteDetail}'
                              '?subject=${Uri.encodeComponent(subjectName ?? '')}'
                              '&subjectId=${Uri.encodeComponent(subjectId ?? '')}'
                              '&gradeLevel=${Uri.encodeComponent(gradeLevel != null ? 'Grade $gradeLevel' : '')}'
                              '&topicId=${Uri.encodeComponent(topicId)}'
                              '&topicName=${Uri.encodeComponent(resolvedTopicName)}',
                            );
                          },
                          child: const Text('Browse Subject Notes'),
                        ),
                      ),
                    ],
                  ] else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: notes.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final n = notes[idx];
                          return _RecommendedShortNoteTile(
                            note: n,
                            onTap: () {
                              Navigator.of(sheetCtx).pop();
                              openRecommendedShortNote(
                                context,
                                n,
                                fallbackSubjectId: subjectId,
                                fallbackSubjectName: subjectName,
                                fallbackGradeLabel: gradeLevel != null
                                    ? 'Grade $gradeLevel'
                                    : null,
                                fallbackTopicId: topicId,
                                fallbackTopicName: resolvedTopicName,
                              );
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
