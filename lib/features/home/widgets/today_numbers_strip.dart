import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../../services/app_colors.dart';
import '../providers/home_provider.dart';

/// «أرقام اليوم» — شريط أربعة أرقام من ملخص لوحة البيانات:
/// مبيعات اليوم، عملاء جدد، فرص مفتوحة، فواتير معلقة — مع أسهم اتجاه.
class TodayNumbersStrip extends StatelessWidget {
  const TodayNumbersStrip({super.key});

  static final NumberFormat _compact = NumberFormat.compact(locale: 'ar');

  int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('${v ?? ''}') ?? 0;
  }

  double _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse('${v ?? ''}') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final summary = context.watch<HomeProvider>().summary;

    final sales = _asDouble(summary['salesToday']);
    final newClients = _asInt(summary['leads'] ?? summary['totalClients']);
    final openOpps = _asInt(summary['opportunities']);
    final pendingInvoices = _asInt(
      summary['pendingInvoices'] ?? summary['pendingApprovals'],
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'أرقام اليوم',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText(isDark),
                ),
              ),
              const Spacer(),
              // مؤشر «مباشر»
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: AppColors.classicSuccess,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                'مباشر',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.classicText2(isDark),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Row(
              children: [
                _NumberCell(
                  label: 'مبيعات',
                  value: _compact.format(sales),
                  trend: summary['salesTodayTrend']?.toString() ?? '',
                  isDark: isDark,
                  gold: true,
                ),
                _Divider(isDark: isDark),
                _NumberCell(
                  label: 'عملاء جدد',
                  value: '$newClients',
                  // شارة الاتجاه تظهر فقط إذا وُجد مفتاحها فعليًا في
                  // الملخص — لا نختلق «+0» عند غيابه.
                  trend: summary['leadsTrend'] == null
                      ? ''
                      : '+${_asInt(summary['leadsTrend'])}',
                  isDark: isDark,
                ),
                _Divider(isDark: isDark),
                _NumberCell(
                  label: 'فرص مفتوحة',
                  value: '$openOpps',
                  trend: '',
                  isDark: isDark,
                ),
                _Divider(isDark: isDark),
                _NumberCell(
                  label: 'فواتير معلقة',
                  value: '$pendingInvoices',
                  trend: '',
                  isDark: isDark,
                  danger: pendingInvoices > 0,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  final bool isDark;
  const _Divider({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 36,
      color: AppColors.classicBorder(isDark),
    );
  }
}

class _NumberCell extends StatelessWidget {
  final String label;
  final String value;
  final String trend;
  final bool isDark;
  final bool danger;
  final bool gold;

  const _NumberCell({
    required this.label,
    required this.value,
    required this.trend,
    required this.isDark,
    this.danger = false,
    this.gold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: AppColors.classicText2(isDark),
            ),
          ),
          const SizedBox(height: 5),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (trend.isNotEmpty)
                Icon(
                  trend.startsWith('-')
                      ? Icons.arrow_downward_rounded
                      : Icons.arrow_upward_rounded,
                  size: 11,
                  color: trend.startsWith('-')
                      ? AppColors.classicError
                      : AppColors.classicSuccess,
                ),
              if (trend.isNotEmpty) const SizedBox(width: 2),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: danger
                          ? AppColors.classicError
                          : gold
                              ? AppColors.classicGold(isDark)
                              : AppColors.classicText(isDark),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
