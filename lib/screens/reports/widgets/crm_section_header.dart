import 'package:flutter/material.dart';

import '../../../services/app_colors.dart';
import '../../../services/design_tokens.dart';

/// عنوان قسم لوحة CRM بهوية «الكلاسي الهادئ»: خط ذهبي شعري،
/// بلاطة أيقونة على سطح داخلي، عنوان كحلي/كريمي ووصف مقروء.
/// الخط يتبع إعدادات التطبيق دائمًا (لا عائلة مثبّتة هنا).
class CrmSectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color? iconColor;
  final String? subtitle;
  final Widget? trailing;
  final bool isDark;

  const CrmSectionHeader({
    super.key,
    required this.title,
    required this.icon,
    this.iconColor,
    this.subtitle,
    this.trailing,
    required this.isDark,
  });

  /// رفع الألوان الدلالية/الذهبية لدرجات تُقرأ في الوضعين.
  Color get _accent {
    final color = iconColor ?? AppColors.gold;
    if (color == AppColors.gold) return AppColors.classicGold(isDark);
    if (color == AppColors.error || color == AppColors.errorLight) {
      return AppColors.classicError(isDark);
    }
    if (color == AppColors.warning || color == AppColors.warningLight) {
      return AppColors.classicWarning(isDark);
    }
    if (color == AppColors.success || color == AppColors.successLight) {
      return AppColors.classicSuccess(isDark);
    }
    if (color == AppColors.info || color == AppColors.infoLight) {
      return AppColors.classicInfo(isDark);
    }
    return color;
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accent;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // الخط الذهبي الشعري — بصمة الهوية
          Container(
            width: 3,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.gold,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.classicInner(isDark),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.classicText(isDark),
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.classicText2(isDark),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: AppSpacing.sm),
            trailing!,
          ],
        ],
      ),
    );
  }
}
