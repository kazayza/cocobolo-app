import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';

/// مكونات CRM المشتركة (Module J) — لغة فرع design/tokens نفسها
/// التي بُنيت بها شاشات التصنيع: مرساة كحلية بخط ذهبي شعري،
/// بطاقات منظمة على كريمي، بلاطات وشارات حالة، وخط Tajawal من
/// الثيم. نعيد استخدام مكونات الفرع القائمة بدل نسخها.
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
        MDateField,
        MDropdown,
        mInfoLine;

final NumberFormat _moneyFormat = NumberFormat('#,##0', 'en_US');
final NumberFormat _decimalFormat = NumberFormat('#,##0.##', 'en_US');

/// مبلغ بجنيه مصري كما في شاشات الويب والتطبيق.
String crmMoney(dynamic value) => '${_moneyFormat.format(mNum(value))} ج.م';

String crmNumber(dynamic value) => _decimalFormat.format(mNum(value));

/// قيمة مؤشر حسب صيغته من الخادم (عدد/مبلغ/نسبة/أيام/عشري).
String crmKpiValue(Map<String, dynamic> kpi) {
  final value = mNum(kpi['value']);
  switch (mStr(kpi['format'])) {
    case 'money':
      return crmMoney(value);
    case 'percent':
      return '${_decimalFormat.format(value)}٪';
    case 'days':
      return '${_decimalFormat.format(value)} يوم';
    case 'decimal':
      return _decimalFormat.format(value);
    default:
      return _moneyFormat.format(value);
  }
}

/// بطاقة مؤشر تقرير مع مقارنة الفترة السابقة إن أرسلها الخادم.
class CrmKpiCard extends StatelessWidget {
  final Map<String, dynamic> kpi;

