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

    // قائمة مرقّمة تبدأ من ٢ (بطاقة «أهم مهمة اليوم» هي البند ١)
    final rows = <Widget>[
      if (approvals > 0)
        _DueRow(
          number: 2,
          icon: Icons.verified_outlined,
          title: 'طلبات تحتاج اعتماد',
          subtitle: 'طلبات إغلاق بالانتظار من مدير المبيعات',
          badgeCount: approvals,
          onTap: onOpenApprovals,
        ),
      if (newTasks > 0)
        _DueRow(
          number: 3,
          icon: Icons.assignment_outlined,
          title: 'تكليفات جديدة',
          subtitle: 'تكليفات من مدير المبيعات تنتظر قراءتك',
          badgeCount: newTasks,
          onTap: onOpenTasks,
        ),
      if (showAttendance)
        _DueRow(
          number: 4,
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
              Expanded(
                child: Text(
                  'باقي المستحق عليك',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.classicText(isDark),
                  ),
                ),
              ),
              if (extraCount > 0)
                Text(
                  '$extraCount+ بنود',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.classicGold(isDark),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // الصفوف داخل بطاقة بسطح وحدود كسائر أقسام الشاشة — كانت عائمة
          // على الخلفية مباشرة فبدت ناقصة بلا إطار يجمعها.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  rows[i],
                  if (i < rows.length - 1)
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: AppColors.classicBorder(isDark)
                          .withValues(alpha: 0.5),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DueRow extends StatelessWidget {
  final int number;
  final IconData icon;
  final String title;
  final String subtitle;
  final int badgeCount;
  final VoidCallback onTap;

  const _DueRow({
    required this.number,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badgeCount = 0,
  });

  static const List<String> _arabicDigits = [
    '٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩',
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          // حشوة أفقية أوسع وعمود رقم أعرض: الرقم كان ملتصقًا بحافة
          // الشاشة في اتجاه البداية ويبدو مقصوصًا في الوضعين.
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
          child: Row(
            children: [
              // رقم البند بالذهبي — تكملة لترقيم «أهم مهمة اليوم»
              SizedBox(
                width: 26,
                child: Text(
                  _arabicDigits[number],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.classicGold(isDark),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // أيقونة في إطار دائري
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.classicBorder(isDark)),
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: AppColors.classicText(isDark),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.classicText(isDark),
                            ),
                          ),
                        ),
                        if (badgeCount > 0) ...[
                          const SizedBox(width: 7),
                          // شارة العدد الحمراء الصغيرة (الأحمر للشارات فقط)
                          Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.classicError(isDark),
                              shape: BoxShape.circle,
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '$badgeCount',
                                maxLines: 1,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  height: 1,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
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
