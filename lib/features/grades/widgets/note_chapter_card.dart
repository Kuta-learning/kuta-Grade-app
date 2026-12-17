import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../models/content_access.dart';
import '../models/note_models.dart';
import 'content_access_badge.dart';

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
          // Header row: Chapter number badge + optional Read Completed badge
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
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F5E9),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF81C784)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 13,
                        color: Color(0xFF2E7D32),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Read',
                        style: const TextStyle(
                          fontFamily: AppTypography.fontFamilyOpenSans,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF2E7D32),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(width: 6),
              ContentAccessBadge(access: access, compact: true),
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
              // Read button (Orange if unread, Green if completed)
              Expanded(
                child: InkWell(
                  onTap: onRead,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    height: 35,
                    decoration: BoxDecoration(
                      color: chapter.isCompleted
                          ? const Color(0xFF2E7D32)
                          : AppColors.orange500,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          access.requiresPurchase
                              ? Icons.lock_outline_rounded
                              : chapter.isCompleted
                              ? Icons.check_circle_outline
                              : Icons.menu_book_outlined,
                          size: 14,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          access.requiresPurchase
                              ? 'Unlock'
                              : chapter.isCompleted
                              ? 'Completed'
                              : 'Read',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),

              // Download button (Light grey pill)
              Expanded(
                child: InkWell(
                  onTap: onDownload,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    height: 35,
                    decoration: BoxDecoration(
                      color: AppColors.inputFill,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.file_download_outlined,
                          size: 15,
                          color: AppColors.orange500,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          access.requiresPurchase ? 'Unlock' : 'Download',
                          style: const TextStyle(
                            fontFamily: AppTypography.fontFamilyOpenSans,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.headlineDark,
                          ),
                        ),
                      ],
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
