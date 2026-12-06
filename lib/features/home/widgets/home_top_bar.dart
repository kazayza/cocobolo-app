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

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Row(
        children: [
          // صورة المستخدم الفعلية (لا حرف أول)
          GestureDetector(
            onTap: onAvatarTap,
            child: ProfileAvatar(
              initial: displayName.isNotEmpty
                  ? displayName.substring(0, 1).toUpperCase()
                  : 'U',
              size: 42,
              circle: true,
              goldRing: true,
            ),
          ),
          const Spacer(),
          // لوجو البرنامج الحقيقي + الاسم بالإنجليزية فقط
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/images/logo.png',
                width: 26,
                height: 26,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Icon(
                  Icons.diamond_outlined,
                  size: 22,
                  color: AppColors.classicGold(isDark),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'COCOBOLO',
                style: TextStyle(
                  fontSize: 15,
                  letterSpacing: 1.6,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText(isDark),
                ),
              ),
            ],
          ),
          const Spacer(),
          // زر تبديل الوضع الليلي / النهاري
          IconButton(
            tooltip: 'تبديل المظهر',
            onPressed: () => ThemeService().toggleTheme(),
            icon: Icon(
              isDark
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
              size: 22,
              color: AppColors.classicText(isDark),
            ),
          ),
          // جرس الإشعارات بعدّاد غير المقروء
          Consumer<HomeProvider>(
            builder: (context, provider, _) {
              return _BellButton(
                count: provider.unreadCount,
                isDark: isDark,
                onPressed: onNotificationPressed,
              );
            },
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
        IconButton(
          onPressed: onPressed,
          icon: Icon(
            Icons.notifications_none_rounded,
            size: 24,
            color: AppColors.classicText(isDark),
          ),
        ),
        if (count > 0)
          Positioned(
            top: 6,
            left: 6,
            child: Container(
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              decoration: const BoxDecoration(
                color: AppColors.classicError,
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
