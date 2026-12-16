import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../services/app_colors.dart';
import '../../../services/permission_service.dart';
import '../models/home_quick_action.dart';
import 'section_header.dart';

/// إجراءات سريعة — تظهر حسب صلاحيات الإضافة لكل شاشة
class QuickActionsRow extends StatelessWidget {
  final void Function(HomeQuickAction action) onAction;
  final int? employeeId;

  const QuickActionsRow({
    super.key,
    required this.onAction,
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
        const SectionHeader(title: 'إجراء سريع'),
        const SizedBox(height: 12),
        Row(
          children: [
            for (var i = 0; i < actions.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(
                child: _QuickActionTile(
                  action: actions[i],
                  isPrimary: i == 0,
                  onTap: () {
                    HapticFeedback.mediumImpact();
                    onAction(actions[i]);
                  },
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
  final bool isPrimary;
  final VoidCallback onTap;

  const _QuickActionTile({
    required this.action,
    required this.isPrimary,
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
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  // الإجراء الأول مميّز: نهارًا تعبئة كحلية بأيقونة بيضاء،
                  // وليلًا سطح داخلي بحدّ شعري ذهبي وأيقونة ذهبية — فالدائرة
                  // الكحلية على الخلفية الكحلية الليلية كانت بلا تباين يُقرأ.
                  // الباقي دوائر فاتحة/مفرّغة بحدود رفيعة كما في التصميم.
                  color: isPrimary
                      ? (isDark
                          ? AppColors.classicInner(true)
                          : AppColors.navy)
                      : (isDark
                          ? Colors.transparent
                          : AppColors.classicCard(false)),
                  border: isPrimary
                      ? (isDark
                          ? Border.all(color: AppColors.classicBorder(true))
                          : null)
                      : Border.all(color: AppColors.classicBorder(isDark)),
                ),
                child: Icon(
                  action.icon,
                  size: 20,
                  color: isPrimary
                      ? (isDark
                          ? AppColors.classicGold(true)
                          : Colors.white)
                      : AppColors.classicText(isDark),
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
