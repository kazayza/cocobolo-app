import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/hr_parity_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/design_kit.dart';
import 'hr_common.dart';

/// التقارير الشهرية — تبويبا الحضور والرواتب بمرآة صفحتي الويب:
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

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.monthlyHrReports),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: hrAppBar(
        context,
        title: 'التقارير الشهرية',
        route: FormNames.monthlyHrReports,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _loading || _busy ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const AppLoading()
          : _error != null
              ? AppError(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      AppSpacing.lg,
                      AppSpacing.page,
                      AppSpacing.xxl,
                    ),
                    children: [
                      hrAnchor(
                        isDark,
                        title: 'تقارير ${hrMonthLabel(_month)}',
                        subtitle: 'الحضور والرواتب بفلاتر الشهر والفرع',
                        icon: Icons.summarize_rounded,
                        action: hrPrimaryButton(
                          isDark,
                          label: 'تصدير Excel',
                          icon: Icons.download_rounded,
                          busy: _busy,
                          onPressed: _export,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      _buildFilters(isDark),
                      const SizedBox(height: AppSpacing.lg),
                      _buildTabs(isDark),
                      const SizedBox(height: AppSpacing.lg),
                      if (_tab == 0)
                        _buildAttendance(isDark)
                      else
                        _buildPayroll(isDark),
                    ],
                  ),
                ),
    );
  }

  Widget _buildFilters(bool isDark) {
    return hrCard(
      isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          hrMonthPicker(
            isDark,
            month: _month,
            onChanged: (month) {
              setState(() => _month = month);
              _load();
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          hrBranchChips(
            isDark,
            branches: _branches,
            selected: _branchId,
            includeAll: true,
            onChanged: (branchId) {
              setState(() => _branchId = branchId);
              _load();
            },
          ),
          if (_tab == 0) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _departmentCtrl,
                    style: hrText(isDark),
                    decoration: InputDecoration(
                      labelText: 'القسم (اختياري)',
                      labelStyle: hrCaption(isDark),
                      prefixIcon: Icon(Icons.apartment_rounded,
                          color: AppColors.classicGold(isDark)),
                      filled: true,
                      fillColor: AppColors.classicInner(isDark),
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                        borderSide: BorderSide(
                            color: AppColors.classicBorder(isDark)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                        borderSide: BorderSide(
                            color: AppColors.classicBorder(isDark)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                        borderSide: BorderSide(
                            color: AppColors.classicGold(isDark)),
                      ),
                    ),
                    onSubmitted: (_) => _load(),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                hrSecondaryButton(
                  isDark,
                  label: 'تطبيق',
                  icon: Icons.filter_alt_rounded,
                  onPressed: _busy ? null : _load,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTabs(bool isDark) {
    Widget tab(int index, String label, IconData icon) {
      final selected = _tab == index;
      return Expanded(
        child: InkWell(
          onTap: () => setState(() => _tab = index),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.classicGoldChampagne
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: selected
                      ? AppColors.navy
                      : AppColors.classicText2(isDark),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  label,
                  style: hrText(
                    isDark,
                    weight: FontWeight.w800,
                    color: selected ? AppColors.navy : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Row(
        children: [
          tab(0, 'تقرير الحضور', Icons.fact_check_rounded),
          tab(1, 'تقرير الرواتب', Icons.payments_rounded),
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
    final totals = report['totals'] is Map
        ? Map<String, dynamic>.from(report['totals'] as Map)
        : <String, dynamic>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2.35,
          mainAxisSpacing: AppSpacing.sm,
          crossAxisSpacing: AppSpacing.sm,
          children: [
            hrStatTile(isDark,
                label: 'الموظفون',
                value: '${hrInt(totals['employeeCount'])}',
                icon: Icons.people_rounded),
            hrStatTile(isDark,
                label: 'أيام الحضور',
                value: '${hrInt(totals['presentDays'])}',
                icon: Icons.check_circle_rounded,
                color: AppColors.classicSuccess(isDark)),
            hrStatTile(isDark,
                label: 'أيام الغياب',
                value: '${hrInt(totals['absentDays'])}',
                icon: Icons.cancel_rounded,
                color: AppColors.classicError(isDark)),
            hrStatTile(isDark,
                label: 'متوسط نسبة الحضور',
                value:
                    '${hrMoney(totals['averageAttendancePercentage'])}٪',
                icon: Icons.percent_rounded),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        if (rows.isEmpty)
          const AppEmpty(
            icon: Icons.fact_check_outlined,
            message: 'لا توجد بيانات حضور لهذا الشهر',
            hint: 'غيّر الشهر أو الفرع أو القسم',
          )
        else
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.sm),
            _attendanceRow(isDark, rows[i]),
          ],
      ],
    );
  }

  Widget _attendanceRow(bool isDark, Map<String, dynamic> row) {
    return hrCard(
      isDark,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hrStr(row['EmployeeName'], 'موظف'),
                      style: hrText(isDark, weight: FontWeight.w800),
                    ),
                    Text(
                      hrStr(row['Department'], 'بلا قسم'),
                      style: hrCaption(isDark),
                    ),
                  ],
                ),
              ),
              Text(
                '${hrMoney(row['AttendancePercentage'])}٪',
                style: hrText(isDark,
                    size: AppType.title, weight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              _fact(isDark, 'أيام العمل', '${hrInt(row['WorkingDays'])}'),
              _fact(isDark, 'حضور', '${hrInt(row['PresentDays'])}'),
              _fact(isDark, 'غياب', '${hrInt(row['AbsentDays'])}'),
              _fact(isDark, 'أيام تأخير', '${hrInt(row['LateDays'])}'),
              _fact(isDark, 'خروج مبكر',
                  '${hrInt(row['EarlyLeaveDays'])}'),
              _fact(isDark, 'الساعات', hrMoney(row['TotalHours'])),
              _fact(isDark, 'دقائق التأخير',
                  '${hrInt(row['TotalLateMinutes'])}'),
              _fact(isDark, 'ساعات الجزاءات',
                  hrMoney(row['TotalPenaltyHours'])),
            ],
          ),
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
    final totals = report['totals'] is Map
        ? Map<String, dynamic>.from(report['totals'] as Map)
        : <String, dynamic>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2.35,
          mainAxisSpacing: AppSpacing.sm,
          crossAxisSpacing: AppSpacing.sm,
          children: [
            hrStatTile(isDark,
                label: 'إجمالي الأساسي',
                value: '${hrMoney(totals['basic'])} جـ',
                icon: Icons.account_balance_wallet_rounded),
            hrStatTile(isDark,
                label: 'مكافآت داخل الراتب',
                value: '${hrMoney(totals['bonus'])} جـ',
                icon: Icons.card_giftcard_rounded),
            hrStatTile(isDark,
                label: 'إجمالي الخصومات',
                value:
                    '${hrMoney(hrNum(totals['absence']) + hrNum(totals['late']) + hrNum(totals['loan']) + hrNum(totals['penalty']))} جـ',
                icon: Icons.money_off_rounded,
                color: AppColors.classicError(isDark)),
            hrStatTile(isDark,
                label: 'إجمالي الصافي',
                value: '${hrMoney(totals['net'])} جـ',
                icon: Icons.payments_rounded,
                color: AppColors.classicSuccess(isDark)),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        if (rows.isEmpty)
          const AppEmpty(
            icon: Icons.payments_outlined,
            message: 'لا توجد رواتب مسجلة لهذا الشهر',
            hint: 'عالج رواتب فرع أولًا أو غيّر الفلتر',
          )
        else
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.sm),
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
    return hrCard(
      isDark,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hrStr(row['EmployeeName'], 'موظف'),
                      style: hrText(isDark, weight: FontWeight.w800),
                    ),
                    Text(
                      [
                        hrStr(row['Department']),
                        hrStr(row['JobTitle']),
                        hrStr(row['BranchName'], 'بدون فرع'),
                      ].where((s) => s.isNotEmpty).join(' • '),
                      style: hrCaption(isDark),
                    ),
                  ],
                ),
              ),
              hrStatusBadge(
                  isDark, hrStr(row['PaymentStatus'], 'قيد المراجعة')),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              _fact(isDark, 'أيام العمل',
                  '${hrInt(row['WorkingDaysInMonth'])}'),
              _fact(isDark, 'حضور', '${hrInt(row['PresentDays'])}'),
              _fact(isDark, 'غياب', '${hrInt(row['AbsenceDays'])}'),
              _fact(isDark, 'دقائق التأخير',
                  '${hrInt(row['LateMinutesTotal'])}'),
              _fact(isDark, 'الأساسي',
                  '${hrMoney(row['BasicSalary'])} جـ'),
              _fact(isDark, 'المكافآت',
                  '${hrMoney(row['BonusInPayroll'])} جـ'),
              _fact(isDark, 'الخصومات', '${hrMoney(deductions)} جـ'),
              _fact(
                isDark,
                'مصدر الحضور',
                row['IsManualAttendance'] == true ? 'يدوي' : 'بصمة',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Text('الصافي', style: hrCaption(isDark)),
              const Spacer(),
              Text(
                '${hrMoney(row['NetSalary'])} جـ',
                style: hrText(isDark,
                    size: AppType.title, weight: FontWeight.w800),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _fact(bool isDark, String label, String value) {
    return Text('$label: $value', style: hrCaption(isDark));
  }
}
