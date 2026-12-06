import 'package:flutter/material.dart';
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

    // لون اللوجو حسب الوضع: ذهبي ليلًا، كحلي نهارًا (طلب المالك)
    final logoColor =
        isDark ? AppColors.classicGold(isDark) : AppColors.navy;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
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
          const SizedBox(width: 8),
          Text(
            'COCOBOLO',
            style: TextStyle(
              fontSize: 13,
              letterSpacing: 2.6,
              fontWeight: FontWeight.w800,
              color: logoColor,
            ),
          ),
          const Spacer(),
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
              color: AppColors.classicText(isDark),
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
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Icon(
              Icons.notifications_none_rounded,
              size: 21,
              color: AppColors.classicText(isDark),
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
