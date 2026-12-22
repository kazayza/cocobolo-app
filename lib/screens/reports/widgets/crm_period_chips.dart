import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../services/app_colors.dart';
import '../../../services/app_haptics.dart';
import '../../../services/design_tokens.dart';

/// بلاطات الفترة هي الفلتر نفسه (كما في الصورة المعتمدة):
/// بلاطات متساوية العرض على صفّين، النشطة كحلية ممتلئة
/// بخط ذهبي سفلي، وغير النشطة بيضاء/داكنة بحدّ شعري.
/// القيم والترتيب كما هما حرفيًا، والخط يتبع الإعدادات.
class CrmPeriodChips extends StatelessWidget {
  final String selectedPeriod;
  final ValueChanged<String> onPeriodChanged;
  final VoidCallback onCustomDatePick;
  final String? dateFrom;
  final String? dateTo;
  final bool isDark;

  const CrmPeriodChips({
    super.key,
    required this.selectedPeriod,
    required this.onPeriodChanged,
    required this.onCustomDatePick,
    this.dateFrom,
    this.dateTo,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Column(
        children: [
          // الصف الأول: اليوم / الأسبوع / الشهر / 3 شهور
          Row(
            children: [
              _tile('اليوم', 'today', Icons.today_rounded),
              const SizedBox(width: AppSpacing.sm),
              _tile('الأسبوع', 'week', Icons.date_range_rounded),
              const SizedBox(width: AppSpacing.sm),
              _tile('الشهر', 'month', Icons.calendar_month_rounded),
              const SizedBox(width: AppSpacing.sm),
              _tile('3 شهور', '3months', Icons.calendar_today_rounded),
            ],
          ),
          const SizedBox(width: AppSpacing.sm),
          // الصف الثاني: 6 شهور / سنة / مخصص — بنفس عرض بلاطات
          // الصف الأول (الخانة الرابعة فارغة عمدًا للتساوي)
          Row(
            children: [
              _tile('6 شهور', '6months', Icons.calendar_view_month_rounded),
              const SizedBox(width: AppSpacing.sm),
              _tile('سنة', 'year', Icons.event_note_rounded),
              const SizedBox(width: AppSpacing.sm),
              _customTile(),
              const SizedBox(width: AppSpacing.sm),
              const Expanded(child: SizedBox.shrink()),
            ],
          ),

          // === عرض الفترة المختارة ===
          if (dateFrom != null && dateTo != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: AppColors.classicInner(isDark),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(
                  color: AppColors.gold.withValues(alpha: 0.45),
                ),
              ),
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 2,
                children: [
                  Icon(
                    Icons.date_range_rounded,
                    color: AppColors.classicGold(isDark),
                    size: 16,
                  ),
                  Text(
                    '${_formatDisplayDate(dateFrom!)} → '
                    '${_formatDisplayDate(dateTo!)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.classicGold(isDark),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '(${_calculateDays()} يوم)',
                    maxLines: 1,
                    style: TextStyle(
                      color: AppColors.classicText2(isDark),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ).animate().fadeIn(duration: 300.ms),
          ],
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }

  Widget _tile(String label, String period, IconData icon) {
    return Expanded(
      child: _tileBody(
        label: label,
        icon: icon,
        isSelected: selectedPeriod == period,
        onTap: () {
          AppHaptics.selection();
          onPeriodChanged(period);
        },
      ),
    );
  }

  Widget _customTile() {
    return Expanded(
      child: _tileBody(
        label: 'مخصص',
        icon: Icons.edit_calendar_rounded,
        isSelected: selectedPeriod == 'custom',
        onTap: () {
          AppHaptics.selection();
          onCustomDatePick();
        },
      ),
    );
  }

  Widget _tileBody({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final fg = isSelected
        ? const Color(0xFFF7F1E5)
        : AppColors.classicText2(isDark);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Container(
          decoration: BoxDecoration(
            gradient: isSelected
                ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.navyLight, AppColors.navy],
                  )
                : null,
            color: isSelected ? null : AppColors.classicCard(isDark),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: isSelected
                  ? AppColors.gold.withValues(alpha: 0.55)
                  : AppColors.classicBorder(isDark),
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: AppColors.navy.withValues(alpha: 0.28),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 9, 4, 7),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      size: 18,
                      color: isSelected ? AppColors.goldLight : fg,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: fg,
                        fontSize: 13,
                        fontWeight: isSelected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              // الخط الذهبي السفلي للبلاطة النشطة كما في الصورة
              Container(
                height: 3,
                color: isSelected ? AppColors.gold : Colors.transparent,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // === تنسيق التاريخ للعرض ===
  String _formatDisplayDate(String date) {
    try {
      final d = DateTime.parse(date);
      const months = [
        'يناير',
        'فبراير',
        'مارس',
        'أبريل',
        'مايو',
        'يونيو',
        'يوليو',
        'أغسطس',
        'سبتمبر',
        'أكتوبر',
        'نوفمبر',
        'ديسمبر',
      ];
      return '${d.day} ${months[d.month - 1]}';
    } catch (e) {
      return date;
    }
  }

  // === حساب عدد الأيام ===
  String _calculateDays() {
    try {
      final from = DateTime.parse(dateFrom!);
      final to = DateTime.parse(dateTo!);
      final diff = to.difference(from).inDays + 1;
      return '$diff';
    } catch (e) {
      return '0';
    }
  }
}
