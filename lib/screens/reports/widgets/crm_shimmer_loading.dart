import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../services/app_colors.dart';
import '../../../services/design_tokens.dart';

/// شيمر تحميل لوحة CRM بنفس الهوية: كروت بيضاء/كحلية داكنة
/// بحدّ شعري، بلاطات فترة متساوية، وكارت بطل كحلي بخط ذهبي —
/// يحاكي شكل اللوحة بعد التحميل دون أي نص.
class CrmShimmerLoading extends StatelessWidget {
  final bool isDark;

  const CrmShimmerLoading({super.key, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          // بلاطات الفترة (4 + 3 كما في اللوحة)
          _buildTilesShimmer(),
          const SizedBox(height: AppSpacing.lg),

          // كارت البطل الكحلي
          _buildHeroShimmer(height: 260),
          const SizedBox(height: 20),

          // أقسام اللوحة
          _buildSectionShimmer(),
          const SizedBox(height: AppSpacing.lg),
          _buildSectionShimmer(height: 280),
          const SizedBox(height: AppSpacing.lg),
          _buildSectionShimmer(height: 250),
          const SizedBox(height: AppSpacing.lg),
          _buildSectionShimmer(height: 200),
        ],
      ),
    );
  }

  Widget _shimmer(Widget child) {
    return child
        .animate(onPlay: (controller) => controller.repeat())
        .shimmer(duration: 1200.ms, color: _shimmerHighlight);
  }

  // === بلاطات الفترة ===
  Widget _buildTilesShimmer() {
    Widget tile({bool active = false}) {
      return Expanded(
        child: Container(
          height: 58,
          decoration: BoxDecoration(
            gradient: active
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.navyLight, AppColors.navy],
                  )
                : null,
            color: active ? null : AppColors.classicCard(isDark),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: active
                  ? AppColors.gold.withValues(alpha: 0.55)
                  : AppColors.classicBorder(isDark),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Container(
                height: 3,
                color: active ? AppColors.gold : Colors.transparent,
              ),
            ],
          ),
        ),
      );
    }

    return _shimmer(
      Column(
        children: [
          Row(
            children: [
              tile(),
              const SizedBox(width: AppSpacing.sm),
              tile(),
              const SizedBox(width: AppSpacing.sm),
              tile(active: true),
              const SizedBox(width: AppSpacing.sm),
              tile(),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              tile(),
              const SizedBox(width: AppSpacing.sm),
              tile(),
              const SizedBox(width: AppSpacing.sm),
              tile(),
              const SizedBox(width: AppSpacing.sm),
              const Expanded(child: SizedBox.shrink()),
            ],
          ),
        ],
      ),
    );
  }

  // === كارت البطل الكحلي ===
  Widget _buildHeroShimmer({double height = 200}) {
    return _shimmer(
      Container(
        height: height,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [AppColors.navyLight, AppColors.navy, AppColors.navyDark],
          ),
          borderRadius: BorderRadius.circular(AppRadius.xxl),
          border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _buildShimmerBox(36, 36, radius: 10, onNavy: true),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: _buildShimmerBox(120, 16, onNavy: true),
                    ),
                  ),
                  _buildShimmerBox(30, 16, radius: 10, onNavy: true),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              Center(child: _buildShimmerBox(130, 40, onNavy: true)),
              const SizedBox(height: 8),
              Center(child: _buildShimmerBox(90, 14, onNavy: true)),
              const Spacer(),
              Container(
                height: 3,
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Container(
                height: 50,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.30),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // === قسم عادي ===
  Widget _buildSectionShimmer({double height = 200}) {
    return _shimmer(
      Container(
        height: height,
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.classicBorder(isDark)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 3,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppColors.gold,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                _buildShimmerBox(36, 36, radius: 10),
                const SizedBox(width: 10),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _buildShimmerBox(140, 16),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            ...List.generate(4, (index) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    _buildShimmerBox(60, 12),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 8,
                        decoration: BoxDecoration(
                          color: AppColors.classicInner(isDark),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildShimmerBox(30, 12),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  // === صندوق شيمر واحد ===
  Widget _buildShimmerBox(
    double width,
    double height, {
    double radius = 6,
    bool onNavy = false,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: onNavy
            ? Colors.white.withValues(alpha: 0.16)
            : AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }

  // === لون لمعة الشيمر: ذهبي خفيف بهوية اللوحة ===
  Color get _shimmerHighlight => isDark
      ? AppColors.classicGoldChampagne.withValues(alpha: 0.14)
      : AppColors.gold.withValues(alpha: 0.20);
}
