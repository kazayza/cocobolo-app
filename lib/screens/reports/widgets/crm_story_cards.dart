import 'package:flutter/material.dart';

import '../../../services/app_colors.dart';
import '../../../services/design_tokens.dart';
import '../../../models/dashboard_model.dart';

/// بطاقة البطل + التنبيهات + أقسام المؤشرات المنظمة.
///
/// إعادة تصميم معتمدة: كارت بطل كحلي واحد (الإيراد الفعلي ونموه
/// والتحويل والصفقات الناجحة والمحصل)، ثم صف تنبيهات، ثم باقي
/// مؤشرات القصة الست أقسامًا ظاهرة منظمة بدل صفحات متحركة مخفية.
/// كل أرقام KPI الأصلية ظاهرة، والخط يتبع إعدادات المستخدم.
class CrmStoryCards extends StatelessWidget {
  final KPIData kpi;
  final DashboardPeriod period;
  final bool isDark;

  const CrmStoryCards({
    super.key,
    required this.kpi,
    required this.period,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeroCard(),
          const SizedBox(height: 12),
          _buildAlertsCard(),
          const SizedBox(height: 12),
          _buildPerformanceSection(),
          const SizedBox(height: 12),
          _buildFinancialSection(),
          const SizedBox(height: 12),
          _buildMarketingSection(),
          const SizedBox(height: 12),
          _buildEfficiencySection(),
          const SizedBox(height: 12),
          _buildSummarySection(),
        ],
      ),
    );
  }

  // ══════════════════════════════════════
  // كارت البطل الكحلي
  // ══════════════════════════════════════
  Widget _buildHeroCard() {
    final gold = AppColors.classicGold(true);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [AppColors.navyLight, AppColors.navy, AppColors.navyDark],
        ),
        borderRadius: AppRadius.all(AppRadius.xl),
        border: Border.all(
          color: isDark
              ? AppColors.classicGoldChampagne.withValues(alpha: 0.35)
              : AppColors.navy.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: isDark ? 0.45 : 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.65),
                  ),
                  color: AppColors.gold.withValues(alpha: 0.12),
                ),
                child: Icon(Icons.visibility_outlined, color: gold, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'الإيرادات المحققة',
                      style: TextStyle(
                        color: gold,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'الإيراد الفعلي للفترة',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        _grouped(kpi.currentActualRevenue),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 36,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'ج.م',
                        style: TextStyle(
                          color: gold,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _buildGrowthBadge(kpi.actualRevenueGrowth, onNavy: true),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'مقارنة بالفترة السابقة',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 14),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.16)),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _buildHeroStat(
                  'نسبة التحويل',
                  '${kpi.currentConversion}%',
                  growth: kpi.conversionGrowth,
                  icon: Icons.trending_up_rounded,
                ),
              ),
              _buildHeroDivider(),
              Expanded(
                child: _buildHeroStat(
                  'صفقات ناجحة',
                  '${kpi.currentWon}',
                  growth: kpi.wonGrowth,
                ),
              ),
              _buildHeroDivider(),
              Expanded(
                child: _buildHeroStat(
                  'المبلغ المحصل',
                  _money(kpi.currentCollected),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeroDivider() {
    return Container(
      width: 1,
      height: 44,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: Colors.white.withValues(alpha: 0.16),
    );
  }

  Widget _buildHeroStat(
    String label,
    String value, {
    double? growth,
    IconData? icon,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 11,
                ),
                maxLines: 2,
              ),
            ),
            if (icon != null) ...[
              const SizedBox(width: 4),
              Icon(icon, color: AppColors.classicGold(true), size: 16),
            ],
          ],
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        if (growth != null && growth != 0)
          _buildGrowthText(growth, onNavy: true),
      ],
    );
  }

  // ══════════════════════════════════════
  // صف التنبيهات
  // ══════════════════════════════════════
  Widget _buildAlertsCard() {
    final hasAlerts = kpi.totalAlerts > 0;
    final alerts = <_AlertItem>[
      if (kpi.overdueTasks > 0)
        _AlertItem(
          Icons.schedule_outlined,
          kpi.overdueTasks,
          'مهام متأخرة',
          AppColors.classicError(isDark),
        ),
      if (kpi.stagnantOpportunities > 0)
        _AlertItem(
          Icons.pause_circle_outline,
          kpi.stagnantOpportunities,
          'فرص راكدة',
          AppColors.classicWarning(isDark),
        ),
      if (kpi.overdueFollowUps > 0)
        _AlertItem(
          Icons.calendar_month_outlined,
          kpi.overdueFollowUps,
          'متابعات متأخرة',
          AppColors.classicWarning(isDark),
        ),
      if (kpi.openComplaints > 0)
        _AlertItem(
          Icons.support_agent_outlined,
          kpi.openComplaints,
          'شكاوى مفتوحة',
          AppColors.classicInfo(isDark),
        ),
      if (kpi.todayTasks > 0)
        _AlertItem(
          Icons.task_alt,
          kpi.todayTasks,
          'مهام اليوم',
          AppColors.classicSuccess(isDark),
        ),
    ];

    return _buildSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildIconTile(
                hasAlerts
                    ? Icons.warning_amber_rounded
                    : Icons.check_circle_outline,
                hasAlerts
                    ? AppColors.classicWarning(isDark)
                    : AppColors.classicSuccess(isDark),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasAlerts ? 'تنبيهات تحتاج متابعة' : 'لا توجد تنبيهات!',
                      style: TextStyle(
                        color: AppColors.classicText(isDark),
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      hasAlerts
                          ? alerts
                                .map((a) => '${a.count} ${a.label}')
                                .join(' • ')
                          : 'كل شيء يسير بشكل ممتاز',
                      style: TextStyle(
                        color: AppColors.classicText2(isDark),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasAlerts)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.classicError(isDark)
                        .withValues(alpha: 0.12),
                    borderRadius: AppRadius.all(AppRadius.pill),
                    border: Border.all(
                      color: AppColors.classicError(isDark)
                          .withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    '${kpi.totalAlerts}',
                    style: TextStyle(
                      color: AppColors.classicError(isDark),
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          if (alerts.isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildAlertsGrid(alerts),
          ],
        ],
      ),
    );
  }

  Widget _buildAlertsGrid(List<_AlertItem> alerts) {
    final rows = <Widget>[];
    for (var i = 0; i < alerts.length; i += 2) {
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _buildAlertCell(alerts[i])),
            const SizedBox(width: 8),
            Expanded(
              child: i + 1 < alerts.length
                  ? _buildAlertCell(alerts[i + 1])
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
      if (i + 2 < alerts.length) rows.add(const SizedBox(height: 8));
    }
    return Column(children: rows);
  }

  Widget _buildAlertCell(_AlertItem alert) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: alert.color.withValues(alpha: 0.10),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: alert.color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(alert.icon, color: alert.color, size: 17),
          const SizedBox(width: 6),
          Text(
            '${alert.count}',
            style: TextStyle(
              color: AppColors.classicText(isDark),
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              alert.label,
              style: TextStyle(
                color: AppColors.classicText2(isDark),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 2,
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════
  // قسم ملخص الأداء
  // ══════════════════════════════════════
  Widget _buildPerformanceSection() {
    return _buildSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            Icons.insights_outlined,
            'ملخص الأداء',
            trailing: _buildGrowthBadge(kpi.opportunitiesGrowth),
          ),
          _buildTileGrid([
            _TileData(
              'فرص جديدة',
              '${kpi.currentOpportunities}',
              growth: kpi.opportunitiesGrowth,
            ),
            _TileData(
              'صفقات مكسبة',
              '${kpi.currentWon}',
              growth: kpi.wonGrowth,
            ),
            _TileData('صفقات خاسرة', '${kpi.currentLost}'),
            _TileData(
              'نسبة التحويل',
              '${kpi.currentConversion}%',
              growth: kpi.conversionGrowth,
            ),
          ]),
        ],
      ),
    );
  }

  // ══════════════════════════════════════
  // قسم الملخص المالي
  // ══════════════════════════════════════
  Widget _buildFinancialSection() {
    return _buildSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            Icons.payments_outlined,
            'الملخص المالي',
            trailing: _buildGrowthBadge(kpi.actualRevenueGrowth),
          ),
          _buildTileGrid([
            _TileData(
              'الإيراد الفعلي',
              _money(kpi.currentActualRevenue),
              growth: kpi.actualRevenueGrowth,
            ),
            _TileData('الإيراد المتوقع', _money(kpi.currentExpectedRevenue)),
            _TileData('المبلغ المحصل', _money(kpi.currentCollected)),
            _TileData(
              'نسبة التحصيل',
              '${kpi.collectionRate.toStringAsFixed(0)}%',
            ),
          ]),
        ],
      ),
    );
  }

  // ══════════════════════════════════════
  // قسم التسويق والعائد
  // ══════════════════════════════════════
  Widget _buildMarketingSection() {
    return _buildSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            Icons.campaign_outlined,
            'التسويق والعائد',
            trailing: _buildGrowthBadge(kpi.roiGrowth),
          ),
          _buildTileGrid([
            _TileData(
              'العائد على الاستثمار',
              '${kpi.roi.toStringAsFixed(0)}%',
              growth: kpi.roiGrowth,
            ),
            _TileData('تكلفة التسويق', _money(kpi.currentMarketingCost)),
            _TileData('تكلفة الاكتساب', _money(kpi.cac)),
            _TileData(
              'عائد لكل جنيه',
              kpi.currentMarketingCost > 0
                  ? (kpi.currentActualRevenue / kpi.currentMarketingCost)
                        .toStringAsFixed(1)
                  : '0',
            ),
          ]),
        ],
      ),
    );
  }

  // ══════════════════════════════════════
  // قسم الكفاءة والسرعة
  // ══════════════════════════════════════
  Widget _buildEfficiencySection() {
    final improvement = kpi.prevAvgCloseTime > 0
        ? ((kpi.prevAvgCloseTime - kpi.currentAvgCloseTime) /
                  kpi.prevAvgCloseTime *
                  100)
              .toStringAsFixed(0)
        : '0';
    return _buildSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            Icons.timer_outlined,
            'الكفاءة والسرعة',
            trailing: _buildGrowthBadge(
              kpi.avgCloseTimeGrowth,
              invertColors: true,
            ),
          ),
          _buildTileGrid([
            _TileData(
              'متوسط وقت الإغلاق',
              '${kpi.currentAvgCloseTime} يوم',
              growth: kpi.avgCloseTimeGrowth,
              invertGrowth: true,
            ),
            _TileData('الفترة السابقة', '${kpi.prevAvgCloseTime} يوم'),
            _TileData(
              'الفرق',
              '${(kpi.currentAvgCloseTime - kpi.prevAvgCloseTime).abs()} يوم',
            ),
            _TileData('نسبة التحسن', '$improvement%'),
          ]),
        ],
      ),
    );
  }

  // ══════════════════════════════════════
  // قسم الملخص النصي التحليلي
  // ══════════════════════════════════════
  Widget _buildSummarySection() {
    return _buildSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(Icons.summarize_outlined, 'ملخص تحليلي'),
          Text(
            _generateSummaryText(kpi),
            style: TextStyle(
              color: AppColors.classicText(isDark),
              fontSize: 13,
              height: 1.9,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════
  // عناصر مشتركة
  // ══════════════════════════════════════
  Widget _buildSectionCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: AppRadius.all(AppRadius.xl),
        border: Border.all(color: AppColors.classicBorder(isDark)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _buildIconTile(IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppRadius.all(AppRadius.sm),
      ),
      child: Icon(icon, color: color, size: 20),
    );
  }

  Widget _buildSectionHeader(IconData icon, String title, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 26,
            decoration: BoxDecoration(
              color: AppColors.classicGold(isDark),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          _buildIconTile(
            icon,
            isDark ? AppColors.classicGold(true) : AppColors.navy,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: AppColors.classicText(isDark),
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  /// شبكة بلاطات بعمودين؛ بلا stretch وبلا LayoutBuilder حتى تبقى
  /// آمنة عند خط كبير، وكل بلاطة تأخذ ارتفاعها الطبيعي.
  Widget _buildTileGrid(List<_TileData> tiles) {
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += 2) {
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _buildTile(tiles[i])),
            const SizedBox(width: 10),
            Expanded(
              child: i + 1 < tiles.length
                  ? _buildTile(tiles[i + 1])
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
      if (i + 2 < tiles.length) rows.add(const SizedBox(height: 10));
    }
    return Column(children: rows);
  }

  Widget _buildTile(_TileData tile) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tile.label,
            style: TextStyle(
              color: AppColors.classicText2(isDark),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 2,
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              tile.value,
              style: TextStyle(
                color: AppColors.classicText(isDark),
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (tile.growth != null && tile.growth != 0)
            _buildGrowthText(tile.growth!, invertColors: tile.invertGrowth),
        ],
      ),
    );
  }

  // === شارة النمو ===
  Widget _buildGrowthBadge(
    double growth, {
    bool invertColors = false,
    bool onNavy = false,
  }) {
    if (growth == 0) return const SizedBox.shrink();

    final isPositive = growth > 0;
    final isGood = invertColors ? !isPositive : isPositive;
    final color = onNavy
        ? (isGood
              ? AppColors.classicSuccess(true)
              : AppColors.classicError(true))
        : (isGood
              ? AppColors.classicSuccess(isDark)
              : AppColors.classicError(isDark));

    return Flexible(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerEnd,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: onNavy ? 0.22 : 0.12),
            borderRadius: AppRadius.all(AppRadius.pill),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isPositive ? Icons.arrow_upward : Icons.arrow_downward,
                color: color,
                size: 13,
              ),
              const SizedBox(width: 2),
              Text(
                '${growth.abs().toStringAsFixed(0)}% عن السابق',
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // === نص النمو الصغير ===
  Widget _buildGrowthText(
    double growth, {
    bool invertColors = false,
    bool onNavy = false,
  }) {
    final isPositive = growth > 0;
    final isGood = invertColors ? !isPositive : isPositive;
    final color = onNavy
        ? (isGood
              ? AppColors.classicSuccess(true)
              : AppColors.classicError(true))
        : (isGood
              ? AppColors.classicSuccess(isDark)
              : AppColors.classicError(isDark));
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPositive ? Icons.arrow_upward : Icons.arrow_downward,
            color: color,
            size: 12,
          ),
          const SizedBox(width: 2),
          Text(
            '${growth.abs().toStringAsFixed(0)}%',
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  // === تنسيق الأموال: فواصل آلاف + ج.م، بلا اختصارات ===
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

  // === توليد الملخص النصي (نفس الجمل والأرقام، بلا رموز) ===
  String _generateSummaryText(KPIData kpi) {
    final buffer = StringBuffer();

    buffer.write(
      'تم تحقيق ${kpi.currentWon} صفقة من أصل ${kpi.currentOpportunities} فرصة',
    );
    buffer.write(' بنسبة تحويل ${kpi.currentConversion}%');

    if (kpi.conversionGrowth > 0) {
      buffer.write(' (ارتفاع ${kpi.conversionGrowth.toStringAsFixed(0)}%)');
    } else if (kpi.conversionGrowth < 0) {
      buffer.write(
        ' (انخفاض ${kpi.conversionGrowth.abs().toStringAsFixed(0)}%)',
      );
    }
    buffer.writeln('.');

    buffer.writeln();
    buffer.write('إجمالي الإيراد ${_money(kpi.currentActualRevenue)}');
    buffer.writeln(' بمتوسط إغلاق ${kpi.currentAvgCloseTime} أيام.');

    if (kpi.currentCollected > 0) {
      buffer.writeln();
      buffer.write('تم تحصيل ${_money(kpi.currentCollected)}');
      buffer.writeln(' (${kpi.collectionRate.toStringAsFixed(0)}% تحصيل).');
    }

    if (kpi.currentMarketingCost > 0) {
      buffer.writeln();
      buffer.write('تكلفة التسويق ${_money(kpi.currentMarketingCost)}');
      buffer.writeln(' بعائد ${kpi.roi.toStringAsFixed(0)}%.');
    }

    if (kpi.totalAlerts > 0) {
      buffer.writeln();
      final alerts = <String>[];
      if (kpi.overdueFollowUps > 0) {
        alerts.add('${kpi.overdueFollowUps} متابعات متأخرة');
      }
      if (kpi.stagnantOpportunities > 0) {
        alerts.add('${kpi.stagnantOpportunities} فرص راكدة');
      }
      if (kpi.overdueTasks > 0) alerts.add('${kpi.overdueTasks} مهام متأخرة');
      if (kpi.openComplaints > 0) {
        alerts.add('${kpi.openComplaints} شكاوى مفتوحة');
      }
      buffer.write('يوجد ${alerts.join(' و ')} تحتاج اهتمام.');
    }

    return buffer.toString();
  }
}

// === نماذج داخلية ===
class _TileData {
  final String label;
  final String value;
  final double? growth;
  final bool invertGrowth;

  const _TileData(
    this.label,
    this.value, {
    this.growth,
    this.invertGrowth = false,
  });
}

class _AlertItem {
  final IconData icon;
  final int count;
  final String label;
  final Color color;

  const _AlertItem(this.icon, this.count, this.label, this.color);
}
