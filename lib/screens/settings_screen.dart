import 'package:flutter/material.dart';
import '../widgets/app_snackbar.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:image_picker/image_picker.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/home/widgets/home_accent.dart';
import '../features/home/widgets/profile_avatar.dart';
import '../services/notification_service.dart';
import '../services/permission_service.dart';
import '../core/auth/session_service.dart';
import '../providers/auth_provider.dart';
import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/design_tokens.dart';
import '../services/profile_avatar_service.dart';
import '../services/theme_service.dart';
import '../widgets/design_kit.dart';
import '../services/update_service.dart';
import 'change_password_screen.dart';
import 'login_screen.dart';

import '../widgets/app_drawer.dart';

/// حبر أيقونات/أقسام الإعدادات: الألوان الممررة (كحلي/ذهبي غامق)
/// شبه غير مرئية على الأسطح الداكنة، فتُرفع داكنًا فقط لدرجات
/// الخطة الفاتحة؛ الفاتح يبقى كما هو تمامًا.
Color _settingsInk(Color color, bool isDark) {
  if (!isDark) return color;
  if (color == HomeAccent.navy) return AppColors.darkTextSecondary;
  if (color == HomeAccent.goldDark) return AppColors.goldLight;
  if (color == Colors.red) return AppColors.classicError(true);
  return color;
}
/// ─────────────────────────────────────────────────────────────
///  الإعدادات — إعادة تصميم بهوية COCOBOLO (Navy × Gold)
///  - Theme-aware بالكامل (نهاري / ليلي)
///  - ترويسة متدرجة + بطاقة ملف شخصي + أقسام ملونة
/// ─────────────────────────────────────────────────────────────
class SettingsScreen extends StatefulWidget {
  final int userId;
  final String username;
  final String? fullName;

  const SettingsScreen({
    Key? key,
    required this.userId,
    required this.username,
    this.fullName,
  }) : super(key: key);

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _notificationsEnabled = true;
  late bool _darkMode = ThemeService().isDarkMode;
  String _appVersion = '';
  String _buildNumber = '';

  @override
  void initState() {
    super.initState();
    _loadAppVersion();
    // تحميل الصورة الشخصية المحفوظة عند فتح الإعدادات
    ProfileAvatarService().load();
  }

