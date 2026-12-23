import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import '../manufacturing/manufacturing_common.dart';

/// مكوّنات أوامر الصيانة المشتركة (Module H) — مفردات بلازور
/// 301b3e9 حرفيًا، وشارات الحالات والموعد، وبطاقة قسم بلغة
/// الفرع (كحلي #102139 وذهبي #C8A95E وكريمي)، وقائمة اختيار
/// بالمعرّف، وحوارات تأكيد/إدخال بهوية الحوارات الموحدة.
/// الخط من إعدادات المستخدم (Tajawal) عبر الثيم — لا عائلة
/// مفروضة هنا. المبالغ تصل محجوبة من الخادم بحسب الدور؛
/// ما كان فارغًا لا يُعرض أصلًا.

/// مبلغ بفواصل آلاف وعلامتين عند الحاجة، مع العملة.
String maintMoney(dynamic value) {
  if (value == null) return '—';
  final n = mNum(value);
  final format = NumberFormat('#,##0.##', 'en_US');
  return '${format.format(n)} ج.م';
}

/// هل وصل مبلغ فعلي من الخادم (غير محجوب)؟
bool maintHasAmount(dynamic value) => value != null && mStr(value).isNotEmpty;

// ═══ المفردات (DeliveryOutcomesDto.cs) ═══

const Map<String, String> maintStatusLabels = {
  'Pending': 'بانتظار الصيانة',
  'InProgress': 'قيد الصيانة',
  'ReadyForRedelivery': 'جاهز لإعادة التسليم',
  'Redelivered': 'أعيد تسليمه',
  'Unrepairable': 'تعذّر إصلاحه',
  'ClosedByReplacement': 'أُغلق باستبدال',
  'ClosedByCredit': 'أُغلق بردّ نهائي/رصيد',
  'Cancelled': 'أُلغي الطلب',
};

const Map<String, String> maintReasonLabels = {
  'ManufacturingDefect': 'عيب تصنيع',
  'HandlingDamage': 'تلف مناولة (عمالة التسليم)',
  'CustomerModification': 'تعديل بطلب العميل',
};

const Map<String, String> maintSourceLabels = {
  'DeliveryReturn': 'مرتجع تسليم',
  'Complaint': 'شكوى',
  'Direct': 'مباشر',
};

const Map<String, String> maintBearerLabels = {
  'Company': 'على الشركة',
  'Client': 'على العميل',
};

const Map<String, String> maintCostLineLabels = {
  'Materials': 'خامات',
  'Labor': 'مصنعية',
  'Transport': 'نقل',
  'Other': 'أخرى',
};

/// المراحل العشر الثابتة بترتيبها — العرض فقط؛ الخادم يرسلها
/// أيضًا في اختيارات الخطة وهو المرجع عند الإنشاء.
const List<String> maintFixedStages = [
  'نجارة',
  'قشرة',
  'معادن',
  'زجاج ورخام',
  'دهان',
  'تنجيد',
  'تشطيب',
  'جوده - بروفا',
  'تغليف',
  'تحميل',
];

String maintLabel(Map<String, String> labels, dynamic raw,
    [String fallback = '—']) {
  final key = mStr(raw);
  if (key.isEmpty) return fallback;
  return labels[key] ?? key;
}

/// لون وأيقونة حالة الأمر — نص وأيقونة، لا لون وحده.
(Color, IconData) maintStatusStyle(bool isDark, dynamic raw) {
  switch (mStr(raw)) {
    case 'Pending':
      return (AppColors.classicWarning(isDark), Icons.hourglass_top_rounded);
    case 'InProgress':
      return (AppColors.classicInfo(isDark), Icons.build_rounded);
    case 'ReadyForRedelivery':
      return (AppColors.classicGold(isDark), Icons.inventory_2_rounded);
    case 'Redelivered':
      return (AppColors.classicSuccess(isDark), Icons.verified_rounded);
    case 'Unrepairable':
      return (AppColors.classicError(isDark), Icons.block_rounded);
    case 'ClosedByReplacement':
      return (AppColors.classicInfo(isDark), Icons.swap_horiz_rounded);
    case 'ClosedByCredit':
      return (AppColors.classicInfo(isDark), Icons.account_balance_wallet_rounded);
    case 'Cancelled':
      return (
        isDark ? AppColors.neutralLight : AppColors.neutral,
        Icons.cancel_rounded
      );
    default:
      return (
        isDark ? AppColors.neutralLight : AppColors.neutral,
        Icons.schedule_rounded
      );
  }
}

