import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../models/dashboard_model.dart';
import '../../../services/app_colors.dart';
import '../../../services/app_haptics.dart';
import '../../../services/design_tokens.dart';

/// شريط الفلاتر النشطة: شيبس بأسماء القيم الحقيقية من
/// [FilterLists] كما هي، وزر «مسح الكل» — بهوية الكحلي
/// والعاجي والذهبي المحدود، والخط يتبع الإعدادات.
class CrmFilterBar extends StatelessWidget {
  final FilterLists filterLists;
  final int? selectedEmployeeId;
  final int? selectedSourceId;
  final int? selectedStageId;
  final int? selectedAdTypeId;
  final VoidCallback onClear;
  final bool isDark;

  const CrmFilterBar({
    super.key,
    required this.filterLists,
    this.selectedEmployeeId,
    this.selectedSourceId,
    this.selectedStageId,
    this.selectedAdTypeId,
    required this.onClear,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final activeFilters = _getActiveFilters();

    if (activeFilters.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs,
      ),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.classicBorder(isDark)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.classicInner(isDark),
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                    border: Border.all(color: AppColors.classicBorder(isDark)),
                  ),
                  child: Icon(
                    Icons.tune_rounded,
                    color: AppColors.classicGold(isDark),
                    size: 18,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: activeFilters.map(_buildFilterChip).toList(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    AppHaptics.tap();
                    onClear();
                  },
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.classicError(isDark)
                          .withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: Border.all(
                        color: AppColors.classicError(isDark)
                            .withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.close_rounded,
                          color: AppColors.classicError(isDark),
                          size: 16,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'مسح الكل',
                          maxLines: 1,
                          style: TextStyle(
                            color: AppColors.classicError(isDark),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ).animate().fadeIn(duration: 300.ms).slideY(begin: -0.2, end: 0),
    );
  }

  // === شيبس فلتر نشط واحد ===
  Widget _buildFilterChip(_ActiveFilter filter) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.classicInner(isDark),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: filter.color.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(filter.icon, color: filter.color, size: 15),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                filter.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.classicText(isDark),
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // === جمع الفلاتر النشطة (نفس المنطق والأسماء حرفيًا) ===
  List<_ActiveFilter> _getActiveFilters() {
    final List<_ActiveFilter> filters = [];

    if (selectedEmployeeId != null) {
      final emp = filterLists.employees.firstWhere(
        (e) => e.employeeId == selectedEmployeeId,
        orElse: () => FilterEmployee(employeeId: 0, fullName: 'غير معروف'),
      );
      filters.add(
        _ActiveFilter(
          icon: Icons.person_rounded,
          label: emp.fullName,
          color: AppColors.classicSuccess(isDark),
        ),
      );
    }

    if (selectedSourceId != null) {
      final src = filterLists.sources.firstWhere(
        (e) => e.sourceId == selectedSourceId,
        orElse: () => FilterSource(sourceId: 0, name: 'غير معروف'),
      );
      filters.add(
        _ActiveFilter(
          icon: Icons.source_rounded,
          label: src.name,
          color: AppColors.classicInfo(isDark),
        ),
      );
    }

    if (selectedStageId != null) {
      final stg = filterLists.stages.firstWhere(
        (e) => e.stageId == selectedStageId,
        orElse: () => FilterStage(stageId: 0, name: 'غير معروف'),
      );
      filters.add(
        _ActiveFilter(
          icon: Icons.stairs_rounded,
          label: stg.name,
          color: AppColors.classicGold(isDark),
        ),
      );
    }

    if (selectedAdTypeId != null) {
      final adt = filterLists.adTypes.firstWhere(
        (e) => e.adTypeId == selectedAdTypeId,
        orElse: () => FilterAdType(adTypeId: 0, name: 'غير معروف'),
      );
      filters.add(
        _ActiveFilter(
          icon: Icons.campaign_rounded,
          label: adt.name,
          color: AppColors.classicWarning(isDark),
        ),
      );
    }

    return filters;
  }
}

// === Model داخلي للفلتر النشط ===
class _ActiveFilter {
  final IconData icon;
  final String label;
  final Color color;

  _ActiveFilter({required this.icon, required this.label, required this.color});
}
