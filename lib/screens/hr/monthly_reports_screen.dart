import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/hr_parity_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/design_kit.dart';
import 'hr_common.dart';

/// التقارير الشهرية — بلغة «طلب إذن» المرجع المعتمد (أحمد 2026-12-28):
/// شريط نافي وكبسولة ذهبية وهيرو متدرج وكروت بيضاء وبلاطات مختارها
/// نافي بحد ذهبي وشريط سفلي أبيض بزر ذهبي. تبويبا الحضور والرواتب
/// بمرآة صفحتي الويب:
/// شهر وفرع (والكل اختياري هنا للعرض) وقسم للحضور، إجماليات
/// وصفوف، وتصدير Excel بالأعمدة نفسها التي يصدّرها الويب.
class MonthlyReportsScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// بيانات معاينة جاهزة للاختبارات البصرية — بلا شبكة عند تمريرها.
  final Map<String, dynamic>? previewData;

  const MonthlyReportsScreen({
    super.key,
    required this.userId,
    required this.username,
    this.previewData,
  });

  @override
  State<MonthlyReportsScreen> createState() => _MonthlyReportsScreenState();
}

class _MonthlyReportsScreenState extends State<MonthlyReportsScreen> {
  final HrParityService _service = HrParityService();
  final TextEditingController _departmentCtrl = TextEditingController();

  String _month = hrMonthKey(DateTime.now());
  int _tab = 0; // 0 حضور، 1 رواتب
  List<Map<String, dynamic>> _branches = [];
  int? _branchId;
  Map<String, dynamic>? _attendance;
  Map<String, dynamic>? _payroll;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  bool get _isDark => hrIsDark();