/// شارة حالة الأمر: الاسم العربي من الخادم إن وصل، وإلا المفردات.
Widget maintStatusBadge(bool isDark, Map<String, dynamic> order) {
  final (color, icon) = maintStatusStyle(isDark, order['status']);
  return StatusBadge(
    label: mStr(order['statusName'],
        maintLabel(maintStatusLabels, order['status'])),
    color: color,
    icon: icon,
    small: true,
  );
}

/// شارة مصدر الأمر (شكوى/مباشر/مرتجع تسليم).
Widget maintSourceBadge(bool isDark, Map<String, dynamic> order) {
  final source = mStr(order['source']);
  final icon = switch (source) {
    'Complaint' => Icons.report_problem_rounded,
    'DeliveryReturn' => Icons.local_shipping_rounded,
    _ => Icons.build_circle_rounded,
  };
  return StatusBadge(
    label: mStr(order['sourceName'], maintLabel(maintSourceLabels, source)),
    color: AppColors.classicInfo(isDark),
    icon: icon,
    small: true,
  );
}

/// شارة متحمّل التكلفة إن حُدّد؛ الشركة مستند داخلي لا فاتورة.
Widget? maintBearerBadge(bool isDark, Map<String, dynamic> order) {
  final bearer = mStr(order['costBearer']);
  if (bearer.isEmpty) {
    return StatusBadge(
      label: 'متحمّل التكلفة غير محدد',
      color: AppColors.classicWarning(isDark),
      icon: Icons.help_outline_rounded,
      small: true,
    );
  }
  return StatusBadge(
    label: mStr(order['costBearerName'], maintLabel(maintBearerLabels, bearer)),
    color: bearer == 'Company'
        ? AppColors.classicGold(isDark)
        : AppColors.classicSuccess(isDark),
    icon: bearer == 'Company'
        ? Icons.business_rounded
        : Icons.person_rounded,
    small: true,
  );
}

/// شارة حالة الموعد من الخادم: متجاوز (تصعيد) أو قريب (تذكير
/// قبل الموعد بيومين)؛ البعيد بلا شارة حتى لا تزدحم البطاقة.
Widget? maintDueBadge(bool isDark, Map<String, dynamic> order) {
  final due = mMap(order['dueState']);
  final kind = mStr(due['kind']);
  final days = mInt(due['days']);
  if (kind == 'overdue') {
    return StatusBadge(
      label: days <= 1 ? 'تجاوز الموعد' : 'تجاوز الموعد $days أيام',
      color: AppColors.classicError(isDark),
      icon: Icons.warning_amber_rounded,
      small: true,
    );
  }
  if (kind == 'dueSoon') {
    return StatusBadge(
      label: days == 0
          ? 'الموعد اليوم'
          : days == 1
              ? 'الموعد غدًا'
              : 'الموعد بعد يومين',
      color: AppColors.classicWarning(isDark),
      icon: Icons.event_rounded,
      small: true,
    );
  }
  return null;
}

