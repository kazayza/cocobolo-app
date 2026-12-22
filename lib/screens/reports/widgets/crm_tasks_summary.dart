import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:percent_indicator/circular_percent_indicator.dart';

import '../../../services/app_colors.dart';
import '../../../services/design_tokens.dart';
import '../../../widgets/design_kit.dart';
import '../../../models/dashboard_model.dart';
import 'crm_section_header.dart';

/// ملخص المهام — هوية كحلي #102139 / عاجي #F7F1E5 / ذهبي محدود
/// #C8A95E (AppColors.classic*). مؤشر إنجاز دائري كحلي/ذهبي وكل
/// الأرقام ظاهرة: إجمالي/مكتملة/معلقة/جارية/ملغاة/متأخرة/نسبة
/// الإنجاز/الأولويات/الأنواع. الخط من إعدادات المستخدم.
class CrmTasksSummary extends StatelessWidget {
  final TasksData tasks;
  final bool isDark;

  const CrmTasksSummary({super.key, required this.tasks, required this.isDark});

  bool get _dark => isDark;

  @override
  Widget build(BuildContext context) {
    final summary = tasks.summary;
    if (summary.totalTasks == 0) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        radius: AppRadius.lg,
        child: Column(
          children: [
            CrmSectionHeader(
              title: 'ملخص المهام',
              icon: Icons.task_alt_rounded,
              iconColor: AppColors.classicGold(_dark),
              subtitle: '${_group(summary.totalTasks)} مهمة',
              isDark: _dark,
            ),
            _hero(summary),
            const SizedBox(height: 12),
            _statusGrid(summary),
            const SizedBox(height: 12),
            _priorities(summary),
            if (tasks.byType.isNotEmpty) ...[
              const SizedBox(height: 12),
              _byType(summary),
            ],
          ],
        ),
      ),
    ).animate().fadeIn(duration: 500.ms, delay: 450.ms);
  }

  // === لوحة كحلية: دائرة الإنجاز + الإجمالي والمكتملة ===
  Widget _hero(TasksSummary summary) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: _dark
              ? [AppColors.classicDarkInner, AppColors.classicDarkBg]
              : [AppColors.navyLight, AppColors.navy],
        ),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: _dark ? 0.45 : 0.35),
        ),
      ),
      child: Row(
        children: [
          CircularPercentIndicator(
            radius: 52,
            lineWidth: 10,
            percent: (summary.completionRate / 100).clamp(0.0, 1.0),
            center: SizedBox(
              width: 78,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${summary.completionRate.toStringAsFixed(0)}%',
                      maxLines: 1,
                      style: const TextStyle(
                        color: AppColors.classicLightBg,
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                      ),
                    ),
                    const Text(
                      'إنجاز',
                      maxLines: 1,
                      style: TextStyle(
                        color: AppColors.classicGoldChampagne,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            progressColor: AppColors.gold,
            backgroundColor: Colors.white.withValues(alpha: 0.16),
            circularStrokeCap: CircularStrokeCap.round,
            animation: true,
            animationDuration: 1200,
            backgroundWidth: 6,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _heroStat(
                  Icons.assignment_rounded,
                  'إجمالي المهام',
                  _group(summary.totalTasks),
                ),
                const SizedBox(height: 14),
                _heroStat(
                  Icons.check_circle_rounded,
                  'مكتملة',
                  _group(summary.completed),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _heroStat(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: AppColors.classicGoldChampagne),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: AppColors.classicLightBg.withValues(alpha: 0.78),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    color: AppColors.classicLightBg,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // === الحالات: معلقة / جارية / ملغاة / متأخرة — كلها ظاهرة ===
  Widget _statusGrid(TasksSummary summary) {
    final cells = <_StatusCell>[
      _StatusCell(
        Icons.schedule_rounded,
        'معلقة',
        summary.pending,
        _dark ? AppColors.classicInfo(true) : AppColors.navy,
      ),
      _StatusCell(
        Icons.play_circle_rounded,
        'جارية',
        summary.inProgress,
        AppColors.classicGold(_dark),
      ),
      _StatusCell(
        Icons.cancel_rounded,
        'ملغاة',
        summary.cancelled,
        AppColors.classicHint(_dark),
      ),
      _StatusCell(
        Icons.warning_amber_rounded,
        'متأخرة',
        summary.overdue,
        AppColors.classicError(_dark),
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final cellWidth = (constraints.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: cells
              .map(
                (cell) => SizedBox(
                  width: cellWidth,
                  child: _statusCard(cell, summary.totalTasks),
                ),
              )
              .toList(),
        );
      },
    );
  }

  Widget _statusCard(_StatusCell cell, int total) {
    final factor = total > 0 ? (cell.count / total).clamp(0.0, 1.0) : 0.0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _dark ? AppColors.classicDarkCard : AppColors.classicLightCard,
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.classicBorder(_dark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(cell.icon, size: 18, color: cell.color),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  cell.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.classicText2(_dark),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              _group(cell.count),
              maxLines: 1,
              style: TextStyle(
                color: AppColors.classicText(_dark),
                fontSize: 20,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
          ),
          const SizedBox(height: 8),
          _bar(factor, cell.color),
        ],
      ),
    );
  }

  // === الأولويات ===
  Widget _priorities(TasksSummary summary) {
    final total = summary.totalTasks;
    return _panel(
      title: 'حسب الأولوية',
      icon: Icons.flag_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 9,
              child: Row(
                children: [
                  if (summary.highPriority > 0)
                    Expanded(
                      flex: summary.highPriority,
                      child: Container(color: AppColors.gold),
                    ),
                  if (summary.normalPriority > 0)
                    Expanded(
                      flex: summary.normalPriority,
                      child: Container(
                        color: _dark
                            ? AppColors.classicInfo(true)
                            : AppColors.navy,
                      ),
                    ),
                  if (summary.lowPriority > 0)
                    Expanded(
                      flex: summary.lowPriority,
                      child: Container(
                        color: AppColors.classicHint(_dark)
                            .withValues(alpha: 0.55),
                      ),
                    ),
                  if (summary.highPriority == 0 &&
                      summary.normalPriority == 0 &&
                      summary.lowPriority == 0)
                    Expanded(
                      child: Container(color: AppColors.classicInner(_dark)),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final cellWidth = (constraints.maxWidth - 16) / 3;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: cellWidth,
                    child: _priorityItem(
                      'عالية',
                      summary.highPriority,
                      total,
                      AppColors.classicGold(_dark),
                    ),
                  ),
                  SizedBox(
                    width: cellWidth,
                    child: _priorityItem(
                      'عادية',
                      summary.normalPriority,
                      total,
                      _dark ? AppColors.classicInfo(true) : AppColors.navy,
                    ),
                  ),
                  SizedBox(
                    width: cellWidth,
                    child: _priorityItem(
                      'منخفضة',
                      summary.lowPriority,
                      total,
                      AppColors.classicHint(_dark),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _priorityItem(String label, int count, int total, Color color) {
    final percentage = total > 0 ? (count / total * 100) : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.classicText2(_dark),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            '${_group(count)} (${percentage.toStringAsFixed(0)}%)',
            maxLines: 1,
            style: TextStyle(
              color: AppColors.classicText(_dark),
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  // === حسب النوع ===
  Widget _byType(TasksSummary summary) {
    return _panel(
      title: 'حسب النوع',
      icon: Icons.category_rounded,
      child: Column(
        children: tasks.byType.asMap().entries.map((entry) {
          final item = entry.value;
          final rate = item.total > 0 ? (item.completed / item.total) : 0.0;
          final complete = item.total > 0 && item.completed >= item.total;
          final color = complete
              ? AppColors.classicGold(_dark)
              : (_dark ? AppColors.classicInfo(true) : AppColors.navy);
          return Padding(
            padding: EdgeInsets.only(
              bottom: entry.key == tasks.byType.length - 1 ? 0 : 12,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        style: TextStyle(
                          color: AppColors.classicText(_dark),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${_group(item.completed)}/${_group(item.total)}',
                      style: TextStyle(
                        color: color,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _bar(rate.clamp(0.0, 1.0), color),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _panel({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.classicInner(_dark)
            .withValues(alpha: _dark ? 0.5 : 0.6),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(_dark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.classicGold(_dark)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: AppColors.classicText(_dark),
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _bar(double factor, Color color) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: Stack(
        children: [
          Container(height: 8, color: AppColors.classicInner(_dark)),
          FractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: factor == 0 ? 0.0 : factor.clamp(0.03, 1.0),
            child: Container(
              height: 8,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _group(int value) {
    final negative = value < 0;
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return '${negative ? '-' : ''}$buffer';
  }
}

class _StatusCell {
  final IconData icon;
  final String label;
  final int count;
  final Color color;

  const _StatusCell(this.icon, this.label, this.count, this.color);
}
