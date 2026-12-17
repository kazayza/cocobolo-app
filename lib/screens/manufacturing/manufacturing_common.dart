import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/manufacturing_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import 'stage_images_screen.dart';
import 'stage_materials_screen.dart';

/// مكوّنات التصنيع المشتركة (المرحلة ج) — تحليل دفاعي لاستجابات
/// الـAPI (أرقام نصية وقيم فارغة وحالات قديمة لا تُسقط الشاشة)،
/// وشارات الحالات، وبطاقة المرحلة الواحدة التي تظهر في تفاصيل
/// الخطة ومتابعة المراحل معًا، وإجراءات المرحلة المؤكدة.
/// الهوية «الكلاسي الهادئ»: مرساة كحلية بخط ذهبي شعري، وعنصر
/// ذهبي ممتلئ واحد في الشاشة هو إجراءها الرئيس، وكل سطح واعٍ
/// بالوضعين عبر مساعدات AppColors الكلاسيكية. لا أسعار هنا.

// ═══ تحليل دفاعي ═══

int mInt(dynamic v) =>
    v is num ? v.toInt() : int.tryParse('${v ?? ''}'.trim()) ?? 0;

double mNum(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.trim()) ?? 0;

String mStr(dynamic v, [String fallback = '']) {
  final s = (v ?? '').toString().trim();
  return s.isEmpty || s == 'null' ? fallback : s;
}

bool mBool(dynamic v) =>
    v == true || v == 1 || v.toString().toLowerCase() == 'true';

Map<String, dynamic> mMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> mList(dynamic v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : <Map<String, dynamic>>[];

DateTime? mDateTime(dynamic v) =>
    v == null ? null : DateTime.tryParse(v.toString());

String mDate(dynamic v) {
  final dt = mDateTime(v);
  if (dt == null) return mStr(v, '—');
  return DateFormat('yyyy/MM/dd').format(dt);
}

String mDateTimeText(dynamic v) {
  final dt = mDateTime(v);
  if (dt == null) return mStr(v, '—');
  return DateFormat('yyyy/MM/dd HH:mm').format(dt);
}

/// تاريخ بصيغة الـAPI (yyyy-MM-dd) من منتقي التاريخ.
String mApiDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// كمية بلا أصفار زائدة: 12 لا 12.00، و2.5 كما هي.
String mQty(dynamic v) {
  final n = mNum(v);
  if (n == n.roundToDouble()) return n.toStringAsFixed(0);
  return n
      .toStringAsFixed(3)
      .replaceAll(RegExp(r'0+$'), '')
      .replaceAll(RegExp(r'\.$'), '');
}

// ═══ الحالات: تعريف واحد للون والأيقونة في نطاق التصنيع ═══

const Map<String, String> _statusLabels = {
  'draft': 'مسودة',
  'saved': 'محفوظة',
  'approved': 'معتمدة',
  'pending': 'قيد الاعتماد',
  'rejected': 'مرفوضة',
  'declined': 'رافض',
  'accepted': 'موافق',
  'completed': 'منتهية',
  'complete': 'منتهية',
  'done': 'منتهية',
  'inprogress': 'جارية',
  'running': 'جارية',
  'notstarted': 'لم تبدأ',
  'late': 'متأخرة',
  'overdue': 'متأخرة',
  'invited': 'بانتظار الرد',
  'waiting': 'بانتظار الرد',
};

/// نص الحالة كما يعرض: العربية من الخادم كما هي، والإنجليزية
/// المعروفة تُترجم لمفردات الشاشات القائمة.
String mStatusLabel(dynamic raw, [String fallback = '—']) {
  final s = mStr(raw);
  if (s.isEmpty) return fallback;
  final key = s.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
  return _statusLabels[key] ?? s;
}

(Color, IconData) mStatusStyle(bool isDark, dynamic raw) {
  final s = mStatusLabel(raw, '');
  final lower = s.toLowerCase();
  bool has(List<String> words) => words.any(lower.contains);
  if (has(['مرفوض', 'رافض', 'rejected', 'declined'])) {
    return (AppColors.classicError(isDark), Icons.cancel_rounded);
  }
  if (has(['متأخر', 'late', 'overdue'])) {
    return (AppColors.classicError(isDark), Icons.warning_amber_rounded);
  }
  if (has(['معتمد', 'منته', 'مكتمل', 'موافق', 'approved', 'completed'])) {
    return (AppColors.classicSuccess(isDark), Icons.verified_rounded);
  }
  if (has(['جار', 'قيد التشغيل', 'قيد التنفيذ', 'بدأت', 'running'])) {
    return (AppColors.classicInfo(isDark), Icons.play_circle_rounded);
  }
  if (has(['بانتظار', 'قيد الاعتماد', 'معلق', 'معلّق', 'pending'])) {
    return (AppColors.classicWarning(isDark), Icons.hourglass_top_rounded);
  }
  if (has(['محفوظ', 'saved'])) {
    return (AppColors.classicGold(isDark), Icons.bookmark_rounded);
  }
  if (has(['مسودة', 'draft'])) {
    return (
      isDark ? AppColors.neutralLight : AppColors.neutral,
      Icons.edit_note_rounded
    );
  }
  return (
    isDark ? AppColors.neutralLight : AppColors.neutral,
    Icons.schedule_rounded
  );
}

/// شارة حالة التصنيع الموحدة فوق StatusBadge.
Widget mStatusBadge(bool isDark, dynamic raw, {bool small = true}) {
  final (color, icon) = mStatusStyle(isDark, raw);
  return StatusBadge(
    label: mStatusLabel(raw),
    color: color,
    icon: icon,
    small: small,
  );
}

// ═══ هيكل الشاشة والمرساة ═══

PreferredSizeWidget mAppBar(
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
    title: Text(
      title,
      style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.classicText(true),
          ),
    ),
    actions: actions,
  );
}