  Future<void> _loadAppVersion() async {
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      setState(() {
        _appVersion = packageInfo.version;
        _buildNumber = packageInfo.buildNumber;
      });
    } catch (e) {
      debugPrint('Error loading app version: $e');
    }
  }

  String _getInitials() {
    final name = widget.fullName ?? widget.username;
    if (name.isEmpty) return 'م';
    final parts = name.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name[0].toUpperCase();
  }

  String _getRoleTitle() {
    final role = PermissionService().role?.toLowerCase();
    switch (role) {
      case 'admin':
        return 'المدير العام';
      case 'salesmanager':
        return 'مدير المبيعات';
      case 'sales':
        return 'موظف مبيعات';
      case 'accountmanager':
        return 'مدير الحسابات';
      case 'account':
        return 'موظف حسابات';
      case 'warehouse':
        return 'أمين المخزن';
      case 'cashier':
        return 'أمين الخزينة';
      default:
        return 'مستخدم';
    }
  }

  Color _getRoleColor() =>
      Theme.of(context).brightness == Brightness.dark
          ? AppColors.goldLight
          : HomeAccent.goldDark;

  void _showLogoutDialog() {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.classicError(isDark).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.logout_rounded,
                color: AppColors.classicError(isDark),
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'تسجيل الخروج',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'هل تريد تسجيل الخروج من التطبيق؟',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'إلغاء',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _logout();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'خروج',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _logout() async {
    PermissionService().clear();
    AuthProvider().clear();
    NotificationService().stopPolling();
    await SessionService.instance.clear();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('userId');
    await prefs.remove('username');
    await prefs.remove('fullName');

    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      drawer: buildAppDrawer(currentRoute: 'settings'),
      body: CustomScrollView(
        slivers: [
          // ── الترويسة المتدرجة ──────────────────────────
          SliverAppBar( leading: const AppDrawerMenuButton(),
            actions: const [
              Padding(
                padding: EdgeInsetsDirectional.only(end: 16),
                child: Icon(Icons.settings_rounded, color: Colors.white, size: 20),
              ),
            ],
            expandedHeight: 72,
            pinned: true,
            backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
            foregroundColor: isDark ? Colors.white : HomeAccent.navy,
            elevation: 0,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: isDark
                        ? const [
                            HomeAccent.navyDark,
                            HomeAccent.navy,
                            HomeAccent.navyLight,
                          ]
                        : const [
                            HomeAccent.navy,
                            HomeAccent.navyLight,
                            AppPalette.navyDeep,
                          ],
                  ),
                ),
                child: const Center(
                  child: Text(
                    'الإعدادات',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // ── بطاقة الملف الشخصي ──────────────────
                  _buildProfileCard(),

                  const SizedBox(height: 20),

                  // ── إعدادات التطبيق ─────────────────────
                  _buildSection(
                    title: 'إعدادات التطبيق',
                    icon: Icons.settings_rounded,
                    color: HomeAccent.navy,
                    children: [
                      _buildNavigationTile(
                        icon: Icons.person_rounded,
                        title: 'الصورة الشخصية',
                        color: HomeAccent.navy,
                        onTap: _showAvatarSheet,
                      ),
                      _buildSwitchTile(
                        icon: Icons.notifications_rounded,
                        title: 'الإشعارات',
                        subtitle: 'تفعيل/إيقاف الإشعارات',
                        value: _notificationsEnabled,
                        color: HomeAccent.goldDark,
                        onChanged: (value) =>
                            setState(() => _notificationsEnabled = value),
                      ),
                      _buildSwitchTile(
                        icon: Icons.dark_mode_rounded,
                        title: 'الوضع الليلي',
                        subtitle: 'تبديل بين الوضع الليلي والنهاري',
                        value: _darkMode,
                        color: HomeAccent.navy,
                        onChanged: (value) {
                          setState(() => _darkMode = value);
                          ThemeService().setDarkMode(value);
                        },
                      ),
                      _buildSwitchTile(
                        icon: Icons.vibration_rounded,
                        title: 'الاهتزاز عند اللمس',
                        subtitle: 'اهتزاز خفيف عند الضغط على الأزرار',
                        value: AppHaptics.enabled,
                        color: HomeAccent.goldDark,
                        onChanged: (value) {
                          AppHaptics.setEnabled(value);
                          setState(() {});
                        },
                      ),
                      _buildNavigationTile(
                        icon: Icons.lock_rounded,
                        title: 'تغيير كلمة المرور',
                        color: HomeAccent.goldDark,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => ChangePasswordScreen(
                                userId: widget.userId,
                                username: widget.username,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // ── الخط: النوع والحجم ───────────────────
                  _buildFontSection(),

                  const SizedBox(height: 20),

                  // ── معلومات ─────────────────────────────
                  _buildSection(
                    title: 'معلومات التطبيق',
                    icon: Icons.info_rounded,
                    color: HomeAccent.navy,
                    children: [
                      _buildNavigationTile(
                        icon: Icons.description_rounded,
                        title: 'سياسة الخصوصية',
                        color: HomeAccent.navy,
                        onTap: () => _showPrivacyPolicyDialog(),
                      ),
                      _buildNavigationTile(
                        icon: Icons.help_rounded,
                        title: 'المساعدة والدعم',
                        color: HomeAccent.goldDark,
                        onTap: () => _showHelpDialog(),
                      ),
                      _buildNavigationTile(
                        icon: Icons.info_rounded,
                        title: 'عن التطبيق',
                        color: HomeAccent.goldDark,
                        onTap: () => _showAboutDialog(),
                      ),
                      _buildNavigationTile(
                        icon: Icons.system_update_rounded,
                        title: 'التحقق من التحديثات',
                        color: HomeAccent.navy,
                        onTap: _checkForUpdates,
                      ),
                    ],
                  ),

                  const SizedBox(height: 28),

                  // ── زر تسجيل الخروج ─────────────────────
                  _buildLogoutButton(),

                  const SizedBox(height: 28),

                  // ── معلومات الإصدار ─────────────────────
                  _buildVersionInfo(),

                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // بطاقة الملف الشخصي
  // ═══════════════════════════════════════════════════════════

  Widget _buildProfileCard() {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final roleColor = _getRoleColor();
    final displayName = widget.fullName ?? widget.username;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: HomeAccent.gold.withValues(alpha: isDark ? 0.35 : 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: HomeAccent.gold.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          // أفاتار (صورة المستخدم أو الحرف) بحلقة ذهبية
          ProfileAvatar(initial: _getInitials(), size: 56, goldRing: true),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName.isEmpty ? 'المستخدم' : displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: roleColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: roleColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: roleColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _getRoleTitle(),
                        style: TextStyle(
                          color: roleColor,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 850.ms).slideY(begin: 0.12, end: 0, duration: 850.ms, curve: Curves.easeOutCubic).scale(begin: const Offset(0.95, 0.95), end: const Offset(1, 1), duration: 850.ms, curve: Curves.easeOutCubic);
  }

  // ═══════════════════════════════════════════════════════════
  // القسم
  // ═══════════════════════════════════════════════════════════

  Widget _buildSection({
    required String title,
    required IconData icon,
    required Color color,
    required List<Widget> children,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final ink = _settingsInk(
      color,
      Theme.of(context).brightness == Brightness.dark,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ترويسة القسم
        Row(
          children: [
            Container(
              width: 4,
              height: 18,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [ink, ink.withValues(alpha: 0.4)],
                ),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 8),
            Icon(icon, size: 17, color: ink),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // البطاقات
        Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    indent: 60,
                    color: scheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                children[i],
              ],
            ],
          ),
        ),
      ],
    ).animate().fadeIn(duration: 850.ms, delay: 150.ms).slideY(begin: 0.12, end: 0, duration: 850.ms, delay: 150.ms, curve: Curves.easeOutCubic).scale(begin: const Offset(0.95, 0.95), end: const Offset(1, 1), duration: 850.ms, delay: 150.ms, curve: Curves.easeOutCubic);
  }

  // ═══════════════════════════════════════════════════════════
  // البلاطات
  // ═══════════════════════════════════════════════════════════

  // ═══════════════════════════════════════════════════════════
  // قسم الخط — نوع الخط وحجمه (يُحفظ في ThemeService ويُطبق فورًا
  // على التطبيق كله عبر main.dart). مبني بمكوّنات نظام التصميم.
  // ═══════════════════════════════════════════════════════════
  Widget _buildFontSection() {
    final themeService = ThemeService();
    final theme = Theme.of(context);
    final outline =
        theme.colorScheme.outlineVariant.withValues(alpha: 0.5);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSectionHeader(
            title: 'تخصيص المظهر',
            subtitle: 'الخط والحجم والوضع الفاتح أو الداكن',
            icon: Icons.text_fields_rounded,
          ),
          const SizedBox(height: AppSpacing.lg),

          // ── نوع الخط: كل خيار معروض بخطه نفسه ──
          Text('نوع الخط', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          for (final option in ThemeService.fontOptions) ...[
            Builder(builder: (context) {
              final selected = themeService.fontFamily == option.family;
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: InkWell(
                  borderRadius: AppRadius.all(AppRadius.md),
                  onTap: () async {
                    AppHaptics.selection();
                    await ThemeService().setFontFamily(option.family);
                    if (mounted) setState(() {});
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.md,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: AppRadius.all(AppRadius.md),
                      border: Border.all(
                        color: selected ? AppColors.gold : outline,
                        width: selected ? 2 : 1,
                      ),
                      color: selected
                          ? AppColors.gold.withValues(alpha: 0.08)
                          : null,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            option.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextTheme.style(
                              option.family,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Flexible(
                          child: Text(
                          'نص تجريبي 123',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextTheme.style(
                            option.family,
                            fontSize: 13,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          color: selected
                              ? AppColors.gold
                              : theme.colorScheme.outline,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],

          const SizedBox(height: AppSpacing.sm),

          // ── حجم الخط: ثلاث درجات، نص كل درجة بحجمها الفعلي ──
          Text('حجم الخط', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              for (var i = 0; i < ThemeService.fontScaleOptions.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Builder(builder: (context) {
                    final option = ThemeService.fontScaleOptions[i];
                    final selected = themeService.fontScaleIndex == i;
                    return InkWell(
                      borderRadius: AppRadius.all(AppRadius.md),
                      onTap: () async {
                        AppHaptics.selection();
                        await ThemeService().setFontScaleIndex(i);
                        if (mounted) setState(() {});
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.md,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: AppRadius.all(AppRadius.md),
                          border: Border.all(
                            color: selected ? AppColors.gold : outline,
                            width: selected ? 2 : 1,
                          ),
                          color: selected
                              ? AppColors.gold.withValues(alpha: 0.08)
                              : null,
                        ),
                        child: Text(
                          option.name,
                          style: TextStyle(
                            fontSize: 14 * option.factor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ],
          ),

          const SizedBox(height: AppSpacing.lg),

          // ── معاينة حية للخط المختار كما في المرجع ──
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.10),
              borderRadius: AppRadius.all(AppRadius.md),
              border: Border.all(
                color: AppColors.gold.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              children: [
                Text(
                  'معاينة الخط',
                  style: AppTextTheme.style(
                    themeService.fontFamily,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'هذا هو النص التجريبي لتوضيح شكل الخط المختار',
                  textAlign: TextAlign.center,
                  style: AppTextTheme.style(
                    themeService.fontFamily,
                    fontSize: 13 * themeService.fontScale,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.lg),

          // ── اختيار فاتح / داكن كما في المرجع ──
          Text('المظهر', style: theme.textTheme.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _buildThemeChoice(
                  label: 'فاتح',
                  icon: Icons.light_mode_rounded,
                  selected: !_darkMode,
                  onTap: () {
                    AppHaptics.selection();
                    setState(() => _darkMode = false);
                    ThemeService().setDarkMode(false);
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _buildThemeChoice(
                  label: 'داكن',
                  icon: Icons.dark_mode_rounded,
                  selected: _darkMode,
                  onTap: () {
                    AppHaptics.selection();
                    setState(() => _darkMode = true);
                    ThemeService().setDarkMode(true);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    ).animate().fadeIn(duration: 850.ms, delay: 300.ms).slideY(begin: 0.12, end: 0, duration: 850.ms, delay: 300.ms, curve: Curves.easeOutCubic).scale(begin: const Offset(0.95, 0.95), end: const Offset(1, 1), duration: 850.ms, delay: 300.ms, curve: Curves.easeOutCubic);
  }

  Widget _buildThemeChoice({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final outline =
        Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.5);
    return InkWell(
      borderRadius: AppRadius.all(AppRadius.md),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        decoration: BoxDecoration(
          borderRadius: AppRadius.all(AppRadius.md),
          border: Border.all(
            color: selected ? AppColors.gold : outline,
            width: selected ? 2 : 1,
          ),
          color: selected ? AppColors.gold.withValues(alpha: 0.16) : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected
                  ? AppColors.classicGold(
                      Theme.of(context).brightness == Brightness.dark,
                    )
                  : null,
            ),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSwitchTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required Color color,
    required ValueChanged<bool> onChanged,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final ink = _settingsInk(
      color,
      Theme.of(context).brightness == Brightness.dark,
    );

    return SwitchListTile(
      value: value,
      onChanged: (v) {
        AppHaptics.selection();
        onChanged(v);
      },
      activeTrackColor: ink.withValues(alpha: 0.6),
      secondary: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: ink, size: 20),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: scheme.onSurface,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11.5),
      ),
    );
  }

  Widget _buildNavigationTile({
    required IconData icon,
    required String title,
    required Color color,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final ink = _settingsInk(
      color,
      Theme.of(context).brightness == Brightness.dark,
    );

    return ListTile(
      onTap: () {
        AppHaptics.tap();
        onTap();
      },
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: ink.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: ink, size: 20),
      ),
      title: Text(
        title,
        style: TextStyle(
          color: scheme.onSurface,
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      trailing: Icon(
        Directionality.of(context) == TextDirection.rtl
            ? Icons.chevron_left_rounded
            : Icons.chevron_right_rounded,
        size: 20,
        color: scheme.onSurfaceVariant,
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // زر الخروج + معلومات الإصدار
  // ═══════════════════════════════════════════════════════════

  Widget _buildLogoutButton() {
    final ink = AppColors.classicError(
      Theme.of(context).brightness == Brightness.dark,
    );

    return Material(
      color: ink.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () {
          AppHaptics.tap();
          _showLogoutDialog();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ink.withValues(alpha: 0.30)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.logout_rounded, color: ink, size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                'تسجيل الخروج',
                maxLines: 1,
                style: TextStyle(
                  color: ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVersionInfo() {
    final scheme = Theme.of(context).colorScheme;

    return Column(
      children: [
        Text(
          'COCOBOLO',
          style: TextStyle(
            color: HomeAccent.gold,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _appVersion.isNotEmpty
              ? 'الإصدار $_appVersion${_buildNumber.isNotEmpty ? ' ($_buildNumber)' : ''}'
              : 'جاري تحميل الإصدار...',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
        ),
        const SizedBox(height: 6),
        Text(
          '© ${DateTime.now().year} COCOBOLO - جميع الحقوق محفوظة',
          style: TextStyle(
            color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 10),
        // توقيع المصمم
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: HomeAccent.gold.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: HomeAccent.gold.withValues(alpha: 0.2)),
          ),
          child: Text(
            'تصميم وتطوير: أحمد الرفاعى',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  // ═══════════════════════════════════════════════════════════
  // الصورة الشخصية
  // ═══════════════════════════════════════════════════════════

  void _showAvatarSheet() {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final avatarService = ProfileAvatarService();

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'الصورة الشخصية',
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'تظهر في الشاشة الرئيسية والقائمة الجانبية',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  // معاينة
                  ProfileAvatar(
                    initial: _getInitials(),
                    size: 64,
                    goldRing: true,
                  ),
                  const SizedBox(width: 16),
                  // المعرض
                  Expanded(
                    child: _AvatarAction(
                      icon: Icons.photo_library_rounded,
                      label: 'من المعرض',
                      color: HomeAccent.navy,
                      onTap: () {
                        Navigator.pop(context);
                        _pickAndSave(avatarService, ImageSource.gallery);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  // الكاميرا
                  Expanded(
                    child: _AvatarAction(
                      icon: Icons.photo_camera_rounded,
                      label: 'كاميرا',
                      color: HomeAccent.navy,
                      onTap: () {
                        Navigator.pop(context);
                        _pickAndSave(avatarService, ImageSource.camera);
                      },
                    ),
                  ),
                ],
              ),
              if (avatarService.imagePath != null) ...[
                const SizedBox(height: 12),
                // إزالة
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      avatarService.remove();
                    },
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.classicError(isDark),
                      size: 20,
                    ),
                    label: Text(
                      'إزالة الصورة',
                      style: TextStyle(
                        color: AppColors.classicError(isDark),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// اختيار الصورة + حفظها + رسالة تأكيد
  Future<void> _pickAndSave(
    ProfileAvatarService avatarService,
    ImageSource source,
  ) async {
    final path = await avatarService.pickAndSave(source);
    if (!mounted) return;

    if (path != null) {
      AppSnackbar.show(context, '✅ تم حفظ الصورة الشخصية');
    }
  }

  // ═══════════════════════════════════════════════════════════
  // سياسة الخصوصية
  // ═══════════════════════════════════════════════════════════

  void _showPrivacyPolicyDialog() {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _settingsInk(HomeAccent.navy, isDark)
                    .withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.privacy_tip_rounded,
                color: _settingsInk(HomeAccent.navy, isDark),
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'سياسة الخصوصية',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ConstrainedBox(
            // سقف نسبي حتى لا يتجاوز الحوار شاشة قصيرة/أفقية
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.55,
            ),
            child: ListView(
            children: [
              _PrivacySection(
                title: '1. البيانات التي نجمعها',
                body:
                    'يقوم تطبيق COCOBOLO بجمع البيانات اللازمة فقط لتشغيل النظام: '
                    'بيانات الحساب (الاسم، اسم المستخدم، البريد الإلكتروني)، '
                    'بيانات العملاء والمبيعات والمصروفات المرتبطة بدورك الوظيفي، '
                    'وتسجيلات الحضور والانصراف الخاصة بك.',
                scheme: scheme,
              ),
              _PrivacySection(
                title: '2. كيفية استخدام البيانات',
                body:
                    'تُستخدم البيانات حصراً لأغراض تشغيل النظام وتقديم الخدمة: '
                    'إدارة علاقات العملاء (CRM)، متابعة المبيعات، إعداد التقارير، '
                    'وإشعارات العمل. لا تُستخدم بياناتك لأي غرض تسويقي خارجي.',
                scheme: scheme,
              ),
              _PrivacySection(
                title: '3. حماية البيانات',
                body:
                    'نستخدم إجراءات أمنية متوافقة مع المعايير لحماية بياناتك: '
                    'تشفير كلمات المرور (bcrypt)، وضوابط وصول صارمة حسب الصلاحيات، '
                    'وتسجيل نشاط النظام للمراجعة. يبقى وصولك للبيانات محدوداً '
                    'بصلاحياتك المعتمدة من الإدارة.',
                scheme: scheme,
              ),
              _PrivacySection(
                title: '4. مشاركة البيانات',
                body:
                    'لا نبيع بياناتك ولا نشاركها مع أي طرف خارجي. تبقى بياناتك '
                    'داخل نظام الشركة فقط، وتظهر للمستخدمين الآخرين وفق صلاحياتهم '
                    'المحددة من إدارة النظام.',
                scheme: scheme,
              ),
              _PrivacySection(
                title: '5. التعديلات على السياسة',
                body:
                    'قد نقوم بتحديث سياسة الخصوصية من وقت لآخر. أي تغييرات '
                    'تُنشر داخل التطبيق، واستمرار استخدامك للنظام يعني موافقتك '
                    'على السياسة المحدثة.',
                scheme: scheme,
              ),
            ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'إغلاق',
              style: TextStyle(
                color: HomeAccent.gold,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // المساعدة والدعم
  // ═══════════════════════════════════════════════════════════

  void _showHelpDialog() {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _settingsInk(HomeAccent.goldDark, isDark)
                    .withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.support_agent_rounded,
                color: _settingsInk(HomeAccent.goldDark, isDark),
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'المساعدة والدعم',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'كيف يمكننا مساعدتك؟',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13.5),
            ),
            const SizedBox(height: 16),
            // الأسئلة الشائعة
            _HelpItem(
              icon: Icons.help_outline_rounded,
              title: 'الأسئلة الشائعة',
              subtitle: 'إجابات سريعة لأكثر الأسئلة تكراراً',
              color: HomeAccent.navy,
              onTap: () {
                Navigator.pop(context);
                _showFaqDialog();
              },
            ),
            const SizedBox(height: 10),
            // تواصل مع الدعم
            _HelpItem(
              icon: Icons.headset_mic_rounded,
              title: 'تواصل مع الدعم الفني',
              subtitle: 'أرسل استفسارك وسنرد عليك في أقرب وقت',
              color: HomeAccent.navy,
              onTap: () {
                Navigator.pop(context);
                _showContactSupportDialog();
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'إغلاق',
              style: TextStyle(
                color: HomeAccent.gold,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showFaqDialog() {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text(
          'الأسئلة الشائعة',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.55,
            ),
            child: ListView(
            children: [
              _FaqItem(
                q: 'نسيت كلمة المرور، ماذا أفعل؟',
                a: 'تواصل مع مدير النظام أو مسؤول الصلاحيات لإعادة تعيين كلمة المرور الخاصة بك.',
                scheme: scheme,
              ),
              _FaqItem(
                q: 'لا أرى بعض الشاشات في القائمة؟',
                a: 'ظهور الشاشات يعتمد على الصلاحيات الممنوحة لحسابك. تواصل مع الإدارة إذا كنت تحتاج صلاحية إضافية.',
                scheme: scheme,
              ),
              _FaqItem(
                q: 'كيف أغير كلمة المرور؟',
                a: 'من الإعدادات ← تغيير كلمة المرور، وأدخل كلمة المرور الحالية ثم الجديدة (8 أحرف على الأقل).',
                scheme: scheme,
              ),
              _FaqItem(
                q: 'التطبيق لا يعمل بالشكل المطلوب؟',
                a: 'تأكد من اتصال الإنترنت، وحاول إعادة تشغيل التطبيق. إذا استمرت المشكلة تواصل مع الدعم الفني.',
                scheme: scheme,
              ),
            ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'إغلاق',
              style: TextStyle(
                color: HomeAccent.gold,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showContactSupportDialog() {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: const Text(
          'تواصل مع الدعم الفني',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'فريق الدعم الفني جاهز لمساعدتك',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13.5),
            ),
            const SizedBox(height: 16),
            _ContactRow(
              icon: Icons.email_rounded,
              label: 'البريد الإلكتروني',
              value: 'support@cocobolo.com',
              color: HomeAccent.navy,
            ),
            const SizedBox(height: 12),
            _ContactRow(
              icon: Icons.phone_rounded,
              label: 'الهاتف',
              value: '02-12345678',
              color: HomeAccent.navy,
            ),
            const SizedBox(height: 12),
            _ContactRow(
              icon: Icons.access_time_rounded,
              label: 'ساعات العمل',
              value: 'الأحد - الخميس، 9ص - 5م',
              color: HomeAccent.goldDark,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'إغلاق',
              style: TextStyle(
                color: HomeAccent.gold,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showComingSoon(String feature) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              Icons.construction_rounded,
              color: AppColors.classicGold(isDark),
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$feature - قريباً! 🚀',
                style: TextStyle(color: scheme.onSurface),
              ),
            ),
          ],
        ),
        backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _showAboutDialog() {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            // لوجو التطبيق
            Container(
              width: 52,
              height: 52,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [HomeAccent.navyDark, HomeAccent.navyLight],
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: HomeAccent.gold.withValues(alpha: 0.5),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  'assets/images/logo.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.diamond_rounded,
                    color: HomeAccent.gold,
                    size: 26,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            const Text(
              'COCOBOLO',
              style: TextStyle(
                color: HomeAccent.gold,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'نظام إدارة متكامل للمبيعات والعملاء',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
            ),
            const SizedBox(height: 20),
            _buildAboutRow(
              'الإصدار',
              _appVersion.isNotEmpty ? _appVersion : '...',
            ),
            _buildAboutRow(
              'البناء',
              _buildNumber.isNotEmpty ? _buildNumber : '...',
            ),
            _buildAboutRow('المطور', 'احمد الرفاعى'),
            _buildAboutRow('السنة', '${DateTime.now().year}'),
            const SizedBox(height: 16),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: HomeAccent.gold.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'تصميم وتطوير: أحمد الرفاعى',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'إغلاق',
              style: TextStyle(
                color: HomeAccent.gold,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutRow(String label, String value) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // التحقق من التحديثات
  // ═══════════════════════════════════════════════════════════

  bool _checkingUpdate = false;

  Future<void> _checkForUpdates() async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);

    try {
      final info = await UpdateService.checkForUpdate();
      if (!mounted) return;

      if (info != null && info['hasUpdate'] == true) {
        // فيه تحديث → نفس ديالوج التحديث مع التحميل والتثبيت
        await UpdateService.showUpdateDialog(context: context, updateInfo: info);
      } else if (info != null) {
        // مفيش تحديث → ديالوج مطمئن
        await _showNoUpdateDialog(info);
      } else {
        AppSnackbar.show(context, 'تعذر الاتصال بخادم التحديثات، تحقق من الإنترنت');
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(context, 'خطأ في التحقق من التحديثات: $e');
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _showNoUpdateDialog(Map<String, dynamic> info) async {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentVersion = info['currentVersion']?.toString() ?? _appVersion;
    final latestVersion = info['latestVersion']?.toString() ?? _appVersion;

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: _settingsInk(HomeAccent.goldDark, isDark)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.check_circle_rounded,
                color: _settingsInk(HomeAccent.goldDark, isDark),
                size: 30,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'لا توجد تحديثات',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'أنت على أحدث إصدار',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: HomeAccent.gold.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: HomeAccent.gold.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      Text(
                        'نسختك الحالية',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        currentVersion,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: AppColors.classicGold(isDark),
                        ),
                      ),
                    ],
                  ),
                  Icon(Icons.arrow_forward_rounded, size: 18, color: scheme.onSurfaceVariant),
                  Column(
                    children: [
                      Text(
                        'أحدث نسخة',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        latestVersion,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: AppColors.classicGold(isDark),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'حسناً',
              style: TextStyle(
                color: HomeAccent.gold,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

}

/// زر إجراء في شيت الصورة الشخصية (معرض / كاميرا)
class _AvatarAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _AvatarAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = _settingsInk(
      color,
      Theme.of(context).brightness == Brightness.dark,
    );

    return Material(
      color: ink.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ink.withValues(alpha: 0.3)),
          ),
          child: Column(
            children: [
              Icon(icon, color: ink, size: 26),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
// Widgets مساعدة لشاشة الإعدادات
// ═══════════════════════════════════════════════════════════

/// قسم في سياسة الخصوصية
class _PrivacySection extends StatelessWidget {
  final String title;
  final String body;
  final ColorScheme scheme;

  const _PrivacySection({
    required this.title,
    required this.body,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12.5,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

/// بند في قائمة المساعدة
class _HelpItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _HelpItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = _settingsInk(
      color,
      Theme.of(context).brightness == Brightness.dark,
    );

    return Material(
      color: ink.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: ink.withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: ink, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_left_rounded,
                color: scheme.onSurfaceVariant,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// سؤال وجواب في الأسئلة الشائعة
class _FaqItem extends StatelessWidget {
  final String q;
  final String a;
  final ColorScheme scheme;

  const _FaqItem({required this.q, required this.a, required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.help_rounded, size: 16, color: HomeAccent.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  q,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            a,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// صف تواصل (بريد / هاتف / ساعات)
class _ContactRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _ContactRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = _settingsInk(
      color,
      Theme.of(context).brightness == Brightness.dark,
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: ink.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: ink, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
