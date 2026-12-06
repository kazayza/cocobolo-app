import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../services/app_colors.dart';
import '../providers/home_provider.dart';

/// بطاقة «أهم مهمة اليوم» — أهم عنصر مستحق واحد فقط بترتيب الأولوية:
/// المتابعات المتأخرة، ثم التكليفات، ثم الاعتمادات.
/// زر الإجراء هو العنصر الوحيد المملوء بالذهبي في الشاشة كلها.
class TopTaskCard extends StatelessWidget {
  final VoidCallback onOpenFollowUps;
  final VoidCallback onOpenTasks;
  final VoidCallback onOpenApprovals;

  const TopTaskCard({
    super.key,
    required this.onOpenFollowUps,
    required this.onOpenTasks,
    required this.onOpenApprovals,
  });

  int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('${v ?? ''}') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<HomeProvider>();
    final summary = provider.summary;

    final overdue = _asInt(summary['followUpsOverdue']);
    final tasksToday = _asInt(summary['tasksToday']);
    final approvals = _asInt(summary['pendingApprovals']);

    // ترتيب الأولوية: متابعات متأخرة ← تكليفات ← اعتمادات
    final String title;
    final String subtitle;
    final String buttonLabel;
    final VoidCallback onAction;
    if (overdue > 0) {
      title = '$overdue متابعات متأخرة';
      subtitle = 'متابعات تجاوزت موعدها وتحتاج تدخلك الآن';
      buttonLabel = 'ابدأ المتابعات';
      onAction = onOpenFollowUps;
    } else if (tasksToday > 0) {
      title = '$tasksToday تكليفات لهذا اليوم';
      subtitle = 'تكليفات مسندة إليك تنتظر التنفيذ';
      buttonLabel = 'ابدأ التكليفات';
      onAction = onOpenTasks;
    } else if (approvals > 0) {
      title = '$approvals طلبات تحتاج اعتمادك';
      subtitle = 'طلبات إغلاق بالانتظار من مدير المبيعات';
      buttonLabel = 'راجع الاعتمادات';
      onAction = onOpenApprovals;
    } else {
      return const SizedBox.shrink();
    }

    // حلقة نسبة إنجاز مهام اليوم: من نسبة جاهزة في الملخص إن وُجدت،
    // وإلا نسبة تقريبية من عدد المهام العاجلة المنفذة.
    double percent = 0;
    final rawPercent = summary['tasksTodayPercent'];
    if (rawPercent is num) {
      percent = (rawPercent / 100).clamp(0.0, 1.0);
    } else {
      final urgent = provider.urgentTasks.length;
      final total = tasksToday + overdue;
      if (total > 0) {
        percent = ((total - urgent).clamp(0, total) / total).clamp(0.0, 1.0);
      }
    }
    final percentText = '${(percent * 100).round()}%';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.classicBorder(isDark)),
          boxShadow: [
            BoxShadow(
              color: AppColors.classicInk.withValues(alpha: isDark ? 0.3 : 0.06),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 3,
                        height: 14,
                        decoration: BoxDecoration(
                          color: AppColors.classicGold(isDark),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'أهم مهمة اليوم',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.classicGold(isDark),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: AppColors.classicText2(isDark),
                    ),
                  ),
                  const SizedBox(height: 14),
                  // الزر الذهبي الوحيد المملوء في الشاشة — بتدرّج اللوحة v2
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: onAction,
                      borderRadius: BorderRadius.circular(30),
                      child: Ink(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: AppColors.classicGoldGradient(isDark),
                          ),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              buttonLabel,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.classicInk,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.arrow_back_rounded,
                              size: 16,
                              color: AppColors.classicInk,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            // حلقة نسبة الإنجاز + سطر التوضيح — يسار البطاقة
            Column(
              children: [
                SizedBox(
                  width: 74,
                  height: 74,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: percent,
                        strokeWidth: 5,
                        backgroundColor:
                            AppColors.classicInner(isDark),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          AppColors.classicGold(isDark),
                        ),
                      ),
                      Text(
                        percentText,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.classicText(isDark),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'من شغل اليوم خلص',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: AppColors.classicText2(isDark),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
