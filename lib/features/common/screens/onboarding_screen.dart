import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/constants/asset_constants.dart';
import '../../../core/router/route_names.dart';
import '../../../core/storage/shared_prefs_storage.dart';
import '../../../core/storage/storage_keys.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/responsive_layout.dart';

/// Onboarding screen displaying key product highlights matching the reference design.
/// Features a soft ambient background, elevated square illustration cards,
/// centered typography, responsive pagination dots, and primary CTA.
///
/// The illustration card is sized from *both* the available width and height
/// (via [LayoutBuilder]) so short phones such as the iPhone SE fit without
/// scrolling, while tablets cap the artwork at a balanced maximum size.
class OnboardingScreen extends StatefulWidget {
  final int initialPage;

  const OnboardingScreen({super.key, this.initialPage = 0});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  /// Maximum illustration edge length, shared by phone and tablet layouts so
  /// the artwork never dominates a large viewport.
  static const double _maxArtworkSize = 360.0;

  /// Accessibility text scaling above this threshold switches the page to a
  /// scrollable fallback, where content needs the full width and a modest,
  /// fixed-size illustration.
  static const double _scrollFallbackTextScale = 1.3;

  late final PageController _pageController;
  late int _currentPage;

  late final List<_OnboardingPageData> _pages;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPage;
    _pageController = PageController(initialPage: widget.initialPage);

