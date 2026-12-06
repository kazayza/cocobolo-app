import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../services/app_colors.dart';
import '../providers/home_provider.dart';

/// «باقي المستحق عليك» — قائمة ببقية العناصر المستحقة بعد بطاقة
/// أهم مهمة اليوم: طلبات تحتاج اعتماد، تكليفات جديدة، تسجيل بصمة الحضور.
/// لا يوجد صف «أصناف قاربت على النفاد» — محذوف نهائيًا بقرار المالك.
class DueListSection extends StatelessWidget {
  final VoidCallback onOpenApprovals;
  final VoidCallback onOpenTasks;
  final VoidCallback onOpenAttendance;

  /// هل المستخدم مرتبط بموظف وله صلاحية البصمة (يُحسب في الشاشة الأم)
  final bool showAttendance;

  /// عدد العناصر الإضافية غير الظاهرة (يُعرض كـ «+ N يوم»)
  final int extraCount;

  const DueListSection({
    super.key,
    required this.onOpenApprovals,
    required this.onOpenTasks,
    required this.onOpenAttendance,
    this.showAttendance = false,
    this.extraCount = 0,
  });

  int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('${v ?? ''}') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final summary = context.watch<HomeProvider>().summary;

    final approvals = _asInt(summary['pendingApprovals']);
    final newTasks = _asInt(summary['tasksToday']);

    final rows = <Widget>[
      if (approvals > 0)
        _DueRow(
          icon: Icons.verified_outlined,
          title: 'طلبات تحتاج اعتماد',
          subtitle: 'طلبات إغلاق بالانتظار من مدير المبيعات',
          badgeCount: approvals,
          onTap: onOpenApprovals,
        ),
      if (newTasks > 0)
        _DueRow(
          icon: Icons.assignment_outlined,
          title: 'تكليفات جديدة',
          subtitle: 'تكليفات من مدير المبيعات تنتظر قراءتك',
          badgeCount: newTasks,
          onTap: onOpenTasks,
        ),
      if (showAttendance)
        _DueRow(
          icon: Icons.fingerprint_rounded,
          title: 'تسجيل بصمة الحضور',
          subtitle: 'لم تسجل حضورك بعد اليوم',
          onTap: onOpenAttendance,
        ),
    ];

    if (rows.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'باقي المستحق عليك',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText(isDark),
                ),
              ),
              const Spacer(),
              if (extraCount > 0)
                Text(
                  '+ $extraCount يوم',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.classicGold(isDark),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Column(children: rows),
          ),
        ],
      ),
    );
  }
}

class _DueRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final int badgeCount;
  final VoidCallback onTap;

  const _DueRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              // شارة العدد الحمراء الصغيرة (الأحمر للشارات فقط)
              if (badgeCount > 0)
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppColors.classicError,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$badgeCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      height: 1,
                    ),
                  ),
                )
              else
                Icon(icon, size: 22, color: AppColors.classicGold(isDark)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.classicText2(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_left_rounded,
                size: 20,
                color: AppColors.classicText2(isDark),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