/// مرساة الهوية: كحلي في الوضعين يختمه خط ذهبي شعري.
Widget mAnchor(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String subtitle,
  Widget? trailing,
}) {
  final textTheme = Theme.of(context).textTheme;
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: AppGradients.identityHeader,
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      border: Border(
        bottom: BorderSide(
          color: AppColors.gold.withValues(alpha: 0.55),
          width: 1,
        ),
      ),
    ),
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
                style: textTheme.titleLarge?.copyWith(
                  color: AppColors.classicText(true),
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.goldLight,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing,
        ],
      ],
    ),
  );
}

/// مبدّل أوضاع مقسّم (نطاق/عرض) بلا ملء ذهبي: النشط بطاقة
/// بإطار ذهبي شعري ونص ذهبي، كما في شاشة العمولات.
class MSegmented extends StatelessWidget {
  final List<(String, String, IconData)> options;
  final String value;
  final ValueChanged<String> onChanged;

  const MSegmented({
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
                        color:
                            value == option.$1 ? gold : AppColors.classicText2(isDark),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          option.$2,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.labelLarge?.copyWith(
                                    color: value == option.$1
                                        ? gold
                                        : AppColors.classicText2(isDark),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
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

/// رقاقة تصفية (حالة/نطاق) بارتفاع لمس كامل.
class MChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  final IconData? icon;

  const MChip({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = AppColors.classicGold(isDark);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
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
            Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: active ? gold : AppColors.classicText2(isDark),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

/// زر إجراء بطاقة ملوّن ناعم (اعتماد/إنهاء/صور/خامات...).
class MActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool busy;
  final VoidCallback? onTap;

  const MActionButton({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    this.busy = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: InkWell(
        onTap: busy ? null : onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                )
              else
                Icon(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: color,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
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

/// سطر معلومة: تسمية ثانوية وقيمة واضحة.
Widget mInfoLine(
  BuildContext context,
  bool isDark,
  String label,
  String value, {
  bool strong = false,
}) {
  final textTheme = Theme.of(context).textTheme;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 118,
          child: Text(
            label,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.classicText2(isDark),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.classicText(isDark),
              fontSize: 13,
              fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

/// حقل نصي بهوية النموذج المعتمد: تسمية فوقه وملء داخلي.
class MTextField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final int maxLines;
  final bool requiredMark;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;

  const MTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.maxLines = 1,
    this.requiredMark = false,
    this.errorText,
    this.onChanged,
    this.textInputAction,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText2(isDark),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (requiredMark)
              Text(
                ' *',
                style: TextStyle(
                  color: AppColors.classicError(isDark),
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          onChanged: onChanged,
          textInputAction: textInputAction,
          style: textTheme.bodyMedium?.copyWith(
            color: AppColors.classicText(isDark),
            fontSize: 14,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: textTheme.bodyMedium?.copyWith(
              color: AppColors.classicHint(isDark),
              fontSize: 13,
            ),
            errorText: errorText,
            filled: true,
            fillColor: AppColors.classicInner(isDark),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide(
                color: AppColors.classicGold(isDark).withValues(alpha: 0.7),
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide(color: AppColors.classicError(isDark)),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide(color: AppColors.classicError(isDark)),
            ),
          ),
        ),
      ],
    );
  }
}

/// حقل تاريخ يفتح منتقي التاريخ، وقابل للمسح عند الحاجة.
class MDateField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final String hint;
  final bool clearable;
  final ValueChanged<DateTime?> onChanged;

  const MDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint = 'اختر التاريخ',
    this.clearable = false,
  });

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: value ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 3),
      locale: const Locale('ar'),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textTheme.bodyMedium?.copyWith(
            color: AppColors.classicText2(isDark),
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Material(
          color: AppColors.classicInner(isDark),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: InkWell(
            onTap: () => _pick(context),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 12),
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
                      style: textTheme.bodyMedium?.copyWith(
                        color: value == null
                            ? AppColors.classicHint(isDark)
                            : AppColors.classicText(isDark),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (clearable && value != null)
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      color: AppColors.classicText2(isDark),
                      tooltip: 'مسح التاريخ',
                      onPressed: () => onChanged(null),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// قائمة منسدلة بهوية الحقول؛ قيمة قديمة غير موجودة في الخيارات
/// تُضاف إليها حتى لا تنهار الشاشة (قيم مخزنة منحرفة).
class MDropdown extends StatelessWidget {
  final String label;
  final String? value;
  final List<String> options;
  final String hint;
  final ValueChanged<String?> onChanged;

  const MDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hint = 'الكل',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final items = <String>{
      ...options.where((o) => o.trim().isNotEmpty),
      if (value != null && value!.trim().isNotEmpty) value!,
    }.toList()
      ..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textTheme.bodyMedium?.copyWith(
            color: AppColors.classicText2(isDark),
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.classicInner(isDark),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String?>(
              value: value,
              isExpanded: true,
              hint: Text(
                hint,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicHint(isDark),
                  fontSize: 13.5,
                ),
              ),
              icon: Icon(
                Icons.expand_more_rounded,
                color: AppColors.classicGold(isDark),
              ),
              dropdownColor: AppColors.classicCard(isDark),
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText(isDark),
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(hint),
                ),
                for (final item in items)
                  DropdownMenuItem<String?>(
                    value: item,
                    child: Text(item, overflow: TextOverflow.ellipsis),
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

void mSnack(BuildContext context, String message, {bool error = false}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error
          ? AppColors.classicError(isDark)
          : AppColors.classicSuccess(isDark),
    ),
  );
}

// ═══ بطاقة المرحلة وإجراءاتها ═══

/// أنواع الاعتماد الأربعة بعد إنهاء مسؤول المرحلة، بمفردات
/// بلازور: مدير المصنع ومدير الإنتاج ومهندس التنفيذ والجودة.
const List<(String, String, String)> mApprovalKinds = [
  ('worker', 'مسؤول المرحلة', 'canComplete'),
  ('factory', 'مدير المصنع', 'canApproveFactory'),
  ('production', 'مدير الإنتاج', 'canApproveProduction'),
  ('execution', 'مهندس التنفيذ', 'canApproveExecution'),
  ('quality', 'الجودة', 'canApproveQuality'),
];

String mApprovalLabel(String kind) {
  for (final entry in mApprovalKinds) {
    if (entry.$1 == kind) return entry.$2;
  }
  return kind;
}

/// بطاقة مرحلة واحدة: المسؤول والجودة والمدة والمواعيد المخططة
/// والفعلية ونسبة تحديد المواعيد وفرعيتا النجارة داخل بطاقتها
/// وسلسلة الاعتمادات، وأزرار الإجراءات من أعلام الخادم فقط —
/// ما لا يسمح به الخادم لا يظهر أصلًا.
class MStageCard extends StatelessWidget {
  final Map<String, dynamic> stage;

  /// سطر سياق فوق اسم المرحلة (العميل والأمر في متابعة المراحل).
  final String? contextLine;
  final VoidCallback? onTapContext;
  final bool busy;
  final void Function(String kind)? onApprove;
  final VoidCallback? onComplete;
  final VoidCallback? onDateChange;
  final VoidCallback? onImages;
  final VoidCallback? onMaterials;

  const MStageCard({
    super.key,
    required this.stage,
    this.contextLine,
    this.onTapContext,
    this.busy = false,
    this.onApprove,
    this.onComplete,
    this.onDateChange,
    this.onImages,
    this.onMaterials,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final actions = mMap(stage['actions']);
    final approvals = mMap(stage['approvals']);
    final subStages = mList(stage['subStages']);
    final duration = mInt(stage['durationDays']);
    final imagesCount = mInt(stage['imagesCount']);
    final materialsCount = mInt(stage['materialsCount']);
    final qualityStatus = mStr(stage['qualityStatus']);
    final instructions = mStr(stage['instructions']);
    final note = mStr(stage['note']);
    final datesSetBy = mStr(stage['datesSetBy']);

    final approvalButtons = <Widget>[
      if (mBool(actions['canComplete']) && onComplete != null)
        MActionButton(
          label: 'إنهاء المرحلة',
          icon: Icons.task_alt_rounded,
          color: AppColors.classicSuccess(isDark),
          busy: busy,
          onTap: onComplete,
        ),
      for (final kind in const ['factory', 'production', 'execution', 'quality'])
        if (mBool(actions[
                mApprovalKinds.firstWhere((e) => e.$1 == kind).$3]) &&
            onApprove != null)
          MActionButton(
            label: kind == 'quality'
                ? 'اعتماد الجودة'
                : 'اعتماد ${mApprovalLabel(kind)}',
            icon: Icons.verified_rounded,
            color: AppColors.classicSuccess(isDark),
            busy: busy,
            onTap: () => onApprove!(kind),
          ),
    ];

    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (contextLine != null && contextLine!.isNotEmpty) ...[
            GestureDetector(
              onTap: onTapContext,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      contextLine!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicGold(isDark),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (onTapContext != null)
                    Icon(
                      Icons.chevron_left_rounded,
                      size: 18,
                      color: AppColors.classicGold(isDark),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  mStr(stage['stageName'], 'مرحلة'),
                  style: textTheme.titleMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              mStatusBadge(isDark, stage['status']),
            ],
          ),
          if (qualityStatus.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  'الجودة: ',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                mStatusBadge(isDark, qualityStatus),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.classicInner(isDark),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Column(
              children: [
                mInfoLine(context, isDark, 'مسؤول المرحلة',
                    mStr(stage['workerName'], 'غير مُسند')),
                mInfoLine(context, isDark, 'مسؤول الجودة',
                    mStr(stage['qualityUserName'], 'غير محدد')),
                mInfoLine(
                  context,
                  isDark,
                  'المدة والمواعيد',
                  duration > 0
                      ? '$duration ${duration == 1 ? 'يوم' : 'أيام'} — ${mDate(stage['plannedStart'])} إلى ${mDate(stage['plannedEnd'])}'
                      : '${mDate(stage['plannedStart'])} إلى ${mDate(stage['plannedEnd'])}',
                ),
                if (stage['actualStart'] != null || stage['actualEnd'] != null)
                  mInfoLine(
                    context,
                    isDark,
                    'الفعلي',
                    'بدأت ${mDate(stage['actualStart'])}'
                        '${stage['actualEnd'] != null ? ' — انتهت ${mDate(stage['actualEnd'])}' : ''}',
                  ),
                if (datesSetBy.isNotEmpty)
                  mInfoLine(
                    context,
                    isDark,
                    'حدّد المواعيد',
                    '$datesSetBy${stage['datesSetAt'] != null ? ' بتاريخ ${mDate(stage['datesSetAt'])}' : ''}',
                  ),
              ],
            ),
          ),
          if (subStages.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'فرعيتا النجارة',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText2(isDark),
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            for (final sub in subStages) ...[
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.classicInner(isDark),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                    color: AppColors.classicGold(isDark)
                        .withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.account_tree_rounded,
                      size: 16,
                      color: AppColors.classicGold(isDark),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        mStr(sub['typeName'], 'نوع نجارة'),
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      sub['plannedStart'] == null && sub['plannedEnd'] == null
                          ? 'بلا مواعيد'
                          : '${mDate(sub['plannedStart'])} إلى ${mDate(sub['plannedEnd'])}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
            ],
          ],
          if (instructions.isNotEmpty) ...[
            const SizedBox(height: 4),
            mInfoLine(context, isDark, 'التعليمات', instructions),
          ],
          if (note.isNotEmpty)
            mInfoLine(context, isDark, 'ملاحظة', note),
          const SizedBox(height: 10),
          Text(
            'الاعتمادات',
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.classicText2(isDark),
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final kind in mApprovalKinds)
                _approvalChip(context, isDark, kind.$2, mMap(approvals[kind.$1])),
            ],
          ),
          for (final kind in mApprovalKinds)
            if (mBool(mMap(approvals[kind.$1])['done']) &&
                mStr(mMap(approvals[kind.$1])['by']).isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${kind.$2}: ${mStr(mMap(approvals[kind.$1])['by'])}'
                  '${mMap(approvals[kind.$1])['at'] != null ? ' بتاريخ ${mDateTimeText(mMap(approvals[kind.$1])['at'])}' : ''}',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 11.5,
                  ),
                ),
              ),
          if (approvalButtons.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (var i = 0; i < approvalButtons.length; i += 2) ...[
              Row(
                children: [
                  Expanded(child: approvalButtons[i]),
                  if (i + 1 < approvalButtons.length) ...[
                    const SizedBox(width: 8),
                    Expanded(child: approvalButtons[i + 1]),
                  ],
                ],
              ),
              if (i + 2 < approvalButtons.length) const SizedBox(height: 8),
            ],
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              if (onImages != null)
                Expanded(
                  child: MActionButton(
                    label: 'صور المرحلة ($imagesCount)',
                    icon: Icons.photo_library_rounded,
                    color: AppColors.classicInfo(isDark),
                    busy: busy,
                    onTap: onImages,
                  ),
                ),
              if (onImages != null && onMaterials != null)
                const SizedBox(width: 8),
              if (onMaterials != null)
                Expanded(
                  child: MActionButton(
                    label: 'الخامات المتوقعة ($materialsCount)',
                    icon: Icons.inventory_2_rounded,
                    color: AppColors.classicGold(isDark),
                    busy: busy,
                    onTap: onMaterials,
                  ),
                ),
            ],
          ),
          if (mBool(actions['canRequestDateChange']) &&
              onDateChange != null) ...[
            const SizedBox(height: 8),
            MActionButton(
              label: 'طلب تغيير التاريخ',
              icon: Icons.event_repeat_rounded,
              color: AppColors.classicWarning(isDark),
              busy: busy,
              onTap: onDateChange,
            ),
          ],
        ],
      ),
    );
  }

  Widget _approvalChip(
    BuildContext context,
    bool isDark,
    String label,
    Map<String, dynamic> approval,
  ) {
    final done = mBool(approval['done']);
    final color = done
        ? AppColors.classicSuccess(isDark)
        : AppColors.classicText2(isDark);
    return Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: done ? 0.12 : 0.06),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            done ? Icons.check_circle_rounded : Icons.circle_outlined,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: color,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }
}

/// تنفيذ إجراءات المرحلة المؤكدة من أي شاشة تعرض بطاقتها.
/// يعيد true عند نجاح تغيير يستدعي إعادة التحميل.
class MStageActions {
  MStageActions._();

