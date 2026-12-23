import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';

export '../manufacturing/manufacturing_common.dart'
    show
        mInt,
        mNum,
        mStr,
        mBool,
        mMap,
        mList,
        mDate,
        mDateTimeText,
        mApiDate,
        mQty,
        mAppBar,
        mAnchor,
        MSegmented,
        MChip,
        MStatTile,
        MSearchBar,
        MActionButton,
        mInfoLine,
        MTextField,
        MDateField,
        MDropdown;

/// مكوّنات خامات المصنع المشتركة — لغة فرع design/tokens نفسها
/// كما في شاشات التصنيع: ترويسة كحلية #102139 بخط ذهبي #C8A95E،
/// خلفية كريمية نهارًا، بطاقات منظمة، بلاطات حالة وشارات.
/// الخط خط الإعدادات (Tajawal افتراضيًا) عبر الثيم، بلا أي خط
/// مضمّن في الشاشة. الحالات بمفردات بلازور حرفيًا.

/// مبلغ بصيغة بلازور N2 مع فاصلة آلاف.
String matMoney(dynamic value) {
  if (value == null) return '—';
  return NumberFormat('#,##0.00', 'en_US').format(mNum(value));
}

/// حالة طلب شراء الخامات كما في بلازور.
String matRequestStatusLabel(dynamic raw) {
  switch (mStr(raw)) {
    case 'Draft':
      return 'مسودة';
    case 'PendingFactoryReview':
      return 'بانتظار مراجعة المصنع';
    case 'PendingApproval':
      return 'بانتظار اعتماد مدير الحسابات';
    case 'Approved':
      return 'معتمد';
    case 'PartiallyApproved':
      return 'اعتماد جزئي';
    case 'Rejected':
      return 'مرفوض';
    case 'Cancelled':
      return 'ملغي';
    default:
      return mStr(raw, '—');
  }
}

(Color, IconData) matRequestStatusStyle(bool isDark, dynamic raw) {
  switch (mStr(raw)) {
    case 'Approved':
      return (AppColors.classicSuccess(isDark), Icons.verified_rounded);
    case 'PartiallyApproved':
      return (AppColors.classicWarning(isDark), Icons.fact_check_rounded);
    case 'Rejected':
    case 'Cancelled':
      return (AppColors.classicError(isDark), Icons.cancel_rounded);
    case 'PendingFactoryReview':
    case 'PendingApproval':
      return (AppColors.classicWarning(isDark), Icons.hourglass_top_rounded);
    case 'Draft':
      return (
        isDark ? AppColors.neutralLight : AppColors.neutral,
        Icons.edit_note_rounded
      );
    default:
      return (
        isDark ? AppColors.neutralLight : AppColors.neutral,
        Icons.schedule_rounded
      );
  }
}

Widget matRequestStatusBadge(bool isDark, dynamic raw) {
  final (color, icon) = matRequestStatusStyle(isDark, raw);
  return StatusBadge(
    label: matRequestStatusLabel(raw),
    color: color,
    icon: icon,
    small: true,
  );
}

/// حالة فاتورة شراء الخامات: مستلَمة/بانتظار الاستلام/ملغاة.
String matInvoiceStatusLabel(Map<String, dynamic> invoice) {
  if (mStr(invoice['status']) == 'Cancelled') return 'ملغاة';
  return mBool(invoice['isReceived']) ? 'مستلَمة' : 'بانتظار الاستلام';
}

Widget matInvoiceStatusBadge(bool isDark, Map<String, dynamic> invoice) {
  final label = matInvoiceStatusLabel(invoice);
  final (color, icon) = switch (label) {
    'مستلَمة' => (AppColors.classicSuccess(isDark), Icons.move_to_inbox_rounded),
    'ملغاة' => (AppColors.classicError(isDark), Icons.cancel_rounded),
    _ => (AppColors.classicWarning(isDark), Icons.hourglass_top_rounded),
  };
  return StatusBadge(label: label, color: color, icon: icon, small: true);
}

/// بطاقة قائمة منظمة: أيقونة في رقعة، عنوان وشارة، وسطور معلومات.
class MatCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget? badge;
  final List<Widget> lines;
  final VoidCallback? onTap;
  final Widget? footer;

  const MatCard({
    super.key,
    required this.icon,
    required this.title,
    this.badge,
    this.lines = const [],
    this.onTap,
    this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.classicInner(isDark),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: AppColors.classicBorder(isDark)),
                ),
                child: Icon(
                  icon,
                  color: AppColors.classicGold(isDark),
                  size: 21,
                ),
              ),
              const SizedBox(width: AppSpacing.sm + 2),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    height: 1.35,
                  ),
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: AppSpacing.sm),
                badge!,
              ],
            ],
          ),
          if (lines.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            ...lines,
          ],
          if (footer != null) ...[
            const SizedBox(height: AppSpacing.sm),
            footer!,
          ],
        ],
      ),
    );
  }
}

