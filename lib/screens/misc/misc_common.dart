import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/design_kit.dart';

/// مكوّنات وحدة L المشتركة — لغة فرع المالك المعتمدة
/// (design/tokens): ترويسة كحلية #102139 بخط ذهبي شعري،
/// بطاقات منظمة على كريمي، ذهبي #C8A95E، وخط إعدادات
/// المستخدم عبر الثيم في كل نص جديد، وعربية فصحى. تحليل دفاعي لاستجابات الـAPI
/// حتى لا تُسقط قيمة فارغة أو رقم نصي أي شاشة.

// ── تحليل دفاعي ─────────────────────────────────────────────
int xInt(dynamic v) =>
    v is num ? v.toInt() : int.tryParse('${v ?? ''}'.trim()) ?? 0;

double xNum(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.trim()) ?? 0;

String xStr(dynamic v, [String fallback = '']) {
  final s = (v ?? '').toString().trim();
  return s.isEmpty || s == 'null' ? fallback : s;
}

bool xBool(dynamic v) =>
    v == true || v == 1 || v.toString().toLowerCase() == 'true';

Map<String, dynamic> xMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> xList(dynamic v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : <Map<String, dynamic>>[];

DateTime? xDateTime(dynamic v) =>
    v == null ? null : DateTime.tryParse(v.toString());

String xDate(dynamic v) {
  final dt = xDateTime(v);
  if (dt == null) return xStr(v, '—');
  return DateFormat('yyyy/MM/dd').format(dt);
}

String xDateTimeText(dynamic v) {
  final dt = xDateTime(v);
  if (dt == null) return xStr(v, '—');
  return DateFormat('yyyy/MM/dd HH:mm').format(dt);
}

/// تاريخ بصيغة الـAPI (yyyy-MM-dd).
String xApiDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

final NumberFormat _moneyFmt = NumberFormat('#,##0.##');

String xMoney(dynamic v) => _moneyFmt.format(xNum(v));

/// لون من نص الخادم (#RRGGBB) دفاعيًا — ألوان بيانات التسويق.
Color xColor(dynamic v, Color fallback) {
  final s = xStr(v).replaceAll('#', '');
  if (s.length == 6) {
    final parsed = int.tryParse(s, radix: 16);
    if (parsed != null) return Color(0xFF000000 | parsed);
  }
  return fallback;
}

// ── نصوص بخط إعدادات المستخدم (يرث عائلة الثيم) ─────────────
TextStyle xStyle({
  double size = 14,
  FontWeight weight = FontWeight.w500,
  Color? color,
  double? height,
}) =>
    // بلا عائلة مفروضة: يرث خط إعدادات المستخدم من الثيم.
    TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
    );

void xSnack(BuildContext context, String message, {bool error = false}) {
  AppSnackbar.show(
    context,
    message,
    type: error ? AppSnackType.error : AppSnackType.success,
  );
}

// ── هيكل الشاشة ─────────────────────────────────────────────
PreferredSizeWidget xAppBar(
  BuildContext context, {
  required String title,
  bool drawer = false,
  List<Widget> actions = const [],
}) {
  return AppBar(
    leading: drawer
        ? AppDrawerMenuButton(color: AppColors.classicText(true))
        : IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'رجوع',
            onPressed: () => Navigator.maybePop(context),
          ),
    backgroundColor: AppColors.navy,
    foregroundColor: AppColors.classicText(true),
    elevation: 0,
    centerTitle: true,
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(1),
      child: Container(
        height: 1,
        color: AppColors.gold.withValues(alpha: 0.55),
      ),
    ),
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: xStyle(
        size: 17,
        weight: FontWeight.w800,
        color: AppColors.classicText(true),
      ),
    ),
    actions: actions,
  );
}

/// مرساة الهوية الكحلية بخط ذهبي شعري داخل القص.
Widget xAnchor({
  required IconData icon,
  required String title,
  required String subtitle,
  Widget? trailing,
}) {
  return ClipRRect(
    borderRadius: BorderRadius.circular(AppRadius.xl),
    child: Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navyDark, AppColors.navy, AppColors.navyLight],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(icon, color: AppColors.gold, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: xStyle(
                          size: 17,
                          weight: FontWeight.w800,
                          color: AppColors.classicText(true),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: xStyle(
                          size: 12,
                          weight: FontWeight.w600,
                          color: AppColors.goldLight,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  Flexible(child: trailing),
                ],
              ],
            ),
          ),
          Container(
            height: 1,
            margin: const EdgeInsets.symmetric(horizontal: 20),
            color: AppColors.gold.withValues(alpha: 0.55),
          ),
        ],
      ),
    ),
  );
}

/// مبدّل أوضاع مقسّم بلا ملء ذهبي.
class XSegmented extends StatelessWidget {
  final List<(String, String, IconData)> options;
  final String value;
  final ValueChanged<String> onChanged;

