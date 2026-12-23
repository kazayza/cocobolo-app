import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../services/app_colors.dart';
import '../../services/crm_reports_service.dart';
import '../../services/design_tokens.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'crm_common.dart';

/// أيقونة كل تقرير من التقارير الاثني عشر كما في فهرس الويب.
const Map<String, IconData> _reportIcons = {
  'dashboard': Icons.dashboard_customize_rounded,
  'pipeline': Icons.filter_alt_rounded,
  'revenue': Icons.payments_rounded,
  'win-rate': Icons.emoji_events_rounded,
  'employee-performance': Icons.groups_rounded,
  'overdue-followups': Icons.alarm_rounded,
  'contact-methods': Icons.phone_in_talk_rounded,
  'lost-reasons': Icons.trending_down_rounded,
  'source-roi': Icons.campaign_rounded,
  'lead-conversion': Icons.how_to_reg_rounded,
  'daily-activity': Icons.calendar_view_week_rounded,
  'stale-deals': Icons.hourglass_bottom_rounded,
};

/// فهرس تقارير CRM الاثني عشر — مرآة /crm/reports في الويب:
/// بطاقة لكل تقرير بعنوانه ووصفه، والبوابة خادمية
/// (مدراء الليدز أو صلاحية لوحة CRM).
class CrmReportsScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const CrmReportsScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<CrmReportsScreen> createState() => _CrmReportsScreenState();
}

class _CrmReportsScreenState extends State<CrmReportsScreen> {
  final CrmReportsService _service = CrmReportsService();