/// بطاقة قسم بلغة الفرع: عنوان بأيقونة ذهبية وخط فاصل شعري.
class MaintSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  const MaintSection({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: AppColors.gold
                      .withValues(alpha: isDark ? 0.18 : 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(icon,
                    size: 17, color: AppColors.classicGold(isDark)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 10),
          Container(height: 1, color: AppColors.classicBorder(isDark)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

/// قائمة اختيار بالمعرّف الرقمي وتسمية عربية — للموظفين
/// والعاملين. قيمة قديمة غير موجودة تُضاف حتى لا تنهار الشاشة.
class MaintIdDropdown extends StatelessWidget {
  final String label;
  final int? value;
  final List<(int, String)> options;
  final String hint;
  final ValueChanged<int?> onChanged;

  const MaintIdDropdown({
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
    final textTheme = Theme.of(context).textTheme;
    final seen = <int>{};
    final items = <(int, String)>[];
    for (final option in options) {
      if (option.$1 > 0 && seen.add(option.$1)) items.add(option);
    }
    if (value != null && value! > 0 && !seen.contains(value)) {
      items.add((value!, 'رقم $value'));
    }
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
            child: DropdownButton<int?>(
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
                DropdownMenuItem<int?>(value: null, child: Text(hint)),
                for (final item in items)
                  DropdownMenuItem<int?>(
                    value: item.$1,
                    child: Text(item.$2, overflow: TextOverflow.ellipsis),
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

/// حوار تأكيد بهوية الحوارات: عنوان كحلي وزر ممتلئ للإجراء.
/// يعيد true عند التأكيد فقط.
Future<bool> maintConfirm(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String body,
  required String confirmLabel,
  bool danger = false,
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => IdentityDialog(
      icon: icon,
      title: title,
      actions: [
        IdentityDialogAction(
          label: 'تراجع',
          onPressed: () => Navigator.pop(dialogContext, false),
        ),
        IdentityDialogAction(
          label: confirmLabel,
          filled: true,
          danger: danger,
          onPressed: () => Navigator.pop(dialogContext, true),
        ),
      ],
      child: Text(
        body,
        style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
              color: AppColors.classicText(isDark),
              fontSize: 13.5,
              height: 1.6,
            ),
      ),
    ),
  );
  return result == true;
}

/// حوار إدخال نص واحد (سبب/ملحوظة) مع تحقق الإلزام محليًا قبل
/// الإرسال — الخادم يتحقق أيضًا ويرجع رسالته العربية.
Future<String?> maintTextPrompt(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String label,
  required String confirmLabel,
  String? hint,
  bool required = true,
  bool danger = false,
  int maxLines = 3,
}) async {
  return showDialog<String>(
    context: context,
    builder: (_) => _MaintTextPromptDialog(
      icon: icon,
      title: title,
      label: label,
      confirmLabel: confirmLabel,
      hint: hint,
      required: required,
      danger: danger,
      maxLines: maxLines,
    ),
  );
}

class _MaintTextPromptDialog extends StatefulWidget {
  final IconData icon;
  final String title;
  final String label;
  final String confirmLabel;
  final String? hint;
  final bool required;
  final bool danger;
  final int maxLines;

  const _MaintTextPromptDialog({
    required this.icon,
    required this.title,
    required this.label,
    required this.confirmLabel,
    required this.hint,
    required this.required,
    required this.danger,
    required this.maxLines,
  });

  @override
  State<_MaintTextPromptDialog> createState() => _MaintTextPromptDialogState();
}

class _MaintTextPromptDialogState extends State<_MaintTextPromptDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (widget.required && text.isEmpty) {
      setState(() => _error = 'هذا الحقل إلزامي');
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    return IdentityDialog(
      icon: widget.icon,
      title: widget.title,
      errorText: _error,
      actions: [
        IdentityDialogAction(
          label: 'تراجع',
          onPressed: () => Navigator.pop(context),
        ),
        IdentityDialogAction(
          label: widget.confirmLabel,
          filled: true,
          danger: widget.danger,
          onPressed: _submit,
        ),
      ],
      child: MTextField(
        label: widget.label,
        controller: _controller,
        hint: widget.hint,
        maxLines: widget.maxLines,
        requiredMark: widget.required,
      ),
    );
  }
}

/// أزرار إجراءات في صفوف من زرين — كل زر من علم خادم فقط.
class MaintActionGrid extends StatelessWidget {
  final List<Widget> buttons;

  const MaintActionGrid({super.key, required this.buttons});

  @override
  Widget build(BuildContext context) {
    if (buttons.isEmpty) return const SizedBox.shrink();
    final rows = <Widget>[];
    for (var i = 0; i < buttons.length; i += 2) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
      rows.add(Row(
        children: [
          Expanded(child: buttons[i]),
          const SizedBox(width: 8),
          Expanded(
            child: i + 1 < buttons.length
                ? buttons[i + 1]
                : const SizedBox.shrink(),
          ),
        ],
      ));
    }
    return Column(children: rows);
  }
}
