import 'package:flutter/material.dart';

import '../../../../services/app_colors.dart';
import '../../../../services/app_haptics.dart';
import '../../../../services/permission_service.dart';
import 'staggered_reveal.dart';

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
          // الارتفاع يكبر قليلًا مع قياس الخط حتى لا تُقص التسمية
          height: 64 *
              MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.25),
          child: Row(
            children: [
              for (final item in before)
                _NavCell(item: item, active: item.label == 'الموجز', isDark: isDark),
              // زر «+» الأوسط
              Expanded(
                child: Center(
                  child: onCreate == null
                      ? const SizedBox.shrink()
                      : PressScale(
                          child: GestureDetector(
                          onTap: () {
                            AppHaptics.tap();
                            onCreate!();
                          },
                          child: Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              // زر إضافة ذهبي مملوء في المنتصف كما في
                              // الصورة المرجعية، بأيقونة كحلية.
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: AppColors.classicGoldGradient(isDark),
                              ),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.gold.withValues(alpha: 0.4),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.add_rounded,
                              color: AppColors.navy,
                              size: 28,
                            ),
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
    // النشط ذهبي على حبة ذهبية فاتحة، وغير النشط كحلي كما في المرجع
    final color = active
        ? AppColors.classicGold(isDark)
        : (isDark ? AppColors.classicText2(true) : AppColors.navy);

    return Expanded(
      child: InkWell(
        onTap: () {
          AppHaptics.tap();
          item.onTap();
        },
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: active
                  ? AppColors.gold.withValues(alpha: isDark ? 0.18 : 0.25)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                    fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
