import 'package:flutter/material.dart';

import '../../../services/app_colors.dart';
import '../../../services/app_haptics.dart';
import '../../../services/permission_service.dart';
import '../models/home_quick_action.dart';
import 'section_header.dart';
import 'staggered_reveal.dart';

/// إجراءات سريعة — تظهر حسب صلاحيات الإضافة لكل شاشة
class QuickActionsRow extends StatelessWidget {
  final void Function(HomeQuickAction action) onAction;
  final VoidCallback? onMore;
  final int? employeeId;

  const QuickActionsRow({
    super.key,
    required this.onAction,
    this.onMore,
    this.employeeId,
  });

  @override
  Widget build(BuildContext context) {
    // التصميم المعتمد: أربعة أزرار كحد أقصى بترتيب ثابت —
    // عميل محتمل، عرض سعر، مصروف، تكليف — وكل زر يظهر فقط
    // إن ملك المستخدم صلاحيته، وما لا صلاحية له لا يترك فراغًا.
    const allowedOrder = [
      'add_lead',
      'add_quotation',
      'add_expense',
      'add_task',
    ];
    final available = HomeQuickAction.available(
      PermissionService(),
      employeeId: employeeId ?? PermissionService().employeeId,
    );
    final actions = [
      for (final key in allowedOrder)
        ...available.where((a) => a.action == key),
    ];
    if (actions.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'إجراءات سريعة'),
        const SizedBox(height: 12),
        Row(
          children: [
            for (var i = 0; i < actions.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: PressScale(
                  child: _QuickActionTile(
                  action: actions[i],
                  onTap: () {
                    AppHaptics.tap();
                    onAction(actions[i]);
                  },
                  ),
                ),
              ),
            ],
            if (onMore != null) ...[
              const SizedBox(width: 10),
              Expanded(
                child: PressScale(
                  child: _MoreTile(
                  onTap: () {
                    AppHaptics.tap();
                    onMore!();
                  },
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  final HomeQuickAction action;
  final VoidCallback onTap;

  const _QuickActionTile({
    required this.action,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  // الإجراء الأول مميّز: نهارًا تعبئة كحلية بأيقونة بيضاء،
                  // وليلًا سطح داخلي بحدّ شعري ذهبي وأيقونة ذهبية — فالدائرة
                  // الكحلية على الخلفية الكحلية الليلية كانت بلا تباين يُقرأ.
                  // الباقي دوائر فاتحة/مفرّغة بحدود رفيعة كما في التصميم.
                  color: isDark ? AppColors.classicInner(true) : AppColors.navy,
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.45),
                  ),
                ),
                child: Icon(
                  action.icon,
                  size: 23,
                  color: AppColors.goldLight,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                action.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 11.5,
                  color: AppColors.classicText(isDark),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


/// «المزيد» — يفتح القائمة الجانبية (وجهة حقيقية قائمة في التطبيق).
class _MoreTile extends StatelessWidget {
  final VoidCallback onTap;
  const _MoreTile({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.classicCard(isDark),
                  border: Border.all(color: AppColors.classicBorder(isDark)),
                ),
                child: Icon(
                  Icons.more_horiz_rounded,
                  size: 23,
                  color: AppColors.classicText(isDark),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'المزيد',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 11.5,
                  color: AppColors.classicText(isDark),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
