import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';

import '../../../services/app_colors.dart';
import '../../../services/design_tokens.dart';
import '../../../models/dashboard_model.dart';

/// اتجاه المبيعات بخطوط كحلية وذهبية ولمس يعرض القيم.
///
/// مفاتيح السلاسل الأربع كما كانت (الفرص/المكسبة/الخاسرة/الإيراد)،
/// وشارة أفضل يوم، وارتفاع يتناسب مع مقياس خط المستخدم، وتواريخ
/// عربية عند توفر تاريخ قابل للقراءة في التسمية.
class CrmTrendChart extends StatefulWidget {
  final TrendData trend;
  final bool isDark;

  const CrmTrendChart({super.key, required this.trend, required this.isDark});

  @override
  State<CrmTrendChart> createState() => _CrmTrendChartState();
}

class _CrmTrendChartState extends State<CrmTrendChart> {
  bool _showOpportunities = true;
  bool _showWon = true;
  bool _showLost = false;
  bool _showRevenue = false;
  int? _touchedIndex;

  bool get _isDark => widget.isDark;

  Color get _oppColor => _isDark ? AppColors.classicInfo(true) : AppColors.navy;
  Color get _wonColor => AppColors.classicGold(_isDark);
  Color get _lostColor => AppColors.classicError(_isDark);
  Color get _revenueColor => AppColors.classicSuccess(_isDark);

  @override
  Widget build(BuildContext context) {
    final data = widget.trend.data;
    if (data.isEmpty) return const SizedBox.shrink();

    // ارتفاع الرسم يتناسب مع مقياس خط إعدادات المستخدم.
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final chartHeight = (210 * textScale.clamp(1.0, 1.6)).clamp(210.0, 320.0);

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
            _buildHeader(data),
            _buildToggleButtons(),
            const SizedBox(height: 14),
            SizedBox(
              height: chartHeight,
              child: LineChart(
                _buildChartData(data),
                duration: const Duration(milliseconds: 500),
              ),
            ),
            if (_touchedIndex != null && _touchedIndex! < data.length) ...[
              const SizedBox(height: 10),
              _buildTouchInfo(data[_touchedIndex!]),
            ],
            const SizedBox(height: 12),
            _buildQuickSummary(data),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(List<TrendItem> data) {
    final bestDay = _bestDay(data);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
              Icons.trending_up_rounded,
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
                  'اتجاه المبيعات',
                  style: TextStyle(
                    color: AppColors.classicText(_isDark),
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  widget.trend.type == 'monthly' ? 'عرض شهري' : 'عرض يومي',
                  style: TextStyle(
                    color: AppColors.classicText2(_isDark),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          if (bestDay != null && bestDay.wonDeals > 0)
            Flexible(child: _buildBestDayBadge(bestDay)),
        ],
      ),
    );
  }

  // === شارة أفضل يوم ===
  Widget _buildBestDayBadge(TrendItem bestDay) {
    final gold = AppColors.classicGold(_isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: _isDark ? 0.18 : 0.16),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.emoji_events_outlined, color: gold, size: 18),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'أفضل يوم',
                  style: TextStyle(
                    color: gold,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${_arabicDate(bestDay.label)} • ${bestDay.wonDeals} صفقة',
                  style: TextStyle(
                    color: AppColors.classicText(_isDark),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (bestDay.revenue > 0)
                  Text(
                    'إيراد ${_money(bestDay.revenue)}',
                    style: TextStyle(
                      color: AppColors.classicText2(_isDark),
                      fontSize: 11,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  TrendItem? _bestDay(List<TrendItem> data) {
    TrendItem? best;
    for (final item in data) {
      if (best == null || item.wonDeals > best.wonDeals) best = item;
    }
    return best;
  }

  // === أزرار التبديل (وسيلة إيضاح السلاسل) ===
  Widget _buildToggleButtons() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          _buildToggleChip(
            'الفرص',
            _showOpportunities,
            _oppColor,
            (v) => setState(() => _showOpportunities = v),
          ),
          _buildToggleChip(
            'المكسبة',
            _showWon,
            _wonColor,
            (v) => setState(() => _showWon = v),
          ),
          _buildToggleChip(
            'الخاسرة',
            _showLost,
            _lostColor,
            (v) => setState(() => _showLost = v),
          ),
          _buildToggleChip(
            'الإيراد',
            _showRevenue,
            _revenueColor,
            (v) => setState(() => _showRevenue = v),
          ),
        ],
      ),
    );
  }

