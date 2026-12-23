import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/misc_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'misc_common.dart';

/// لوحة التسويق المستقلة — مرآة MarketingDashboard في بلازور
/// بمقاييسها نفسها، وليست لوحة CRM الجزئية.
class MarketingDashboardScreen extends StatefulWidget {
  final int userId;
  final String username;

  const MarketingDashboardScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<MarketingDashboardScreen> createState() =>
      _MarketingDashboardScreenState();
}

class _MarketingDashboardScreenState
    extends State<MarketingDashboardScreen> {
  final MiscService _service = MiscService.instance;

  late DateTime _dateFrom;
  late DateTime _dateTo;
  String _channel = 'all';

  bool _loading = true;
  String? _error;
  Map<String, dynamic> _data = {};

  static const Map<String, String> _channels = {
    'all': 'كل القنوات',
    'fb': 'فيسبوك',
    'ig': 'إنستجرام',
    'whatsapp': 'واتساب',
    'traffic': 'زيارات / حركة',
    'other': 'أخرى',
  };

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _dateFrom = DateTime(now.year, now.month);
    _dateTo = DateTime(now.year, now.month, now.day);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.marketingDashboard(
        dateFrom: xApiDate(_dateFrom),
        dateTo: xApiDate(_dateTo),
        channel: _channel,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  void _preset(String preset) {
    final now = DateTime.now();
    setState(() {
      switch (preset) {
        case 'currentMonth':
          _dateFrom = DateTime(now.year, now.month);
          _dateTo = DateTime(now.year, now.month, now.day);
        case 'previousMonth':
          _dateFrom = DateTime(now.year, now.month - 1);
          _dateTo = DateTime(now.year, now.month, 0);
        case 'last30':
          _dateTo = DateTime(now.year, now.month, now.day);
          _dateFrom = _dateTo.subtract(const Duration(days: 29));
      }
    });
    _load();
  }

  Color _scoreColor(String scoreClass) {
    final isDark = _isDark;
    final normalized = scoreClass.toLowerCase();
    if (normalized.contains('success') || normalized.contains('good')) {
      return AppColors.classicSuccess(isDark);
    }
    if (normalized.contains('danger') ||
        normalized.contains('error') ||
        normalized.contains('bad')) {
      return AppColors.classicError(isDark);
    }
    if (normalized.contains('warning') || normalized.contains('warn')) {
      return AppColors.classicWarning(isDark);
    }
    return AppColors.classicGold(isDark);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.marketingDashboard),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: xAppBar(
        context,
        title: 'لوحة التسويق',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _load,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.classicGold(isDark),
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            _anchor(isDark),
            const SizedBox(height: 12),
            _filters(isDark),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل لوحة التسويق…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else ...[
              _alerts(isDark),
              _kpis(isDark),
              const SizedBox(height: 12),
              _funnel(isDark),
              const SizedBox(height: 12),
              _campaigns(isDark),
              const SizedBox(height: 12),
              _channelsCard(isDark),
              const SizedBox(height: 12),
              _targets(isDark),
              const SizedBox(height: 12),
              _employeeTargets(isDark),
              const SizedBox(height: 12),
              _vsSales(isDark),
              const SizedBox(height: 12),
              _scoreComponents(isDark),
              const SizedBox(height: 12),
              _trends(isDark),
            ],
          ],
        ),
      ),
    );
  }

  Widget _anchor(bool isDark) {
    final score = xNum(_data['PerformanceScore']);
    final scoreColor = _scoreColor(xStr(_data['ScoreClass']));
    return xAnchor(
      icon: Icons.campaign_rounded,
      title: _loading
          ? 'لوحة التسويق'
          : 'مؤشر الأداء ${score.toStringAsFixed(1)} / 10',
      subtitle: _loading
          ? 'جارٍ حساب مقاييس التسويق…'
          : '${xStr(_data['ScoreLabel'], 'أداء التسويق')} — '
              '${xStr(_data['ChannelName'], _channels[_channel] ?? '')}'
              '${xStr(_data['OverallDelta']).isEmpty ? '' : ' — ${xStr(_data['OverallDelta'])}'}',
      trailing: _loading
          ? null
          : Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: scoreColor, width: 3),
                color: scoreColor.withValues(alpha: 0.16),
              ),
              alignment: Alignment.center,
              child: Text(
                score.toStringAsFixed(1),
                style: xStyle(
                  size: 17,
                  weight: FontWeight.w900,
                  color: AppColors.classicText(true),
                ),
              ),
            ),
    );
  }

  Widget _filters(bool isDark) {
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          xSectionTitle(
            context,
            title: 'الفترة والقناة',
            icon: Icons.filter_alt_rounded,
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                XChip(
                  label: 'الشهر الحالي',
                  onTap: () => _preset('currentMonth'),
                ),
                const SizedBox(width: 8),
                XChip(
                  label: 'الشهر السابق',
                  onTap: () => _preset('previousMonth'),
                ),
                const SizedBox(width: 8),
                XChip(
                  label: 'آخر 30 يومًا',
                  onTap: () => _preset('last30'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: XDateField(
                  label: 'من تاريخ',
                  value: _dateFrom,
                  onChanged: (value) {
                    if (value != null) setState(() => _dateFrom = value);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: XDateField(
                  label: 'إلى تاريخ',
                  value: _dateTo,
                  onChanged: (value) {
                    if (value != null) setState(() => _dateTo = value);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          XDropdown(
            label: 'القناة',
            value: _channel,
            options: [
              for (final entry in _channels.entries)
                (entry.key, entry.value),
            ],
            onChanged: (value) =>
                setState(() => _channel = value ?? 'all'),
          ),
          const SizedBox(height: 12),
          GoldButton(
            label: 'تطبيق الفترة والقناة',
            icon: Icons.search_rounded,
            onPressed: () {
              if (_dateTo.isBefore(_dateFrom)) {
                xSnack(context, 'تاريخ النهاية قبل تاريخ البداية',
                    error: true);
                return;
              }
              _load();
            },
          ),
        ],
      ),
    );
  }

  Widget _alerts(bool isDark) {
    final alerts = xList(_data['Alerts']);
    if (alerts.isEmpty) return const SizedBox.shrink();
    Color colorFor(String type) => switch (type.toLowerCase()) {
          'good' => AppColors.classicSuccess(isDark),
          'bad' => AppColors.classicError(isDark),
          'warn' || 'warning' => AppColors.classicWarning(isDark),
          _ => AppColors.classicInfo(isDark),
        };
    IconData iconFor(String type) => switch (type.toLowerCase()) {
          'good' => Icons.check_circle_rounded,
          'bad' => Icons.error_rounded,
          'warn' || 'warning' => Icons.warning_rounded,
          _ => Icons.info_rounded,
        };
    return Column(
      children: [
        for (final alert in alerts) ...[
          xCard(
            context,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  iconFor(xStr(alert['Type'])),
                  color: colorFor(xStr(alert['Type'])),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        xStr(alert['Text']),
                        style: xStyle(
                          size: 13.5,
                          weight: FontWeight.w800,
                          color: AppColors.classicText(isDark),
                          height: 1.5,
                        ),
                      ),
                      if (xStr(alert['Detail']).isNotEmpty)
                        Text(
                          xStr(alert['Detail']),
                          style: xStyle(
                            size: 12,
                            color: AppColors.classicText2(isDark),
                            height: 1.5,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _kpis(bool isDark) {
    final kpis = xList(_data['Kpis']);
    if (kpis.isEmpty) {
      return xCard(
        context,
        child: Text(
          'لا توجد مقاييس تسويق في الفترة المختارة.',
          style: xStyle(
            size: 13,
            color: AppColors.classicText2(isDark),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        xSectionTitle(
          context,
          title: 'مؤشرات الأداء',
          icon: Icons.insights_rounded,
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: kpis.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.18,
          ),
          itemBuilder: (context, index) {
            final kpi = kpis[index];
            final color = xColor(
              kpi['Color'],
              AppCharts.series(index, isDark: isDark),
            );
            final delta = xStr(kpi['Delta']);
            final deltaUp = delta.contains('+') ||
                delta.contains('▲') ||
                delta.contains('↑');
            final deltaDown = delta.contains('-') ||
                delta.contains('▼') ||
                delta.contains('↓');
            final goodWhenUp = xBool(kpi['GoodWhenUp']);
            final deltaColor = (!deltaUp && !deltaDown)
                ? AppColors.classicText2(isDark)
                : ((deltaUp == goodWhenUp)
                    ? AppColors.classicSuccess(isDark)
                    : AppColors.classicError(isDark));
            return xCard(
              context,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.insights_rounded,
                          size: 18,
                          color: color,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          xStr(kpi['Label']),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: xStyle(
                            size: 12,
                            weight: FontWeight.w700,
                            color: AppColors.classicText2(isDark),
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    xStr(kpi['Value'], '—'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: xStyle(
                      size: 19,
                      weight: FontWeight.w900,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                  if (delta.isNotEmpty)
                    Text(
                      delta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: xStyle(
                        size: 11.5,
                        weight: FontWeight.w800,
                        color: deltaColor,
                      ),
                    ),
                  if (xStr(kpi['Sub']).isNotEmpty)
                    Text(
                      xStr(kpi['Sub']),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: xStyle(
                        size: 11,
                        color: AppColors.classicHint(isDark),
                        height: 1.4,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _funnel(bool isDark) {
    final stages = xList(_data['Funnel']);
    if (stages.isEmpty) return const SizedBox.shrink();
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          xSectionTitle(
            context,
            title: 'قمع التحويل',
            icon: Icons.filter_alt_rounded,
          ),
          const SizedBox(height: 12),
          for (final stage in stages) ...[
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        xStr(stage['Name']),
                        style: xStyle(
                          size: 13,
                          weight: FontWeight.w800,
                          color: AppColors.classicText(isDark),
                        ),
                      ),
                      if (xStr(stage['Sub']).isNotEmpty)
                        Text(
                          xStr(stage['Sub']),
                          style: xStyle(
                            size: 11,
                            color: AppColors.classicHint(isDark),
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  '${xInt(stage['Count'])}',
                  style: xStyle(
                    size: 16,
                    weight: FontWeight.w900,
                    color: xColor(
                      stage['Color'],
                      AppColors.classicGold(isDark),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge(
                  label:
                      '${xNum(stage['PercentOfFirst']).toStringAsFixed(1)}%',
                  color: xColor(
                    stage['Color'],
                    AppColors.classicGold(isDark),
                  ),
                  small: true,
                ),
              ],
            ),
            const SizedBox(height: 6),
            xProgressBar(
              context,
              percent: xNum(stage['PercentOfFirst']),
              color: xColor(
                stage['Color'],
                AppColors.classicGold(isDark),
              ),
            ),
            if (xStr(stage['Retention']).isNotEmpty ||
                xStr(stage['DropOff']).isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  [
                    if (xStr(stage['Retention']).isNotEmpty)
                      'الاحتفاظ: ${xStr(stage['Retention'])}',
                    if (xStr(stage['DropOff']).isNotEmpty)
                      'التسرب: ${xStr(stage['DropOff'])}',
                  ].join(' — '),
                  style: xStyle(
                    size: 11,
                    color: AppColors.classicText2(isDark),
                  ),
                ),
              ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _campaigns(bool isDark) {
    final top = xList(_data['TopCampaigns']);
    final worst = xList(_data['WorstCampaigns']);
    if (top.isEmpty && worst.isEmpty) return const SizedBox.shrink();

    Widget list(String title, List<Map<String, dynamic>> rows, Color color) {
      if (rows.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: xStyle(
              size: 13,
              weight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          for (final campaign in rows)
            xInfoLine(
              context,
              icon: Icons.campaign_rounded,
              label: xStr(campaign['Name'], 'حملة'),
              value:
                  '${xInt(campaign['Leads'])} ليد — '
                  '${xInt(campaign['Qualified'])} مؤهل — '
                  '${xNum(campaign['Rate']).toStringAsFixed(1)}%',
            ),
          const SizedBox(height: 8),
        ],
      );
    }

    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          xSectionTitle(
            context,
            title: 'الحملات',
            icon: Icons.campaign_rounded,
          ),
          const SizedBox(height: 10),
          list('الأفضل أداءً', top, AppColors.classicSuccess(isDark)),
          list('الأضعف أداءً', worst, AppColors.classicError(isDark)),
        ],
      ),
    );
  }

  Widget _channelsCard(bool isDark) {
    final channels = xList(_data['Channels']);
    if (channels.isEmpty) return const SizedBox.shrink();
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          xSectionTitle(
            context,
            title: 'القنوات والمصادر',
            icon: Icons.hub_rounded,
          ),
          const SizedBox(height: 10),
          for (final channel in channels) ...[
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: xColor(
                      channel['Color'],
                      AppColors.classicGold(isDark),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    xStr(channel['Name'], 'قناة'),
                    style: xStyle(
                      size: 13.5,
                      weight: FontWeight.w800,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                ),
                StatusBadge(
                  label: '${xInt(channel['Leads'])} ليد',
                  color: xColor(
                    channel['Color'],
                    AppColors.classicGold(isDark),
                  ),
                  small: true,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'مؤهل ${xInt(channel['Qualified'])} — '
              'عملاء ${xInt(channel['Customers'])} — '
              'إنفاق ${xMoney(channel['Spend'])} — '
              'CPL ${xStr(channel['Cpl'], '—')} — '
              'CAC ${xStr(channel['Cac'], '—')}',
              style: xStyle(
                size: 11.5,
                color: AppColors.classicText2(isDark),
                height: 1.6,
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _targets(bool isDark) {
    final targets = xList(_data['Targets']);
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          xSectionTitle(
            context,
            title: 'المستهدفات',
            icon: Icons.track_changes_rounded,
          ),
          const SizedBox(height: 10),
          xInfoLine(
            context,
            icon: Icons.payments_rounded,
            label: 'مستهدف مبيعات الفترة',
            value: xMoney(_data['MonthlySalesTarget']),
          ),
          xInfoLine(
            context,
            icon: Icons.trending_up_rounded,
            label: 'إيراد الشركة الفعلي',
            value:
                '${xMoney(_data['CompanyActualRevenue'])} '
                '(${xNum(_data['CompanyTargetPercent']).toStringAsFixed(1)}%)',
          ),
          const SizedBox(height: 6),
          xProgressBar(
            context,
            percent: xNum(_data['CompanyTargetPercent']),
            color: AppColors.classicGold(isDark),
          ),
          if (xInt(_data['SalesEmployeeCount']) > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: xInfoLine(
                context,
                icon: Icons.people_rounded,
                label: 'نصيب الموظف من المستهدف',
                value:
                    '${xMoney(_data['PerEmployeeMonthlyTarget'])} '
                    '× ${xInt(_data['SalesEmployeeCount'])} موظف',
              ),
            ),
          for (final target in targets) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    xStr(target['Metric']),
                    style: xStyle(
                      size: 13,
                      weight: FontWeight.w800,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                ),
                StatusBadge(
                  label: xBool(target['Achieved'])
                      ? 'تم تحقيقه'
                      : '${xNum(target['Percent']).toStringAsFixed(1)}%',
                  color: xBool(target['Achieved'])
                      ? AppColors.classicSuccess(isDark)
                      : AppColors.classicWarning(isDark),
                  small: true,
                ),
              ],
            ),
            Text(
              'الفعلي ${xStr(target['Actual'], '—')} من مستهدف '
              '${xStr(target['Target'], '—')}',
              style: xStyle(
                size: 11.5,
                color: AppColors.classicText2(isDark),
              ),
            ),
            const SizedBox(height: 5),
            xProgressBar(
              context,
              percent: xNum(target['Percent']),
              color: xBool(target['Achieved'])
                  ? AppColors.classicSuccess(isDark)
                  : AppColors.classicWarning(isDark),
            ),
          ],
        ],
      ),
    );
  }

  Widget _employeeTargets(bool isDark) {
    final employees = xList(_data['EmployeeTargets']);
    if (employees.isEmpty) return const SizedBox.shrink();
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          xSectionTitle(
            context,
            title: 'مستهدفات موظفي المبيعات',
            icon: Icons.people_rounded,
          ),
          const SizedBox(height: 10),
          for (final employee in employees) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    xStr(employee['EmployeeName'], 'موظف'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: xStyle(
                      size: 13.5,
                      weight: FontWeight.w800,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                ),
                StatusBadge(
                  label: xStr(employee['StatusText'],
                      '${xNum(employee['Percent']).toStringAsFixed(1)}%'),
                  color: _scoreColor(xStr(employee['StatusClass'])),
                  small: true,
                ),
              ],
            ),
            Text(
              '${xMoney(employee['ActualAmount'])} من '
              '${xMoney(employee['TargetAmount'])}',
              style: xStyle(
                size: 11.5,
                color: AppColors.classicText2(isDark),
              ),
            ),
            const SizedBox(height: 5),
            xProgressBar(
              context,
              percent: xNum(employee['Percent']),
              color: _scoreColor(xStr(employee['StatusClass'])),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _vsSales(bool isDark) {
    final vs = xMap(_data['VsSales']);
    if (vs.isEmpty) return const SizedBox.shrink();
    String percent(dynamic value) =>
        '${xNum(value).toStringAsFixed(1)}%';
    final rows = <(String, String)>[
      ('الليدز', '${xInt(vs['Leads'])}'),
      ('تم التواصل', '${xInt(vs['Contacted'])}'),
      ('المؤهلون', '${xInt(vs['Qualified'])}'),
      ('فرص البيع', '${xInt(vs['Opportunities'])}'),
      ('العملاء', '${xInt(vs['Customers'])}'),
      ('فواتير البيع المرتبطة', '${xInt(vs['SalesInvoices'])}'),
      ('قيمة المبيعات', xMoney(vs['SalesValue'])),
      ('معدل التواصل', percent(vs['ContactedRate'])),
      ('معدل التأهيل', percent(vs['QualifiedRate'])),
      ('تسرب قبل التواصل', percent(vs['ContactedDrop'])),
      ('تسرب قبل التأهيل', percent(vs['QualifiedDrop'])),
      ('تسرب قبل الفرص', percent(vs['OpportunitiesDrop'])),
      ('تسرب قبل العملاء', percent(vs['CustomersDrop'])),
    ];
    if (rows.isEmpty && xStr(vs['StatusText']).isEmpty) {
      return const SizedBox.shrink();
    }
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          xSectionTitle(
            context,
            title: 'التسويق مقابل المبيعات',
            icon: Icons.compare_arrows_rounded,
          ),
          const SizedBox(height: 8),
          if (xStr(vs['StatusText']).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: StatusBadge(
                label: xStr(vs['StatusText']),
                color: _scoreColor(xStr(vs['StatusClass'])),
                small: true,
              ),
            ),
          for (final row in rows)
            xInfoLine(
              context,
              icon: Icons.percent_rounded,
              label: row.$1,
              value: row.$2,
            ),
        ],
      ),
    );
  }

  Widget _scoreComponents(bool isDark) {
    final components = xList(_data['ScoreComponents']);
    if (components.isEmpty) return const SizedBox.shrink();
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          xSectionTitle(
            context,
            title: 'مكونات مؤشر الأداء',
            icon: Icons.pie_chart_rounded,
          ),
          const SizedBox(height: 10),
          if (xBool(_data['ScoreCapped']))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'المؤشر محدود بسقف 4 من 10 لعدم وجود عملاء أو إيراد في الفترة، كما في الويب.',
                style: xStyle(
                  size: 12,
                  weight: FontWeight.w700,
                  color: AppColors.classicWarning(isDark),
                  height: 1.6,
                ),
              ),
            ),
          for (final component in components) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    xStr(component['Label']),
                    style: xStyle(
                      size: 13,
                      weight: FontWeight.w800,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                ),
                Text(
                  '${xNum(component['Earned']).toStringAsFixed(1)} / '
                  '${xNum(component['Weight']).toStringAsFixed(0)}',
                  style: xStyle(
                    size: 12.5,
                    weight: FontWeight.w800,
                    color: AppColors.classicGold(isDark),
                  ),
                ),
              ],
            ),
            if (xStr(component['Detail']).isNotEmpty)
              Text(
                xStr(component['Detail']),
                style: xStyle(
                  size: 11.5,
                  color: AppColors.classicText2(isDark),
                  height: 1.5,
                ),
              ),
            const SizedBox(height: 5),
            xProgressBar(
              context,
              percent: xNum(component['Weight']) <= 0
                  ? 0
                  : xNum(component['Earned']) /
                      xNum(component['Weight']) *
                      100,
              color: AppColors.classicGold(isDark),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _trends(bool isDark) {
    final trends = <(String, String, IconData)>[
      ('اتجاه الليدز', 'LeadsTrend', Icons.trending_up_rounded),
      ('اتجاه التحويل', 'ConversionTrend', Icons.swap_horiz_rounded),
      ('اتجاه تكلفة الليد CPL', 'CplTrend', Icons.payments_rounded),
      ('اتجاه العائد ROAS', 'RoasTrend', Icons.trending_up_rounded),
    ];
    final visible = trends
        .where((trend) => xList(_data[trend.$2]).isNotEmpty)
        .toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        for (var i = 0; i < visible.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          _trendCard(
            visible[i].$1,
            visible[i].$3,
            xList(_data[visible[i].$2]),
            AppCharts.series(i, isDark: isDark),
            isDark,
          ),
        ],
      ],
    );
  }

  Widget _trendCard(
    String title,
    IconData icon,
    List<Map<String, dynamic>> points,
    Color color,
    bool isDark,
  ) {
    final values = points.map((p) => xNum(p['Value'] ?? p['Count'])).toList();
    final maxValue =
        values.fold<double>(1, (a, b) => a > b ? a : b);
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          xSectionTitle(context, title: title, icon: icon),
          const SizedBox(height: 12),
          SizedBox(
            height: 96,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final point in points)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          xNum(point['Value'] ?? point['Count']) % 1 == 0
                              ? '${xNum(point['Value'] ?? point['Count']).toInt()}'
                              : xNum(point['Value'] ?? point['Count']).toStringAsFixed(1),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: xStyle(
                            size: 9,
                            weight: FontWeight.w700,
                            color: AppColors.classicText2(isDark),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          margin:
                              const EdgeInsets.symmetric(horizontal: 2),
                          height: 8 +
                              46 * (xNum(point['Value'] ?? point['Count']) / maxValue),
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          xStr(point['Label'] ?? point['Date']),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: xStyle(
                            size: 8.5,
                            color: AppColors.classicHint(isDark),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
