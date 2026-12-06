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

  /// فرق اليوم عن أمس من سلسلة CSV («1,2,3») — «+1»/«−1» أو '' بلا بيانات
  static String _diffTrendFromCsv(String? csv) {
    final parts = _csvNumbers(csv);
    if (parts.length < 2) return '';
    final diff = parts.last - parts[parts.length - 2];
    if (diff == 0) return '';
    return diff > 0 ? '+$diff' : '−${diff.abs()}';
  }

  /// نسبة تغيّر اليوم عن أمس من سلسلة CSV — «+12%»/«−8%» أو '' بلا بيانات
  static String _pctTrendFromCsv(String? csv) {
    final parts = _csvNumbers(csv);
    if (parts.length < 2) return '';
    final prev = parts[parts.length - 2];
    if (prev <= 0) return '';
    final pct = ((parts.last - prev) / prev * 100).round();
    if (pct == 0) return '';
    return pct > 0 ? '+$pct%' : '−${pct.abs()}%';
  }

  static List<double> _csvNumbers(String? csv) {
    if (csv == null || csv.trim().isEmpty) return const [];
    return [
      for (final part in csv.split(','))
        if (double.tryParse(part.trim()) != null)
          double.parse(part.trim()),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final summary = context.watch<HomeProvider>().summary;

    // مفاتيح /api/dashboard الفعلية: newClientsToday و openOpportunities
    // (وليس leads/opportunities) — القِدم تُبقى احتياطًا فقط
    final sales = _asDouble(summary['salesToday']);
    final newClients = _asInt(
      summary['newClientsToday'] ?? summary['leads'] ?? summary['totalClients'],
    );
    final openOpps = _asInt(
      summary['openOpportunities'] ?? summary['opportunities'],
    );
    final pendingInvoices = _asInt(
      summary['pendingInvoices'] ?? summary['pendingApprovals'],
    );
    // اتجاهات حقيقية من سلاسل آخر ٧ أيام (CSV) — فارغة إن لم توفّرها
    // الخلفية بدلًا من «+0» مضلّل
    final salesTrend = _pctTrendFromCsv(summary['salesTrend7']?.toString());
    final clientsTrend = _diffTrendFromCsv(summary['clientsTrend7']?.toString());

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
                decoration: BoxDecoration(
                  color: AppColors.classicSuccess(isDark),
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
                  target: sales,
                  format: (v) => _compact.format(v),
                  trend: salesTrend,
                  isDark: isDark,
                  gold: true,
                ),
                _Divider(isDark: isDark),
                _NumberCell(
                  label: 'عملاء جدد',
                  target: newClients,
                  format: (v) => '${v.round()}',
                  trend: clientsTrend,
                  isDark: isDark,
                ),
                _Divider(isDark: isDark),
                _NumberCell(
                  label: 'فرص مفتوحة',
                  target: openOpps,
                  format: (v) => '${v.round()}',
                  trend: '',
                  isDark: isDark,
                ),
                _Divider(isDark: isDark),
                _NumberCell(
                  label: 'فواتير معلقة',
                  target: pendingInvoices,
                  format: (v) => '${v.round()}',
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
  final num target;
  final String Function(num) format;
  final String trend;
  final bool isDark;
  final bool danger;
  final bool gold;

  const _NumberCell({
    required this.label,
    required this.target,
    required this.format,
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
                      ? AppColors.classicError(isDark)
                      : AppColors.classicSuccess(isDark),
                ),
              if (trend.isNotEmpty) const SizedBox(width: 2),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  // عدّاد تصاعدي سريع عند ظهور الأرقام (اقتراح مُعتمد)
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: target.toDouble()),
                    duration: const Duration(milliseconds: 650),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => Text(
                      format(target is int ? v.round() : v),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: danger
                            ? AppColors.classicError(isDark)
                            : gold
                                ? AppColors.classicGold(isDark)
                                : AppColors.classicText(isDark),
                      ),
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