    _pages = [
      // Slide 1: Excel in Your Exams
      _OnboardingPageData(
        title: 'Excel in Your Exams',
        description:
            'Personalized learning paths for Grade 6, 8 & 12. Master complex topics with interactive practice and expert guidance.',
        imageAsset: AssetConstants.onboardingImage1,
      ),

      // Slide 2: Study Notes & Flexible Access
      _OnboardingPageData(
        title: 'Study Notes & Access',
        description:
            'Review topic-aligned short notes and easily unlock exam bundles or notes in the Payments tab via Chapa or school activation codes.',
        imageAsset: AssetConstants.onboardingImage2,
      ),

      // Slide 3: Track Your Progress
      _OnboardingPageData(
        title: 'Track Your Progress',
        description:
            'Review your exam scores, accuracy, and custom filtered exam history anytime to focus on topics that matter most.',
        imageAsset: AssetConstants.onboardingImage3,
      ),
    ];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Precache all onboarding images at the target decode resolution (1080px)
    // so Flutter never has to decode a full 6000x6000 image on-demand.
    for (final page in _pages) {
      precacheImage(
        ResizeImage(AssetImage(page.imageAsset), width: 1080),
        context,
      );
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onNext() {
    if (_currentPage < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _navigateToRegister();
    }
  }

  void _onPrevious() {
    _pageController.previousPage(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeInOutCubic,
    );
  }

  Future<void> _navigateToRegister() async {
    // Record in local storage that onboarding has been completed
    final storage = await SharedPrefsStorage.getInstance();
    await storage.setBool(StorageKeys.hasSeenOnboarding, value: true);

    if (mounted) {
      context.go(RouteNames.register);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.lightSurfaceStatusBar,
      child: Scaffold(
        backgroundColor: AppColors.surfaceApp,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(context),

            // Swipeable page content. The illustration flexes against the
            // remaining height, so portrait phones fit without scrolling.
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _pages.length,
                onPageChanged: (index) {
                  setState(() {
                    _currentPage = index;
                  });
                },
                itemBuilder: (context, index) =>
                    _buildPage(context, _pages[index]),
              ),
            ),

            _buildPagination(context),
            _buildPrimaryCta(context),
          ],
        ),
      ),
      ),
    );
  }

  // ── Top navigation row: back arrow (left) + skip (right) ─────────────────
  Widget _buildTopBar(BuildContext context) {
    return Padding(
      padding: ResponsiveLayout.only(
        context,
        top: 8.0,
        left: 4.0,
        right: 4.0,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Back arrow is only available from the second slide onwards.
          if (_currentPage > 0)
            IconButton(
              onPressed: _onPrevious,
              icon: Icon(
                Icons.arrow_back_rounded,
                color: const Color(0xFF9D4300),
                size: ResponsiveLayout.size(context, 24.0, min: 20.0),
              ),
              tooltip: 'Back',
              padding: EdgeInsets.all(ResponsiveLayout.size(context, 8.0)),
            )
          else
            SizedBox(
              // Placeholder keeps the Skip button aligned with the back arrow.
              width: ResponsiveLayout.size(context, 48.0, min: 44.0),
            ),

          // Skip button – hidden on the last slide.
          if (_currentPage < _pages.length - 1)
            TextButton(
              onPressed: _navigateToRegister,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF9D4300),
                padding: ResponsiveLayout.symmetric(
                  context,
                  horizontal: 16.0,
                  vertical: 8.0,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20.0),
                ),
              ),
              child: Text(
                'Skip',
                style: AppTypography.labelMdSemiBold
                    .copyWith(
                      fontSize: 14.5,
                      letterSpacing: 0.2,
                      color: AppColors.orange900,
                    )
                    .responsive(context),
              ),
            )
          else
            SizedBox(
              // Reserve space so the layout stays stable on the last slide.
              width: ResponsiveLayout.size(context, 48.0, min: 44.0),
            ),
        ],
      ),
    );
  }

  // ── Single onboarding slide ──────────────────────────────────────────────
  Widget _buildPage(BuildContext context, _OnboardingPageData item) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontalPadding = ResponsiveLayout.size(
          context,
          AppSpacing.space6,
        );

        // Scrolling is only a safety net: landscape viewports and extreme
        // accessibility font scales need it, normal portrait phones do not.
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final needsScrollFallback =
            MediaQuery.orientationOf(context) == Orientation.landscape ||
            textScale > _scrollFallbackTextScale;

        // In the scroll fallback the card no longer competes for flexible
        // height, so size it from the available width and a conservative
        // fraction of the viewport height.
        final fallbackArtworkSize = math
            .min(
              math.min(
                constraints.maxWidth - horizontalPadding * 2,
                constraints.maxHeight * 0.42,
              ),
              _maxArtworkSize,
            )
            .clamp(120.0, _maxArtworkSize)
            .toDouble();

        final content = Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: Column(
            mainAxisSize: needsScrollFallback
                ? MainAxisSize.min
                : MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // The square illustration gets the leftover height; on regular
              // phones it is width-capped at 360 dp, on short phones it shrinks
              // until the text below still fits.
              if (needsScrollFallback)
                _OnboardingCard(item: item, size: fallbackArtworkSize)
              else
                Flexible(child: _OnboardingCard(item: item)),

              ResponsiveLayout.vGap(context, AppSpacing.space8),

              // Heading text
              Text(
                item.title,
                style: AppTypography.displayLg
                    .copyWith(
                      fontSize: 32,
                      color: AppColors.textPrimary,
                      letterSpacing: -0.7,
                    )
                    .responsive(context),
                textAlign: TextAlign.center,
              ),

              ResponsiveLayout.vGap(context, AppSpacing.space2),

              // Subtitle / body description
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: ResponsiveLayout.isTablet(context) ? 380.0 : 320.0,
                ),
                child: Text(
                  item.description,
                  style: AppTypography.bodyLg
                      .copyWith(
                        fontSize: 17,
                        height: 1.55,
                        color: AppColors.textSecondary,
                        letterSpacing: 0.3,
                      )
                      .responsive(context),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        );

        if (!needsScrollFallback) return content;

        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: content,
        );
      },
    );
  }

  // ── Functional pagination dots ───────────────────────────────────────────
  Widget _buildPagination(BuildContext context) {
    final dotHeight = ResponsiveLayout.size(context, 7.5, min: 6.0);
    final activeDotWidth = ResponsiveLayout.size(context, 26.0, min: 22.0);

    return Padding(
      padding: ResponsiveLayout.only(
        context,
        top: AppSpacing.space2,
        bottom: AppSpacing.space6,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(_pages.length, (index) {
          final bool isActive = index == _currentPage;

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _pageController.animateToPage(
                index,
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeInOutCubic,
              );
            },
            child: Padding(
              padding: ResponsiveLayout.symmetric(
                context,
                horizontal: 3.5,
                vertical: 8.0,
              ),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOutCubic,
                width: isActive ? activeDotWidth : dotHeight,
                height: dotHeight,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(dotHeight / 2),
                  color: isActive
                      ? const Color(0xFF9D4300)
                      : const Color(0xFFD6CDC6),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ── Primary bottom CTA: "Next" / "Get Started →" ─────────────────────────
  Widget _buildPrimaryCta(BuildContext context) {
    final buttonHeight = ResponsiveLayout.size(context, 58.0, min: 50.0);
    final horizontalPadding = ResponsiveLayout.size(
      context,
      AppSpacing.space6,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        0,
        horizontalPadding,
        ResponsiveLayout.size(context, AppSpacing.space8, min: 20.0),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            // Keep the CTA proportional on tablets instead of stretching edge
            // to edge, while still filling phone widths.
            maxWidth: ResponsiveLayout.contentMaxWidth(
              context,
              phone: double.infinity,
              tablet: 480.0,
            ),
          ),
          child: SizedBox(
            width: double.infinity,
            height: buttonHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFF97316),
                borderRadius: BorderRadius.circular(buttonHeight / 2),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFF97316).withValues(alpha: 0.35),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 6,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ElevatedButton(
                onPressed: _onNext,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(buttonHeight / 2),
                  ),
                  padding: EdgeInsets.symmetric(
                    horizontal: ResponsiveLayout.size(context, 24.0),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _currentPage < _pages.length - 1
                                  ? 'Next'
                                  : 'Get Started',
                              style: AppTypography.headlineLg
                                  .copyWith(
                                    color: Colors.white,
                                    fontSize: 17.5,
                                    letterSpacing: 0.2,
                                  )
                                  .responsive(context),
                            ),
                            ResponsiveLayout.hGap(context, 8.0),
                            Icon(
                              Icons.arrow_forward_rounded,
                              color: Colors.white,
                              size: ResponsiveLayout.size(
                                context,
                                20.0,
                                min: 18.0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Onboarding page content data container.
class _OnboardingPageData {
  final String title;
  final String description;
  final String imageAsset;

  const _OnboardingPageData({
    required this.title,
    required this.description,
    required this.imageAsset,
  });
}

/// Square illustration card — clean image display, no shadows, no floating badges.
///
/// When no explicit [size] is supplied the card derives its edge length from
/// the incoming constraints, using the smaller of the available width and
/// height. That makes it shrink smoothly on short screens and stay capped on
/// tablets.
class _OnboardingCard extends StatelessWidget {
  final _OnboardingPageData item;
  final double? size;

  const _OnboardingCard({required this.item, this.size});

  @override
  Widget build(BuildContext context) {
    final explicitSize = size;
    if (explicitSize != null) {
      return _buildCard(context, explicitSize);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = MediaQuery.sizeOf(context).width;
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : screenWidth;
        final availableHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : availableWidth;

        // Images are square (6000x6000), so width == height.
        final dimension = math
            .min(math.min(availableWidth, availableHeight), 360.0)
            .toDouble();

        return _buildCard(context, dimension);
      },
    );
  }

  Widget _buildCard(BuildContext context, double dimension) {
    return SizedBox(
      width: dimension,
      height: dimension,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          ResponsiveLayout.size(context, 8.0),
        ),
        child: Image.asset(
          item.imageAsset,
          fit: BoxFit.contain,
          // Decode at 1080px max — matches a 360px card at 3× density.
          // Avoids decoding the full 6000x6000 source, cutting load time dramatically.
          cacheWidth: 1080,
          errorBuilder: (context, error, stackTrace) => Container(
            color: const Color(0xFFE8F1FC),
            child: Center(
              child: Icon(
                Icons.school_outlined,
                size: ResponsiveLayout.size(context, 56.0, min: 40.0),
                color: AppColors.navy700.withValues(alpha: 0.4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