/// عنوان قسم داخل شاشة: أيقونة ذهبية ونص كحلي عريض.
Widget matSectionTitle(
  BuildContext context, {
  required IconData icon,
  required String title,
  String? subtitle,
  Widget? trailing,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final textTheme = Theme.of(context).textTheme;
  return Row(
    children: [
      Icon(icon, color: AppColors.classicGold(isDark), size: 19),
      const SizedBox(width: 6),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: textTheme.titleMedium?.copyWith(
                color: AppColors.classicText(isDark),
                fontWeight: FontWeight.w800,
                fontSize: 15,
              ),
            ),
            if (subtitle != null)
              Text(
                subtitle,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 11.5,
                  height: 1.45,
                ),
              ),
          ],
        ),
      ),
      if (trailing != null) trailing,
    ],
  );
}

/// جسم شاشة قائمة: تحميل/خطأ/فراغ/محتوى بسحب للتحديث.
class MatListBody extends StatelessWidget {
  final bool loading;
  final String? error;
  final bool isEmpty;
  final String emptyMessage;
  final IconData emptyIcon;
  final Future<void> Function() onRefresh;
  final List<Widget> children;

  const MatListBody({
    super.key,
    required this.loading,
    required this.error,
    required this.isEmpty,
    required this.emptyMessage,
    required this.emptyIcon,
    required this.onRefresh,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (loading) {
      return Center(
        child: CircularProgressIndicator(color: AppColors.classicGold(isDark)),
      );
    }
    if (error != null) {
      return AppError(message: error!, onRetry: onRefresh);
    }
    return RefreshIndicator(
      color: AppColors.classicGold(isDark),
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        children: [
          ...children,
          if (isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xl),
              child: AppEmpty(
                message: emptyMessage,
                icon: emptyIcon,
                onRefresh: onRefresh,
              ),
            ),
        ],
      ),
    );
  }
}

/// رسالة نجاح/خطأ موحدة من رد الخادم.
void matSnack(BuildContext context, String message, {bool error = false}) {
  AppSnackbar.show(
    context,
    message,
    type: error ? AppSnackType.error : AppSnackType.success,
  );
}

/// صلاحية من خريطة permissions في رد الخادم.
bool matPerm(Map<String, dynamic> data, String key) =>
    mBool(mMap(data['permissions'])[key]);

/// منتقي عنصر من قائمة خادم في ورقة سفلية ببحث — للخامة
/// والمورّد والجوب أوردر وطلب الشراء المعتمد.
Future<Map<String, dynamic>?> matPick(
  BuildContext context, {
  required String title,
  required List<Map<String, dynamic>> items,
  required String Function(Map<String, dynamic>) labelOf,
  String Function(Map<String, dynamic>)? subtitleOf,
  String searchHint = 'بحث',
}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final isDark = Theme.of(sheetContext).brightness == Brightness.dark;
      final search = TextEditingController();
      var filtered = items;
      return StatefulBuilder(
        builder: (context, setSheetState) {
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                left: AppSpacing.lg,
                right: AppSpacing.lg,
                bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  matSectionTitle(
                    context,
                    icon: Icons.list_alt_rounded,
                    title: title,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  MSearchBar(
                    controller: search,
                    hint: searchHint,
                    onSearch: () {},
                    onChanged: (value) {
                      final needle = value.trim();
                      setSheetState(() {
                        filtered = needle.isEmpty
                            ? items
                            : items
                                .where((item) =>
                                    labelOf(item).contains(needle) ||
                                    (subtitleOf?.call(item) ?? '')
                                        .contains(needle))
                                .toList();
                      });
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.55,
                    ),
                    child: filtered.isEmpty
                        ? AppEmpty(
                            message: 'لا توجد عناصر مطابقة',
                            icon: Icons.search_off_rounded,
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: AppSpacing.sm),
                            itemBuilder: (_, index) {
                              final item = filtered[index];
                              final subtitle = subtitleOf?.call(item);
                              return AppCard(
                                onTap: () => Navigator.pop(context, item),
                                padding: const EdgeInsets.all(AppSpacing.md),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      labelOf(item),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall
                                          ?.copyWith(
                                            color:
                                                AppColors.classicText(isDark),
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14,
                                          ),
                                    ),
                                    if (subtitle != null &&
                                        subtitle.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        subtitle,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: AppColors.classicText2(
                                                isDark,
                                              ),
                                              fontSize: 12,
                                            ),
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// حقل اختيار يفتح [matPick] ويعرض القيمة الحالية.
class MatPickerField extends StatelessWidget {
  final String label;
  final String value;
  final String hint;
  final IconData icon;
  final bool requiredMark;
  final VoidCallback? onTap;

  const MatPickerField({
    super.key,
    required this.label,
    required this.value,
    required this.hint,
    required this.icon,
    this.requiredMark = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final hasValue = value.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          requiredMark ? '$label *' : label,
          style: textTheme.labelLarge?.copyWith(
            color: AppColors.classicText(isDark),
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 6),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm + 2,
            ),
            decoration: BoxDecoration(
              color: AppColors.classicInner(isDark),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Row(
              children: [
                Icon(icon, color: AppColors.classicGold(isDark), size: 19),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    hasValue ? value : hint,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      color: hasValue
                          ? AppColors.classicText(isDark)
                          : AppColors.classicText2(isDark),
                      fontSize: 13.5,
                      fontWeight:
                          hasValue ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppColors.classicText2(isDark),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