  List<Map<String, dynamic>> _reports = [];
  List<Map<String, dynamic>> _employees = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _reports = mList(snapshot['reports']);
      _employees = mList(snapshot['employees']);
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getReportsIndex();
      if (!mounted) return;
      setState(() {
        _reports = mList(data['reports']);
        _employees = mList(data['employees']);
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل تقارير CRM';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      drawer: AppDrawer(
        userId: widget.userId,
        username: widget.username,
        currentRoute: 'frmCRM_Dashboard/reports',
      ),
      appBar: mAppBar(context, title: 'تقارير CRM', drawer: true),
      backgroundColor: AppColors.classicBg(isDark),
      body: crmStateBody(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              mAnchor(
                context,
                icon: Icons.assessment_rounded,
                title: 'تقارير إدارة علاقات العملاء',
                subtitle:
                    'اثنا عشر تقريرًا كما في الويب: خط الأنابيب والإيرادات '
                    'والأداء والمتابعات والمصادر وتحويل العملاء المحتملين',
              ),
              const SizedBox(height: 16),
              for (final report in _reports)
                _reportTile(context, report),
            ],
          ),
        ),
      ),
    );
  }

  Widget _reportTile(BuildContext context, Map<String, dynamic> report) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final key = mStr(report['key']);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CrmReportDetailScreen(
              userId: widget.userId,
              username: widget.username,
              report: report,
              employees: _employees,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.classicInner(isDark),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                    color:
                        AppColors.classicGold(isDark).withValues(alpha: 0.4),
                  ),
                ),
                child: Icon(
                  _reportIcons[key] ?? Icons.assessment_rounded,
                  color: AppColors.classicGold(isDark),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mStr(report['title']),
                      style: textTheme.titleMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      mStr(report['description']),
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_left_rounded,
                color: AppColors.classicText2(isDark),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// تقرير واحد من الاثني عشر بفلاتر صفحته في الويب: فترة وموظف
/// وحد أيام حيث توجد، ومؤشرات بمقارنة الفترة السابقة، وأقسام
/// بأشرطة نسبية، وصفوف تفصيلية.
class CrmReportDetailScreen extends StatefulWidget {
  final int userId;
  final String username;
  final Map<String, dynamic> report;
  final List<Map<String, dynamic>> employees;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const CrmReportDetailScreen({
    super.key,
    required this.userId,
    required this.username,
    required this.report,
    this.employees = const [],
    this.debugSnapshot,
  });

  @override
  State<CrmReportDetailScreen> createState() => _CrmReportDetailScreenState();
}

class _CrmReportDetailScreenState extends State<CrmReportDetailScreen> {
  final CrmReportsService _service = CrmReportsService();

  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  DateTime? _from;
  DateTime? _to;
  int? _employeeId;
  int? _minDays;

  String get _key => mStr(widget.report['key']);
  bool get _hasPeriod => widget.report['hasPeriod'] == true;
  bool get _employeeFilter => widget.report['employeeFilter'] == true;
  Map<String, dynamic>? get _threshold =>
      widget.report['threshold'] is Map
          ? mMap(widget.report['threshold'])
          : null;

  @override
  void initState() {
    super.initState();
    _minDays = _threshold == null ? null : mInt(_threshold!['default']);
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _data = snapshot;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getReport(
        _key,
        from: _from == null ? null : mApiDate(_from!),
        to: _to == null ? null : mApiDate(_to!),
        employeeId: _employeeId,
        minDays: _minDays,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
        final period = mMap(data['period']);
        _from ??= DateTime.tryParse(mStr(period['from']));
        _to ??= DateTime.tryParse(mStr(period['to']));
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل التقرير';
        _loading = false;
      });
    }
  }

  String get _periodLabel {
    final period = mMap(_data?['period']);
    if (period['from'] != null) {
      return 'الفترة: ${mDate(period['from'])} — ${mDate(period['to'])}';
    }
    if (period['asOf'] != null) {
      return 'حتى تاريخ: ${mDate(period['asOf'])}';
    }
    return mStr(widget.report['description']);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final data = _data;
    return Scaffold(
      appBar: mAppBar(context, title: mStr(widget.report['title'])),
      backgroundColor: AppColors.classicBg(isDark),
      body: crmStateBody(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: data == null
            ? const AppEmpty(message: 'لا توجد بيانات')
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                  children: [
                    mAnchor(
                      context,
                      icon: _reportIcons[_key] ?? Icons.assessment_rounded,
                      title: mStr(widget.report['title']),
                      subtitle: _periodLabel,
                    ),
                    const SizedBox(height: 14),
                    _filters(context),
                    const SizedBox(height: 14),
                    CrmKpiGrid(kpis: mList(data['kpis'])),
                    for (final section in mList(data['sections'])) ...[
                      const SizedBox(height: 14),
                      CrmSectionCard(
                        title: mStr(section['title']),
                        rows: mList(section['rows']),
                      ),
                    ],
                    if (mList(data['details']).isNotEmpty) ...[
                      const SizedBox(height: 18),
                      AppSectionHeader(title: 'التفاصيل'),
                      const SizedBox(height: 8),
                      for (final row in mList(data['details']))
                        CrmDetailTile(row: row),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  Widget _filters(BuildContext context) {
    final employeeNames = [
      'كل الموظفين',
      for (final e in widget.employees) mStr(e['name']),
    ];
    final selectedEmployeeName = _employeeId == null
        ? 'كل الموظفين'
        : mStr(
            widget.employees.firstWhere(
              (e) => mInt(e['id']) == _employeeId,
              orElse: () => const {},
            )['name'],
            'كل الموظفين',
          );
    return Column(
      children: [
        if (_hasPeriod)
          Row(
            children: [
              Expanded(
                child: MDateField(
                  label: 'من تاريخ',
                  value: _from,
                  hint: 'البداية',
                  clearable: true,
                  onChanged: (value) {
                    setState(() => _from = value);
                    _load();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MDateField(
                  label: 'إلى تاريخ',
                  value: _to,
                  hint: 'اليوم',
                  clearable: true,
                  onChanged: (value) {
                    setState(() => _to = value);
                    _load();
                  },
                ),
              ),
            ],
          ),
        if (_employeeFilter) ...[
          if (_hasPeriod) const SizedBox(height: 10),
          MDropdown(
            label: 'الموظف',
            value: selectedEmployeeName,
            options: employeeNames,
            hint: 'كل الموظفين',
            onChanged: (value) {
              setState(() {
                if (value == null || value == 'كل الموظفين') {
                  _employeeId = null;
                } else {
                  final match = widget.employees.firstWhere(
                    (e) => mStr(e['name']) == value,
                    orElse: () => const {},
                  );
                  _employeeId = mInt(match['id']) > 0 ? mInt(match['id']) : null;
                }
              });
              _load();
            },
          ),
        ],
        if (_threshold != null) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final days in const [1, 3, 7, 14, 30])
                MChip(
                  label: '$days+ يوم',
                  active: _minDays == days,
                  onTap: () {
                    setState(() => _minDays = days);
                    _load();
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}