  @override
  void initState() {
    super.initState();
    final preview = widget.previewData;
    if (preview != null) {
      _month = hrStr(preview['month'], _month);
      _tab = hrInt(preview['tab']);
      _branches = hrRows(preview['branches']);
      _branchId =
          preview['branchId'] == null ? null : hrInt(preview['branchId']);
      _attendance = preview['attendance'] as Map<String, dynamic>?;
      _payroll = preview['payroll'] as Map<String, dynamic>?;
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _departmentCtrl.dispose();
    super.dispose();
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    AppSnackbar.show(
      context,
      message,
      type: error ? AppSnackType.error : AppSnackType.success,
    );
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final department = _departmentCtrl.text.trim();
      // كل تقرير على حدة: من يملك الحضور فقط (أو الرواتب فقط)
      // لا يحجبه رفض التبويب الآخر.
      Future<Map<String, dynamic>> safe(
          Future<Map<String, dynamic>> future) async {
        try {
          return await future;
        } catch (e) {
          return {'error': e.toString()};
        }
      }

      final branches = await _service
          .getPayrollBranches()
          .catchError((_) => <Map<String, dynamic>>[]);
      final attendance = await safe(_service.getAttendanceMonthlyReport(
        month: _month,
        branchId: _branchId,
        department: department.isEmpty ? null : department,
      ));
      final payroll = await safe(_service.getPayrollMonthlyReport(
        month: _month,
        branchId: _branchId,
      ));
      if (!mounted) return;
      setState(() {
        _branches = branches;
        _attendance = attendance;
        _payroll = payroll;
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

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      if (_tab == 0) {
        final department = _departmentCtrl.text.trim();
        await _service.downloadAndShareExcel(
          path: '/api/attendance/monthly-report/export',
          query: {
            'month': _month,
            'branchId': _branchId,
            'department': department.isEmpty ? null : department,
          },
          fileName: 'attendance-$_month.xlsx',
          shareText: 'تقرير الحضور الشهري — ${hrMonthLabel(_month)}',
        );
      } else {
        await _service.downloadAndShareExcel(
          path: '/api/payroll/export',
          query: {'month': _month, 'branchId': _branchId},
          fileName: 'payroll-$_month.xlsx',
          shareText: 'تقرير الرواتب الشهري — ${hrMonthLabel(_month)}',
        );
      }
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool get _largeFont => MediaQuery.textScalerOf(context).scale(10) > 12;

  Map<String, dynamic> _totalsOf(Map<String, dynamic>? report) {
    final totals = report?['totals'];
    return totals is Map
        ? Map<String, dynamic>.from(totals)
        : <String, dynamic>{};
  }

  String get _branchLabel {
    if (_branchId == null) return 'كل الفروع';
    for (final branch in _branches) {
      if (hrInt(branch['BranchID']) == _branchId) {
        return hrStr(branch['BranchName'], 'فرع');
      }
    }
    return 'فرع';
  }

  String get _departmentLabel {
    final department = _departmentCtrl.text.trim();
    return department.isEmpty ? 'كل الأقسام' : department;
  }

  double _payrollDeductions(Map<String, dynamic> totals) =>
      hrNum(totals['absence']) +
      hrNum(totals['late']) +
      hrNum(totals['loan']) +
      hrNum(totals['penalty']);

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: FormNames.monthlyHrReports),
        backgroundColor: isDark ? AppPalette.navyInk : AppPalette.slate100,
        appBar: AppBar(
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          title: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.2),
                  borderRadius: AppRadius.all(AppRadius.xs),
                ),
                child: const Icon(
                  Icons.summarize_rounded,
                  color: AppColors.gold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'التقارير الشهرية',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      'الموارد البشرية',
                      style: TextStyle(fontSize: 11, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: <Widget>[
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'تحديث',
              onPressed: _loading || _busy ? null : _load,
            ),
            Container(
              margin: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm + 2,
                horizontal: AppSpacing.md,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: AppColors.gold,
                borderRadius: AppRadius.all(AppRadius.pill),
              ),
              alignment: Alignment.center,
              child: Text(
                _tab == 0 ? 'الحضور' : 'الرواتب',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: AppColors.navy,
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: _buildBottomBar(isDark),
        body: _loading
            ? const AppLoading()
            : _error != null
                ? AppError(message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.xxl,
                      ),
                      children: <Widget>[
                        _buildHero(isDark),
                        const SizedBox(height: AppSpacing.lg),
                        _buildTabs(isDark),
                        const SizedBox(height: AppSpacing.lg),
                        _buildFilters(isDark),
                        const SizedBox(height: AppSpacing.lg),
                        if (_tab == 0)
                          _buildAttendance(isDark)
                        else
                          _buildPayroll(isDark),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _card(bool isDark, {required Widget child}) {
    return AppCard(
      color: isDark ? AppPalette.slate800 : Colors.white,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: child,
    );
  }

  InputDecoration _modernInputDecoration(
    bool isDark,
    String label,
    IconData icon,
  ) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        color: AppColors.textSecondary(isDark),
        fontSize: 11.5,
      ),
      prefixIcon: Icon(icon, color: AppColors.goldDark, size: 19),
      filled: true,
      fillColor:
          isDark ? Colors.white.withValues(alpha: 0.03) : AppPalette.slate50,
      border: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: AppColors.divider(isDark)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: AppColors.divider(isDark)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.gold, width: 1.4),
      ),
    );
  }

  Widget _buildHero(bool isDark) {
    final isAttendance = _tab == 0;
    final report = isAttendance ? _attendance : _payroll;
    final hasError = report?['error'] != null;
    final totals = _totalsOf(report);
    final rows = hrRows(report?['rows']);
    final employees = hasError
        ? '—'
        : '${isAttendance ? hrInt(totals['employeeCount']) : rows.length}';
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppGradients.identityCard,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      isAttendance
                          ? 'متوسط نسبة الحضور'
                          : 'إجمالي الصافي',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasError
                          ? '—'
                          : isAttendance
                              ? '${hrMoney(totals['averageAttendancePercentage'])}٪'
                              : '${hrMoney(totals['net'])} جـ',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: AppColors.gold,
                        height: 1.15,
                      ),
                    ),
                    Text(
                      'تقارير ${hrMonthLabel(_month)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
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
                  children: <Widget>[
                    Text(
                      employees,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                    const Text(
                      'الموظفون',
                      style: TextStyle(fontSize: 11, color: AppColors.gold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final pillWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  SizedBox(
                    width: pillWidth,
                    child: _glassPill(
                      icon: isAttendance
                          ? Icons.check_circle_rounded
                          : Icons.account_balance_wallet_rounded,
                      label: isAttendance ? 'أيام الحضور' : 'إجمالي الأساسي',
                      value: hasError
                          ? '—'
                          : isAttendance
                              ? '${hrInt(totals['presentDays'])}'
                              : '${hrMoney(totals['basic'])} جـ',
                    ),
                  ),
                  SizedBox(
                    width: pillWidth,
                    child: _glassPill(
                      icon: isAttendance
                          ? Icons.cancel_rounded
                          : Icons.money_off_rounded,
                      label: isAttendance ? 'أيام الغياب' : 'إجمالي الخصومات',
                      value: hasError
                          ? '—'
                          : isAttendance
                              ? '${hrInt(totals['absentDays'])}'
                              : '${hrMoney(_payrollDeductions(totals))} جـ',
                      isHighlighted: true,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _glassPill({
    required IconData icon,
    required String label,
    required String value,
    bool isHighlighted = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: isHighlighted
            ? AppColors.gold.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.07),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(
          color: isHighlighted
              ? AppColors.gold.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: AppColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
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

  Widget _buildTabs(bool isDark) {
    Widget tab(int index, String label, IconData icon) {
      final selected = _tab == index;
      return FilledButton.icon(
        onPressed: () => setState(() => _tab = index),
        style: FilledButton.styleFrom(
          backgroundColor: selected
              ? AppColors.navy
              : (isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : AppPalette.slate100),
          foregroundColor: selected ? Colors.white : AppColors.text(isDark),
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: AppRadius.all(AppRadius.md),
            side: BorderSide(
              color: selected ? AppColors.gold : AppColors.divider(isDark),
            ),
          ),
        ),
        icon: Icon(icon, size: 18, color: AppColors.gold),
        label: Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
        ),
      );
    }

    if (_largeFont) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          tab(0, 'تقرير الحضور', Icons.fact_check_rounded),
          const SizedBox(height: AppSpacing.sm),
          tab(1, 'تقرير الرواتب', Icons.payments_rounded),
        ],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(child: tab(0, 'تقرير الحضور', Icons.fact_check_rounded)),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: tab(1, 'تقرير الرواتب', Icons.payments_rounded)),
      ],
    );
  }

  Widget _buildFilters(bool isDark) {
    DateTime currentMonth() {
      final parts = _month.split('-');
      return DateTime(int.parse(parts[0]), int.parse(parts[1]));
    }

    void moveMonth(int delta) {
      final d = currentMonth();
      setState(() => _month = hrMonthKey(DateTime(d.year, d.month + delta)));
      _load();
    }

    final departmentField = TextField(
      controller: _departmentCtrl,
      style: TextStyle(fontSize: 13, color: AppColors.text(isDark)),
      decoration: _modernInputDecoration(
        isDark,
        'القسم (اختياري)',
        Icons.apartment_rounded,
      ),
      onSubmitted: (_) => _load(),
    );
    final applyButton = FilledButton.icon(
      onPressed: _busy ? null : _load,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.all(AppRadius.md),
          side: const BorderSide(color: AppColors.gold),
        ),
      ),
      icon: const Icon(
        Icons.filter_alt_rounded,
        size: 18,
        color: AppColors.gold,
      ),
      label: const Text(
        'تطبيق',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
      ),
    );

    return _card(
      isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'الشهر والفرع',
            icon: Icons.filter_alt_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.03)
                  : AppPalette.slate50,
              borderRadius: AppRadius.all(AppRadius.md),
              border: Border.all(color: AppColors.divider(isDark)),
            ),
            child: Row(
              children: <Widget>[
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded),
                  color: AppColors.goldDark,
                  tooltip: 'الشهر السابق',
                  onPressed: () => moveMonth(-1),
                ),
                Expanded(
                  child: Column(
                    children: <Widget>[
                      Text(
                        'الشهر',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSecondary(isDark),
                        ),
                      ),
                      Text(
                        hrMonthLabel(_month),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: AppColors.text(isDark),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded),
                  color: AppColors.goldDark,
                  tooltip: 'الشهر التالي',
                  onPressed: () => moveMonth(1),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'الفرع',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppColors.text(isDark),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final tileWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - AppSpacing.sm) / 2;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  SizedBox(
                    width: tileWidth,
                    child: _filterTile(
                      isDark,
                      label: 'كل الفروع',
                      selected: _branchId == null,
                      onTap: () {
                        setState(() => _branchId = null);
                        _load();
                      },
                    ),
                  ),
                  for (final branch in _branches)
                    SizedBox(
                      width: tileWidth,
                      child: _filterTile(
                        isDark,
                        label: hrStr(branch['BranchName'], 'فرع'),
                        selected: _branchId == hrInt(branch['BranchID']),
                        onTap: () {
                          setState(
                            () => _branchId = hrInt(branch['BranchID']),
                          );
                          _load();
                        },
                      ),
                    ),
                ],
              );
            },
          ),
          if (_tab == 0) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            if (_largeFont)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  departmentField,
                  const SizedBox(height: AppSpacing.sm),
                  applyButton,
                ],
              )
            else
              Row(
                children: <Widget>[
                  Expanded(child: departmentField),
                  const SizedBox(width: AppSpacing.sm),
                  applyButton,
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _filterTile(
    bool isDark, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.all(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.navy
              : (isDark
                  ? Colors.white.withValues(alpha: 0.03)
                  : AppPalette.slate50),
          borderRadius: AppRadius.all(AppRadius.md),
          border: Border.all(
            color: selected ? AppColors.gold : AppColors.divider(isDark),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: <Widget>[
            const Icon(
              Icons.apartment_rounded,
              size: 20,
              color: AppColors.gold,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: selected ? Colors.white : AppColors.text(isDark),
                ),
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: AppColors.gold,
              ),
          ],
        ),
      ),
    );
  }

  Widget _infoCell(
    bool isDark,
    String label,
    String value,
    IconData icon, {
    bool emphasize = false,
  }) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.03)
            : AppPalette.slate50,
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.divider(isDark)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 18, color: AppColors.goldDark),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary(isDark),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: emphasize ? 16 : 12.5,
                    fontWeight: FontWeight.w900,
                    color: emphasize
                        ? (isDark ? AppColors.goldLight : AppColors.navy)
                        : AppColors.text(isDark),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoGrid(List<Widget> cells) {
    final visible = cells.where((c) => c is! SizedBox).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final cellWidth = _largeFont
            ? constraints.maxWidth
            : (constraints.maxWidth - AppSpacing.sm) / 2;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final cell in visible)
              SizedBox(width: cellWidth, child: cell),
          ],
        );
      },
    );
  }

  Widget _totalsCard(bool isDark, List<Widget> cells) {
    return _card(
      isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'إجماليات الشهر',
            icon: Icons.summarize_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          _infoGrid(cells),
        ],
      ),
    );
  }

  Widget _avatar(bool isDark, String name) {
    return CircleAvatar(
      radius: 22,
      backgroundColor: AppColors.navy.withValues(alpha: isDark ? 0.5 : 0.1),
      child: Text(
        name.isNotEmpty ? name.substring(0, 1) : '؟',
        style: TextStyle(
          color: isDark ? AppColors.goldLight : AppColors.navy,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _employeeHeader(
    bool isDark, {
    required String name,
    required String subtitle,
    Widget? trailing,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _avatar(isDark, name),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                name,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: AppColors.text(isDark),
                ),
              ),
              if (subtitle.isNotEmpty)
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary(isDark),
                  ),
                ),
            ],
          ),
        ),
        if (trailing != null) ...<Widget>[
          const SizedBox(width: AppSpacing.sm),
          trailing,
        ],
      ],
    );
  }

  Widget _cardStrip({
    required IconData icon,
    required String label,
    required String value,
    required String boxValue,
    required String boxLabel,
  }) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppGradients.identityCard,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: AppRadius.all(AppRadius.lg),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 22, color: AppColors.gold),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Colors.white70,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: AppColors.gold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: AppRadius.all(AppRadius.md),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.12),
              ),
            ),
            child: Column(
              children: <Widget>[
                Text(
                  boxValue,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                Text(
                  boxLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.gold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttendance(bool isDark) {
    final report = _attendance ?? const <String, dynamic>{};
    if (report['error'] != null) {
      return AppError(message: '${report['error']}', onRetry: _load);
    }
    final rows = hrRows(report['rows']);
    final totals = _totalsOf(report);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _totalsCard(isDark, <Widget>[
          _infoCell(
            isDark,
            'الموظفون',
            '${hrInt(totals['employeeCount'])}',
            Icons.people_rounded,
            emphasize: true,
          ),
          _infoCell(
            isDark,
            'أيام الحضور',
            '${hrInt(totals['presentDays'])}',
            Icons.check_circle_rounded,
            emphasize: true,
          ),
          _infoCell(
            isDark,
            'أيام الغياب',
            '${hrInt(totals['absentDays'])}',
            Icons.cancel_rounded,
            emphasize: true,
          ),
          _infoCell(
            isDark,
            'متوسط نسبة الحضور',
            '${hrMoney(totals['averageAttendancePercentage'])}٪',
            Icons.percent_rounded,
            emphasize: true,
          ),
        ]),
        const SizedBox(height: AppSpacing.lg),
        if (rows.isEmpty)
          const AppEmpty(
            icon: Icons.fact_check_outlined,
            message: 'لا توجد بيانات حضور لهذا الشهر',
            hint: 'غيّر الشهر أو الفرع أو القسم',
          )
        else
          for (var i = 0; i < rows.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            _attendanceRow(isDark, rows[i]),
          ],
      ],
    );
  }

  Widget _attendanceRow(bool isDark, Map<String, dynamic> row) {
    final name = hrStr(row['EmployeeName'], 'موظف');
    return _card(
      isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _employeeHeader(
            isDark,
            name: name,
            subtitle: hrStr(row['Department'], 'بلا قسم'),
          ),
          const SizedBox(height: AppSpacing.md),
          _cardStrip(
            icon: Icons.fact_check_rounded,
            label: 'نسبة الحضور',
            value: '${hrMoney(row['AttendancePercentage'])}٪',
            boxValue: '${hrInt(row['PresentDays'])}',
            boxLabel: 'أيام حضور',
          ),
          const SizedBox(height: AppSpacing.md),
          _infoGrid(<Widget>[
            _infoCell(
              isDark,
              'أيام العمل',
              '${hrInt(row['WorkingDays'])}',
              Icons.calendar_month_rounded,
            ),
            _infoCell(
              isDark,
              'حضور',
              '${hrInt(row['PresentDays'])}',
              Icons.check_circle_rounded,
            ),
            _infoCell(
              isDark,
              'غياب',
              '${hrInt(row['AbsentDays'])}',
              Icons.cancel_rounded,
            ),
            _infoCell(
              isDark,
              'أيام تأخير',
              '${hrInt(row['LateDays'])}',
              Icons.schedule_rounded,
            ),
            _infoCell(
              isDark,
              'خروج مبكر',
              '${hrInt(row['EarlyLeaveDays'])}',
              Icons.hourglass_top_rounded,
            ),
            _infoCell(
              isDark,
              'الساعات',
              hrMoney(row['TotalHours']),
              Icons.schedule_outlined,
            ),
            _infoCell(
              isDark,
              'دقائق التأخير',
              '${hrInt(row['TotalLateMinutes'])}',
              Icons.schedule_rounded,
            ),
            _infoCell(
              isDark,
              'ساعات الجزاءات',
              hrMoney(row['TotalPenaltyHours']),
              Icons.money_off_rounded,
            ),
          ]),
        ],
      ),
    );
  }

  Widget _buildPayroll(bool isDark) {
    final report = _payroll ?? const <String, dynamic>{};
    if (report['error'] != null) {
      return AppError(message: '${report['error']}', onRetry: _load);
    }
    final rows = hrRows(report['rows']);
    final totals = _totalsOf(report);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _totalsCard(isDark, <Widget>[
          _infoCell(
            isDark,
            'إجمالي الأساسي',
            '${hrMoney(totals['basic'])} جـ',
            Icons.account_balance_wallet_rounded,
            emphasize: true,
          ),
          _infoCell(
            isDark,
            'مكافآت داخل الراتب',
            '${hrMoney(totals['bonus'])} جـ',
            Icons.card_giftcard_rounded,
            emphasize: true,
          ),
          _infoCell(
            isDark,
            'إجمالي الخصومات',
            '${hrMoney(_payrollDeductions(totals))} جـ',
            Icons.money_off_rounded,
            emphasize: true,
          ),
          _infoCell(
            isDark,
            'إجمالي الصافي',
            '${hrMoney(totals['net'])} جـ',
            Icons.payments_rounded,
            emphasize: true,
          ),
        ]),
        const SizedBox(height: AppSpacing.lg),
        if (rows.isEmpty)
          const AppEmpty(
            icon: Icons.payments_outlined,
            message: 'لا توجد رواتب مسجلة لهذا الشهر',
            hint: 'عالج رواتب فرع أولًا أو غيّر الفلتر',
          )
        else
          for (var i = 0; i < rows.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            _payrollRow(isDark, rows[i]),
          ],
      ],
    );
  }

  Widget _payrollRow(bool isDark, Map<String, dynamic> row) {
    final deductions = hrNum(row['AbsenceDeduction']) +
        hrNum(row['LateDeduction']) +
        hrNum(row['LoanDeduction']) +
        hrNum(row['PenaltyDeduction']);
    final name = hrStr(row['EmployeeName'], 'موظف');
    return _card(
      isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _employeeHeader(
            isDark,
            name: name,
            subtitle: <String>[
              hrStr(row['Department']),
              hrStr(row['JobTitle']),
              hrStr(row['BranchName'], 'بدون فرع'),
            ].where((s) => s.isNotEmpty).join(' • '),
            trailing: hrStatusBadge(
              isDark,
              hrStr(row['PaymentStatus'], 'قيد المراجعة'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          _cardStrip(
            icon: Icons.payments_rounded,
            label: 'الصافي',
            value: '${hrMoney(row['NetSalary'])} جـ',
            boxValue: '${hrMoney(deductions)} جـ',
            boxLabel: 'الخصومات',
          ),
          const SizedBox(height: AppSpacing.md),
          _infoGrid(<Widget>[
            _infoCell(
              isDark,
              'أيام العمل',
              '${hrInt(row['WorkingDaysInMonth'])}',
              Icons.calendar_month_rounded,
            ),
            _infoCell(
              isDark,
              'حضور',
              '${hrInt(row['PresentDays'])}',
              Icons.check_circle_rounded,
            ),
            _infoCell(
              isDark,
              'غياب',
              '${hrInt(row['AbsenceDays'])}',
              Icons.cancel_rounded,
            ),
            _infoCell(
              isDark,
              'دقائق التأخير',
              '${hrInt(row['LateMinutesTotal'])}',
              Icons.schedule_rounded,
            ),
            _infoCell(
              isDark,
              'الأساسي',
              '${hrMoney(row['BasicSalary'])} جـ',
              Icons.account_balance_wallet_rounded,
            ),
            _infoCell(
              isDark,
              'المكافآت',
              '${hrMoney(row['BonusInPayroll'])} جـ',
              Icons.card_giftcard_rounded,
            ),
            _infoCell(
              isDark,
              'الخصومات',
              '${hrMoney(deductions)} جـ',
              Icons.money_off_rounded,
            ),
            _infoCell(
              isDark,
              'مصدر الحضور',
              row['IsManualAttendance'] == true ? 'يدوي' : 'بصمة',
              Icons.fact_check_rounded,
            ),
          ]),
        ],
      ),
    );
  }

  Widget _buildBottomBar(bool isDark) {
    final summary = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          _tab == 0
              ? 'تقرير الحضور • $_branchLabel • $_departmentLabel'
              : 'تقرير الرواتب • $_branchLabel',
          style: TextStyle(
            fontSize: 11,
            color: AppColors.textSecondary(isDark),
          ),
        ),
        Text(
          hrMonthLabel(_month),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: isDark ? AppColors.gold : AppColors.navy,
          ),
        ),
      ],
    );
    final exportButton = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: _busy
          ? FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy,
                disabledBackgroundColor: AppColors.gold,
                disabledForegroundColor: AppColors.navy,
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.all(AppRadius.lg),
                ),
              ),
              onPressed: null,
              icon: const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.navy,
                ),
              ),
              label: const Text(
                'جاري التصدير...',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
              ),
            )
          : GoldButton(
              label: 'تصدير Excel',
              icon: Icons.download_rounded,
              onPressed: _loading ||
                      _error != null ||
                      (_tab == 0 ? _attendance : _payroll)?['error'] != null
                  ? null
                  : _export,
            ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm + 2,
        AppSpacing.lg,
        AppSpacing.md + 2,
      ),
      decoration: BoxDecoration(
        color: isDark ? AppPalette.slate800 : Colors.white,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: _largeFont
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  summary,
                  const SizedBox(height: 8),
                  exportButton,
                ],
              )
            : Row(
                children: <Widget>[
                  Expanded(child: summary),
                  const SizedBox(width: 10),
                  exportButton,
                ],
              ),
      ),
    );
  }
}