  const XSegmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = AppColors.classicGold(isDark);
    return Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Row(
        children: [
          for (final option in options)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(option.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  constraints: const BoxConstraints(minHeight: 44),
                  decoration: BoxDecoration(
                    color: value == option.$1
                        ? AppColors.classicCard(isDark)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: value == option.$1
                        ? Border.all(color: gold.withValues(alpha: 0.55))
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        option.$3,
                        size: 16,
                        color: value == option.$1
                            ? gold
                            : AppColors.classicText2(isDark),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          option.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: xStyle(
                            size: 12.5,
                            weight: FontWeight.w700,
                            color: value == option.$1
                                ? gold
                                : AppColors.classicText2(isDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// رقاقة تصفية بارتفاع لمس كامل.
class XChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  final IconData? icon;

  const XChip({
    super.key,
    required this.label,
    this.active = false,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = AppColors.classicGold(isDark);
    return Semantics(
      button: true,
      selected: active,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? gold.withValues(alpha: isDark ? 0.16 : 0.12)
                : AppColors.classicInner(isDark),
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: active
                  ? gold.withValues(alpha: 0.6)
                  : AppColors.classicBorder(isDark),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 15,
                  color: active ? gold : AppColors.classicText2(isDark),
                ),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: xStyle(
                    size: 12.5,
                    weight: FontWeight.w700,
                    color: active ? gold : AppColors.classicText2(isDark),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// بلاطة إحصاء بعدّاد حقيقي.
class XStatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  const XStatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.navy
              : AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: selected
                ? AppColors.gold.withValues(alpha: 0.65)
                : AppColors.classicBorder(isDark),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 17,
              color: selected ? AppColors.goldLight : color,
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: xStyle(
                  size: 16,
                  weight: FontWeight.w900,
                  color: selected
                      ? AppColors.classicText(true)
                      : AppColors.classicText(isDark),
                ),
              ),
            ),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: xStyle(
                size: 10.5,
                weight: FontWeight.w600,
                color: selected
                    ? AppColors.goldLight
                    : AppColors.classicText2(isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// حقل نصي بلغة الفرع وخط إعدادات المستخدم.
class XTextField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool requiredMark;
  final bool obscureText;
  final bool readOnly;
  final ValueChanged<String>? onChanged;

  const XTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.maxLines = 1,
    this.requiredMark = false,
    this.obscureText = false,
    this.readOnly = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          requiredMark ? '$label *' : label,
          style: xStyle(
            size: 12.5,
            weight: FontWeight.w700,
            color: AppColors.classicText(isDark),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: obscureText ? 1 : maxLines,
          obscureText: obscureText,
          readOnly: readOnly,
          onChanged: onChanged,
          style: xStyle(
            size: 14,
            color: AppColors.classicText(isDark),
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: xStyle(
              size: 13,
              color: AppColors.classicHint(isDark),
            ),
            filled: true,
            fillColor: AppColors.classicInner(isDark),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide:
                  BorderSide(color: AppColors.classicBorder(isDark)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide:
                  BorderSide(color: AppColors.classicBorder(isDark)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide(
                color: AppColors.classicGold(isDark),
                width: 1.4,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// قائمة منسدلة بسيطة (قيم نصية) بلغة الفرع.
class XDropdown extends StatelessWidget {
  final String label;
  final String? value;
  final List<(String, String)> options;
  final String hint;
  final ValueChanged<String?> onChanged;

  const XDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint = 'اختر',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final validValue =
        options.any((o) => o.$1 == value) ? value : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: xStyle(
            size: 12.5,
            weight: FontWeight.w700,
            color: AppColors.classicText(isDark),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: AppColors.classicInner(isDark),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: AppColors.classicBorder(isDark)),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: validValue,
              isExpanded: true,
              hint: Text(
                hint,
                style: xStyle(
                  size: 13,
                  color: AppColors.classicHint(isDark),
                ),
              ),
              style: xStyle(
                size: 14,
                color: AppColors.classicText(isDark),
              ),
              dropdownColor: AppColors.classicCard(isDark),
              icon: Icon(
                Icons.expand_more_rounded,
                color: AppColors.classicGold(isDark),
              ),
              items: [
                for (final option in options)
                  DropdownMenuItem<String>(
                    value: option.$1,
                    child: Text(
                      option.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: xStyle(
                        size: 14,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                  ),
              ],
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}

/// حقل تاريخ بمنتقي النظام.
class XDateField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final String hint;
  final bool clearable;
  final ValueChanged<DateTime?> onChanged;

  const XDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint = 'اختر التاريخ',
    this.clearable = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: xStyle(
            size: 12.5,
            weight: FontWeight.w700,
            color: AppColors.classicText(isDark),
          ),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () async {
            final now = DateTime.now();
            final picked = await showDatePicker(
              context: context,
              initialDate: value ?? now,
              firstDate: DateTime(2020),
              lastDate: now.add(const Duration(days: 365 * 3)),
            );
            if (picked != null) onChanged(picked);
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.classicInner(isDark),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.calendar_month_rounded,
                  size: 18,
                  color: AppColors.classicGold(isDark),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    value == null
                        ? hint
                        : DateFormat('yyyy/MM/dd').format(value!),
                    style: xStyle(
                      size: 14,
                      color: value == null
                          ? AppColors.classicHint(isDark)
                          : AppColors.classicText(isDark),
                    ),
                  ),
                ),
                if (clearable && value != null)
                  GestureDetector(
                    onTap: () => onChanged(null),
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AppColors.classicText2(isDark),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// سطر معلومة: أيقونة + تسمية + قيمة.
Widget xInfoLine(
  BuildContext context, {
  required IconData icon,
  required String label,
  required String value,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.classicGold(isDark)),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: xStyle(
            size: 12.5,
            weight: FontWeight.w700,
            color: AppColors.classicText2(isDark),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: xStyle(
              size: 12.5,
              color: AppColors.classicText(isDark),
              height: 1.5,
            ),
          ),
        ),
      ],
    ),
  );
}

/// زر إجراء ناعم ملوّن بعرض كامل.
class XActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool busy;
  final VoidCallback? onTap;

  const XActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    this.busy = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: busy ? null : onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: color.withValues(alpha: 0.28)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                )
              else
                Icon(icon, size: 18, color: color),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: xStyle(
                    size: 13.5,
                    weight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// حوار تأكيد موحد.
Future<bool> xConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'تأكيد',
  bool danger = false,
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: AppColors.classicCard(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        title: Text(
          title,
          style: xStyle(
            size: 16,
            weight: FontWeight.w800,
            color: AppColors.classicText(isDark),
          ),
        ),
        content: Text(
          message,
          style: xStyle(
            size: 13.5,
            color: AppColors.classicText2(isDark),
            height: 1.6,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              'إلغاء',
              style: xStyle(
                size: 13.5,
                weight: FontWeight.w700,
                color: AppColors.classicText2(isDark),
              ),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: danger
                  ? AppColors.classicError(isDark)
                  : AppColors.navy,
              foregroundColor: AppColors.classicText(true),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              confirmLabel,
              style: xStyle(size: 13.5, weight: FontWeight.w800),
            ),
          ),
        ],
      ),
    ),
  );
  return result == true;
}

/// ورقة سفلية موحدة للنماذج.
Future<T?> xSheet<T>(
  BuildContext context, {
  required String title,
  required Widget Function(StateSetter setSheet) body,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.classicBg(isDark),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => Directionality(
      textDirection: TextDirection.rtl,
      child: StatefulBuilder(
        builder: (context, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 14,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: xStyle(
                    size: 17,
                    weight: FontWeight.w900,
                    color: AppColors.classicText(isDark),
                  ),
                ),
                const SizedBox(height: 14),
                body(setSheet),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// مشاركة ملف CSV بايتات عبر ورقة المشاركة.
Future<void> xShareCsv(
  BuildContext context, {
  required List<int> bytes,
  required String fileName,
  required String text,
}) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);
  if (!context.mounted) return;
  await SharePlus.instance.share(
    ShareParams(
      files: <XFile>[XFile(file.path, mimeType: 'text/csv')],
      text: text,
    ),
  );
}

/// شريط تقدم بسيط بنسبة مئوية.
Widget xProgressBar(
  BuildContext context, {
  required double percent,
  required Color color,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final clamped = percent.clamp(0, 100) / 100;
  return ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: LinearProgressIndicator(
      value: clamped,
      minHeight: 8,
      backgroundColor: AppColors.classicInner(isDark),
      valueColor: AlwaysStoppedAnimation<Color>(color),
    ),
  );
}

/// عنوان قسم داخل بطاقة.
Widget xSectionTitle(
  BuildContext context, {
  required String title,
  IconData? icon,
  Widget? trailing,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return Row(
    children: [
      Container(
        width: 4,
        height: 20,
        decoration: BoxDecoration(
          color: AppColors.classicGold(isDark),
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      const SizedBox(width: 10),
      if (icon != null) ...[
        Icon(icon, size: 18, color: AppColors.classicGold(isDark)),
        const SizedBox(width: 8),
      ],
      Expanded(
        child: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: xStyle(
            size: 15,
            weight: FontWeight.w800,
            color: AppColors.classicText(isDark),
          ),
        ),
      ),
      if (trailing != null) trailing,
    ],
  );
}

/// بطاقة محتوى موحدة.
Widget xCard(BuildContext context, {required Widget child, VoidCallback? onTap}) {
  return AppCard(onTap: onTap, child: child);
}
