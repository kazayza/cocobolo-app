import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/theme_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';

/// مكوّنات وحدة الموارد البشرية المشتركة (Module K) — لغة
/// الشاشات المعتمدة: مرساة كحلية بخط ذهبي شعري، بطاقات منظمة
/// على كريمي، بلاطات حالات، وخط Tajawal في شاشات الوحدة كلها
/// كما في الويب. كل سطح واعٍ بالوضعين عبر مساعدات AppColors.

bool hrIsDark() => ThemeService().isDarkMode;

/// نمط نص Tajawal بمقاسات سلم AppType — خط شاشات الوحدة.
TextStyle hrText(
  bool isDark, {
  double size = AppType.body,
  FontWeight weight = FontWeight.w500,
  Color? color,
}) =>
    GoogleFonts.tajawal(
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppColors.classicText(isDark),
    );

TextStyle hrCaption(bool isDark, {Color? color}) => hrText(
      isDark,
      size: AppType.caption,
      weight: FontWeight.w600,
      color: color ?? AppColors.classicText2(isDark),
    );

int hrInt(dynamic v) =>
    v is num ? v.toInt() : int.tryParse('${v ?? ''}'.trim()) ?? 0;

double hrNum(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.trim()) ?? 0;

String hrStr(dynamic v, [String fallback = '']) {
  final s = (v ?? '').toString().trim();
  return s.isEmpty || s == 'null' ? fallback : s;
}

List<Map<String, dynamic>> hrRows(dynamic v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : <Map<String, dynamic>>[];

String hrMoney(dynamic v) =>
    NumberFormat('#,##0.##').format(hrNum(v));

String hrMonthKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

String hrMonthLabel(String month) {
  try {
    final parts = month.split('-');
    return DateFormat('MMMM yyyy', 'ar')
        .format(DateTime(int.parse(parts[0]), int.parse(parts[1])));
  } catch (_) {
    return month;
  }
}

String hrApiDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// شريط علوي كحلي موحد لشاشات الوحدة.
PreferredSizeWidget hrAppBar(
  BuildContext context, {
  required String title,
  String? route,
  List<Widget> actions = const [],
}) {
  return AppBar(
    leading: route == null
        ? IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.maybePop(context),
          )
        : const AppDrawerMenuButton(),
    title: Text(
      title,
      style: GoogleFonts.tajawal(
        fontSize: AppType.titleLg,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      ),
    ),
    backgroundColor: AppColors.navy,
    foregroundColor: Colors.white,
    elevation: 0,
    iconTheme: const IconThemeData(color: Colors.white),
    actions: actions,
  );
}

/// مرساة الشاشة: عنوان وسياق وإجراء رئيس ذهبي واحد.
Widget hrAnchor(
  bool isDark, {
  required String title,
  required String subtitle,
  required IconData icon,
  Widget? action,
}) {
  return Container(
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: AppGradients.identityHeader,
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
      ),
      borderRadius: BorderRadius.circular(AppRadius.xl),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Icon(icon, color: AppColors.classicGoldChampagne, size: 26),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.tajawal(
                  fontSize: AppType.titleLg,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: GoogleFonts.tajawal(
                  fontSize: AppType.caption,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.78),
                ),
              ),
            ],
          ),
        ),
            if (action != null) action,
          ],
          ),
        ),
        Container(
          height: 1.2,
          color: AppColors.classicGold(isDark),
        ),
      ],
    ),
  );
}

/// بطاقة محتوى منظمة على سطح الوحدة.
Widget hrCard(bool isDark, {required Widget child, EdgeInsets? padding}) {
  return Container(
    padding: padding ?? const EdgeInsets.all(AppSpacing.lg),
    decoration: BoxDecoration(
      color: AppColors.classicCard(isDark),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      border: Border.all(color: AppColors.classicBorder(isDark)),
    ),
    child: child,
  );
}

/// بلاطة رقم/حالة صغيرة.
Widget hrStatTile(
  bool isDark, {
  required String label,
  required String value,
  required IconData icon,
  Color? color,
}) {
  final accent = color ?? AppColors.classicGold(isDark);
  return Container(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.md,
    ),
    decoration: BoxDecoration(
      color: AppColors.classicInner(isDark),
      borderRadius: BorderRadius.circular(AppRadius.md),
      border: Border.all(color: AppColors.classicBorder(isDark)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: accent),
            const SizedBox(width: AppSpacing.xs),
            Expanded(child: Text(label, style: hrCaption(isDark))),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          value,
          style: hrText(isDark, size: AppType.title, weight: FontWeight.w800),
        ),
      ],
    ),
  );
}

