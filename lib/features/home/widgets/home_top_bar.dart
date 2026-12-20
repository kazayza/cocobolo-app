import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../providers/auth_provider.dart';
import '../../../../services/app_colors.dart';
import '../../../../services/theme_service.dart';
import '../providers/home_provider.dart';
import 'profile_avatar.dart';

/// الترويسة العلوية للتصميم «الكلاسي الهادئ»:
/// صورة المستخدم الفعلية + لوجو البرنامج الحقيقي واسمه +
/// جرس الإشعارات بعدّاد غير المقروء.
class HomeTopBar extends StatelessWidget {
  final VoidCallback onNotificationPressed;
  final VoidCallback onAvatarTap;

  const HomeTopBar({
    super.key,
    required this.onNotificationPressed,
    required this.onAvatarTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = AuthProvider();
    final displayName =
        (auth.fullName != null && auth.fullName!.trim().isNotEmpty)
            ? auth.fullName!
            : (auth.username ?? 'المستخدم');

    // هيدر كحلي: اللوجو وبجواره ترحيب المستخدم وتحته التاريخ
    // (ملاحظة المالك: حذف كلمة COCOBOLO وتكرار الصورة لتوفير مساحة).
    const logoColor = AppColors.goldLight;
    const weekdays = [
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    final now = DateTime.now();
    final dateText =
        '${weekdays[now.weekday - 1]} ${DateFormat('d MMMM y', 'ar').format(now)}';

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.centerStart,
          end: AlignmentDirectional.centerEnd,
          colors: [AppColors.navy, AppColors.navyLight],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Row(
        children: [
          // لوجو البرنامج بلا إطار دائري + الاسم بالإنجليزية فقط — أقصى اليمين
          ColorFiltered(
            colorFilter: ColorFilter.mode(logoColor, BlendMode.srcIn),
            child: Image.asset(
              'assets/images/logo.png',
              width: 34,
              height: 34,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Text(
                'B',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: logoColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'مرحباً $displayName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.lightBackground,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  dateText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: logoColor,
                  ),
                ),
              ],
            ),
          ),
          // جرس الإشعارات بعدّاد غير المقروء، ثم صورة المستخدم الفعلية
          Consumer<HomeProvider>(
            builder: (context, provider, _) {
              return _BellButton(
                count: provider.unreadCount,
                isDark: isDark,
                onPressed: onNotificationPressed,
              );
            },
          ),
          // زر تبديل الوضع الليلي / النهاري — إضافة المالك، بجوار الجرس
          IconButton(
            tooltip: 'تبديل المظهر',
            onPressed: () => ThemeService().toggleTheme(),
            icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              size: 22,
              color: AppColors.lightBackground,
            ),
          ),
          GestureDetector(
            onTap: onAvatarTap,
            child: ProfileAvatar(
              initial: displayName.isNotEmpty
                  ? displayName.substring(0, 1).toUpperCase()
                  : 'U',
              size: 52,
              circle: true,
              goldRing: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _BellButton extends StatelessWidget {
  final int count;
  final bool isDark;
  final VoidCallback onPressed;

  const _BellButton({
    required this.count,
    required this.isDark,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.08),
              border: Border.all(
                color: AppColors.gold.withValues(alpha: 0.55),
              ),
            ),
            child: const Icon(
              Icons.notifications_none_rounded,
              size: 21,
              color: AppColors.lightBackground,
            ),
          ),
        ),
        if (count > 0)
          Positioned(
            top: -2,
            left: -2,
            child: Container(
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
              decoration: BoxDecoration(
                color: AppColors.classicError(isDark),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  count > 99 ? '99+' : '$count',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
