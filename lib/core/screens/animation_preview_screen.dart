import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:go_router/go_router.dart';
import 'package:kuta_grade/core/constants/app_colors.dart';
import 'package:kuta_grade/core/constants/asset_constants.dart';
import 'package:kuta_grade/core/router/app_router.dart';
import 'package:kuta_grade/core/widgets/dot_lottie_loading_widget.dart';

/// Simple preview screen for testing the dotLottie loading animations in
/// different sizes, tints and background contexts.
class AnimationPreviewScreen extends StatefulWidget {
  const AnimationPreviewScreen({super.key});

  @override
  State<AnimationPreviewScreen> createState() => _AnimationPreviewScreenState();
}

class _AnimationPreviewScreenState extends State<AnimationPreviewScreen> {
  static const List<_AnimationOption> _animations = [
    _AnimationOption('Animation 1', AssetConstants.loadingAnimation1),
    _AnimationOption('Animation 2', AssetConstants.loadingAnimation2),
    _AnimationOption('Animation 3', AssetConstants.loadingAnimation3),
  ];

  static const List<double> _sizePresets = [60, 80, 100, 140, 180, 200];
  static const List<double> _comparisonSizes = [60, 100, 140, 180];

  static const List<_ColorOption> _colors = [
    _ColorOption('Original', null),
    _ColorOption('Orange', AppColors.orange500),
    _ColorOption('Navy', AppColors.brandPrimary),
    _ColorOption('Green', AppColors.success),
    _ColorOption('Blue', AppColors.info),
    _ColorOption('Red', AppColors.danger),
    _ColorOption('Black', Color(0xFF0F172A)),
  ];

  static const List<_BackgroundOption> _backgrounds = [
    _BackgroundOption('Transparent', Colors.transparent, Color(0xFFE2E8F0)),
    _BackgroundOption('White', Colors.white, Color(0xFFE2E8F0)),
    _BackgroundOption('Soft Peach', Color(0xFFFFF7ED), Color(0xFFFED7AA)),
    _BackgroundOption('Dark', Color(0xFF0F172A), Color(0xFF1E293B)),
  ];

  int _animationIndex = 0;
  double _selectedSize = 140;
  int _colorIndex = 1;
  int _backgroundIndex = 1;
  bool _showOverlay = false;

  _AnimationOption get _selectedAnimation => _animations[_animationIndex];
  Color? get _selectedColor => _colors[_colorIndex].color;
  _BackgroundOption get _selectedBackground => _backgrounds[_backgroundIndex];

  Future<void> _openApp() async {
    final destination = await AppRouter.resolveInitialRoute();
    if (!mounted) return;
    context.go(destination);
  }

  Future<void> _triggerOverlayPreview() async {
    setState(() => _showOverlay = true);
    await Future.delayed(const Duration(seconds: 3));
    if (mounted) {
      setState(() => _showOverlay = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final background = _selectedBackground;

    return Stack(
      children: [
        Scaffold(
          backgroundColor: const Color(0xFFF8FAFC),
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            scrolledUnderElevation: 0,
            centerTitle: false,
            title: Text(
              'Animation Preview',
              style: GoogleFonts.poppins(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF0F172A),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.brandPrimary,
                    backgroundColor: AppColors.navyLight100,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: _openApp,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                  label: Text(
                    'Go to App',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Hero preview ────────────────────────────────────
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      vertical: 32,
                      horizontal: 20,
                    ),
                    decoration: BoxDecoration(
                      color: background.cardColor,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: background.borderColor,
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: DotLottieLoadingWidget(
                        assetPath: _selectedAnimation.assetPath,
                        size: _selectedSize,
                        color: _selectedColor,
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ── Animation selector ──────────────────────────────
                  _sectionTitle('Animation'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(_animations.length, (index) {
                      final selected = _animationIndex == index;
                      return _SelectionPill(
                        label: _animations[index].label,
                        selected: selected,
                        onTap: () => setState(() => _animationIndex = index),
                      );
                    }),
                  ),

                  const SizedBox(height: 20),

                  // ── Size selector ───────────────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _sectionTitle('Size'),
                      Text(
                        '${_selectedSize.round()} px',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.orange600,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: _selectedSize,
                    min: 40,
                    max: 200,
                    divisions: 32,
                    activeColor: AppColors.orange500,
                    inactiveColor: const Color(0xFFE2E8F0),
                    label: '${_selectedSize.round()} px',
                    onChanged: (value) =>
                        setState(() => _selectedSize = value.roundToDouble()),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _sizePresets.map((size) {
                      final selected = _selectedSize == size;
                      return _SelectionPill(
                        label: '${size.round()} px',
                        selected: selected,
                        onTap: () => setState(() => _selectedSize = size),
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 20),

                  // ── Color selector ──────────────────────────────────
                  _sectionTitle('Tint Color'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(_colors.length, (index) {
                      final option = _colors[index];
                      final selected = _colorIndex == index;
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setState(() => _colorIndex = index),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? const Color(0xFF0F172A)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selected
                                  ? const Color(0xFF0F172A)
                                  : const Color(0xFFCBD5E1),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color:
                                      option.color ?? const Color(0xFFF8FAFC),
                                  border: Border.all(
                                    color: const Color(0xFF94A3B8),
                                  ),
                                ),
                                child: option.color == null
                                    ? const Icon(
                                        Icons.palette_outlined,
                                        size: 11,
                                        color: Color(0xFF475569),
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                option.label,
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: selected
                                      ? Colors.white
                                      : const Color(0xFF334155),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),

                  const SizedBox(height: 20),

                  // ── Background selector ─────────────────────────────
                  _sectionTitle('Background'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(_backgrounds.length, (index) {
                      final selected = _backgroundIndex == index;
                      return _SelectionPill(
                        label: _backgrounds[index].label,
                        selected: selected,
                        selectedColor: const Color(0xFF0F172A),
                        onTap: () => setState(() => _backgroundIndex = index),
                      );
                    }),
                  ),

                  const SizedBox(height: 28),

                  // ── Size comparison ─────────────────────────────────
                  _sectionTitle('Size Comparison'),
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 12,
                    children: _comparisonSizes.map((size) {
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: DotLottieLoadingWidget(
                              assetPath: _selectedAnimation.assetPath,
                              size: size,
                              color: _selectedColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${size.round()} px',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 28),

                  // ── Full-screen overlay preview ─────────────────────
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.orange500,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    onPressed: _triggerOverlayPreview,
                    icon: const Icon(Icons.fullscreen_rounded, size: 20),
                    label: Text(
                      'Trigger Full-Screen Overlay (3 sec)',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_showOverlay)
          Positioned.fill(
            child: Material(
              color: Colors.white.withValues(alpha: 0.97),
              child: Center(
                child: DotLottieLoadingWidget(
                  assetPath: _selectedAnimation.assetPath,
                  size: _selectedSize,
                  color: _selectedColor,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: GoogleFonts.poppins(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: const Color(0xFF475569),
      ),
    );
  }
}

class _SelectionPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color selectedColor;

  const _SelectionPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.selectedColor = AppColors.orange500,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? selectedColor : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? selectedColor : const Color(0xFFCBD5E1),
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : const Color(0xFF334155),
          ),
        ),
      ),
    );
  }
}

class _AnimationOption {
  final String label;
  final String assetPath;

  const _AnimationOption(this.label, this.assetPath);
}

class _ColorOption {
  final String label;
  final Color? color;

  const _ColorOption(this.label, this.color);
}

class _BackgroundOption {
  final String label;
  final Color cardColor;
  final Color borderColor;

  const _BackgroundOption(this.label, this.cardColor, this.borderColor);
}
