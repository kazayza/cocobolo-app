import 'package:flutter/material.dart';

import '../widgets/app_snackbar.dart';

import 'dart:ui' as ui;

import 'package:intl/intl.dart' hide TextDirection;
import 'package:fl_chart/fl_chart.dart';

import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../widgets/design_kit.dart';
import '../services/theme_service.dart';
import '../services/recovery_service.dart';
import 'opportunity_details_screen.dart';

import '../widgets/app_drawer.dart';

/// تقرير استرداد الفرص الخاسرة — نفس الحقول والأزرار والتبويبات
/// الحالية (جدول + اتجاه شهري + أداء موظفين + أسباب خسارة)، بلغة
/// شاشة «طلب إذن» المرجع المعتمد من أحمد 2026-12-28: شريط نافي
/// بأيقونة ذهبية في مربع شفاف وعنوان/وصف وكبسولة ذهبية، هيرو
/// متدرج نافي بقيمة ذهبية كبيرة وصندوق زجاجي وحبوب زجاجية، كروت
/// بيضاء بأقسام وشبكة بيانات معنونة بكل الحقول، بلاطات مختارها
/// نافي بحد ذهبي وعلامة ذهبية، مدخلات slate بأيقونة ذهبية داكنة
/// وتركيز ذهبي، وشريط تنقل صفحات أبيض. خط إعدادات أحمد بلا فرض
/// عائلة، ونص لا يقل عن 11، وتواريخ عربية، وهاتف معزول الاتجاه.
class LostRecoveryReportScreen extends StatefulWidget {
  final int userId;
  final String username;

  const LostRecoveryReportScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<LostRecoveryReportScreen> createState() =>
      _LostRecoveryReportScreenState();
}

class _LostRecoveryReportScreenState extends State<LostRecoveryReportScreen> {
  bool _loading = true;
  bool _searching = false;
  String? _errorMsg;
  bool _autoRefresh = true;

  DateTime? _from;
  DateTime? _to;
  String _quick = 'all';
  String _status = 'all';
  int? _empId;
  String _q = '';
  final _searchCtrl = TextEditingController();

  Map<String, dynamic> _result = {
    'Rows': <dynamic>[],
    'RowCount': 0,
    'TotalValue': 0,
    'UncontactedCount': 0,
    'ContactedCount': 0,
    'RejectedCount': 0,
    'RevivedCount': 0,
    'PageIndex': 1,
    'PageSize': 50,
    'TotalPages': 1,
    'HasMore': false,
  };

  List<dynamic> _csEmployees = [];
  List<dynamic> _trend = [];
  List<dynamic> _staff = [];
  List<dynamic> _reasons = [];
  String _tab = 'table'; // table | trend | staff | reasons

  bool get _isDark => ThemeService().isDarkMode;

  bool get _hasActiveFilters =>
      _q.trim().isNotEmpty ||
      _status != 'all' ||
      _empId != null ||
      _from != null ||
      _to != null;

  @override
  void initState() {
    super.initState();
    _loadEmployees();
    _loadReport();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    final emps = await RecoveryService.getCsEmployees();
    if (mounted) setState(() => _csEmployees = emps);
  }

  Future<void> _loadReport() async {
    setState(() {
      _loading = true;
      _errorMsg = null;
    });
    try {
      final res = await RecoveryService.getReport(
        from: _from != null ? DateFormat('yyyy-MM-dd').format(_from!) : null,
        to: _to != null ? DateFormat('yyyy-MM-dd').format(_to!) : null,
        status: _status,
        employeeId: _empId,
        search: _q,
        pageIndex: _result['PageIndex'] ?? 1,
        pageSize: _result['PageSize'] ?? 50,
      );
      final trend = await RecoveryService.getTrend(months: 12);
      final staff = await RecoveryService.getStaffPerformance();
      final reasons = await RecoveryService.getReasonsAnalysis();
      if (!mounted) return;
      setState(() {
        _result = res;
        _trend = trend;
        _staff = staff;
        _reasons = reasons;
        _loading = false;
      });
    } catch (e) {
      if (mounted)
        setState(() {
          _loading = false;
          _errorMsg = e.toString();
        });
    }
  }

