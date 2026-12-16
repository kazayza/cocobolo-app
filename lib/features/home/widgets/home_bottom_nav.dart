import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../services/app_colors.dart';
import '../../../../services/permission_service.dart';

/// عنصر وسيط في شريط التنقل السفلي
class HomeNavItem {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const HomeNavItem({
    required this.label,
    required this.icon,
    required this.onTap,
  });
}

/// شريط التنقل السفلي: «الموجز» أولًا و«المزيد» آخرًا ثابتان،
/// الخانتان الوسطيان حسب دور المستخدم، وزر «+» الأوسط لا يظهر
/// إلا لمن يملك أي صلاحية إنشاء.
class HomeBottomNav extends StatelessWidget {
  final VoidCallback onMore;
  final VoidCallback? onCreate;
  final List<HomeNavItem> middleItems;

  const HomeBottomNav({
    super.key,
    required this.onMore,
    required this.onCreate,
    required this.middleItems,
  });

  /// هل للمستخدم أي صلاحية إنشاء (تُظهر زر «+»)
  static bool hasAnyCreatePermission(PermissionService p) {
    return p.isAdmin ||
        p.canAdd(FormNames.leadsCrm) ||
        p.canAdd(FormNames.expensesAdd) ||
        p.canAdd(FormNames.partiesInvoices) ||
        p.canAdd(FormNames.priceRequests) ||
        p.canAdd(FormNames.partiesAdd);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // البنية: الموجز | وسيط ١ | + | وسيط ٢ | المزيد
    final middle = middleItems.take(2).toList();
    final brief = HomeNavItem(
      label: 'الموجز',
      icon: Icons.home_rounded,
      onTap: () {},
    );
    final more = HomeNavItem(
      label: 'المزيد',
      icon: Icons.grid_view_rounded,
      onTap: onMore,
    );
    final before = <HomeNavItem>[brief, if (middle.isNotEmpty) middle[0]];
    final after = <HomeNavItem>[if (middle.length > 1) middle[1], more];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        border: Border(
          top: BorderSide(color: AppColors.classicBorder(isDark)),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              for (final item in before)
                _NavCell(item: item, active: item.label == 'الموجز', isDark: isDark),
              // زر «+» الأوسط
              Expanded(
                child: Center(
                  child: onCreate == null
                      ? const SizedBox.shrink()
                      : GestureDetector(
                          onTap: () {
                            HapticFeedback.mediumImpact();
                            onCreate!();
                          },
                          child: Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              // ليس مملوءًا بالذهبي: العنصر الذهبي المملوء
                              // الوحيد في الشاشة هو زر بطاقة «أهم مهمة
                              // اليوم». هذا الزر سطح داخلي بحدّ شعري ذهبي
                              // وأيقونة ذهبية — يبقى بارزًا دون كسر القاعدة.
                              color: AppColors.classicInner(isDark),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.classicGold(isDark),
                                width: 1.2,
                              ),
                            ),
                            child: Icon(
                              Icons.add_rounded,
                              color: AppColors.classicGold(isDark),
                              size: 26,
                            ),
                          ),
                        ),
                ),
              ),
              for (final item in after)
                _NavCell(item: item, isDark: isDark),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavCell extends StatelessWidget {
  final HomeNavItem item;
  final bool active;
  final bool isDark;

  const _NavCell({
    required this.item,
    required this.isDark,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = active
        ? AppColors.classicGold(isDark)
        : AppColors.classicText2(isDark);

    return Expanded(
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          item.onTap();
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(item.icon, size: 22, color: color),
            const SizedBox(height: 3),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
