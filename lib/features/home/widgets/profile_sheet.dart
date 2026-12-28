import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../providers/auth_provider.dart';
import '../../../screens/login_screen.dart';
import '../../../screens/settings_screen.dart';
import '../../../services/app_colors.dart';
import '../../../services/notification_service.dart';
import '../../../services/permission_service.dart';
import '../../../core/auth/session_service.dart';
import '../providers/home_provider.dart';
import 'profile_avatar.dart';

/// بطاقة الملف السريعة — تفتح بالضغط على صورة المستخدم في الترويسة
/// (اقتراح مُعتمد): بيانات المستخدم + أرقام اليوم السريعة +
/// ملفي + الإعدادات + تسجيل الخروج، بهوية «الكلاسي الهادئ».
class ProfileSheet extends StatelessWidget {
  final VoidCallback? onMyProfile;

  const ProfileSheet({super.key, this.onMyProfile});

  /// تعرض البطاقة كـ Bottom Sheet بزوايا الهوية.
  static Future<void> show(
    BuildContext context, {
    VoidCallback? onMyProfile,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // الـ Bottom Sheet يُبنى فوق الـ Navigator الجذري، خارج شجرة الصفحة،
    // لذلك نلتقط HomeProvider من سياق الاستدعاء ونعيد توفيره داخل البطاقة
    // وإلا رمى ProviderNotFoundException (الشاشة الحمراء).
    final home = context.read<HomeProvider>();
    return showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.classicCard(isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ChangeNotifierProvider<HomeProvider>.value(
        value: home,
        child: ProfileSheet(onMyProfile: onMyProfile),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = AuthProvider();
    final home = context.watch<HomeProvider>();
    final displayName =
        (auth.fullName != null && auth.fullName!.trim().isNotEmpty)
            ? auth.fullName!
            : (auth.username ?? 'المستخدم');

    final sales = home.summary['salesToday'];
    final salesText = sales is num
        ? NumberFormat.compact(locale: 'ar').format(sales)
        : '—';

    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // مقبض السحب
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.classicBorder(isDark),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 18),

              // الصورة + الاسم + الدور
              ProfileAvatar(
                initial: displayName.isNotEmpty
                    ? displayName.substring(0, 1).toUpperCase()
                    : 'U',
                size: 64,
                circle: true,
                goldRing: true,
              ),
              const SizedBox(height: 10),
              Text(
                displayName,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText(isDark),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                auth.role ?? '',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.classicText2(isDark),
                ),
              ),

              const SizedBox(height: 18),

              // أرقام اليوم السريعة
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.classicInner(isDark),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    _QuickStat(
                      label: 'مبيعات اليوم',
                      value: salesText,
                      isDark: isDark,
                      gold: true,
                    ),
                    _QuickStat(
                      label: 'تكليفات عاجلة',
                      value: '${home.urgentTasks.length}',
                      isDark: isDark,
                    ),
                    _QuickStat(
                      label: 'غير مقروء',
                      value: '${home.unreadCount}',
                      isDark: isDark,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // ملفي
              _SheetAction(
                icon: Icons.badge_outlined,
                label: 'ملفي',
                color: AppColors.classicText(isDark),
                isDark: isDark,
                onTap: () {
                  Navigator.pop(context);
                  onMyProfile?.call();
                },
              ),
              const SizedBox(height: 8),

              // الإعدادات
              _SheetAction(
                icon: Icons.settings_outlined,
                label: 'الإعدادات',
                color: AppColors.classicText(isDark),
                isDark: isDark,
                onTap: () {
                  Navigator.pop(context);
                  if (auth.userId == null) return;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SettingsScreen(
                        userId: auth.userId!,
                        username: auth.username ?? '',
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 8),

              // تسجيل الخروج
              _SheetAction(
                icon: Icons.logout_rounded,
                label: 'تسجيل الخروج',
                color: AppColors.classicError(isDark),
                isDark: isDark,
                onTap: () => _confirmLogout(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.classicCard(isDark),
        title: Text(
          'تسجيل الخروج',
          style: TextStyle(color: AppColors.classicText(isDark)),
        ),
        content: Text(
          'هل أنت متأكد من تسجيل الخروج؟',
          style: TextStyle(color: AppColors.classicText2(isDark)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'تسجيل الخروج',
              style: TextStyle(color: AppColors.classicError(isDark)),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    PermissionService().clear();
    AuthProvider().clear();
    NotificationService().stopPolling();
    await SessionService.instance.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('userId');
    await prefs.remove('username');
    await prefs.remove('fullName');

    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }
}

class _QuickStat extends StatelessWidget {
  final String label;
  final String value;
  final bool isDark;
  final bool gold;

  const _QuickStat({
    required this.label,
    required this.value,
    required this.isDark,
    this.gold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: gold
                  ? AppColors.classicGold(isDark)
                  : AppColors.classicText(isDark),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: AppColors.classicText2(isDark),
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool isDark;
  final VoidCallback onTap;

  const _SheetAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.classicBorder(isDark)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 10),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 14,
                color: AppColors.classicHint(isDark),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