  Future<void> _goToPage(int page) async {
    if (page < 1) return;
    setState(() => _searching = true);
    try {
      final res = await RecoveryService.getReport(
        from: _from != null ? DateFormat('yyyy-MM-dd').format(_from!) : null,
        to: _to != null ? DateFormat('yyyy-MM-dd').format(_to!) : null,
        status: _status,
        employeeId: _empId,
        search: _q,
        pageIndex: page,
        pageSize: 50,
      );
      if (mounted) setState(() => _result = res);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _setQuick(String k) {
    setState(() {
      _quick = k;
      final today = DateTime.now();
      switch (k) {
        case 'month':
          _from = DateTime.now().subtract(const Duration(days: 30));
          _to = today;
          break;
        case 'quarter':
          _from = DateTime.now().subtract(const Duration(days: 90));
          _to = today;
          break;
        case 'year':
          _from = DateTime(today.year, 1, 1);
          _to = today;
          break;
        case 'all':
          _from = null;
          _to = null;
          break;
      }
    });
    _loadReport();
  }

  void _clearAll() {
    setState(() {
      _q = '';
      _searchCtrl.clear();
      _status = 'all';
      _empId = null;
      _quick = 'all';
      _from = null;
      _to = null;
    });
    _loadReport();
  }

  String _money(dynamic v) {
    if (v == null) return '—';
    try {
      final numericValue = v is num ? v : double.tryParse('$v') ?? 0;
      return '${NumberFormat('#,###').format(numericValue)} ج.م';
    } catch (_) {
      return '$v';
    }
  }

  /// مدخلات slate بأيقونة ذهبية داكنة وتركيز ذهبي — لغة طلب إذن.
  InputDecoration _inputDecoration(
    IconData icon, {
    String? label,
    String? hint,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(
        color: AppColors.textSecondary(_isDark),
        fontSize: 11.5,
      ),
      hintStyle: TextStyle(
        color: AppColors.textSecondary(_isDark),
        fontSize: 12,
      ),
      prefixIcon: Icon(icon, color: AppColors.goldDark, size: 19),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor:
          _isDark ? Colors.white.withValues(alpha: 0.03) : AppPalette.slate50,
      border: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: AppColors.divider(_isDark)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: AppColors.divider(_isDark)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.gold, width: 1.4),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
  }

  /// حبة زجاجية داخل الهيرو — لغة طلب إذن.
  Widget _glassPill(IconData icon, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_LostRecoveryReport'),
        backgroundColor: _isDark ? AppPalette.navyInk : AppPalette.slate100,
        body: NestedScrollView(
          headerSliverBuilder: (ctx, inner) => [
            SliverAppBar(
              leading: const AppDrawerMenuButton(),
              pinned: true,
              expandedHeight: 320,
              backgroundColor: AppColors.navy,
              foregroundColor: Colors.white,
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.2),
                      borderRadius: AppRadius.all(AppRadius.xs),
                    ),
                    child: const Icon(
                      Icons.assessment_rounded,
                      color: AppColors.gold,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'تقرير الاسترداد',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          'استرداد الفرص الخاسرة',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  onPressed: _loading ? null : _loadReport,
                ),
                IconButton(
                  icon: const Icon(Icons.file_download_rounded),
                  onPressed: () {
                    AppSnackbar.show(context, 'تصدير Excel - قريباً');
                  },
                ),
                Container(
                  margin: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 8,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.gold,
                    borderRadius: AppRadius.all(AppRadius.pill),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    "${_result['RowCount'] ?? 0} فرصة",
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ],
              flexibleSpace: FlexibleSpaceBar(background: _buildHero()),
            ),
            SliverToBoxAdapter(child: _buildKpis()),
            SliverToBoxAdapter(child: _buildSegments()),
            SliverToBoxAdapter(child: _buildFilters()),
            SliverToBoxAdapter(child: _buildTabs()),
          ],
          body: _loading ? const AppLoading() : _buildTabContent(),
        ),
      ),
    );
  }

  Widget _buildHero() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: AppGradients.identityCard,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 64, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'إجمالي قيمة الفرص في التقرير',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _money(_result['TotalValue']),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: AppColors.gold,
                            height: 1.15,
                          ),
                        ),
                        const Text(
                          'صورة كاملة: الفرص في طابور الاسترداد + نتائج التواصل والرفض والعودة',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white70,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: AppRadius.all(AppRadius.lg),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '${_result['RowCount'] ?? 0}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            height: 1.1,
                          ),
                        ),
                        const Text(
                          'إجمالي الفرص',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.gold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              LayoutBuilder(
                builder: (context, constraints) {
                  final pillWidth = (constraints.maxWidth - 10) / 2;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      SizedBox(
                        width: pillWidth,
                        child: _glassPill(
                          Icons.restart_alt_rounded,
                          'مُسترد',
                          '${_result['RevivedCount'] ?? 0}',
                        ),
                      ),
                      SizedBox(
                        width: pillWidth,
                        child: _glassPill(
                          Icons.phone_outlined,
                          'لم يُتواصل',
                          '${_result['UncontactedCount'] ?? 0}',
                        ),
                      ),
                      SizedBox(
                        width: pillWidth,
                        child: _glassPill(
                          Icons.phone_in_talk_rounded,
                          'قيد المتابعة',
                          '${_result['ContactedCount'] ?? 0}',
                        ),
                      ),
                      SizedBox(
                        width: pillWidth,
                        child: _glassPill(
                          Icons.cancel_rounded,
                          'رفض نهائي',
                          '${_result['RejectedCount'] ?? 0}',
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKpis() {
    final rowCount = _result['RowCount'] ?? 0;
    final totalValue = _result['TotalValue'] ?? 0;
    final revived = _result['RevivedCount'] ?? 0;
    final uncontacted = _result['UncontactedCount'] ?? 0;

    return Container(
      color: _isDark ? AppPalette.navyInk : AppPalette.slate100,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _kpi(
              Icons.track_changes_rounded,
              '$rowCount',
              'إجمالي الفرص',
              AppColors.info,
            ),
            const SizedBox(width: 8),
            _kpi(
              Icons.payments_outlined,
              _money(totalValue),
              'إجمالي القيمة',
              AppStatus.editPending,
            ),
            const SizedBox(width: 8),
            _kpi(
              Icons.restart_alt_rounded,
              '$revived',
              'مُسترد',
              AppStatus.profit,
            ),
            const SizedBox(width: 8),
            _kpi(
              Icons.trending_down_rounded,
              '$uncontacted',
              'لم يُتواصل',
              AppColors.neutral,
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpi(IconData icon, String val, String label, Color c) {
    return SizedBox(
      width: 145,
      child: AppCard(
        padding: const EdgeInsets.all(14),
        radius: AppRadius.md,
        color: _isDark ? AppPalette.slate800 : Colors.white,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.16),
                borderRadius: AppRadius.all(AppRadius.sm),
              ),
              child: Icon(icon, color: AppColors.goldDark, size: 19),
            ),
            const SizedBox(height: 10),
            AmountText(
              value: val,
              size: 15,
              color: _isDark ? Colors.white : AppColors.navy,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary(_isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegments() {
    final rowCount = _result['RowCount'] ?? 0;
    if (rowCount == 0) return const SizedBox.shrink();
    final total = rowCount > 0 ? rowCount : 1;
    final un = _result['UncontactedCount'] ?? 0;
    final con = _result['ContactedCount'] ?? 0;
    final rej = _result['RejectedCount'] ?? 0;
    final rev = _result['RevivedCount'] ?? 0;

    double pct(int v) => (v / total) * 100;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _isDark ? AppPalette.slate800 : Colors.white,
        borderRadius: AppRadius.all(AppRadius.xxl),
        border: Border.all(color: AppColors.divider(_isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSectionHeader(
            title: 'توزيع الحالات',
            icon: Icons.category_outlined,
          ),
          const SizedBox(height: AppSpacing.md),
          _segment('لم يُتواصل', un, pct(un), AppColors.neutral),
          const SizedBox(height: 8),
          _segment('قيد المتابعة', con, pct(con), AppStatus.overdue),
          const SizedBox(height: 8),
          _segment('رفض نهائي', rej, pct(rej), AppColors.error),
          const SizedBox(height: 8),
          _segment('مُسترد', rev, pct(rev), AppStatus.profit),
        ],
      ),
    );
  }

  Widget _segment(String label, int count, double percent, Color c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
            const Spacer(),
            Text(
              '$count (${percent.toStringAsFixed(0)}%)',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: c,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: percent / 100,
            minHeight: 5,
            backgroundColor: c.withValues(alpha: 0.15),
            valueColor: AlwaysStoppedAnimation(c),
          ),
        ),
      ],
    );
  }

  Widget _buildFilters() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: _isDark ? AppPalette.slate800 : Colors.white,
        borderRadius: AppRadius.all(AppRadius.xxl),
        border: Border.all(color: AppColors.divider(_isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSectionHeader(
            title: 'فلاتر التقرير',
            icon: Icons.search_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: _dateField(
                  'من تاريخ',
                  _from,
                  (d) => setState(() => _from = d),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _dateField(
                  'إلى تاريخ',
                  _to,
                  (d) => setState(() => _to = d),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _status,
                  decoration: _inputDecoration(
                    Icons.category_outlined,
                    label: 'الحالة',
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'all',
                      child: Text(
                        'كل الحالات',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'uncontacted',
                      child: Text(
                        'لم يُتواصل',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'contacting',
                      child: Text(
                        'قيد المتابعة',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'rejected',
                      child: Text(
                        'رفض نهائي',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'revived',
                      child: Text(
                        'مُسترد',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _status = v ?? 'all');
                    _loadReport();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<int?>(
                  value: _empId,
                  decoration: _inputDecoration(
                    Icons.person_rounded,
                    label: 'موظف خدمة العملاء',
                  ),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(
                        'الكل',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    ..._csEmployees.map(
                      (e) => DropdownMenuItem<int?>(
                        value: e['EmployeeID'] ?? e['EmployeeId'],
                        child: Text(
                          e['FullName'] ?? '',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _empId = v);
                    _loadReport();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _q = v),
            onSubmitted: (_) => _loadReport(),
            style: const TextStyle(fontSize: 13),
            decoration: _inputDecoration(
              Icons.search_rounded,
              hint: 'بحث بالعميل / الهاتف...',
              suffixIcon: _q.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _q = '');
                        _loadReport();
                      },
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('آخر شهر', _quick == 'month', () => _setQuick('month')),
                _chip(
                  'آخر 3 شهور',
                  _quick == 'quarter',
                  () => _setQuick('quarter'),
                ),
                _chip(
                  'من أول السنة',
                  _quick == 'year',
                  () => _setQuick('year'),
                ),
                _chip('كل الفترات', _quick == 'all', () => _setQuick('all')),
                if (_hasActiveFilters)
                  _chip('مسح الكل', false, _clearAll, isClear: true),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                'آخر تحديث: ${DateFormat('d MMMM yyyy • h:mm a', 'ar').format(DateTime.now())}',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.neutral,
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  Checkbox(
                    value: _autoRefresh,
                    onChanged: (v) => setState(() => _autoRefresh = v ?? true),
                    activeColor: AppColors.gold,
                    checkColor: AppColors.navy,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  Text('تحديث تلقائي', style: TextStyle(fontSize: 11)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dateField(
    String label,
    DateTime? date,
    Function(DateTime?) onChanged,
  ) {
    return InkWell(
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          firstDate: DateTime(2020),
          lastDate: DateTime.now(),
          initialDate: date ?? DateTime.now(),
        );
        if (d != null) {
          onChanged(d);
          _loadReport();
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: _isDark
              ? Colors.white.withValues(alpha: 0.03)
              : AppPalette.slate50,
          border: Border.all(color: AppColors.divider(_isDark)),
          borderRadius: AppRadius.all(AppRadius.md),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.calendar_month_rounded,
              size: 19,
              color: AppColors.goldDark,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary(_isDark),
                    ),
                  ),
                  Text(
                    date == null
                        ? 'اختر التاريخ'
                        : DateFormat('d MMMM yyyy', 'ar').format(date),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(
    String label,
    bool selected,
    VoidCallback onTap, {
    bool isClear = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: InkWell(
        borderRadius: AppRadius.all(AppRadius.pill),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isClear
                ? AppColors.error.withValues(alpha: 0.10)
                : (selected
                      ? AppColors.navy
                      : (_isDark
                            ? Colors.white.withValues(alpha: 0.03)
                            : AppPalette.slate50)),
            borderRadius: AppRadius.all(AppRadius.pill),
            border: Border.all(
              color: isClear
                  ? AppColors.error.withValues(alpha: 0.35)
                  : (selected
                        ? AppColors.gold
                        : AppColors.divider(_isDark)),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: AppColors.gold,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: isClear
                      ? AppColors.error
                      : (selected ? Colors.white : AppColors.text(_isDark)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabs() {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _isDark ? AppPalette.slate800 : Colors.white,
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.divider(_isDark)),
      ),
      child: Row(
        children: [
          _tabBtn('table', 'الجدول', Icons.table_rows_rounded),
          _tabBtn('trend', 'الاتجاه', Icons.show_chart_rounded),
          _tabBtn('staff', 'الموظفون', Icons.groups_outlined),
          _tabBtn('reasons', 'الأسباب', Icons.category_outlined),
        ],
      ),
    );
  }

  Widget _tabBtn(String key, String label, IconData icon) {
    final sel = _tab == key;
    return Expanded(
      child: InkWell(
        borderRadius: AppRadius.all(AppRadius.sm),
        onTap: () => setState(() => _tab = key),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: sel
                ? AppColors.navy
                : (_isDark
                      ? Colors.white.withValues(alpha: 0.03)
                      : AppPalette.slate50),
            borderRadius: AppRadius.all(AppRadius.sm),
            border: Border.all(
              color: sel ? AppColors.gold : AppColors.divider(_isDark),
              width: sel ? 1.4 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: sel ? AppColors.gold : AppColors.goldDark,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: sel ? Colors.white : AppColors.text(_isDark),
                  ),
                ),
              ),
              if (sel) ...[
                const SizedBox(width: 4),
                const Icon(
                  Icons.check_circle_rounded,
                  size: 14,
                  color: AppColors.gold,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTabContent() {
    if (_searching) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppColors.gold),
            const SizedBox(height: 8),
            Text(
              'جارٍ البحث...',
              style: TextStyle(fontSize: 12, color: AppColors.neutral),
            ),
          ],
        ),
      );
    }

    switch (_tab) {
      case 'trend':
        return _buildTrendTab();
      case 'staff':
        return _buildStaffTab();
      case 'reasons':
        return _buildReasonsTab();
      default:
        return _buildTableTab();
    }
  }

  Widget _buildTableTab() {
    final rows = (_result['Rows'] as List?) ?? [];
    if (rows.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.inbox_rounded,
                size: 48,
                color: AppColors.neutralLight,
              ),
              const SizedBox(height: 12),
              Text(
                _hasActiveFilters
                    ? 'لا توجد نتائج مطابقة'
                    : 'لا توجد بيانات للتقرير بعد',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'جرب تغيير الفلاتر أو البحث',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.neutral,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _isDark ? AppPalette.slate800 : Colors.white,
            borderRadius: AppRadius.all(AppRadius.md),
            border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
          ),
          child: Row(
            children: [
              Text(
                'لم يُتواصل = بلا تواصل بعد الخسارة',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.neutral,
                ),
              ),
              const SizedBox(width: 8),
              Text('•', style: TextStyle(color: AppColors.neutral)),
              const SizedBox(width: 8),
              Text(
                'مُسترد = عاد لدورة البيع',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.success,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
            itemCount: rows.length,
            itemBuilder: (_, i) {
              final r = Map<String, dynamic>.from(rows[i] as Map);
              return _ReportRowCard(
                row: r,
                isDark: _isDark,
                money: _money,
                onOpen: () {
                  final id = r['OpportunityId'] ?? 0;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => OpportunityDetailsScreen(
                        opportunityId: id is int
                            ? id
                            : int.tryParse('$id') ?? 0,
                        userId: widget.userId,
                        username: widget.username,
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        if ((_result['TotalPages'] ?? 1) > 1)
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            decoration: BoxDecoration(
              color: _isDark ? AppPalette.slate800 : Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 16,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: (_result['PageIndex'] ?? 1) <= 1
                      ? null
                      : () => _goToPage((_result['PageIndex'] ?? 1) - 1),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.navy,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.all(AppRadius.md),
                    ),
                  ),
                  child: Text(
                    'السابق',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'صفحة ${_result['PageIndex']} من ${_result['TotalPages']}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: (_result['HasMore'] ?? false) == false
                      ? null
                      : () => _goToPage((_result['PageIndex'] ?? 1) + 1),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.navy,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.all(AppRadius.md),
                    ),
                  ),
                  child: Text(
                    'التالي',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildTrendTab() {
    if (_trend.isEmpty) {
      return Center(
        child: Text(
          'لا توجد بيانات كافية للرسم بعد',
          style: TextStyle(color: AppColors.neutral),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _isDark ? AppPalette.slate800 : Colors.white,
              borderRadius: AppRadius.all(AppRadius.xxl),
              border: Border.all(color: AppColors.divider(_isDark)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppSectionHeader(
                  title: 'الاتجاه الشهري — آخر 12 شهرًا',
                  icon: Icons.show_chart_rounded,
                ),
                Text(
                  'عدد الفرص حسب حالة الصف وتاريخ حدث الحالة',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.neutral,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 300,
                  child: LineChart(
                    LineChartData(
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: 1,
                        getDrawingHorizontalLine: (v) => FlLine(
                          color: Colors.black.withValues(alpha: 0.06),
                          strokeWidth: 1,
                        ),
                      ),
                      titlesData: FlTitlesData(
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 30,
                            getTitlesWidget: (v, meta) {
                              final idx = v.toInt();
                              if (idx < 0 || idx >= _trend.length)
                                return const SizedBox.shrink();
                              final label = '${_trend[idx]['Label'] ?? ''}';
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  label.split('/').last,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.neutral,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 30,
                            getTitlesWidget: (v, meta) => Text(
                              '${v.toInt()}',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.neutral,
                              ),
                            ),
                          ),
                        ),
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      lineBarsData: [
                        _lineBar(
                          _trend
                              .map((e) => (e['Revived'] ?? 0) as int)
                              .toList(),
                          AppColors.successLight,
                        ),
                        _lineBar(
                          _trend
                              .map((e) => (e['Contacting'] ?? 0) as int)
                              .toList(),
                          AppColors.warning,
                        ),
                        _lineBar(
                          _trend
                              .map((e) => (e['Rejected'] ?? 0) as int)
                              .toList(),
                          AppColors.error,
                        ),
                        _lineBar(
                          _trend
                              .map((e) => (e['Uncontacted'] ?? 0) as int)
                              .toList(),
                          AppColors.neutralLight,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  children: [
                    _legendDot('مُسترد', AppColors.successLight),
                    _legendDot('قيد المتابعة', AppColors.warning),
                    _legendDot('رفض نهائي', AppColors.error),
                    _legendDot('لم يُتواصل', AppColors.neutralLight),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  LineChartBarData _lineBar(List<int> values, Color c) {
    return LineChartBarData(
      spots: List.generate(
        values.length,
        (i) => FlSpot(i.toDouble(), values[i].toDouble()),
      ),
      isCurved: false,
      color: c,
      barWidth: 3,
      dotData: const FlDotData(show: true),
      belowBarData: BarAreaData(show: true, color: c.withValues(alpha: 0.12)),
    );
  }

  Widget _legendDot(String label, Color c) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _buildStaffTab() {
    if (_staff.isEmpty) {
      return Center(
        child: Text(
          'لا توجد بيانات أداء بعد',
          style: TextStyle(color: AppColors.neutral),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
      itemCount: _staff.length,
      itemBuilder: (_, i) {
        final s = Map<String, dynamic>.from(_staff[i] as Map);
        final rate = (s['ReviveRate'] ?? 0).toDouble();
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _isDark ? AppPalette.slate800 : Colors.white,
            borderRadius: AppRadius.all(AppRadius.xxl),
            border: Border.all(color: AppColors.divider(_isDark)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.navy,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.55),
                      ),
                    ),
                    child: Center(
                      child: Text(
                        '${(s['FullName'] ?? '?')[0]}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: AppColors.gold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s['FullName'] ?? '',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'مُسترد ${s['Revived']} • ${_money(s['RevivedValue'])}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.goldDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _miniStat('القضايا', '${s['Assigned']}', AppColors.info),
                  const SizedBox(width: 8),
                  _miniStat(
                    'لم يُتواصل',
                    '${s['Uncontacted']}',
                    AppColors.neutral,
                  ),
                  const SizedBox(width: 8),
                  _miniStat(
                    'قيد المتابعة',
                    '${s['Contacting']}',
                    AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  _miniStat('رفض', '${s['Rejected']}', AppColors.error),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (rate / 100).clamp(0, 1),
                  minHeight: 8,
                  backgroundColor: Colors.black.withValues(alpha: 0.08),
                  valueColor: const AlwaysStoppedAnimation(
                    AppColors.successLight,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'نسبة الاسترداد ${rate.toStringAsFixed(0)}%',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.neutral,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _miniStat(String label, String val, Color c) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: _isDark
              ? Colors.white.withValues(alpha: 0.03)
              : AppPalette.slate50,
          borderRadius: AppRadius.all(AppRadius.sm),
          border: Border.all(color: AppColors.divider(_isDark)),
        ),
        child: Column(
          children: [
            Text(
              val,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: c,
              ),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: AppColors.neutral),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReasonsTab() {
    if (_reasons.isEmpty) {
      return Center(
        child: Text(
          'لا توجد أسباب مسجلة بعد',
          style: TextStyle(color: AppColors.neutral),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
      itemCount: _reasons.length,
      itemBuilder: (_, i) {
        final r = Map<String, dynamic>.from(_reasons[i] as Map);
        final rate = (r['ReviveRate'] ?? 0).toDouble();
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _isDark ? AppPalette.slate800 : Colors.white,
            borderRadius: AppRadius.all(AppRadius.xxl),
            border: Border.all(color: AppColors.divider(_isDark)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      r['ReasonName'] ?? '',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'العدد ${r['Total']} • مُسترد ${r['Revived']}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.goldDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (rate / 100).clamp(0, 1),
                  minHeight: 8,
                  backgroundColor: Colors.black.withValues(alpha: 0.08),
                  valueColor: const AlwaysStoppedAnimation(
                    AppColors.successLight,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'نسبة الاسترداد ${rate.toStringAsFixed(0)}% - لمعرفة أين تتركز فرص الاسترداد',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.neutral,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ReportRowCard extends StatelessWidget {
  final Map<String, dynamic> row;
  final bool isDark;
  final String Function(dynamic) money;
  final VoidCallback onOpen;

  const _ReportRowCard({
    required this.row,
    required this.isDark,
    required this.money,
    required this.onOpen,
  });

  Color _statusColor(String s) {
    switch (s) {
      case 'رفض نهائي':
        return AppColors.error;
      case 'مُسترد':
        return AppStatus.profit;
      case 'قيد المتابعة':
        return AppStatus.overdue;
      default:
        return AppColors.neutral;
    }
  }

  Widget _cell(String label, Widget value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary(isDark),
          ),
        ),
        const SizedBox(height: 2),
        value,
      ],
    );
  }

  Widget _cellText(String label, String value) {
    return _cell(
      label,
      Text(
        value,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          color: AppColors.text(isDark),
          height: 1.35,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = '${row['StatusAr'] ?? ''}';
    final color = _statusColor(status);
    final phone = '${row['Phone'] ?? ''}';
    final closedAt = row['ClosedAt'] == null
        ? ''
        : () {
            final dt = DateTime.tryParse(row['ClosedAt'].toString());
            return dt == null
                ? ''
                : DateFormat('d MMMM yyyy', 'ar').format(dt);
          }();
    final cells = <Widget>[
      if (phone.isNotEmpty)
        _cell(
          'الهاتف',
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.phone_rounded,
                size: 16,
                color: AppColors.goldDark,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Directionality(
                  textDirection: ui.TextDirection.ltr,
                  child: Text(
                    phone,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text(isDark),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      _cellText('القيمة المتوقعة', money(row['ExpectedValue'])),
      if (row['LostReasonName'] != null &&
          '${row['LostReasonName']}'.isNotEmpty)
        _cellText('سبب الخسارة', '${row['LostReasonName']}'),
      if (closedAt.isNotEmpty) _cellText('تاريخ الإغلاق', closedAt),
      if (row['CsEmployeeName'] != null &&
          '${row['CsEmployeeName']}'.isNotEmpty)
        _cellText('موظف خدمة العملاء', '${row['CsEmployeeName']}'),
      _cellText('عدد التواصل', '${row['ContactCount'] ?? 0}'),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isDark ? AppPalette.slate800 : Colors.white,
        borderRadius: AppRadius.all(AppRadius.xxl),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: AppRadius.all(AppRadius.xxl),
        child: InkWell(
          borderRadius: AppRadius.all(AppRadius.xxl),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.navy,
                        borderRadius: AppRadius.all(AppRadius.sm),
                        border: Border.all(
                          color: AppColors.gold.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Text(
                        '#${row['OpportunityId']}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: AppColors.gold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        row['ClientName'] ?? '',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                          color: AppColors.text(isDark),
                        ),
                      ),
                    ),
                    StatusBadge(label: status, color: color, small: true),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                const AppSectionHeader(
                  title: 'بيانات الفرصة',
                  icon: Icons.notes_rounded,
                ),
                const SizedBox(height: AppSpacing.sm),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cellWidth = (constraints.maxWidth - 12) / 2;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        for (final cell in cells)
                          SizedBox(width: cellWidth, child: cell),
                      ],
                    );
                  },
                ),
                if (row['LastCsSummary'] != null &&
                    '${row['LastCsSummary']}'.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.03)
                          : AppPalette.slate50,
                      borderRadius: AppRadius.all(AppRadius.md),
                      border: Border.all(color: AppColors.divider(isDark)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const AppSectionHeader(
                          title: 'آخر ملخص تواصل',
                          icon: Icons.phone_in_talk_rounded,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${row['LastCsSummary']}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.text(isDark),
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
