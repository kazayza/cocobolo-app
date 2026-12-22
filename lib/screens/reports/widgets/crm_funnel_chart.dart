import 'package:flutter/material.dart';

import '../../../services/app_colors.dart';
import '../../../services/design_tokens.dart';
import '../../../models/dashboard_model.dart';

/// قمع المبيعات بأشرطة أفقية متناسبة مع عدد كل مرحلة.
///
/// كحلي للمراحل وذهبي لمرحلة النجاح، وكل مرحلة تعرض العدد
/// والقيمة المتوقعة والفعلية ونسبتها من المرحلة السابقة ومن
/// الإجمالي، محسوبة من نفس الأرقام. اللمس يفتح تفاصيل المرحلة
/// كما كان، والخط يتبع إعدادات المستخدم.
class CrmFunnelChart extends StatefulWidget {
  final List<FunnelItem> funnel;
  final bool isDark;

  const CrmFunnelChart({super.key, required this.funnel, required this.isDark});

  @override
  State<CrmFunnelChart> createState() => _CrmFunnelChartState();
}

class _CrmFunnelChartState extends State<CrmFunnelChart> {
  int? _selectedIndex;

  bool get _isDark => widget.isDark;

  @override
  Widget build(BuildContext context) {
    final totalCount = widget.funnel.fold<int>(
      0,
      (sum, item) => sum + item.count,
    );
    final maxCount = widget.funnel.fold<int>(
      0,
      (max, item) => item.count > max ? item.count : max,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.classicCard(_isDark),
          borderRadius: AppRadius.all(AppRadius.xl),
          border: Border.all(color: AppColors.classicBorder(_isDark)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: _isDark ? 0.22 : 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(totalCount),
            ...widget.funnel.asMap().entries.map((entry) {
              return _buildStageRow(
                item: entry.value,
                index: entry.key,
                totalCount: totalCount,
                maxCount: maxCount,
              );
            }),
            if (_selectedIndex != null &&
                _selectedIndex! < widget.funnel.length) ...[
              const SizedBox(height: 12),
              _buildSelectedDetails(widget.funnel[_selectedIndex!]),
            ],
            const SizedBox(height: 12),
            _buildTotalValues(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(int totalCount) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 26,
            decoration: BoxDecoration(
              color: AppColors.classicGold(_isDark),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: (_isDark ? AppColors.classicGold(true) : AppColors.navy)
                  .withValues(alpha: 0.12),
              borderRadius: AppRadius.all(AppRadius.sm),
            ),
            child: Icon(
              Icons.filter_alt_rounded,
              color: _isDark ? AppColors.classicGold(true) : AppColors.navy,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مراحل المبيعات',
                  style: TextStyle(
                    color: AppColors.classicText(_isDark),
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'من الفرص إلى الإغلاق',
                  style: TextStyle(
                    color: AppColors.classicText2(_isDark),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'إجمالي',
                style: TextStyle(
                  color: AppColors.classicText2(_isDark),
                  fontSize: 11,
                ),
              ),
              Text(
                '$totalCount فرصة',
                style: TextStyle(
                  color: AppColors.classicText(_isDark),
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // === مرحلة واحدة: اسم وعدد وشريط متناسب وقيم ونسب ===
  Widget _buildStageRow({
    required FunnelItem item,
    required int index,
    required int totalCount,
    required int maxCount,
  }) {
    final isSuccess = _isSuccessStage(item);
    final isSelected = _selectedIndex == index;
    final barColors = isSuccess
        ? AppColors.classicGoldGradient(_isDark)
        : (_isDark
              ? const [Color(0xFF6B97BC), AppColors.navyLight]
              : const [AppColors.navyLight, AppColors.navy]);
    final accent = isSuccess
        ? AppColors.classicGold(_isDark)
        : (_isDark ? AppColors.classicInfo(true) : AppColors.navy);
    final fraction = maxCount > 0 ? item.count / maxCount : 0.0;
    final ofTotal = totalCount > 0 ? item.count / totalCount * 100 : 0.0;
    final prevCount = index > 0 ? widget.funnel[index - 1].count : 0;
    final ofPrev = index > 0 && prevCount > 0
        ? item.count / prevCount * 100
        : null;

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedIndex = _selectedIndex == index ? null : index;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? accent.withValues(alpha: 0.08)
              : Colors.transparent,
          borderRadius: AppRadius.all(AppRadius.md),
          border: Border.all(
            color: isSelected
                ? accent.withValues(alpha: 0.4)
                : Colors.transparent,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.stageNameAr,
                    style: TextStyle(
                      color: isSuccess
                          ? AppColors.classicGold(_isDark)
                          : AppColors.classicText(_isDark),
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${item.count}',
                  style: TextStyle(
                    color: AppColors.classicText(_isDark),
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  'فرصة',
                  style: TextStyle(
                    color: AppColors.classicText2(_isDark),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              height: 11,
              decoration: BoxDecoration(
                color: AppColors.classicInner(_isDark),
                borderRadius: AppRadius.all(AppRadius.pill),
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: fraction.clamp(0.0, 1.0)),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) {
                    return FractionallySizedBox(
                      widthFactor: item.count > 0
                          ? value.clamp(0.02, 1.0)
                          : 0.0,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: barColors),
                          borderRadius: AppRadius.all(AppRadius.pill),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 3,
              children: [
                _buildMetaText('متوقعة: ${_money(item.totalValue)}'),
                _buildMetaText('فعلية: ${_money(item.actualValue)}'),
                _buildMetaText(
                  '${ofTotal.toStringAsFixed(0)}% من الإجمالي',
                  color: accent,
                  bold: true,
                ),
                if (ofPrev != null)
                  _buildMetaText(
                    '${ofPrev.toStringAsFixed(0)}% من السابق',
                    color: accent,
                    bold: true,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetaText(String text, {Color? color, bool bold = false}) {
    return Text(
      text,
      style: TextStyle(
        color: color ?? AppColors.classicText2(_isDark),
        fontSize: 11,
        fontWeight: bold ? FontWeight.bold : FontWeight.w500,
      ),
    );
  }

  bool _isSuccessStage(FunnelItem item) {
    final ar = item.stageNameAr;
    final en = item.stageName.toLowerCase();
    return ar.contains('ناجح') ||
        ar.contains('مكسب') ||
        ar.contains('رابح') ||
        ar.contains('فاز') ||
        en.contains('won') ||
        en.contains('success');
  }

  // === تفاصيل العنصر المختار ===
  Widget _buildSelectedDetails(FunnelItem item) {
    final accent = _isSuccessStage(item)
        ? AppColors.classicGold(_isDark)
        : (_isDark ? AppColors.classicInfo(true) : AppColors.navy);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 20,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.stageNameAr,
                  style: TextStyle(
                    color: AppColors.classicText(_isDark),
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildDetailItem(
                  Icons.insights_outlined,
                  'العدد',
                  '${item.count}',
                  accent,
                ),
              ),
              _buildDetailDivider(),
              Expanded(
                child: _buildDetailItem(
                  Icons.payments_outlined,
                  'القيمة المتوقعة',
                  _money(item.totalValue),
                  AppColors.classicInfo(_isDark),
                ),
              ),
              _buildDetailDivider(),
              Expanded(
                child: _buildDetailItem(
                  Icons.account_balance_wallet_outlined,
                  'القيمة الفعلية',
                  _money(item.actualValue),
                  AppColors.classicSuccess(_isDark),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailItem(
    IconData icon,
    String label,
    String value,
    Color color,
  ) {
    return Column(
      children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: AppColors.classicText2(_isDark),
            fontSize: 11,
          ),
          textAlign: TextAlign.center,
          maxLines: 2,
        ),
      ],
    );
  }

  Widget _buildDetailDivider() {
    return Container(
      width: 1,
      height: 52,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: AppColors.classicBorder(_isDark),
    );
  }

  // === إجمالي القيم ===
  Widget _buildTotalValues() {
    final totalExpected = widget.funnel.fold<double>(
      0,
      (sum, item) => sum + item.totalValue,
    );
    final totalActual = widget.funnel.fold<double>(
      0,
      (sum, item) => sum + item.actualValue,
    );
    final gap = totalExpected - totalActual;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.classicInner(_isDark),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.classicBorder(_isDark)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _buildDetailItem(
              Icons.payments_outlined,
              'المتوقعة',
              _money(totalExpected),
              AppColors.classicInfo(_isDark),
            ),
          ),
          _buildDetailDivider(),
          Expanded(
            child: _buildDetailItem(
              Icons.account_balance_wallet_outlined,
              'الفعلية',
              _money(totalActual),
              AppColors.classicSuccess(_isDark),
            ),
          ),
          _buildDetailDivider(),
          Expanded(
            child: _buildDetailItem(
              Icons.trending_down_rounded,
              'الفجوة',
              _money(gap),
              gap > 0
                  ? AppColors.classicError(_isDark)
                  : AppColors.classicSuccess(_isDark),
            ),
          ),
        ],
      ),
    );
  }

  // === تنسيق الأموال: فواصل آلاف + ج.م، بلا اختصارات ===
  String _money(double amount) {
    final negative = amount < 0;
    final digits = amount.abs().toStringAsFixed(0);
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return '${negative ? '-' : ''}$buffer ج.م';
  }
}