  static Future<bool> complete(
    BuildContext context,
    ManufacturingService service,
    Map<String, dynamic> stage,
  ) async {
    final stageId = mInt(stage['stageId']);
    if (stageId <= 0) return false;
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.task_alt_rounded,
      title: 'إنهاء المرحلة',
      subtitle: mStr(stage['stageName']),
      message:
          'سيتم تسجيل انتهاء مرحلة ${mStr(stage['stageName'])} وانتقالها إلى الاعتمادات الأربعة. متابعة؟',
      confirmLabel: 'إنهاء المرحلة',
    );
    if (!confirmed || !context.mounted) return false;
    try {
      final res = await service.completeStage(stageId);
      if (context.mounted) {
        mSnack(context,
            mStr(res['message'], 'انتهت المرحلة، بانتظار الاعتمادات'));
      }
      return true;
    } catch (e) {
      if (context.mounted) mSnack(context, e.toString(), error: true);
      return false;
    }
  }

  static Future<bool> approve(
    BuildContext context,
    ManufacturingService service,
    Map<String, dynamic> stage,
    String kind,
  ) async {
    final stageId = mInt(stage['stageId']);
    if (stageId <= 0) return false;
    final label = kind == 'quality'
        ? 'اعتماد الجودة'
        : 'اعتماد ${mApprovalLabel(kind)}';
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.verified_rounded,
      title: label,
      subtitle: mStr(stage['stageName']),
      message:
          'سيتم تسجيل $label لمرحلة ${mStr(stage['stageName'])}. متابعة؟',
      confirmLabel: 'اعتماد',
    );
    if (!confirmed || !context.mounted) return false;
    try {
      final res = await service.approveStage(stageId, kind: kind);
      if (context.mounted) {
        mSnack(context, mStr(res['message'], 'تم تسجيل $label'));
      }
      return true;
    } catch (e) {
      if (context.mounted) mSnack(context, e.toString(), error: true);
      return false;
    }
  }

  /// حوار طلب تغيير التاريخ: بداية ونهاية جديدتان وسبب إلزامي،
  /// والنهاية لا تسبق البداية — نفس تحقق بلازور ورسائله.
  static Future<bool> requestDateChange(
    BuildContext context,
    ManufacturingService service,
    Map<String, dynamic> stage,
  ) async {
    final stageId = mInt(stage['stageId']);
    if (stageId <= 0) return false;
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => _DateChangeDialog(service: service, stage: stage),
    );
    return result ?? false;
  }

  static Future<bool> openImages(
    BuildContext context,
    Map<String, dynamic> stage,
  ) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => StageImagesScreen(
          stageId: mInt(stage['stageId']),
          stageName: mStr(stage['stageName'], 'مرحلة'),
        ),
      ),
    );
    return changed ?? false;
  }

  static Future<bool> openMaterials(
    BuildContext context,
    Map<String, dynamic> stage,
  ) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => StageMaterialsScreen(
          stageId: mInt(stage['stageId']),
          stageName: mStr(stage['stageName'], 'مرحلة'),
        ),
      ),
    );
    return changed ?? false;
  }
}

