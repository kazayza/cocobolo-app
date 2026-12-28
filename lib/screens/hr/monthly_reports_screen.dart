import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/hr_parity_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/design_kit.dart';
import '../attendance_report_screen.dart';
import 'hr_common.dart';
import 'payslip_screen.dart';

/// التقارير الشهرية — بلغة «طلب إذن» المرجع المعتمد (أحمد 2026-12-28):
/// شريط نافي وكبسولة ذهبية وهيرو متدرج وكروت بيضاء وبلاطات مختارها
/// نافي بحد ذهبي وشريط سفلي أبيض بزر ذهبي. تبويبا الحضور والرواتب
/// بمرآة صفحتي الويب:
/// شهر وفرع (والكل اختياري هنا للعرض) وقسم للحضور، إجماليات
/// وصفوف، وتصدير Excel بالأعمدة نفسها التي يصدّرها الويب.
/// اقتراحات أحمد المنفذة 2026-12-28: تفصيل الخصومات، بحث وترتيب
/// داخل الصفوف المعروضة، مقارنة بالشهر السابق، قسم من قوائم
/// الموظفين الحقيقية، ضغط الكارت لسجل الحضور/قسيمة الراتب،
/// مشاركة PDF، ورسم مقارنة فروع من الصفوف المعروضة نفسها.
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
  final TextEditingController _searchCtrl = TextEditingController();

  String _month = hrMonthKey(DateTime.now());
  int _tab = 0; // 0 حضور، 1 رواتب
  List<Map<String, dynamic>> _branches = [];
  List<String> _departments = [];
  int? _branchId;
  String? _department;
  String _sort = 'default';
  Map<String, dynamic>? _attendance;
  Map<String, dynamic>? _payroll;
  Map<String, dynamic>? _previousAttendance;
  Map<String, dynamic>? _previousPayroll;
  bool _loading = true;
  bool _busy = false;
  bool _exportingPdf = false;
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
      _departments = (preview['departments'] as List? ?? const [])
          .map((value) => value.toString())
          .where((value) => value.isNotEmpty)
          .toList();
      _branchId =
          preview['branchId'] == null ? null : hrInt(preview['branchId']);
      final previewDepartment = preview['department']?.toString().trim();
      _department =
          previewDepartment == null || previewDepartment.isEmpty
              ? null
              : previewDepartment;
      _attendance = preview['attendance'] as Map<String, dynamic>?;
      _payroll = preview['payroll'] as Map<String, dynamic>?;
      _previousAttendance =
          preview['previousAttendance'] as Map<String, dynamic>?;
      _previousPayroll = preview['previousPayroll'] as Map<String, dynamic>?;
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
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
      final department = _department;
      final previousMonth = _previousMonthKey(_month);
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
      final departments = await _service
          .getDepartments()
          .catchError((_) => <String>[]);
      final attendance = await safe(_service.getAttendanceMonthlyReport(
        month: _month,
        branchId: _branchId,
        department: department,
      ));
      final payroll = await safe(_service.getPayrollMonthlyReport(
        month: _month,
        branchId: _branchId,
      ));
      final previousAttendance = await safe(
        _service.getAttendanceMonthlyReport(
          month: previousMonth,
          branchId: _branchId,
          department: department,
        ),
      );
      final previousPayroll = await safe(
        _service.getPayrollMonthlyReport(
          month: previousMonth,
          branchId: _branchId,
        ),
      );
      if (!mounted) return;
      setState(() {
        _branches = branches;
        _departments = departments;
        _attendance = attendance;
        _payroll = payroll;
        _previousAttendance = previousAttendance;
        _previousPayroll = previousPayroll;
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
    setState(() {
      _busy = true;
      _exportingPdf = false;
    });
    try {
      if (_tab == 0) {
        await _service.downloadAndShareExcel(
          path: '/api/attendance/monthly-report/export',
          query: {
            'month': _month,
            'branchId': _branchId,
            'department': _department,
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

  String get _departmentLabel => _department ?? 'كل الأقسام';

  String _previousMonthKey(String month) {
    final parts = month.split('-');
    final current = DateTime(int.parse(parts[0]), int.parse(parts[1]));
    return hrMonthKey(DateTime(current.year, current.month - 1));
  }

  String _normalizeSearch(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp('[إأآا]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'[ً-ٟ]'), '');

  List<Map<String, dynamic>> _visibleRows(Map<String, dynamic>? report) {
    final query = _normalizeSearch(_searchCtrl.text);
    final rows = hrRows(report?['rows']).where((row) {
      if (query.isEmpty) return true;
      return _normalizeSearch(hrStr(row['EmployeeName'])).contains(query) ||
          _normalizeSearch(hrStr(row['Department'])).contains(query) ||
          _normalizeSearch(hrStr(row['JobTitle'])).contains(query) ||
          _normalizeSearch(hrStr(row['BranchName'])).contains(query);
    }).toList();
    int compareNum(num a, num b) => b.compareTo(a);
    switch (_sort) {
      case 'absence':
        rows.sort(
          (a, b) => compareNum(
            hrNum(_tab == 0 ? a['AbsentDays'] : a['AbsenceDays']),
            hrNum(_tab == 0 ? b['AbsentDays'] : b['AbsenceDays']),
          ),
        );
        break;
      case 'late':
        rows.sort(
          (a, b) => compareNum(
            hrNum(_tab == 0 ? a['TotalLateMinutes'] : a['LateMinutesTotal']),
            hrNum(_tab == 0 ? b['TotalLateMinutes'] : b['LateMinutesTotal']),
          ),
        );
        break;
      case 'net':
        rows.sort(
          (a, b) => compareNum(
            hrNum(_tab == 0 ? a['AttendancePercentage'] : a['NetSalary']),
            hrNum(_tab == 0 ? b['AttendancePercentage'] : b['NetSalary']),
          ),
        );
        break;
    }
    return rows;
  }

  double _payrollDeductions(Map<String, dynamic> totals) =>
      hrNum(totals['absence']) +
      hrNum(totals['late']) +
      hrNum(totals['loan']) +
      hrNum(totals['penalty']);

  bool get _canOpenAttendanceRows {
    final perms = PermissionService();
    return perms.isAdmin ||
        perms.isSalesManager ||
        perms.isAccountManagerExact ||
        perms.isAccountExact ||
        perms.isHrManager;
  }

  bool _canOpenAttendanceRow(Map<String, dynamic> row) =>
      _canOpenAttendanceRows ||
      (PermissionService().employeeId != null &&
          PermissionService().employeeId == hrInt(row['EmployeeID']));

  bool _canOpenPayrollRow(Map<String, dynamic> row) =>
      hrInt(row['PayrollID']) > 0 &&
      (PermissionService().canViewPayrollModule ||
          (PermissionService().employeeId != null &&
              PermissionService().employeeId == hrInt(row['EmployeeID'])));

  void _openAttendanceRow(Map<String, dynamic> row) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AttendanceReportScreen(
          userId: widget.userId,
          username: widget.username,
          initialEmployeeName: hrStr(row['EmployeeName']),
          initialMonth: _month,
        ),
      ),
    );
  }

  void _openPayrollRow(Map<String, dynamic> row) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PayslipScreen(
          payrollId: hrInt(row['PayrollID']),
          username: widget.username,
        ),
      ),
    );
  }

  String _comparisonText(bool isAttendance) {
    final previous = isAttendance ? _previousAttendance : _previousPayroll;
    if (previous == null || previous['error'] != null) {
      return 'لا توجد بيانات مقارنة متاحة';
    }
    final previousRows = hrRows(previous['rows']);
    if (previousRows.isEmpty) return 'لا توجد بيانات في الشهر السابق';
    final currentTotals = _totalsOf(isAttendance ? _attendance : _payroll);
    final previousTotals = _totalsOf(previous);
    if (isAttendance) {
      final delta = hrNum(currentTotals['averageAttendancePercentage']) -
          hrNum(previousTotals['averageAttendancePercentage']);
      final sign = delta > 0 ? '+' : '';
      return '$sign${hrMoney(delta)} نقطة عن ${hrMonthLabel(_previousMonthKey(_month))}';
    }
    final current = hrNum(currentTotals['net']);
    final before = hrNum(previousTotals['net']);
    final delta = current - before;
    final sign = delta > 0 ? '+' : '';
    final percent = before == 0
        ? ''
        : ' (${delta >= 0 ? '+' : ''}${hrMoney(delta / before * 100)}٪)';
    return '$sign${hrMoney(delta)} جـ$percent عن ${hrMonthLabel(_previousMonthKey(_month))}';
  }

  List<Map<String, dynamic>> _branchAggregates(
    List<Map<String, dynamic>> rows,
  ) {
    final grouped = <String, Map<String, dynamic>>{};
    for (final row in rows) {
      final branchId = hrInt(row['BranchID']);
      var branchName = hrStr(row['BranchName']);
      if (branchName.isEmpty) {
        branchName = branchId == 0 ? 'بدون فرع' : 'فرع $branchId';
        for (final branch in _branches) {
          if (hrInt(branch['BranchID']) == branchId) {
            branchName = hrStr(branch['BranchName'], branchName);
            break;
          }
        }
      }
      final aggregate = grouped.putIfAbsent(
        '$branchId|$branchName',
        () => <String, dynamic>{
          'name': branchName,
          'employees': 0,
          'attendanceTotal': 0.0,
          'absentDays': 0,
          'net': 0.0,
          'deductions': 0.0,
        },
      );
      aggregate['employees'] = hrInt(aggregate['employees']) + 1;
      aggregate['attendanceTotal'] =
          hrNum(aggregate['attendanceTotal']) +
              hrNum(row['AttendancePercentage']);
      aggregate['absentDays'] = hrInt(aggregate['absentDays']) +
          hrInt(_tab == 0 ? row['AbsentDays'] : row['AbsenceDays']);
      aggregate['net'] = hrNum(aggregate['net']) + hrNum(row['NetSalary']);
      aggregate['deductions'] = hrNum(aggregate['deductions']) +
          hrNum(row['AbsenceDeduction']) +
          hrNum(row['LateDeduction']) +
          hrNum(row['LoanDeduction']) +
          hrNum(row['PenaltyDeduction']);
    }
    final result = grouped.values.toList();
    for (final aggregate in result) {
      final employees = hrInt(aggregate['employees']);
      aggregate['averageAttendance'] = employees == 0
          ? 0.0
          : hrNum(aggregate['attendanceTotal']) / employees;
    }
    result.sort(
      (a, b) => hrNum(_tab == 0 ? b['averageAttendance'] : b['net'])
          .compareTo(hrNum(_tab == 0 ? a['averageAttendance'] : a['net'])),
    );
    return result;
  }

  Future<void> _exportPdf() async {
    final isAttendance = _tab == 0;
    final report = isAttendance ? _attendance : _payroll;
    if (report == null || report['error'] != null) return;
    setState(() {
      _busy = true;
      _exportingPdf = true;
    });
    try {
      final rows = _visibleRows(report);
      final totals = _totalsOf(report);
      final branches = _branchAggregates(rows);
      final regular = await PdfGoogleFonts.tajawalRegular();
      final bold = await PdfGoogleFonts.tajawalBold();
      final document = pw.Document();
      pw.Widget line(String label, String value) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 5),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: 150,
                  child: pw.Text(
                    label,
                    style: pw.TextStyle(font: regular, fontSize: 11),
                  ),
                ),
                pw.Expanded(
                  child: pw.Text(
                    value,
                    style: pw.TextStyle(font: bold, fontSize: 11),
                  ),
                ),
              ],
            ),
          );
      document.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          textDirection: pw.TextDirection.rtl,
          theme: pw.ThemeData.withFont(base: regular, bold: bold),
          build: (_) => [
            pw.Text(
              isAttendance
                  ? 'تقرير الحضور الشهري'
                  : 'تقرير الرواتب الشهري',
              style: pw.TextStyle(font: bold, fontSize: 18),
            ),
            pw.SizedBox(height: 6),
            line('الشهر', hrMonthLabel(_month)),
            line('الفرع', _branchLabel),
            if (isAttendance) line('القسم', _departmentLabel),
            if (_searchCtrl.text.trim().isNotEmpty)
              line('البحث المعروض', _searchCtrl.text.trim()),
            line('الصفوف المعروضة', '${rows.length}'),
            line('مقارنة بالشهر السابق', _comparisonText(isAttendance)),
            pw.SizedBox(height: 10),
            pw.Text('إجماليات الشهر',
                style: pw.TextStyle(font: bold, fontSize: 14)),
            pw.SizedBox(height: 6),
            if (isAttendance) ...[
              line('الموظفون', '${hrInt(totals['employeeCount'])}'),
              line('أيام الحضور', '${hrInt(totals['presentDays'])}'),
              line('أيام الغياب', '${hrInt(totals['absentDays'])}'),
              line(
                'متوسط نسبة الحضور',
                '${hrMoney(totals['averageAttendancePercentage'])}٪',
              ),
            ] else ...[
              line('إجمالي الأساسي', '${hrMoney(totals['basic'])} جـ'),
              line('المكافآت', '${hrMoney(totals['bonus'])} جـ'),
              line('خصم غياب', '${hrMoney(totals['absence'])} جـ'),
              line('خصم تأخير', '${hrMoney(totals['late'])} جـ'),
              line('خصم سلفة', '${hrMoney(totals['loan'])} جـ'),
              line('خصم جزاء', '${hrMoney(totals['penalty'])} جـ'),
              line(
                'إجمالي الخصومات',
                '${hrMoney(_payrollDeductions(totals))} جـ',
              ),
              line('إجمالي الصافي', '${hrMoney(totals['net'])} جـ'),
            ],
            pw.SizedBox(height: 12),
            pw.Text('مقارنة الفروع من الصفوف المعروضة',
                style: pw.TextStyle(font: bold, fontSize: 14)),
            pw.SizedBox(height: 6),
            if (branches.isEmpty)
              pw.Text('لا توجد فروع في الصفوف المعروضة')
            else
              for (final branch in branches)
                line(
                  hrStr(branch['name'], 'فرع'),
                  isAttendance
                      ? 'متوسط حضور ${hrMoney(branch['averageAttendance'])}٪ — ${hrInt(branch['employees'])} موظف — غياب ${hrInt(branch['absentDays'])} يوم'
                      : 'صافي ${hrMoney(branch['net'])} جـ — ${hrInt(branch['employees'])} موظف — خصومات ${hrMoney(branch['deductions'])} جـ',
                ),
            pw.SizedBox(height: 12),
            pw.Text('الموظفون المعروضون',
                style: pw.TextStyle(font: bold, fontSize: 14)),
            pw.SizedBox(height: 6),
            if (rows.isEmpty)
              pw.Text('لا توجد صفوف مطابقة')
            else
              for (final row in rows)
                line(
                  hrStr(row['EmployeeName'], 'موظف'),
                  isAttendance
                      ? '${hrStr(row['Department'], 'بلا قسم')} — حضور ${hrInt(row['PresentDays'])} — غياب ${hrInt(row['AbsentDays'])} — تأخير ${hrInt(row['TotalLateMinutes'])} دقيقة — نسبة ${hrMoney(row['AttendancePercentage'])}٪'
                      : '${hrStr(row['Department'], 'بلا قسم')} — أساسي ${hrMoney(row['BasicSalary'])} جـ — مكافآت ${hrMoney(row['BonusInPayroll'])} جـ — خصم غياب ${hrMoney(row['AbsenceDeduction'])} — تأخير ${hrMoney(row['LateDeduction'])} — سلفة ${hrMoney(row['LoanDeduction'])} — جزاء ${hrMoney(row['PenaltyDeduction'])} — صافي ${hrMoney(row['NetSalary'])} جـ',
                ),
          ],
        ),
      );
      final bytes = await document.save();
      final directory = await getTemporaryDirectory();
      final file = File(
        '${directory.path}/${isAttendance ? 'attendance' : 'payroll'}-$_month.pdf',
      );
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf')],
          subject: isAttendance
              ? 'تقرير الحضور الشهري — ${hrMonthLabel(_month)}'
              : 'تقرير الرواتب الشهري — ${hrMonthLabel(_month)}',
          text: isAttendance
              ? 'تقرير الحضور الشهري — ${hrMonthLabel(_month)}'
              : 'تقرير الرواتب الشهري — ${hrMonthLabel(_month)}',
        ),
      );
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _exportingPdf = false;
        });
      }
    }
  }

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
                        _buildSearchSort(isDark),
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

  Widget _card(
    bool isDark, {
    required Widget child,
    VoidCallback? onTap,
  }) {
    return AppCard(
      color: isDark ? AppPalette.slate800 : Colors.white,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      onTap: onTap,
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
          const SizedBox(height: AppSpacing.md),
          _glassPill(
            icon: Icons.trending_up_rounded,
            label: 'مقارنة بالشهر السابق',
            value: hasError ? '—' : _comparisonText(isAttendance),
            isHighlighted: true,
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

    final departmentOptions = <String>{
      if (_department != null) _department!,
      ..._departments,
      ...hrRows(_attendance?['rows'])
          .map((row) => hrStr(row['Department']))
          .where((value) => value.isNotEmpty),
    }.toList()
      ..sort();
    final departmentField = DropdownButtonFormField<String>(
      key: ValueKey<String>(_department ?? ''),
      initialValue: _department ?? '',
      isExpanded: true,
      dropdownColor: isDark ? AppPalette.slate800 : Colors.white,
      style: TextStyle(fontSize: 13, color: AppColors.text(isDark)),
      decoration: _modernInputDecoration(
        isDark,
        'القسم',
        Icons.apartment_rounded,
      ),
      items: <DropdownMenuItem<String>>[
        const DropdownMenuItem<String>(
          value: '',
          child: Text('كل الأقسام'),
        ),
        for (final department in departmentOptions)
          DropdownMenuItem<String>(
            value: department,
            child: Text(department),
          ),
      ],
      onChanged: (value) {
        setState(
          () => _department = value == null || value.isEmpty ? null : value,
        );
        _load();
      },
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
            departmentField,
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
    IconData icon = Icons.apartment_rounded,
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
            Icon(
              icon,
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


  Widget _buildSearchSort(bool isDark) {
    final options = <(String, String, IconData)>[
      ('default', 'الافتراضي', Icons.sort_rounded),
      ('absence', 'أعلى غياب', Icons.cancel_rounded),
      ('late', 'أعلى تأخير', Icons.schedule_rounded),
      (
        'net',
        _tab == 0 ? 'أعلى حضور' : 'أعلى صافي',
        _tab == 0 ? Icons.percent_rounded : Icons.payments_rounded,
      ),
    ];
    return _card(
      isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'بحث وترتيب الموظفين',
            icon: Icons.search_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _searchCtrl,
            style: TextStyle(fontSize: 13, color: AppColors.text(isDark)),
            decoration: _modernInputDecoration(
              isDark,
              'ابحث باسم الموظف أو القسم',
              Icons.search_rounded,
            ).copyWith(
              suffixIcon: _searchCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      tooltip: 'مسح البحث',
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {});
                      },
                    ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final tileWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - AppSpacing.sm) / 2;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  for (final option in options)
                    SizedBox(
                      width: tileWidth,
                      child: _filterTile(
                        isDark,
                        label: option.$2,
                        selected: _sort == option.$1,
                        icon: option.$3,
                        onTap: () => setState(() => _sort = option.$1),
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

  Widget _branchChart(bool isDark, List<Map<String, dynamic>> rows) {
    final branches = _branchAggregates(rows);
    if (branches.isEmpty) return const SizedBox.shrink();
    final maxValue = branches
        .map(
          (branch) => hrNum(
            _tab == 0 ? branch['averageAttendance'] : branch['net'],
          ),
        )
        .fold<double>(0, (a, b) => a > b ? a : b);
    return _card(
      isDark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'مقارنة الفروع',
            icon: Icons.bar_chart_rounded,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            _tab == 0
                ? 'متوسط نسبة الحضور من الصفوف المعروضة'
                : 'إجمالي الصافي من الصفوف المعروضة',
            style: TextStyle(
              fontSize: 11.5,
              color: AppColors.textSecondary(isDark),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          for (var i = 0; i < branches.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    hrStr(branches[i]['name'], 'فرع'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: AppColors.text(isDark),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  _tab == 0
                      ? '${hrMoney(branches[i]['averageAttendance'])}٪'
                      : '${hrMoney(branches[i]['net'])} جـ',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: isDark ? AppColors.goldLight : AppColors.navy,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            ClipRRect(
              borderRadius: AppRadius.all(AppRadius.pill),
              child: LinearProgressIndicator(
                value: maxValue <= 0
                    ? 0
                    : (hrNum(
                          _tab == 0
                              ? branches[i]['averageAttendance']
                              : branches[i]['net'],
                        ) /
                        maxValue),
                minHeight: 10,
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : AppPalette.slate100,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  AppColors.gold,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              _tab == 0
                  ? '${hrInt(branches[i]['employees'])} موظف • غياب ${hrInt(branches[i]['absentDays'])} يوم'
                  : '${hrInt(branches[i]['employees'])} موظف • خصومات ${hrMoney(branches[i]['deductions'])} جـ',
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary(isDark),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _openHint(bool isDark, String label) {
    return Row(
      children: <Widget>[
        const Icon(
          Icons.open_in_new_rounded,
          size: 18,
          color: AppColors.goldDark,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: isDark ? AppColors.goldLight : AppColors.navy,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAttendance(bool isDark) {
    final report = _attendance ?? const <String, dynamic>{};
    if (report['error'] != null) {
      return AppError(message: '${report['error']}', onRetry: _load);
    }
    final allRows = hrRows(report['rows']);
    final rows = _visibleRows(report);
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
        if (rows.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          _branchChart(isDark, rows),
        ],
        const SizedBox(height: AppSpacing.lg),
        if (rows.isEmpty)
          AppEmpty(
            icon: Icons.fact_check_outlined,
            message: allRows.isEmpty
                ? 'لا توجد بيانات حضور لهذا الشهر'
                : 'لا توجد نتائج مطابقة للبحث',
            hint: allRows.isEmpty
                ? 'غيّر الشهر أو الفرع أو القسم'
                : 'غيّر كلمة البحث',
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
    final canOpen = _canOpenAttendanceRow(row);
    return _card(
      isDark,
      onTap: canOpen ? () => _openAttendanceRow(row) : null,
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
          if (canOpen) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _openHint(isDark, 'اضغط لفتح سجل حضور الموظف في هذا الشهر'),
          ],
        ],
      ),
    );
  }

  Widget _buildPayroll(bool isDark) {
    final report = _payroll ?? const <String, dynamic>{};
    if (report['error'] != null) {
      return AppError(message: '${report['error']}', onRetry: _load);
    }
    final allRows = hrRows(report['rows']);
    final rows = _visibleRows(report);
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
            'خصم غياب',
            '${hrMoney(totals['absence'])} جـ',
            Icons.cancel_rounded,
          ),
          _infoCell(
            isDark,
            'خصم تأخير',
            '${hrMoney(totals['late'])} جـ',
            Icons.schedule_rounded,
          ),
          _infoCell(
            isDark,
            'خصم سلفة',
            '${hrMoney(totals['loan'])} جـ',
            Icons.account_balance_rounded,
          ),
          _infoCell(
            isDark,
            'خصم جزاء',
            '${hrMoney(totals['penalty'])} جـ',
            Icons.gavel_rounded,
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
        if (rows.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          _branchChart(isDark, rows),
        ],
        const SizedBox(height: AppSpacing.lg),
        if (rows.isEmpty)
          AppEmpty(
            icon: Icons.payments_outlined,
            message: allRows.isEmpty
                ? 'لا توجد رواتب مسجلة لهذا الشهر'
                : 'لا توجد نتائج مطابقة للبحث',
            hint: allRows.isEmpty
                ? 'عالج رواتب فرع أولًا أو غيّر الفلتر'
                : 'غيّر كلمة البحث',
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
    final canOpen = _canOpenPayrollRow(row);
    return _card(
      isDark,
      onTap: canOpen ? () => _openPayrollRow(row) : null,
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
              'خصم غياب',
              '${hrMoney(row['AbsenceDeduction'])} جـ',
              Icons.cancel_rounded,
            ),
            _infoCell(
              isDark,
              'خصم تأخير',
              '${hrMoney(row['LateDeduction'])} جـ',
              Icons.schedule_rounded,
            ),
            _infoCell(
              isDark,
              'خصم سلفة',
              '${hrMoney(row['LoanDeduction'])} جـ',
              Icons.account_balance_rounded,
            ),
            _infoCell(
              isDark,
              'خصم جزاء',
              '${hrMoney(row['PenaltyDeduction'])} جـ',
              Icons.gavel_rounded,
            ),
            _infoCell(
              isDark,
              'إجمالي الخصومات',
              '${hrMoney(deductions)} جـ',
              Icons.money_off_rounded,
              emphasize: true,
            ),
            _infoCell(
              isDark,
              'مصدر الحضور',
              row['IsManualAttendance'] == true ? 'يدوي' : 'بصمة',
              Icons.fact_check_rounded,
            ),
          ]),
          if (canOpen) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _openHint(isDark, 'اضغط لفتح قسيمة راتب الموظف'),
          ],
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
    final canExport = !_loading &&
        _error == null &&
        (_tab == 0 ? _attendance : _payroll)?['error'] == null;
    Widget busyButton(String label) => FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.gold,
            foregroundColor: AppColors.navy,
            disabledBackgroundColor: AppColors.gold,
            disabledForegroundColor: AppColors.navy,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: 14,
            ),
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
          label: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
          ),
        );
    final exportButtons = Row(
      children: <Widget>[
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: _busy && !_exportingPdf
                ? busyButton('جاري Excel...')
                : GoldButton(
                    label: 'تصدير Excel',
                    icon: Icons.download_rounded,
                    onPressed: canExport && !_busy ? _export : null,
                  ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: _busy && _exportingPdf
                ? busyButton('جاري PDF...')
                : FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.all(AppRadius.lg),
                        side: const BorderSide(color: AppColors.gold),
                      ),
                    ),
                    onPressed: canExport && !_busy ? _exportPdf : null,
                    icon: const Icon(
                      Icons.picture_as_pdf_rounded,
                      size: 18,
                      color: AppColors.gold,
                    ),
                    label: const Text(
                      'مشاركة PDF',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ),
          ),
        ),
      ],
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            summary,
            const SizedBox(height: 8),
            exportButtons,
          ],
        ),
      ),
    );
  }
}
