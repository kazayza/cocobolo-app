import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../models/dashboard_model.dart';
import '../../../services/app_colors.dart';
import '../../../services/app_haptics.dart';
import '../../../services/design_tokens.dart';
import 'crm_section_header.dart';

/// أسباب الخسارة كما في الصورة المعتمدة: أشرطة متناسبة
/// كحلية، والأكبر مميّز بالذهبي، وكل سبب يعرض عدده ونسبته
/// وقيمته المفقودة دائمًا. اللمس يحدّد السبب كما كان،
/// والخط يتبع إعدادات التطبيق.
class CrmLostReasons extends StatefulWidget {
  final List<LostReasonItem> lostReasons;
  final bool isDark;

  const CrmLostReasons({
    super.key,
    required this.lostReasons,
    required this.isDark,
  });

  @override
  State<CrmLostReasons> createState() => _CrmLostReasonsState();
}

class _CrmLostReasonsState extends State<CrmLostReasons> {
  int _touchedIndex = -1;

  bool get isDark => widget.isDark;

  @override
  Widget build(BuildContext context) {
    if (widget.lostReasons.isEmpty) return const SizedBox.shrink();

    final totalLost = widget.lostReasons.fold<int>(
      0,
      (sum, r) => sum + r.count,
    );
    final totalValue = widget.lostReasons.fold<double>(
      0,
      (sum, r) => sum + r.lostValue,
    );
    final topReason = widget.lostReasons.reduce(
      (a, b) => a.count > b.count ? a : b,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.classicBorder(isDark)),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: isDark ? 0.25 : 0.06),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CrmSectionHeader(
              title: 'أسباب الخسارة',
              icon: Icons.cancel_rounded,
              iconColor: AppColors.error,
              subtitle: '$totalLost فرصة خاسرة',
              isDark: isDark,
            ),
            ...widget.lostReasons.asMap().entries.map((entry) {
              return Padding(
                padding: EdgeInsets.only(
                  bottom: entry.key < widget.lostReasons.length - 1
                      ? AppSpacing.sm
                      : 0,
                ),
                child: _buildReasonItem(
                  entry.value,
                  totalLost,
                  entry.key,
                  isTop: identical(entry.value, topReason),
                ),
              );
            }),
            const SizedBox(height: AppSpacing.md),
            _buildLostValueSummary(totalLost, totalValue, topReason),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 500.ms, delay: 600.ms);
  }

  // === عنصر سبب واحد: شريط متناسب + عدد + نسبة + قيمة ===
  Widget _buildReasonItem(
    LostReasonItem item,
    int total,
    int index, {
    required bool isTop,
  }) {
    final percentage =
        item.percentage ?? (total > 0 ? (item.count / total * 100) : 0.0);
    final isTouched = index == _touchedIndex;
    final barFactor = (percentage / 100).clamp(0.0, 1.0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          AppHaptics.selection();
          setState(() {
            _touchedIndex = _touchedIndex == index ? -1 : index;
          });
        },
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            color: isTouched || isTop
                ? AppColors.classicInner(isDark)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: isTop
                  ? AppColors.gold.withValues(alpha: 0.65)
                  : isTouched
                  ? AppColors.classicGold(isDark).withValues(alpha: 0.45)
                  : AppColors.classicBorder(isDark),
              width: isTop ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // الاسم + شارة الأكبر + النسبة
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.classicText(isDark),
                        fontSize: 14,
                        fontWeight: isTop || isTouched
                            ? FontWeight.w800
                            : FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                  ),
                  if (isTop) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.gold,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: const Text(
                        'الأكبر',
                        maxLines: 1,
                        style: TextStyle(
                          color: AppColors.navy,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    _percent(percentage),
                    maxLines: 1,
                    style: TextStyle(
                      color: isTop
                          ? AppColors.classicGold(isDark)
                          : AppColors.classicText(isDark),
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),

              // الشريط المتناسب مع النسبة
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Stack(
                  children: [
                    Container(
                      height: 10,
                      color: isDark
                          ? AppColors.classicDarkDivider
                          : AppColors.classicLightInner,
                    ),
                    FractionallySizedBox(
                      widthFactor: barFactor,
                      child: Container(
                        height: 10,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: isTop
                                ? const [AppColors.goldLight, AppColors.gold]
                                : isDark
                                ? [
                                    AppColors.classicInfo(true),
                                    AppColors.navyLight,
                                  ]
                                : const [AppColors.navyLight, AppColors.navy],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),

              // العدد + القيمة المفقودة
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _meta(
                    Icons.cancel_rounded,
                    '${item.count} فرصة',
                    AppColors.classicText2(isDark),
                  ),
                  _meta(
                    Icons.payments_rounded,
                    'القيمة المفقودة: ${_money(item.lostValue)}',
                    AppColors.classicError(isDark),
                    bold: true,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _meta(IconData icon, String text, Color color, {bool bold = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 12.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }

  // === ملخص القيمة المفقودة ===
  Widget _buildLostValueSummary(
    int totalLost,
    double totalValue,
    LostReasonItem topReason,
  ) {
    final avgLostValue = totalLost > 0 ? totalValue / totalLost : 0.0;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(1);
              final columns = (constraints.maxWidth >= 280 && scale < 1.45)
                  ? 2
                  : 1;
              final cellWidth =
                  (constraints.maxWidth - AppSpacing.sm * (columns - 1)) /
                  columns;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  SizedBox(
                    width: cellWidth,
                    child: _buildSummaryItem(
                      Icons.payments_rounded,
                      'القيمة المفقودة',
                      _money(totalValue),
                      AppColors.classicError(isDark),
                    ),
                  ),
                  SizedBox(
                    width: cellWidth,
                    child: _buildSummaryItem(
                      Icons.calculate_rounded,
                      'متوسط/فرصة',
                      _money(avgLostValue),
                      AppColors.classicWarning(isDark),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: AppColors.classicGold(isDark),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'السبب الأكبر: ',
                        style: TextStyle(
                          color: AppColors.classicText2(isDark),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      TextSpan(
                        text:
                            '${topReason.name} '
                            '(${topReason.count} فرصة - '
                            '${_money(topReason.lostValue)})',
                        style: TextStyle(
                          color: AppColors.classicError(isDark),
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(height: 1.35),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem(
    IconData icon,
    String label,
    String value,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.classicText2(isDark),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 15,
              fontWeight: FontWeight.w900,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }

  // === Helpers ===

  /// مبلغ بفواصل آلاف + «ج.م» دون اختصار يخفي الرقم الحقيقي.
  String _money(double amount) => '${_grouped(amount)} ج.م';

  String _grouped(double amount) {
    final negative = amount < 0;
    final abs = amount.abs();
    final fixed = abs.toStringAsFixed(2);
    final parts = fixed.split('.');
    final intPart = parts[0];
    final buffer = StringBuffer();
    for (var i = 0; i < intPart.length; i++) {
      if (i > 0 && (intPart.length - i) % 3 == 0) buffer.write(',');
      buffer.write(intPart[i]);
    }
    var fraction = parts.length > 1 ? parts[1] : '';
    fraction = fraction.replaceAll(RegExp(r'0+$'), '');
    final result = fraction.isEmpty ? buffer.toString() : '$buffer.$fraction';
    return negative ? '-$result' : result;
  }

  String _percent(double value) {
    final text = value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(1);
    return '$text%';
  }
}