class _DateChangeDialog extends StatefulWidget {
  final ManufacturingService service;
  final Map<String, dynamic> stage;

  const _DateChangeDialog({required this.service, required this.stage});

  @override
  State<_DateChangeDialog> createState() => _DateChangeDialogState();
}

class _DateChangeDialogState extends State<_DateChangeDialog> {
  DateTime? _newStart;
  DateTime? _newEnd;
  final TextEditingController _reason = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _newStart = mDateTime(widget.stage['plannedStart']);
    _newEnd = mDateTime(widget.stage['plannedEnd']);
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_newStart == null || _newEnd == null || _reason.text.trim().isEmpty) {
      setState(() => _error = 'أدخل البداية الجديدة والنهاية الجديدة وسبب التغيير.');
      return;
    }
    if (_newEnd!.isBefore(_newStart!)) {
      setState(() => _error = 'تاريخ النهاية لا يسبق تاريخ البداية.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = await widget.service.requestDateChange(
        mInt(widget.stage['stageId']),
        newStart: mApiDate(_newStart!),
        newEnd: mApiDate(_newEnd!),
        reason: _reason.text.trim(),
      );
      if (!mounted) return;
      mSnack(context,
          mStr(res['message'], 'أُرسل الطلب. التاريخ الحالي لم يتغير.'));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final stage = widget.stage;
    return IdentityDialog(
      icon: Icons.event_repeat_rounded,
      title: 'طلب تغيير تاريخ المرحلة',
      subtitle: mStr(stage['stageName']),
      errorText: _error,
      actions: [
        IdentityDialogAction(
          label: 'تراجع',
          onPressed: _saving ? null : () => Navigator.pop(context, false),
        ),
        IdentityDialogAction(
          label: _saving ? 'جارٍ الإرسال…' : 'إرسال الطلب',
          icon: Icons.send_rounded,
          filled: true,
          onPressed: _saving ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'المواعيد الحالية: ${mDate(stage['plannedStart'])} إلى ${mDate(stage['plannedEnd'])}. '
            'لن يتغير التاريخ حتى يُعتمد الطلب.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText2(
                      Theme.of(context).brightness == Brightness.dark),
                  fontSize: 13,
                  height: 1.6,
                ),
          ),
          const SizedBox(height: 14),
          MDateField(
            label: 'البداية الجديدة',
            value: _newStart,
            onChanged: (v) => setState(() => _newStart = v),
          ),
          const SizedBox(height: 12),
          MDateField(
            label: 'النهاية الجديدة',
            value: _newEnd,
            onChanged: (v) => setState(() => _newEnd = v),
          ),
          const SizedBox(height: 12),
          MTextField(
            label: 'سبب التغيير',
            controller: _reason,
            hint: 'اكتب سبب تغيير المواعيد',
            requiredMark: true,
            maxLines: 3,
          ),
        ],
      ),
    );
  }
}