  Widget _buildToggleChip(
    String label,
    bool isActive,
    Color color,
    ValueChanged<bool> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: GestureDetector(
        onTap: () => onChanged(!isActive),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: isActive
                ? color.withValues(alpha: 0.14)
                : AppColors.classicInner(_isDark),
            borderRadius: AppRadius.all(AppRadius.pill),
            border: Border.all(
              color: isActive ? color : AppColors.classicBorder(_isDark),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: isActive ? color : AppColors.classicHint(_isDark),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: isActive
                      ? AppColors.classicText(_isDark)
                      : AppColors.classicText2(_isDark),
                  fontSize: 12,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // === بطاقة قيم نقطة اللمس ===
  Widget _buildTouchInfo(TrendItem item) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.classicInner(_isDark),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.classicBorder(_isDark)),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.calendar_month_outlined,
                color: AppColors.classicGold(_isDark),
                size: 17,
              ),
              const SizedBox(width: 6),
              Text(
                _arabicDate(item.label),
                style: TextStyle(
                  color: AppColors.classicText(_isDark),
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          if (_showOpportunities)
            _buildTouchItem('فرص', '${item.totalOpportunities}', _oppColor),
          if (_showWon) _buildTouchItem('مكسبة', '${item.wonDeals}', _wonColor),
          if (_showLost)
            _buildTouchItem('خاسرة', '${item.lostDeals}', _lostColor),
          if (_showRevenue)
            _buildTouchItem('إيراد', _money(item.revenue), _revenueColor),
        ],
      ),
    );
  }

  Widget _buildTouchItem(String label, String value, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: AppColors.classicText2(_isDark),
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  // === بناء بيانات الرسم ===
  LineChartData _buildChartData(List<TrendItem> data) {
    final maxY = _calculateMaxY(data);
    final series = _visibleSeries(data);

    return LineChartData(
      gridData: FlGridData(
        show: true,
        drawVerticalLine: false,
        horizontalInterval: maxY > 0 ? maxY / 4 : 1,
        getDrawingHorizontalLine: (value) {
          return FlLine(
            color: AppColors.classicBorder(_isDark).withValues(alpha: 0.7),
            strokeWidth: 0.7,
            dashArray: [5, 5],
          );
        },
      ),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(
          sideTitles: SideTitles(showTitles: false),
        ),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 46,
            getTitlesWidget: (value, meta) {
              if (value == meta.max || value == meta.min) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsetsDirectional.only(end: 5),
                child: Text(
                  _grouped(value),
                  style: TextStyle(
                    color: AppColors.classicHint(_isDark),
                    fontSize: 11,
                  ),
                  textAlign: TextAlign.end,
                ),
              );
            },
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 30,
            interval: _calculateLabelInterval(data.length),
            getTitlesWidget: (value, meta) {
              final index = value.toInt();
              if (index < 0 || index >= data.length) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Text(
                  _arabicDate(data[index].label, short: true),
                  style: TextStyle(
                    color: AppColors.classicHint(_isDark),
                    fontSize: 11,
                  ),
                ),
              );
            },
          ),
        ),
      ),
      borderData: FlBorderData(show: false),
      minX: 0,
      maxX: data.length > 1 ? (data.length - 1).toDouble() : 1,
      minY: 0,
      maxY: maxY,
      lineTouchData: LineTouchData(
        enabled: true,
        handleBuiltInTouches: true,
        touchCallback: (event, response) {
          if (event is FlTapUpEvent || event is FlLongPressEnd) {
            setState(() => _touchedIndex = null);
          } else if (response != null &&
              response.lineBarSpots != null &&
              response.lineBarSpots!.isNotEmpty) {
            setState(() {
              _touchedIndex = response.lineBarSpots!.first.x.toInt();
            });
          }
        },
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (_) => AppColors.navy,
          tooltipPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 7,
          ),
          getTooltipItems: (spots) {
            return spots.map((spot) {
              if (spot.barIndex < 0 || spot.barIndex >= series.length) {
                return null;
              }
              final item = data[spot.x.toInt().clamp(0, data.length - 1)];
              final s = series[spot.barIndex];
              return LineTooltipItem(
                '${s.label}: ${s.valueText(item)}',
                const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              );
            }).toList();
          },
        ),
        getTouchedSpotIndicator: (barData, spotIndexes) {
          return spotIndexes.map((index) {
            return TouchedSpotIndicatorData(
              FlLine(
                color: AppColors.gold.withValues(alpha: 0.6),
                strokeWidth: 1,
                dashArray: [4, 4],
              ),
              FlDotData(
                getDotPainter: (spot, percent, barData, index) {
                  return FlDotCirclePainter(
                    radius: 5,
                    color: barData.color ?? Colors.white,
                    strokeWidth: 2,
                    strokeColor: Colors.white,
                  );
                },
              ),
            );
          }).toList();
        },
      ),
      lineBarsData: series.map((s) => s.line).toList(),
    );
  }

  // === السلاسل الظاهرة بنفس ترتيب خطوط الرسم ===
  List<_Series> _visibleSeries(List<TrendItem> data) {
    final series = <_Series>[];

    if (_showOpportunities) {
      series.add(
        _Series(
          label: 'فرص',
          valueText: (item) => '${item.totalOpportunities}',
          line: _createLine(
            data
                .asMap()
                .entries
                .map(
                  (e) => FlSpot(
                    e.key.toDouble(),
                    e.value.totalOpportunities.toDouble(),
                  ),
                )
                .toList(),
            _oppColor,
          ),
        ),
      );
    }

    if (_showWon) {
      series.add(
        _Series(
          label: 'مكسبة',
          valueText: (item) => '${item.wonDeals}',
          line: _createLine(
            data
                .asMap()
                .entries
                .map(
                  (e) => FlSpot(e.key.toDouble(), e.value.wonDeals.toDouble()),
                )
                .toList(),
            _wonColor,
          ),
        ),
      );
    }

    if (_showLost) {
      series.add(
        _Series(
          label: 'خاسرة',
          valueText: (item) => '${item.lostDeals}',
          line: _createLine(
            data
                .asMap()
                .entries
                .map(
                  (e) => FlSpot(e.key.toDouble(), e.value.lostDeals.toDouble()),
                )
                .toList(),
            _lostColor,
          ),
        ),
      );
    }

    if (_showRevenue) {
      final maxRevenue = data.fold<double>(
        0,
        (max, item) => item.revenue > max ? item.revenue : max,
      );
      final divisor = maxRevenue > 0 ? maxRevenue / _getMaxCount(data) : 1;

      series.add(
        _Series(
          label: 'إيراد',
          valueText: (item) => _money(item.revenue),
          line: _createLine(
            data
                .asMap()
                .entries
                .map(
                  (e) => FlSpot(
                    e.key.toDouble(),
                    divisor > 0 ? e.value.revenue / divisor : 0,
                  ),
                )
                .toList(),
            _revenueColor,
            isDashed: true,
          ),
        ),
      );
    }

    return series;
  }

  LineChartBarData _createLine(
    List<FlSpot> spots,
    Color color, {
    bool isDashed = false,
  }) {
    return LineChartBarData(
      spots: spots,
      isCurved: true,
      curveSmoothness: 0.3,
      color: color,
      barWidth: 2.8,
      isStrokeCapRound: true,
      dashArray: isDashed ? [5, 5] : null,
      dotData: FlDotData(
        show: spots.length <= 15,
        getDotPainter: (spot, percent, barData, index) {
          return FlDotCirclePainter(
            radius: 3,
            color: color,
            strokeWidth: 1.5,
            strokeColor: AppColors.classicCard(_isDark),
          );
        },
      ),
      belowBarData: BarAreaData(
        show: true,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.16), color.withValues(alpha: 0.0)],
        ),
      ),
    );
  }

  // === ملخص سريع ===
  Widget _buildQuickSummary(List<TrendItem> data) {
    final totalOpp = data.fold<int>(
      0,
      (sum, item) => sum + item.totalOpportunities,
    );
    final totalWon = data.fold<int>(0, (sum, item) => sum + item.wonDeals);
    final totalLost = data.fold<int>(0, (sum, item) => sum + item.lostDeals);
    final totalRevenue = data.fold<double>(
      0,
      (sum, item) => sum + item.revenue,
    );
    final avgPerDay = data.isNotEmpty
        ? (totalOpp / data.length).toStringAsFixed(1)
        : '0';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.classicInner(_isDark),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.classicBorder(_isDark)),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildSummaryItem(
                  Icons.insights_outlined,
                  'إجمالي',
                  '$totalOpp',
                  _oppColor,
                ),
              ),
              _buildSummaryDivider(),
              Expanded(
                child: _buildSummaryItem(
                  Icons.handshake_outlined,
                  'مكسبة',
                  '$totalWon',
                  _wonColor,
                ),
              ),
              _buildSummaryDivider(),
              Expanded(
                child: _buildSummaryItem(
                  Icons.trending_down_rounded,
                  'خاسرة',
                  '$totalLost',
                  _lostColor,
                ),
              ),
              _buildSummaryDivider(),
              Expanded(
                child: _buildSummaryItem(
                  Icons.calendar_month_outlined,
                  'متوسط/يوم',
                  avgPerDay,
                  _wonColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.payments_outlined, color: _revenueColor, size: 17),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'إجمالي الإيراد: ${_money(totalRevenue)}',
                    style: TextStyle(
                      color: AppColors.classicText(_isDark),
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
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

  Widget _buildSummaryItem(
    IconData icon,
    String label,
    String value,
    Color color,
  ) {
    return Column(
      children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(height: 3),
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

  Widget _buildSummaryDivider() {
    return Container(
      width: 1,
      height: 54,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: AppColors.classicBorder(_isDark),
    );
  }

  // === Helpers ===
  double _calculateMaxY(List<TrendItem> data) {
    double maxVal = 0;
    for (final item in data) {
      if (_showOpportunities && item.totalOpportunities > maxVal) {
        maxVal = item.totalOpportunities.toDouble();
      }
      if (_showWon && item.wonDeals > maxVal) {
        maxVal = item.wonDeals.toDouble();
      }
      if (_showLost && item.lostDeals > maxVal) {
        maxVal = item.lostDeals.toDouble();
      }
      if (_showRevenue) {
        final maxCount = _getMaxCount(data);
        if (maxCount > maxVal) maxVal = maxCount;
      }
    }
    return maxVal > 0 ? maxVal * 1.2 : 10;
  }

  double _getMaxCount(List<TrendItem> data) {
    double maxVal = 0;
    for (final item in data) {
      if (item.totalOpportunities > maxVal) {
        maxVal = item.totalOpportunities.toDouble();
      }
      if (item.wonDeals > maxVal) maxVal = item.wonDeals.toDouble();
    }
    return maxVal > 0 ? maxVal : 1;
  }

  double _calculateLabelInterval(int dataLength) {
    if (dataLength <= 7) return 1;
    if (dataLength <= 15) return 2;
    if (dataLength <= 30) return 5;
    return (dataLength / 6).roundToDouble();
  }

  /// تاريخ عربي من التسمية إن كانت تاريخًا قابلًا للقراءة،
  /// وإلا تبقى التسمية كما جاءت من الخادم دون اختراع.
  String _arabicDate(String label, {bool short = false}) {
    final date = _parseDate(label);
    if (date == null) return label;
    const months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    const weekdays = [
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    final dayMonth = '${date.day} ${months[date.month - 1]}';
    if (short) return dayMonth;
    return '${weekdays[date.weekday - 1]} $dayMonth';
  }

  DateTime? _parseDate(String label) {
    final parsed = DateTime.tryParse(label.trim());
    if (parsed != null) return parsed;
    final match = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$')
        .firstMatch(label.trim());
    if (match == null) return null;
    final day = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final year = int.parse(match.group(3)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    return DateTime(year, month, day);
  }

  // === تنسيق الأموال والأعداد: فواصل آلاف، بلا اختصارات ===
  String _grouped(double amount) {
    final negative = amount < 0;
    final digits = amount.abs().toStringAsFixed(0);
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return '${negative ? '-' : ''}$buffer';
  }

  String _money(double amount) => '${_grouped(amount)} ج.م';
}

class _Series {
  final String label;
  final String Function(TrendItem item) valueText;
  final LineChartBarData line;

  const _Series({
    required this.label,
    required this.valueText,
    required this.line,
  });
}