  const CrmKpiCard({super.key, required this.kpi});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final hasPrevious = kpi['previous'] != null;
    final value = mNum(kpi['value']);
    final previous = mNum(kpi['previous']);
    final diff = value - previous;
    final diffColor = diff > 0
        ? AppColors.classicSuccess(isDark)
        : diff < 0
            ? AppColors.classicError(isDark)
            : AppColors.classicText2(isDark);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            mStr(kpi['label']),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.classicText2(isDark),
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              crmKpiValue(kpi),
              style: textTheme.titleLarge?.copyWith(
                color: AppColors.classicText(isDark),
                fontSize: 19,
                fontWeight: FontWeight.w900,
                height: 1.15,
              ),
            ),
          ),
          if (hasPrevious) ...[
            const SizedBox(height: 3),
            Row(
              children: [
                Icon(
                  diff > 0
                      ? Icons.arrow_upward_rounded
                      : diff < 0
                          ? Icons.arrow_downward_rounded
                          : Icons.remove_rounded,
                  size: 13,
                  color: diffColor,
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: Text(
                    'السابق: ${crmKpiValue({...kpi, 'value': previous})}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: diffColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// شبكة مؤشرات بعمودين كما في لوحات الفرع.
class CrmKpiGrid extends StatelessWidget {
  final List<Map<String, dynamic>> kpis;

  const CrmKpiGrid({super.key, required this.kpis});

  @override
  Widget build(BuildContext context) {
    if (kpis.isEmpty) return const SizedBox.shrink();
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: kpis.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: 104,
      ),
      itemBuilder: (context, index) => CrmKpiCard(kpi: kpis[index]),
    );
  }
}

Color? crmHexColor(dynamic raw) {
  final text = mStr(raw).replaceAll('#', '');
  if (text.length != 6) return null;
  final value = int.tryParse(text, radix: 16);
  return value == null ? null : Color(0xFF000000 | value);
}

/// قسم تقرير: صفوف بأشرطة نسبية (عدد وقيمة ونسبة) بلغة الفرع.
class CrmSectionCard extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> rows;

  const CrmSectionCard({super.key, required this.title, required this.rows});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final maxCount = rows.fold<num>(
      0,
      (acc, r) => mNum(r['count']) > acc ? mNum(r['count']) : acc,
    );
    return AppSectionCard(
      title: title,
      icon: Icons.bar_chart_rounded,
      color: AppColors.classicGold(isDark),
      child: rows.isEmpty
          ? Text(
              'لا توجد بيانات في هذه الفترة',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText2(isDark),
              ),
            )
          : Column(
              children: [
                for (final row in rows) ...[
                  _sectionRow(context, row, maxCount),
                  if (row != rows.last) const SizedBox(height: 12),
                ],
              ],
            ),
    );
  }

  Widget _sectionRow(
    BuildContext context,
    Map<String, dynamic> row,
    num maxCount,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final count = mNum(row['count']);
    final color = crmHexColor(row['color']) ?? AppColors.classicGold(isDark);
    final extras = <String>[
      if (row['won'] != null) 'ناجحة ${mInt(row['won'])}',
      if (row['lost'] != null) 'خاسرة ${mInt(row['lost'])}',
      if (row['converted'] != null) 'محولة ${mInt(row['converted'])}',
      if (row['opportunities'] != null) 'فرص ${mInt(row['opportunities'])}',
      if (row['interactions'] != null) 'تفاعلات ${mInt(row['interactions'])}',
      if (row['newOpportunities'] != null)
        'فرص جديدة ${mInt(row['newOpportunities'])}',
      if (row['completedTasks'] != null)
        'مهام مكتملة ${mInt(row['completedTasks'])}',
      if (row['expected'] != null) 'متوقع ${crmMoney(row['expected'])}',
      if (row['openValue'] != null && mNum(row['openValue']) > 0)
        'مفتوح ${crmMoney(row['openValue'])}',
      if (row['avgValue'] != null && mNum(row['avgValue']) > 0)
        'متوسط ${crmMoney(row['avgValue'])}',
      if (row['avgCycleDays'] != null && mNum(row['avgCycleDays']) > 0)
        'دورة ${crmNumber(row['avgCycleDays'])} يوم',
      if (row['maxDays'] != null) 'أقصى ${mInt(row['maxDays'])} يوم',
      if (row['revenueShare'] != null && mNum(row['revenueShare']) > 0)
        'حصة الإيراد ${crmNumber(row['revenueShare'])}٪',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                mStr(row['label'], '—'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText(isDark),
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
            if (row['percent'] != null)
              Text(
                '${crmNumber(row['percent'])}٪',
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.classicGold(isDark),
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            const SizedBox(width: 8),
            Text(
              crmNumber(count),
              style: textTheme.titleMedium?.copyWith(
                color: AppColors.classicText(isDark),
                fontWeight: FontWeight.w900,
                fontSize: 15,
              ),
            ),
          ],
        ),
        if (mStr(row['sublabel']).isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 15, top: 2),
            child: Text(
              mStr(row['sublabel']),
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.classicText2(isDark),
                fontSize: 11.5,
              ),
            ),
          ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: LinearProgressIndicator(
            value: maxCount > 0 ? (count / maxCount).clamp(0, 1).toDouble() : 0,
            minHeight: 6,
            backgroundColor: AppColors.classicInner(isDark),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
        if (row['value'] != null || extras.isNotEmpty) ...[
          const SizedBox(height: 5),
          Wrap(
            spacing: 10,
            runSpacing: 2,
            children: [
              if (row['value'] != null)
                Text(
                  crmMoney(row['value']),
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              for (final extra in extras)
                Text(
                  extra,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 11.5,
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// صف تفصيلي لفرصة داخل تقرير أو ملف عميل.
class CrmDetailTile extends StatelessWidget {
  final Map<String, dynamic> row;
  final VoidCallback? onTap;

  const CrmDetailTile({super.key, required this.row, this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final stageColor = crmHexColor(row['stageColor']);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mStr(row['clientName'], '—'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (mStr(row['stageName']).isNotEmpty)
                          StatusBadge(
                            label: mStr(row['stageName']),
                            color: stageColor ?? AppColors.classicGold(isDark),
                            small: true,
                          ),
                        if (mStr(row['employeeName']).isNotEmpty)
                          Text(
                            mStr(row['employeeName']),
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.classicText2(isDark),
                              fontSize: 11.5,
                            ),
                          ),
                        if (mStr(row['sublabel']).isNotEmpty)
                          Text(
                            mStr(row['sublabel']),
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.classicWarning(isDark),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                    if (row['createdAt'] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          mDate(row['createdAt']),
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.classicText2(isDark),
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (row['expectedValue'] != null)
                Text(
                  crmMoney(row['expectedValue']),
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// حالة تحميل/خطأ/فراغ موحدة لشاشات الوحدة.
Widget crmStateBody({
  required bool loading,
  required String? error,
  required VoidCallback onRetry,
  required Widget child,
}) {
  if (loading) return const AppLoading();
  if (error != null) {
    return AppError(message: error, onRetry: onRetry);
  }
  return child;
}