/// منتقي شهر بأسهم تنقل — الشهر بصيغة yyyy-MM.
Widget hrMonthPicker(
  bool isDark, {
  required String month,
  required ValueChanged<String> onChanged,
}) {
  DateTime current() {
    final parts = month.split('-');
    return DateTime(int.parse(parts[0]), int.parse(parts[1]));
  }

  return Row(
    children: [
      IconButton(
        icon: const Icon(Icons.chevron_right_rounded),
        color: AppColors.classicGold(isDark),
        tooltip: 'الشهر السابق',
        onPressed: () {
          final d = current();
          onChanged(hrMonthKey(DateTime(d.year, d.month - 1)));
        },
      ),
      Expanded(
        child: Text(
          hrMonthLabel(month),
          textAlign: TextAlign.center,
          style: hrText(isDark, size: AppType.title, weight: FontWeight.w800),
        ),
      ),
      IconButton(
        icon: const Icon(Icons.chevron_left_rounded),
        color: AppColors.classicGold(isDark),
        tooltip: 'الشهر التالي',
        onPressed: () {
          final d = current();
          onChanged(hrMonthKey(DateTime(d.year, d.month + 1)));
        },
      ),
    ],
  );
}

/// رقائق اختيار فرع: الكل (اختياري) ثم الفروع و«بدون فرع» صفرًا.
Widget hrBranchChips(
  bool isDark, {
  required List<Map<String, dynamic>> branches,
  required int? selected,
  required ValueChanged<int?> onChanged,
  bool includeAll = false,
  String allLabel = 'كل الفروع',
}) {
  Widget chip(String label, int? value) {
    final isSelected = selected == value;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
      child: ChoiceChip(
        label: Text(
          label,
          style: GoogleFonts.tajawal(
            fontSize: AppType.caption,
            fontWeight: FontWeight.w700,
            color: isSelected
                ? AppColors.navy
                : AppColors.classicText(isDark),
          ),
        ),
        selected: isSelected,
        onSelected: (_) => onChanged(value),
        selectedColor: AppColors.classicGoldChampagne,
        backgroundColor: AppColors.classicInner(isDark),
        side: BorderSide(color: AppColors.classicBorder(isDark)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
      ),
    );
  }

  return SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        if (includeAll) chip(allLabel, null),
        for (final branch in branches)
          chip(
            hrStr(branch['BranchName'], 'فرع'),
            hrInt(branch['BranchID']),
          ),
      ],
    ),
  );
}

/// زر رئيس ذهبي ممتلئ — إجراء الشاشة الواحد.
Widget hrPrimaryButton(
  bool isDark, {
  required String label,
  required IconData icon,
  required VoidCallback? onPressed,
  bool busy = false,
}) {
  return FilledButton.icon(
    onPressed: busy ? null : onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.classicGoldChampagne,
      foregroundColor: AppColors.navy,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
    ),
    icon: busy
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(icon, size: 18),
    label: Text(
      label,
      style: GoogleFonts.tajawal(
        fontSize: AppType.body,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

/// زر ثانوي محدد.
Widget hrSecondaryButton(
  bool isDark, {
  required String label,
  required IconData icon,
  required VoidCallback? onPressed,
}) {
  return OutlinedButton.icon(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: AppColors.classicText(isDark),
      side: BorderSide(color: AppColors.classicBorder(isDark)),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
    ),
    icon: Icon(icon, size: 18),
    label: Text(
      label,
      style: GoogleFonts.tajawal(
        fontSize: AppType.body,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// شارة حالة حضور/راتب بلونها وأيقونتها — لا لون وحده.
Widget hrStatusBadge(bool isDark, String status) {
  final (Color color, IconData icon) = switch (status) {
    'حاضر' || 'مدفوع' || 'معتمد' || 'Approved' => (
        AppColors.classicSuccess(isDark),
        Icons.check_circle_rounded
      ),
    'غائب' || 'مرفوض' || 'Rejected' || 'ملغي' => (
        AppColors.classicError(isDark),
        Icons.cancel_rounded
      ),
    'متأخر' || 'قيد المراجعة' || 'Pending' => (
        AppColors.classicWarning(isDark),
        Icons.schedule_rounded
      ),
    'إجازة' || 'راحة' || 'عطلة أسبوعية' => (
        AppColors.classicInfo(isDark),
        Icons.hotel_rounded
      ),
    _ => (AppColors.classicGold(isDark), Icons.info_rounded),
  };
  final label = switch (status) {
    'Pending' => 'قيد الاعتماد',
    'Approved' => 'معتمد',
    'Rejected' => 'مرفوض',
    _ => status,
  };
  return StatusBadge(label: label, color: color, icon: icon, small: true);
}

/// تنبيه داخل الشاشة (تحذير/معلومة) بنص صريح.
Widget hrNotice(
  bool isDark, {
  required String text,
  IconData icon = Icons.info_outline_rounded,
  bool warning = false,
}) {
  final color = warning
      ? AppColors.classicWarning(isDark)
      : AppColors.classicInfo(isDark);
  return Container(
    padding: const EdgeInsets.all(AppSpacing.md),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(AppRadius.md),
      border: Border.all(color: color.withValues(alpha: 0.45)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(text, style: hrCaption(isDark))),
      ],
    ),
  );
}
