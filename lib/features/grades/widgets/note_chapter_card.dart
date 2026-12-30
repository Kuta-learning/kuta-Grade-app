import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../models/content_access.dart';
import '../models/note_models.dart';

/// Reusable card displaying an individual chapter note item with Read and Download actions.
class NoteChapterCard extends StatelessWidget {
  final ChapterNoteItem chapter;
  final VoidCallback onRead;
  final VoidCallback onDownload;
  final ContentAccess access;

  const NoteChapterCard({
    super.key,
    required this.chapter,
    required this.onRead,
    required this.onDownload,
    this.access = const ContentAccess.free(),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderVariant, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row: Chapter number badge + completion state
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.orange500,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  chapter.chapterNumber,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              if (chapter.isCompleted)
                const Text(
                  'Read',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF2E7D32),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // Chapter title
          Text(
            chapter.title,
            style: const TextStyle(
              fontFamily: AppTypography.fontFamilyPoppins,
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: AppColors.headlineDark,
              letterSpacing: -0.2,
            ),
          ),
          Builder(
            builder: (context) {
              final cleanDesc = chapter.description
                  .replaceAll(RegExp(r'!\[([^\]]*)\]\(([^)]+)\)'), '')
                  .trim();
              if (cleanDesc.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                  cleanDesc,
                  style: const TextStyle(
                    fontFamily: AppTypography.fontFamilyOpenSans,
                    fontSize: 12.5,
                    height: 1.45,
                    fontWeight: FontWeight.w400,
                    color: AppColors.textSecondary,
                  ),
                ),
              );
            },
          ),
          if (chapter.pageCount.isNotEmpty || chapter.fileSize.isNotEmpty) ...[
            const SizedBox(height: 10),
            // Meta row (Page count & file size)
            Row(
              children: [
                if (chapter.pageCount.isNotEmpty) ...[
                  const Icon(
                    Icons.menu_book_outlined,
                    size: 14,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    chapter.pageCount,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                if (chapter.pageCount.isNotEmpty && chapter.fileSize.isNotEmpty)
                  const SizedBox(width: 12),
                if (chapter.fileSize.isNotEmpty) ...[
                  const Icon(
                    Icons.description_outlined,
                    size: 14,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    chapter.fileSize,
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamilyOpenSans,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 14),

          // Action buttons row (Read & Download)
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: onRead,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    height: 38,
                    decoration: BoxDecoration(
                      color: chapter.isCompleted
                          ? const Color(0xFFEAF7EE)
                          : AppColors.orange500,
                      borderRadius: BorderRadius.circular(20),
                      border: chapter.isCompleted
                          ? Border.all(color: const Color(0xFFB9DCC3))
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      access.requiresPurchase
                          ? 'Unlock'
                          : chapter.isCompleted
                          ? 'Completed'
                          : 'Read',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: chapter.isCompleted
                            ? const Color(0xFF2E7D32)
                            : Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: onDownload,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppColors.inputFill,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.borderVariant),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      access.requiresPurchase ? 'Unlock' : 'Download',
                      style: const TextStyle(
                        fontFamily: AppTypography.fontFamilyOpenSans,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.headlineDark,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
