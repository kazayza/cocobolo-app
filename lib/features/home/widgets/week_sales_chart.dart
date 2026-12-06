import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';

import '../../../services/app_colors.dart';
import '../providers/home_provider.dart';

/// ─────────────────────────────────────────────────────────────
///  «مبيعات الأسبوع» — رسم خطي لسبعة أيام من ملخص اللوحة
///  مع وسم الذروة (اليوم + القيمة) وشارة نسبة التغيّر عن الأسبوع الماضي.
///
///  مصدر البيانات (يُقرأ دفاعيًا لحين إضافته في الـ API):
///    summary['salesWeek']          قائمة ٧ أيام، كل عنصر رقم أو
///                                  {Amount|Total|Value, Date?}
///    summary['salesPrevWeekTotal'] إجمالي الأسبوع الماضي لحساب الشارة
///  بدون القائمة تُخفى البطاقة كلها.
/// ─────────────────────────────────────────────────────────────
class WeekSalesChart extends StatelessWidget {
  const WeekSalesChart({super.key});

  static final NumberFormat _fmt = NumberFormat('#,##0');

  static const List<String> _dayNames = [
    'اثنين',
    'ثلاثاء',
    'أربعاء',
    'خميس',
    'جمعة',
    'سبت',
    'أحد',
  ];

  static double _value(dynamic item) {
    if (item is num) return item.toDouble();
    if (item is Map) {
      final v = item['Amount'] ?? item['Total'] ?? item['Value'] ?? item['value'] ?? item['amount'];
      if (v is num) return v.toDouble();
      return double.tryParse('${v ?? ''}') ?? 0;
    }
    return 0;
  }

  static String _dayLabel(dynamic item, int index) {
    if (item is Map) {
      final d = item['Date'] ?? item['date'];
      final parsed = DateTime.tryParse('${d ?? ''}');
      if (parsed != null) return _dayNames[parsed.weekday - 1];
      final name = item['Day'] ?? item['day'];
      if (name != null && '$name'.isNotEmpty && name is! num) return '$name';
    }
    // افتراضيًا: آخر ٧ أيام وآخرها اليوم
    final date = DateTime.now().subtract(Duration(days: 6 - index));
    return _dayNames[date.weekday - 1];
  }

  static String _compact(double v) {
    if (v >= 1000) {
      final k = v / 1000;
      final s = k >= 100 ? k.toStringAsFixed(0) : k.toStringAsFixed(1);
      return '$s ألف';
    }
    return _fmt.format(v);
  }

  @override
  Widget build(BuildContext context) {
    final summary = context.watch<HomeProvider>().summary;
    final raw = summary['salesWeek'];
    if (raw is! List || raw.length < 2) return const SizedBox.shrink();

    final items = raw.take(7).toList();
    final values = [for (var i = 0; i < items.length; i++) _value(items[i])];
    // المحور يمينًا إلى يسار: أقدم يوم (سبت) عند أقصى قيمة x
    final spots = [
      for (var i = 0; i < values.length; i++)
        FlSpot((values.length - 1 - i).toDouble(), values[i]),
    ];

    var maxY = values.reduce(math.max);
    if (maxY <= 0) maxY = 1;
    final peakIndex = values.indexOf(values.reduce(math.max));

    // شارة التغيّر عن الأسبوع الماضي
    String? changeBadge;
    final prev = summary['salesPrevWeekTotal'];
    final prevTotal = prev is num ? prev.toDouble() : double.tryParse('${prev ?? ''}') ?? 0;
    if (prevTotal > 0) {
      final curTotal = values.fold<double>(0, (a, b) => a + b);
      final pct = ((curTotal - prevTotal) / prevTotal) * 100;
      changeBadge = '${pct >= 0 ? '' : '-'}${pct.abs().toStringAsFixed(0)}%${pct >= 0 ? '+' : ''}';
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = AppColors.classicGold(isDark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.classicCard(isDark),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.classicBorder(isDark)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'مبيعات الأسبوع',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                  ),
                  if (changeBadge != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: changeBadge.startsWith('-')
                              ? AppColors.classicError(isDark).withValues(alpha: 0.5)
                              : AppColors.classicSuccess(isDark).withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        'عن الأسبوع الماضي $changeBadge',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: changeBadge.startsWith('-')
                              ? AppColors.classicError(isDark)
                              : AppColors.classicSuccess(isDark),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 170,
                child: Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 22),
                      child: LineChart(
                        LineChartData(
                          minY: 0,
                          maxY: maxY * 1.12,
                          gridData: const FlGridData(show: false),
                          titlesData: FlTitlesData(
                            leftTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false),
                            ),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                reservedSize: 20,
                                interval: 1,
                                getTitlesWidget: (value, meta) {
                                  final i = items.length - 1 - value.toInt();
                                  if (i < 0 || i >= items.length) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      _dayLabel(items[i], i),
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        color: AppColors.classicText2(isDark),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          borderData: FlBorderData(show: false),
                          lineTouchData: const LineTouchData(enabled: false),
                          lineBarsData: [
                            LineChartBarData(
                              spots: spots,
                              isCurved: false,
                              color: gold,
                              barWidth: 2,
                              isStrokeCapRound: true,
                              dotData: FlDotData(
                                show: true,
                                getDotPainter: (spot, percent, bar, index) =>
                                    FlDotCirclePainter(
                                  radius: index == peakIndex ? 4 : 2.5,
                                  color: index == peakIndex
                                      ? gold
                                      : AppColors.classicCard(isDark),
                                  strokeWidth: 1.5,
                                  strokeColor: gold,
                                ),
                              ),
                              belowBarData: BarAreaData(
                                show: true,
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    gold.withValues(alpha: 0.18),
                                    gold.withValues(alpha: 0.01),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        duration: const Duration(milliseconds: 400),
                      ),
                    ),
                    // وسم الذروة: اليوم + القيمة فوق أعلى نقطة
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Align(
                        alignment: Alignment(
                          // تحويل موضع النقطة لمحاذاة -1..1 (يُعكس في RTL)
                          items.length < 2
                              ? 0
                              : 1 -
                                  ((items.length - 1 - peakIndex) /
                                          (items.length - 1)) *
                                      2,
                          -1,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.classicInner(isDark),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${_dayLabel(items[peakIndex], peakIndex)} '
                            '${_compact(values[peakIndex])}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: gold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
