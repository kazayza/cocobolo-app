import 'dart:io';
import '../widgets/app_snackbar.dart';
import 'dart:math' as math;

import 'package:excel/excel.dart' as excel;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../services/executive_cockpit_service.dart';
import '../services/theme_service.dart';
import '../widgets/design_kit.dart';

import '../widgets/app_drawer.dart';

/// «القمرة التنفيذية» — بلغة شاشة «طلب إذن» المرجع المعتمد من
/// أحمد (2026-12-28) تمامًا: شريط نافي بأيقونة ذهبية في مربع
/// شفاف وكبسولة ذهبية، هيرو متدرج نافي بقيمة ذهبية كبيرة
/// وصندوق زجاجي وحبوب زجاجية، كروت بيضاء بأقسام وكل البيانات،
/// بلاطات مختارها نافي بحد ذهبي، مؤشرات KPI كبيرة منظمة،
/// خط إعدادات أحمد بلا فرض، نص لا يقل عن 11، تواريخ عربية.
/// نفس البيانات والحقول والأزرار والمسارات والصلاحيات كما هي
/// (تصدير PDF/Excel ببوابة canExport، الخط الزمني ببوابة
/// canViewEmployeeTimeline، اللقطات، الفروع والفترات) — لا
/// أرقام مخترعة، واللوحة المالية المنفصلة لم تُلمس.
class ExecutiveCockpitScreen extends StatefulWidget {
  final int userId;
  final String username;

  const ExecutiveCockpitScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<ExecutiveCockpitScreen> createState() => _ExecutiveCockpitScreenState();
}

class _ExecutiveCockpitScreenState extends State<ExecutiveCockpitScreen> {
  final ExecutiveCockpitService _service = ExecutiveCockpitService();
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _exporting = false;
  String? _error;
  String _period = 'month';
  String _employeeFilter = 'all';
  int? _branchId;
  List<Map<String, dynamic>> _branches = <Map<String, dynamic>>[];
  DateTime? _customFrom;
  DateTime? _customTo;
  bool _snapshotBusy = false;

  bool get _isDark => ThemeService().isDarkMode;
  bool get _largeFont => MediaQuery.textScalerOf(context).scale(10) > 12;
  Map<String, dynamic> get _capabilities => _map(_data?['Capabilities']);
  bool _can(String key) => _capabilities[key] == true;

  static const Map<String, String> _periods = <String, String>{
    'today': 'اليوم',
    'week': 'الأسبوع',
    'month': 'الشهر',
    'quarter': 'ربع السنة',
    'year': 'السنة',
    'custom': 'فترة مخصصة',
  };

  static const Map<String, String> _employeeFilters = <String, String>{
    'all': 'الكل',
    'green': 'نشط',
    'yellow': 'نشاط قليل',
    'red': 'ساكن',
    'off': 'موقوف أو إجازة',
    'gray': 'بلا حساب',
  };

  @override
  void initState() {
    super.initState();
    _load();
    _loadBranches();
  }

  Future<void> _loadBranches() async {
    final branches = await _service.getBranches();
    if (!mounted) return;
    setState(() => _branches = branches);
  }

  Map<String, dynamic> _map(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  List<Map<String, dynamic>> _list(dynamic value) {
    if (value is! List) return <Map<String, dynamic>>[];
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  int _int(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }

  double _num(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse('${value ?? ''}') ?? 0;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _service.getCockpit(
        period: _period,
        branchId: _branchId,
        from: _customFrom,
        to: _customTo,
      );
      if (!mounted) return;
      setState(() {
        _data = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _setPeriod(String value) async {
    if (value == 'custom') {
      final now = DateTime.now();
      final picked = await showDateRangePicker(
        context: context,
        builder: (pickerContext, child) => Theme(
          data: Theme.of(pickerContext).copyWith(
            colorScheme: Theme.of(pickerContext).colorScheme.copyWith(
                  primary: AppColors.navy,
                  onPrimary: AppColors.gold,
                  secondary: AppColors.gold,
                ),
          ),
          child: child ?? const SizedBox.shrink(),
        ),
        firstDate: DateTime(2020),
        lastDate: now,
        initialDateRange: _customFrom != null && _customTo != null
            ? DateTimeRange(start: _customFrom!, end: _customTo!)
            : DateTimeRange(
                start: DateTime(now.year, now.month, 1), end: now),
      );
      if (picked == null || !mounted) return;
      setState(() {
        _period = 'custom';
        _customFrom = picked.start;
        _customTo = picked.end;
      });
      await _load();
      return;
    }
    if (_period == value) return;
    setState(() => _period = value);
    await _load();
  }

  Future<void> _setBranch(int? branchId) async {
    if (_branchId == branchId) return;
    setState(() => _branchId = branchId);
    await _load();
  }

  List<Map<String, dynamic>> get _employees {
    final rows = _list(_data?['Employees']);
    if (_employeeFilter == 'all') return rows;
    return rows.where((row) => row['Status'] == _employeeFilter).toList();
  }

  List<Map<String, dynamic>> get _salesEmployees => _list(_data?['Employees'])
      .where((row) => row['IsSales'] == true && row['Status'] != 'off')
      .toList()
    ..sort((a, b) => _num(b['MonthSales']).compareTo(_num(a['MonthSales'])));

  Future<void> _openTimeline(Map<String, dynamic> employee) async {
    final id = _int(employee['EmployeeId']);
    if (id <= 0 || !_can('canViewEmployeeTimeline')) return;
    var loading = true;
    String? error;
    List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _isDark ? AppPalette.slate800 : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (_, setSheetState) {
          if (loading) {
            _service.getEmployeeTimeline(id).then((value) {
              if (!sheetContext.mounted) return;
              setSheetState(() {
                rows = value;
                loading = false;
              });
            }).catchError((Object value) {
              if (!sheetContext.mounted) return;
              setSheetState(() {
                error = value.toString();
                loading = false;
              });
            });
          }
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.70,
            maxChildSize: 0.94,
            builder: (_, controller) => ListView(
              controller: controller,
              padding: const EdgeInsets.all(18),
              children: [
                Center(
                  child: Container(
                    width: 48,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.divider(_isDark),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 15),
                Row(children: [
                  const Icon(Icons.timeline_rounded, color: AppColors.goldDark, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${employee['FullName'] ?? ''} — ${employee['JobTitle'] ?? ''}',
                      style: TextStyle(
                        color: AppColors.text(_isDark),
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                if (loading)
                  const Padding(
                    padding: EdgeInsets.all(30),
                    child: AppLoading(),
                  )
                else if (error != null)
                  AppError(message: error!, onRetry: () {})
                else if (rows.isEmpty)
                  const AppEmpty(
                    message: 'لا يوجد نشاط مسجل لهذا الموظف',
                    icon: Icons.timeline_rounded,
                  )
                else
                  for (final row in rows) _timelineRow(row),
              ],
            ),
          );
        },
      ),
    );
  }


  Widget _timelineRow(Map<String, dynamic> row) {
    final invoice = row['Kind'] == 'invoice';
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _isDark
            ? Colors.white.withValues(alpha: 0.03)
            : AppPalette.slate50,
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.divider(_isDark)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: AppColors.gold.withValues(alpha: 0.16),
            borderRadius: AppRadius.all(AppRadius.xs),
          ),
          child: Icon(
              invoice
                  ? Icons.receipt_long_rounded
                  : Icons.history_rounded,
              color: AppColors.goldDark,
              size: 18),
        ),
        const SizedBox(width: 9),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${row['What'] ?? 'إجراء'}',
                style: TextStyle(
                    color: AppColors.text(_isDark),
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5)),
            const SizedBox(height: 2),
            Text(_dateTime(row['When']),
                style: TextStyle(
                    color: AppColors.textSecondary(_isDark), fontSize: 11.5)),
          ]),
        ),
      ]),
    );
  }

  Future<void> _exportExcel() async {
    if (_exporting || !_can('canExport')) return;
    setState(() => _exporting = true);
    try {
      final workbook = excel.Excel.createExcel();
      if (workbook.sheets.containsKey('Sheet1')) workbook.delete('Sheet1');
      final summary = workbook['الملخص التنفيذي'];
      summary.appendRow(<excel.CellValue>[
        excel.TextCellValue('المؤشر'),
        excel.TextCellValue('الحالي'),
        excel.TextCellValue('السابق'),
        excel.TextCellValue('سنويًا'),
        excel.TextCellValue('% السابق'),
        excel.TextCellValue('% سنوي'),
      ]);
      for (final entry in _kpiRows()) {
        final value = _map(entry['data']);
        summary.appendRow(<excel.CellValue>[
          excel.TextCellValue('${entry['label']}'),
          excel.DoubleCellValue(_num(value['Value'])),
          excel.DoubleCellValue(_num(value['PrevValue'])),
          excel.DoubleCellValue(_num(value['YearValue'])),
          excel.DoubleCellValue(_num(value['PrevPct'])),
          excel.DoubleCellValue(_num(value['YearPct'])),
        ]);
      }
      final employees = workbook['فريق العمل'];
      employees.appendRow(<excel.CellValue>[
        excel.TextCellValue('الموظف'),
        excel.TextCellValue('الوظيفة'),
        excel.TextCellValue('الحضور'),
        excel.IntCellValue(0),
        excel.TextCellValue('إجراءات الشهر'),
        excel.TextCellValue('آخر نشاط'),
        excel.TextCellValue('مبيعات الشهر'),
        excel.TextCellValue('تحصيل الشهر'),
        excel.TextCellValue('مهام معلقة'),
        excel.TextCellValue('مهام متأخرة'),
        excel.TextCellValue('الحالة'),
      ]);
      employees
          .cell(excel.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 0))
          .value = excel.TextCellValue('إجراءات اليوم');
      for (final row in _list(_data?['Employees'])) {
        employees.appendRow(<excel.CellValue>[
          excel.TextCellValue('${row['FullName'] ?? ''}'),
          excel.TextCellValue('${row['JobTitle'] ?? ''}'),
          excel.TextCellValue('${row['Attendance'] ?? ''}'),
          excel.IntCellValue(_int(row['ActionsToday'])),
          excel.IntCellValue(_int(row['ActionsMonth'])),
          excel.TextCellValue('${row['LastActivityText'] ?? ''}'),
          excel.DoubleCellValue(_num(row['MonthSales'])),
          excel.DoubleCellValue(_num(row['MonthCollection'])),
          excel.IntCellValue(_int(row['TasksPending'])),
          excel.IntCellValue(_int(row['TasksOverdue'])),
          excel.TextCellValue(_statusLabel('${row['Status'] ?? ''}')),
        ]);
      }
      final branches = workbook['مبيعات الفروع'];
      branches.appendRow(<excel.CellValue>[
        excel.TextCellValue('الفرع'),
        excel.TextCellValue('المبيعات'),
      ]);
      for (final row in _list(_data?['BranchSales'])) {
        branches.appendRow(<excel.CellValue>[
          excel.TextCellValue('${row['Name'] ?? ''}'),
          excel.DoubleCellValue(_num(row['Value'])),
        ]);
      }
      final bytes = workbook.save();
      if (bytes == null) throw StateError('تعذر إنشاء ملف Excel');
      final directory = await getApplicationDocumentsDirectory();
      final file = File(
        '${directory.path}/Executive_Cockpit_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.xlsx',
      );
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(
        files: <XFile>[
          XFile(file.path,
              mimeType:
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
        ],
        text: 'لوحة القيادة التنفيذية — ${_data?['PeriodLabel'] ?? ''}',
      ));
    } catch (error) {
      if (mounted) _message('تعذر تصدير Excel: $error', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportPdf() async {
    if (_exporting || !_can('canExport')) return;
    setState(() => _exporting = true);
    try {
      final regularData =
          await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
      final boldData = await rootBundle.load('assets/fonts/Cairo-Bold.ttf');
      final regular = pw.Font.ttf(regularData);
      final bold = pw.Font.ttf(boldData);
      final document = pw.Document();
      document.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        header: (_) => pw.Column(children: [
          pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('لوحة القيادة التنفيذية',
                    style: pw.TextStyle(
                        font: bold,
                        fontSize: 19,
                        color: const PdfColor.fromInt(0xFF13273F))),
                pw.Text('${_data?['PeriodLabel'] ?? ''}',
                    style: pw.TextStyle(font: bold, fontSize: 11)),
              ]),
          pw.Divider(color: const PdfColor.fromInt(0xFFDBBF74), thickness: 1.5),
        ]),
        build: (_) => <pw.Widget>[
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFF4F0E5),
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
            ),
            child: pw.Text('${_data?['Story'] ?? ''}',
                style: pw.TextStyle(font: regular, fontSize: 11)),
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headers: <String>['المؤشر', 'الحالي', '% السابق', '% سنوي'],
            data: _kpiRows().map((entry) {
              final value = _map(entry['data']);
              return <String>[
                '${entry['label']}',
                _money(value['Value']),
                '${_num(value['PrevPct']).toStringAsFixed(1)}%',
                '${_num(value['YearPct']).toStringAsFixed(1)}%',
              ];
            }).toList(),
            headerStyle:
                pw.TextStyle(font: bold, fontSize: 11, color: PdfColors.white),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColor.fromInt(0xFF13273F)),
            cellStyle: pw.TextStyle(font: regular, fontSize: 11),
            cellAlignment: pw.Alignment.centerRight,
          ),
          pw.SizedBox(height: 14),
          pw.Text('الاستثناءات', style: pw.TextStyle(font: bold, fontSize: 12)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: <String>['البند', 'العدد / القيمة'],
            data: _exceptionRows()
                .map((row) => <String>[
                      '${row['label']}',
                      '${row['value']}',
                    ])
                .toList(),
            headerStyle:
                pw.TextStyle(font: bold, fontSize: 11, color: PdfColors.white),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColor.fromInt(0xFF8B2635)),
            cellStyle: pw.TextStyle(font: regular, fontSize: 11),
          ),
          pw.SizedBox(height: 14),
          pw.Text('أعلى المبيعات هذا الشهر',
              style: pw.TextStyle(font: bold, fontSize: 12)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: <String>['الموظف', 'الوظيفة', 'المبيعات', 'التحصيل'],
            data: _salesEmployees
                .take(10)
                .map((row) => <String>[
                      '${row['FullName'] ?? ''}',
                      '${row['JobTitle'] ?? ''}',
                      _money(row['MonthSales']),
                      _money(row['MonthCollection']),
                    ])
                .toList(),
            headerStyle:
                pw.TextStyle(font: bold, fontSize: 11, color: PdfColors.white),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColor.fromInt(0xFF13273F)),
            cellStyle: pw.TextStyle(font: regular, fontSize: 11),
          ),
        ],
        footer: (_) => pw.Center(
          child: pw.Text(
            'بيانات لحظية من نظام COCOBOLO — ${_dateTime(_data?['GeneratedAt'])}',
            style: pw.TextStyle(
                font: regular, fontSize: 11, color: PdfColors.grey600),
          ),
        ),
      ));
      final directory = await getApplicationDocumentsDirectory();
      final file = File(
        '${directory.path}/Executive_Cockpit_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.pdf',
      );
      await file.writeAsBytes(await document.save(), flush: true);
      await SharePlus.instance.share(ShareParams(
        files: <XFile>[XFile(file.path, mimeType: 'application/pdf')],
        text: 'لوحة القيادة التنفيذية — ${_data?['PeriodLabel'] ?? ''}',
      ));
    } catch (error) {
      if (mounted) _message('تعذر إنشاء PDF: $error', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _message(String text, {bool error = false}) {
    AppSnackbar.show(context, text, type: AppSnackbar.typeFor(error ? AppColors.error : AppColors.success), backgroundColor: error ? AppColors.error : AppColors.success);
  }


  /// كارت أبيض بأقسام — لغة المرجع (ليليًا slate800).
  Widget _whiteCard({required Widget child, EdgeInsets? padding}) {
    return AppCard(
      color: _isDark ? AppPalette.slate800 : Colors.white,
      padding: padding ?? const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: child,
    );
  }

  Widget _iconSquare(IconData icon, {Color? color}) {
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.16),
        borderRadius: AppRadius.all(AppRadius.xs),
      ),
      child: Icon(icon, color: color ?? AppColors.goldDark, size: 20),
    );
  }

  /// بلاطة اختيار: المختار نافي بحد ذهبي وعلامة ذهبية،
  /// وغير المختار slate — لغة المرجع تمامًا.
  Widget _tile({
    required String label,
    required bool selected,
    required VoidCallback? onTap,
    IconData? icon,
    Color? dot,
    bool expand = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.all(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.navy
              : (_isDark
                  ? Colors.white.withValues(alpha: 0.03)
                  : AppPalette.slate50),
          borderRadius: AppRadius.all(AppRadius.md),
          border: Border.all(
            color: selected ? AppColors.gold : AppColors.divider(_isDark),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (dot != null) ...[
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
          ],
          if (icon != null) ...[
            Icon(icon,
                size: 17,
                color: selected ? AppColors.gold : AppColors.goldDark),
            const SizedBox(width: 6),
          ],
          if (expand)
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color:
                          selected ? Colors.white : AppColors.text(_isDark))),
            )
          else
            Text(label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color:
                        selected ? Colors.white : AppColors.text(_isDark))),
          if (selected) ...[
            const SizedBox(width: 6),
            const Icon(Icons.check_circle_rounded,
                size: 16, color: AppColors.gold),
          ],
        ]),
      ),
    );
  }

  String get _branchLabel {
    if (_branchId == null) return 'كل الفروع';
    for (final branch in _branches) {
      if ((branch['BranchId'] as num?)?.toInt() == _branchId) {
        return '${branch['BranchNameAr'] ?? 'كل الفروع'}';
      }
    }
    return 'كل الفروع';
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _isDark ? AppPalette.navyInk : AppPalette.slate100;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: 'frm_ExecutiveCockpit'),
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        leading: const AppDrawerMenuButton(),
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.2),
              borderRadius: AppRadius.all(AppRadius.xs),
            ),
            child: const Icon(
              Icons.workspace_premium_rounded,
              color: AppColors.gold,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'القمرة التنفيذية',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                ),
                Text(
                  '${_data?['PeriodLabel'] ?? 'لوحة القيادة التنفيذية'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(fontSize: 11, color: Colors.white70),
                ),
              ],
            ),
          ),
        ]),
        actions: [
          if (_data != null)
            Container(
              margin: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm + 2,
                horizontal: AppSpacing.xs,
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
                _periods[_period] ?? '',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: AppColors.navy,
                ),
              ),
            ),
          if (_data != null)
            PopupMenuButton<String>(
              tooltip: 'إجراءات الشاشة',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (value) {
                if (value == 'pdf') _exportPdf();
                if (value == 'excel') _exportExcel();
                if (value == 'saveSnapshot') _saveSnapshot();
                if (value == 'snapshots') _showSnapshots();
              },
              itemBuilder: (_) => <PopupMenuEntry<String>>[
                if (_can('canExport'))
                  PopupMenuItem(
                    value: 'pdf',
                    enabled: !_exporting,
                    child: ListTile(
                      leading: const Icon(Icons.picture_as_pdf_rounded,
                          color: AppColors.goldDark),
                      title: const Text('تصدير PDF',
                          style: TextStyle(fontSize: 12.5)),
                    ),
                  ),
                if (_can('canExport'))
                  PopupMenuItem(
                    value: 'excel',
                    enabled: !_exporting,
                    child: ListTile(
                      leading: const Icon(Icons.table_chart_rounded,
                          color: AppColors.goldDark),
                      title: const Text('تصدير Excel',
                          style: TextStyle(fontSize: 12.5)),
                    ),
                  ),
                PopupMenuItem(
                  value: 'saveSnapshot',
                  enabled: !_snapshotBusy,
                  child: ListTile(
                    leading: const Icon(Icons.bookmark_add_rounded,
                        color: AppColors.goldDark),
                    title: const Text('حفظ لقطة',
                        style: TextStyle(fontSize: 12.5)),
                  ),
                ),
                PopupMenuItem(
                  value: 'snapshots',
                  enabled: !_snapshotBusy,
                  child: ListTile(
                    leading: const Icon(Icons.bookmarks_rounded,
                        color: AppColors.goldDark),
                    title: const Text('اللقطات المحفوظة',
                        style: TextStyle(fontSize: 12.5)),
                  ),
                ),
              ],
            ),
          IconButton(
            onPressed: _exporting ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
          ),
        ],
      ),
      body: Stack(children: [
        if (_loading)
          const AppLoading(message: 'جاري تجهيز القمرة التنفيذية')
        else if (_error != null)
          AppError(message: _error!, onRetry: _load)
        else if (_data == null)
          AppEmpty(
            message: 'لا توجد بيانات تنفيذية',
            icon: Icons.workspace_premium_outlined,
            onRefresh: _load,
          )
        else
          RefreshIndicator(
            onRefresh: _load,
            color: AppColors.goldDark,
            child: CustomScrollView(slivers: <Widget>[
              SliverToBoxAdapter(child: _hero()),
              SliverToBoxAdapter(child: _filtersCard()),
              SliverToBoxAdapter(child: _story()),
              SliverToBoxAdapter(child: _sectionTitle('نبض الشركة')),
              SliverToBoxAdapter(child: _kpiGrid()),
              SliverToBoxAdapter(child: _pipeline()),
              SliverToBoxAdapter(child: _sectionTitle('قائمة الدخل المصغرة')),
              SliverToBoxAdapter(child: _miniPl()),
              SliverToBoxAdapter(child: _sectionTitle('أعمار الذمم والمستحقات')),
              SliverToBoxAdapter(child: _aging()),
              SliverToBoxAdapter(child: _sectionTitle('التغطية التشغيلية')),
              SliverToBoxAdapter(child: _coverage()),
              SliverToBoxAdapter(child: _sectionTitle('الاتجاهات والتوقعات')),
              SliverToBoxAdapter(child: _trendAndForecast()),
              SliverToBoxAdapter(child: _sectionTitle('الفروع والنشاط')),
              SliverToBoxAdapter(child: _branchesAndActivity()),
              SliverToBoxAdapter(child: _sectionTitle('لوحة الشرف — المبيعات')),
              SliverToBoxAdapter(child: _leaderboard()),
              SliverToBoxAdapter(child: _sectionTitle('فريق العمل')),
              SliverToBoxAdapter(child: _employeeFiltersWidget()),
              SliverList.builder(
                itemCount: _employees.length,
                itemBuilder: (_, index) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _employeeCard(_employees[index]),
                ),
              ),
              SliverToBoxAdapter(child: _sectionTitle('لوحة المدير العام')),
              SliverToBoxAdapter(child: _generalManager()),
              SliverToBoxAdapter(
                  child: _sectionTitle('استثناءات تحتاج قرارًا')),
              SliverToBoxAdapter(child: _exceptions()),
              const SliverToBoxAdapter(child: SizedBox(height: 28)),
            ]),
          ),
        if (_exporting)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.28),
              child: const Center(
                  child:
                      CircularProgressIndicator(color: AppColors.gold)),
            ),
          ),
      ]),
    );
  }


  Widget _hero() {
    final sales = _map(_data?['Sales']);
    final net = _map(_data?['Net']);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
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
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'مبيعات الفترة — القرار في شاشة واحدة',
                    style: TextStyle(fontSize: 11.5, color: Colors.white70),
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      _money(sales['Value']),
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: AppColors.gold,
                        height: 1.15,
                      ),
                    ),
                  ),
                  Text(
                    '${_data?['PeriodLabel'] ?? ''}',
                    style:
                        const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: AppRadius.all(AppRadius.lg),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _money(net['Value']),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                  ),
                  const Text(
                    'صافي الربح',
                    style: TextStyle(fontSize: 11, color: AppColors.gold),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        LayoutBuilder(
          builder: (context, constraints) {
            final pillWidth = _largeFont
                ? constraints.maxWidth
                : (constraints.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: pillWidth,
                  child: _glassPill(
                    icon: Icons.store_rounded,
                    label: 'الفرع',
                    value: _branchLabel,
                  ),
                ),
                SizedBox(
                  width: pillWidth,
                  child: _glassPill(
                    icon: Icons.gavel_rounded,
                    label: 'قرارات معلقة',
                    value: '${_int(_data?['DecisionsPending'])} قرار',
                    isHighlighted: _int(_data?['DecisionsPending']) > 0,
                  ),
                ),
                SizedBox(
                  width: constraints.maxWidth,
                  child: _glassPill(
                    icon: Icons.update_rounded,
                    label: 'آخر تحديث',
                    value: _dateTime(_data?['GeneratedAt']),
                  ),
                ),
              ],
            );
          },
        ),
      ]),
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
        children: [
          Icon(icon, size: 18, color: AppColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style:
                      const TextStyle(fontSize: 11, color: Colors.white70),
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

  /// الفترة والفرع في كارت أبيض ببلاطات المرجع.
  Widget _filtersCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: _whiteCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const AppSectionHeader(
            title: 'الفترة والفرع',
            icon: Icons.tune_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(builder: (_, constraints) {
            final columns = _largeFont
                ? 1
                : constraints.maxWidth >= 900
                    ? 3
                    : 2;
            final tileWidth =
                (constraints.maxWidth - 8 * (columns - 1)) / columns;
            return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _periods.entries
                .map((entry) => SizedBox(
                      width: tileWidth,
                      child: _tile(expand: true,
                      label: entry.key == 'custom' &&
                              _customFrom != null &&
                              _customTo != null
                          ? '${entry.value}: ${DateFormat('d MMMM', 'ar').format(_customFrom!)} — ${DateFormat('d MMMM yyyy', 'ar').format(_customTo!)}'
                          : entry.value,
                      icon: entry.key == 'custom'
                          ? Icons.date_range_rounded
                          : Icons.calendar_today_rounded,
                      selected: _period == entry.key,
                      onTap: () => _setPeriod(entry.key),
                    )))
                .toList(),
            );
          }),
          if (_branches.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            LayoutBuilder(builder: (_, constraints) {
              final columns = _largeFont
                  ? 1
                  : constraints.maxWidth >= 900
                      ? 3
                      : 2;
              final tileWidth =
                  (constraints.maxWidth - 8 * (columns - 1)) / columns;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: tileWidth,
                    child: _tile(
                      expand: true,
                      label: 'كل الفروع',
                      icon: Icons.store_rounded,
                      selected: _branchId == null,
                      onTap: () => _setBranch(null),
                    ),
                  ),
                  ..._branches.map((branch) {
                    final id = (branch['BranchId'] as num?)?.toInt();
                    return SizedBox(
                      width: tileWidth,
                      child: _tile(
                        expand: true,
                        label: '${branch['BranchNameAr'] ?? ''}',
                        icon: Icons.storefront_rounded,
                        selected: _branchId == id,
                        onTap: () => _setBranch(id),
                      ),
                    );
                  }),
                ],
              );
            }),
          ],
        ]),
      ),
    );
  }


  Widget _story() {
    final story = '${_data?['Story'] ?? ''}'.trim();
    if (story.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: _whiteCard(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _iconSquare(Icons.bolt_rounded),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ملخص الفترة',
                    style: TextStyle(
                        color: AppColors.text(_isDark),
                        fontSize: 13,
                        fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(story,
                    style: TextStyle(
                        color: AppColors.text(_isDark),
                        fontSize: 12.5,
                        height: 1.6,
                        fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
        child: AppSectionHeader(title: title),
      );

  List<Map<String, dynamic>> _kpiRows() => <Map<String, dynamic>>[
        {
          'label': 'المبيعات',
          'icon': Icons.paid_rounded,
          'color': AppColors.success,
          'data': _data?['Sales'],
          'invert': false
        },
        {
          'label': 'تحصيلات الفترة',
          'icon': Icons.account_balance_rounded,
          'color': AppColors.info,
          'data': _data?['Collected'],
          'invert': false
        },
        {
          'label': 'المشتريات',
          'icon': Icons.local_shipping_rounded,
          'color': AppColors.warning,
          'data': _data?['Purchases'],
          'invert': true
        },
        {
          'label': 'المصروفات',
          'icon': Icons.receipt_long_rounded,
          'color': AppColors.error,
          'data': _data?['Expenses'],
          'invert': true
        },
        {
          'label': 'صافي الربح',
          'icon': Icons.currency_exchange_rounded,
          'color': AppColors.goldDark,
          'data': _data?['Net'],
          'invert': false
        },
        {
          'label': 'صافي حركة الخزينة',
          'icon': Icons.account_balance_wallet_rounded,
          'color': AppColors.info,
          'data': {'Value': _data?['CashNet']},
          'invert': false,
          'instant': true
        },
        {
          'label': 'رصيد الخزائن',
          'icon': Icons.savings_rounded,
          'color': AppColors.goldDark,
          'data': {'Value': _data?['CashBalance']},
          'invert': false,
          'instant': true
        },
      ];


  Widget _kpiGrid() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(builder: (_, constraints) {
        final columns = _largeFont
            ? 1
            : constraints.maxWidth >= 900
                ? 3
                : 2;
        final width =
            (constraints.maxWidth - 12 * (columns - 1)) / columns;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: _kpiRows().map((item) => _kpiCard(item, width)).toList(),
        );
      }),
    );
  }

  Widget _kpiCard(Map<String, dynamic> item, double width) {
    final data = _map(item['data']);
    final previousPct = _num(data['PrevPct']);
    final annualPct = _num(data['YearPct']);
    final invert = item['invert'] == true;
    final instant = item['instant'] == true;
    return SizedBox(
      width: width,
      child: _whiteCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            _iconSquare(item['icon'] as IconData),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${item['label']}',
                  style: TextStyle(
                      color: AppColors.textSecondary(_isDark),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: AmountText(
                value: _money(data['Value']),
                color: _isDark ? AppColors.gold : AppColors.navy,
                size: 23),
          ),
          const SizedBox(height: 10),
          if (instant)
            Text(
                item['label'] == 'رصيد الخزائن'
                    ? 'الرصيد اللحظي لكل الخزن'
                    : 'حركة الفترة الحالية',
                style: TextStyle(
                    color: AppColors.textSecondary(_isDark), fontSize: 11.5))
          else
            Wrap(spacing: 6, runSpacing: 6, children: [
              _comparison(previousPct, invert, 'السابق'),
              _comparison(annualPct, invert, 'سنوي'),
            ]),
        ]),
      ),
    );
  }

  Widget _comparison(double pct, bool invert, String caption) {
    final good = invert ? pct <= 0 : pct >= 0;
    final color = pct == 0
        ? AppColors.neutral
        : good
            ? AppColors.success
            : AppColors.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: AppRadius.all(AppRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(
            pct > 0
                ? Icons.arrow_upward_rounded
                : pct < 0
                    ? Icons.arrow_downward_rounded
                    : Icons.remove_rounded,
            color: color,
            size: 13),
        const SizedBox(width: 3),
        Text('${pct.abs().toStringAsFixed(1)}% $caption',
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.w800)),
      ]),
    );
  }


  Widget _pipeline() {
    final rows = <Map<String, dynamic>>[
      {
        'label': 'فرص مفتوحة',
        'value': '${_int(_data?['PipelineOpen'])}',
        'icon': Icons.business_center_rounded,
      },
      {
        'label': 'قيمة متوقعة',
        'value': _money(_data?['PipelineValue']),
        'icon': Icons.trending_up_rounded,
      },
      {
        'label': 'متابعة فرص متأخرة',
        'value': '${_int(_data?['PipelineStalled'])}',
        'icon': Icons.schedule_rounded,
      },
      {
        'label': 'طلبات B2B معلقة',
        'value': '${_int(_data?['B2bPending'])}',
        'icon': Icons.business_rounded,
      },
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: _whiteCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const AppSectionHeader(
            title: 'خط الفرص والطلبات',
            icon: Icons.business_center_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(builder: (_, constraints) {
            final columns = _largeFont ? 1 : 2;
            final width =
                (constraints.maxWidth - 10 * (columns - 1)) / columns;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: rows.map((row) {
                return Container(
                  width: width,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _isDark
                        ? Colors.white.withValues(alpha: 0.03)
                        : AppPalette.slate50,
                    borderRadius: AppRadius.all(AppRadius.md),
                    border: Border.all(color: AppColors.divider(_isDark)),
                  ),
                  child: Row(children: [
                    _iconSquare(row['icon'] as IconData),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text('${row['value']}',
                                  style: TextStyle(
                                      color: AppColors.text(_isDark),
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900)),
                            ),
                            Text('${row['label']}',
                                style: TextStyle(
                                    color: AppColors.textSecondary(_isDark),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700)),
                          ]),
                    ),
                  ]),
                );
              }).toList(),
            );
          }),
        ]),
      ),
    );
  }


  Widget _trendAndForecast() {
    final trend = _list(_data?['Trend']);
    final maxValue = trend.fold<double>(
        1,
        (value, row) => math.max(
            value,
            math.max(_num(row['Sales']),
                math.max(_num(row['Collected']), _num(row['Purchases'])))));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(children: [
        _whiteCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const AppSectionHeader(
              title: 'حركة المبيعات والتحصيل والمشتريات',
              icon: Icons.show_chart_rounded,
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(spacing: 4, runSpacing: 6, children: [
              _legend(AppColors.goldDark, 'المبيعات'),
              _legend(AppColors.success, 'المحصّل'),
              _legend(AppColors.navyLight, 'المشتريات'),
            ]),
            const SizedBox(height: 12),
            SizedBox(
              height: 240,
              child: trend.isEmpty
                  ? const AppEmpty(
                      message: 'لا توجد بيانات اتجاه في هذه الفترة',
                      icon: Icons.show_chart_rounded,
                    )
                  : CustomPaint(
                      painter: _ExecutiveTrendPainter(
                        rows: trend,
                        maxValue: maxValue,
                        isDark: _isDark,
                      ),
                      child: const SizedBox.expand(),
                    ),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Container(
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
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'توقع إقفال الشهر',
                      style:
                          TextStyle(fontSize: 11.5, color: Colors.white70),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        _money(_data?['ForecastValue']),
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: AppColors.gold,
                          height: 1.15,
                        ),
                      ),
                    ),
                    Text(
                      'الشهر السابق: ${_money(_data?['LastMonthSales'])}',
                      style: const TextStyle(
                          fontSize: 11.5, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                      '${_num(_data?['ForecastVsLastPct']) >= 0 ? '+' : ''}${_num(_data?['ForecastVsLastPct']).toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: _forecastColor() == AppColors.error
                            ? AppColors.errorLight
                            : AppColors.gold,
                        height: 1.1,
                      ),
                    ),
                    const Text(
                      'مقابل السابق',
                      style: TextStyle(fontSize: 11, color: AppColors.gold),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  Widget _legend(Color color, String label) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 12),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(label,
              style: TextStyle(
                  color: AppColors.textSecondary(_isDark),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700)),
        ]),
      );

  Color _forecastColor() {
    final pct = _num(_data?['ForecastVsLastPct']);
    return pct >= 0
        ? AppColors.success
        : pct >= -15
            ? AppColors.warning
            : AppColors.error;
  }

  Widget _branchesAndActivity() {
    final branches = _list(_data?['BranchSales']);
    final employees = [..._list(_data?['Employees'])]..sort(
        (a, b) => _int(b['ActionsMonth']).compareTo(_int(a['ActionsMonth'])));
    final maxBranch = branches.fold<double>(
        1, (value, row) => math.max(value, _num(row['Value'])));
    final maxActions = employees.fold<int>(
        1, (value, row) => math.max(value, _int(row['ActionsMonth'])));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(children: [
        _rankCard(
          title: 'مبيعات الفروع',
          icon: Icons.store_rounded,
          rows: branches
              .take(8)
              .map((row) => <String, dynamic>{
                    'label': row['Name'],
                    'value': _money(row['Value']),
                    'ratio': _num(row['Value']) / maxBranch,
                    'color': AppColors.navyLight,
                  })
              .toList(),
        ),
        const SizedBox(height: 9),
        _rankCard(
          title: 'الأكثر إجراءً في النظام — 30 يومًا',
          icon: Icons.bar_chart_rounded,
          rows: employees
              .take(8)
              .map((row) => <String, dynamic>{
                    'label': row['FullName'],
                    'value': '${_int(row['ActionsMonth'])}',
                    'ratio': _int(row['ActionsMonth']) / maxActions,
                    'color': AppColors.goldDark,
                  })
              .toList(),
        ),
      ]),
    );
  }


  Widget _rankCard({
    required String title,
    required IconData icon,
    required List<Map<String, dynamic>> rows,
  }) {
    return _whiteCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppSectionHeader(title: title, icon: icon),
        const SizedBox(height: AppSpacing.md),
        if (rows.isEmpty)
          Text('لا توجد بيانات في هذه الفترة',
              style: TextStyle(
                  color: AppColors.textSecondary(_isDark), fontSize: 11.5))
        else
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(children: [
                Row(children: [
                  Expanded(
                    child: Text('${row['label'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: AppColors.text(_isDark),
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 8),
                  AmountText(
                      value: '${row['value'] ?? ''}',
                      color: _isDark ? AppColors.gold : AppColors.navy,
                      size: 12.5,
                      weight: FontWeight.w800),
                ]),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (_num(row['ratio'])).clamp(0, 1),
                    minHeight: 7,
                    color: row['color'] as Color,
                    backgroundColor: AppColors.divider(_isDark),
                  ),
                ),
              ]),
            ),
      ]),
    );
  }

  Widget _leaderboard() {
    final top = _salesEmployees.take(3).toList();
    final bottom = [..._salesEmployees]
      ..sort((a, b) => _num(a['MonthSales']).compareTo(_num(b['MonthSales'])));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(children: [
        _leaderGroup('الأعلى إنتاجًا', top, AppColors.goldDark,
            Icons.emoji_events_rounded),
        const SizedBox(height: 9),
        _leaderGroup('يحتاجون متابعة', bottom.take(3).toList(), AppColors.error,
            Icons.warning_amber_rounded),
      ]),
    );
  }


  Widget _leaderGroup(String title, List<Map<String, dynamic>> rows,
      Color color, IconData icon) {
    return _whiteCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AppSectionHeader(title: title, icon: icon, accent: color),
        const SizedBox(height: AppSpacing.sm),
        if (rows.isEmpty)
          Text('لا توجد بيانات مبيعات هذا الشهر',
              style: TextStyle(
                  color: AppColors.textSecondary(_isDark), fontSize: 11.5))
        else
          for (var index = 0; index < rows.length; index++)
            InkWell(
              onTap: () => _openTimeline(rows[index]),
              borderRadius: AppRadius.all(AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: index == 0 && color == AppColors.goldDark
                        ? AppColors.navy
                        : color.withValues(alpha: 0.12),
                    child: Text('${index + 1}',
                        style: TextStyle(
                            color: index == 0 && color == AppColors.goldDark
                                ? AppColors.gold
                                : color,
                            fontSize: 12,
                            fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${rows[index]['FullName'] ?? ''}',
                              style: TextStyle(
                                  color: AppColors.text(_isDark),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800)),
                          Text('${rows[index]['JobTitle'] ?? ''}',
                              style: TextStyle(
                                  color: AppColors.textSecondary(_isDark),
                                  fontSize: 11.5)),
                        ]),
                  ),
                  const SizedBox(width: 8),
                  AmountText(
                      value: _money(rows[index]['MonthSales']),
                      color: color,
                      size: 13),
                ]),
              ),
            ),
      ]),
    );
  }


  Widget _employeeFiltersWidget() => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Row(
          children: _employeeFilters.entries.map((entry) {
            return Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: _tile(
                label: entry.value,
                dot: _statusColor(entry.key),
                selected: _employeeFilter == entry.key,
                onTap: () => setState(() => _employeeFilter = entry.key),
              ),
            );
          }).toList(),
        ),
      );

  Widget _employeeCard(Map<String, dynamic> employee) {
    final status = '${employee['Status'] ?? 'gray'}';
    final color = _statusColor(status);
    final heat = (employee['Heat7'] as List? ?? const <dynamic>[])
        .map((value) => _int(value))
        .toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _openTimeline(employee),
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        child: _whiteCard(
          child: Column(children: [
            Row(children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.navy,
                child: Text(
                  _initial('${employee['FullName'] ?? ''}'),
                  style: const TextStyle(
                      color: AppColors.gold,
                      fontSize: 15,
                      fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${employee['FullName'] ?? ''}',
                          style: TextStyle(
                              color: AppColors.text(_isDark),
                              fontSize: 14,
                              fontWeight: FontWeight.w900)),
                      Text('${employee['JobTitle'] ?? '—'}',
                          style: TextStyle(
                              color: AppColors.textSecondary(_isDark),
                              fontSize: 11.5)),
                    ]),
              ),
              const SizedBox(width: 8),
              _badge(_statusLabel(status), color),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              _employeeMetric('الحضور', '${employee['Attendance'] ?? '—'}'),
              const SizedBox(width: 8),
              _employeeMetric(
                  'إجراءات اليوم', '${_int(employee['ActionsToday'])}'),
              const SizedBox(width: 8),
              _employeeMetric(
                  'إنتاج الشهر',
                  employee['IsSales'] == true
                      ? _money(employee['MonthSales'])
                      : '—'),
            ]),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('نشاط 7 أيام',
                  style: TextStyle(
                      color: AppColors.textSecondary(_isDark),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              if (status == 'off' || status == 'gray')
                Text('—',
                    style:
                        TextStyle(color: AppColors.neutral, fontSize: 11.5))
              else
                Expanded(
                  child: Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: heat
                        .map((count) => Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                color: _heatColor(count),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ))
                        .toList(),
                  ),
                ),
              const SizedBox(width: 8),
              Flexible(
                child: Text('${employee['LastActivityText'] ?? ''}',
                    textAlign: TextAlign.end,
                    style: TextStyle(
                        color: status == 'red'
                            ? AppColors.error
                            : AppColors.textSecondary(_isDark),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700)),
              ),
            ]),
            if (_int(employee['TasksOverdue']) > 0) ...[
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: _badge(
                  '${_int(employee['TasksPending'])} مهمة — ${_int(employee['TasksOverdue'])} متأخرة',
                  AppColors.error,
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _employeeMetric(String label, String value) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          decoration: BoxDecoration(
            color: _isDark
                ? Colors.white.withValues(alpha: 0.03)
                : AppPalette.slate50,
            borderRadius: AppRadius.all(AppRadius.md),
            border: Border.all(color: AppColors.divider(_isDark)),
          ),
          child: Column(children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  style: TextStyle(
                      color: AppColors.text(_isDark),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900)),
            ),
            const SizedBox(height: 2),
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: AppColors.textSecondary(_isDark),
                    fontSize: 11,
                    fontWeight: FontWeight.w700)),
          ]),
        ),
      );


  Widget _generalManager() {
    final gm = _map(_data?['Gm']);
    final ops = _map(_data?['Ops']);
    final recent = _list(gm['Recent']);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(children: [
        _whiteCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              _iconSquare(Icons.gavel_rounded),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  gm['Found'] == true
                      ? '${gm['FullName'] ?? ''} — ${gm['LastActivityText'] ?? ''}'
                      : 'لم يتم التعرف على المدير العام من المسمى الوظيفي',
                  style: TextStyle(
                      color: AppColors.text(_isDark),
                      fontSize: 13,
                      fontWeight: FontWeight.w900),
                ),
              ),
            ]),
            if (recent.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (final row in recent)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 92,
                          child: Text('${row['When'] ?? ''}',
                              style: TextStyle(
                                  color: AppColors.textSecondary(_isDark),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('${row['What'] ?? ''}',
                              style: TextStyle(
                                  color: AppColors.text(_isDark),
                                  fontSize: 12)),
                        ),
                      ]),
                ),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (_, constraints) {
          final columns = _largeFont
              ? 1
              : constraints.maxWidth >= 900
                  ? 3
                  : 2;
          final width =
              (constraints.maxWidth - 12 * (columns - 1)) / columns;
          final rows = <Map<String, dynamic>>[
            {
              'label': 'طلبات أسعار معلقة',
              'value': gm['PendingPrice'],
              'icon': Icons.price_change_rounded,
              'color': AppColors.warning
            },
            {
              'label': 'شكاوى مصعّدة',
              'value': gm['EscalatedComplaints'],
              'icon': Icons.report_problem_rounded,
              'color': AppColors.error
            },
            {
              'label': 'نشطون اليوم',
              'value':
                  '${_int(gm['TeamActiveToday'])}/${_int(gm['TeamTotal'])}',
              'icon': Icons.groups_rounded,
              'color': AppColors.success
            },
            {
              'label': 'أوامر مصنع مفتوحة',
              'value': ops['FactoryOpen'],
              'icon': Icons.factory_rounded,
              'color': AppColors.navyLight
            },
            {
              'label': 'استلامات المصنع',
              'value': ops['FactoryMonth'],
              'icon': Icons.inventory_rounded,
              'color': AppColors.success
            },
            {
              'label': 'Leads جديدة',
              'value': ops['NewLeads'],
              'icon': Icons.person_add_alt_1_rounded,
              'color': AppColors.goldDark
            },
          ];
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: rows.map((row) => _smallMetric(row, width)).toList(),
          );
        }),
      ]),
    );
  }

  Widget _smallMetric(Map<String, dynamic> row, double width) {
    final color = row['color'] as Color;
    return SizedBox(
      width: width,
      child: _whiteCard(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(children: [
          _iconSquare(row['icon'] as IconData, color: color),
          const SizedBox(width: 9),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: AmountText(
                    value: '${row['value'] ?? 0}',
                    color: AppColors.text(_isDark),
                    size: 19),
              ),
              Text('${row['label'] ?? ''}',
                  style: TextStyle(
                      color: AppColors.textSecondary(_isDark),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
      ),
    );
  }

  List<Map<String, dynamic>> _exceptionRows() {
    final values = _map(_data?['Exceptions']);
    return <Map<String, dynamic>>[
      {
        'label': 'مديونات أكثر من 30 يومًا',
        'value':
            '${_int(values['Debts30'])} — ${_money(values['Debts30Amount'])}',
        'count': values['Debts30'],
        'icon': Icons.account_balance_wallet_rounded,
        'color': AppColors.error
      },
      {
        'label': 'تسليمات متأخرة',
        'value': '${_int(values['LateDeliveries'])}',
        'count': values['LateDeliveries'],
        'icon': Icons.local_shipping_rounded,
        'color': AppColors.error
      },
      {
        'label': 'طلبات أسعار معلقة',
        'value': '${_int(values['PendingPrice'])}',
        'count': values['PendingPrice'],
        'icon': Icons.price_change_rounded,
        'color': AppColors.warning
      },
      {
        'label': 'أصناف برصيد سالب',
        'value': '${_int(values['NegativeStock'])}',
        'count': values['NegativeStock'],
        'icon': Icons.inventory_2_rounded,
        'color': AppColors.warning
      },
      {
        'label': 'Leads بلا متابعة',
        'value': '${_int(values['StalledLeads'])}',
        'count': values['StalledLeads'],
        'icon': Icons.person_off_rounded,
        'color': AppColors.navyLight
      },
      {
        'label': 'شكاوى مفتوحة',
        'value': '${_int(values['OpenComplaints'])}',
        'count': values['OpenComplaints'],
        'icon': Icons.report_problem_rounded,
        'color': AppColors.goldDark
      },
    ];
  }


  Widget _exceptions() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: LayoutBuilder(builder: (_, constraints) {
          final columns = _largeFont
              ? 1
              : constraints.maxWidth >= 900
                  ? 3
                  : 2;
          final width =
              (constraints.maxWidth - 12 * (columns - 1)) / columns;
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: _exceptionRows().map((row) {
              final color = row['color'] as Color;
              return SizedBox(
                width: width,
                child: _whiteCard(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _iconSquare(row['icon'] as IconData, color: color),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment:
                                      AlignmentDirectional.centerStart,
                                  child: Text('${row['value']}',
                                      style: TextStyle(
                                          color: color,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900)),
                                ),
                                const SizedBox(height: 2),
                                Text('${row['label']}',
                                    style: TextStyle(
                                        color: AppColors.text(_isDark),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700)),
                              ]),
                        ),
                      ]),
                ),
              );
            }).toList(),
          );
        }),
      );

  Widget _badge(String text, Color color) =>
      StatusBadge(label: text, color: color);

  Color _statusColor(String status) => switch (status) {
        'green' => AppColors.success,
        'yellow' => AppColors.warning,
        'red' => AppColors.error,
        'off' => AppColors.neutral,
        _ => AppPalette.slate500,
      };

  String _statusLabel(String status) => switch (status) {
        'green' => 'نشط',
        'yellow' => 'نشاط قليل',
        'red' => 'ساكن',
        'off' => 'موقوف أو إجازة',
        _ => 'بلا حساب',
      };

  Color _heatColor(int count) {
    if (count <= 0) return AppColors.error.withValues(alpha: 0.50);
    if (count <= 2) return AppColors.warning.withValues(alpha: 0.50);
    if (count <= 4) return AppColors.success.withValues(alpha: 0.45);
    return AppColors.success;
  }

  String _initial(String value) {
    final text = value.trim();
    return text.isEmpty ? '—' : text.characters.first;
  }

  String _money(dynamic value) =>
      '${NumberFormat('#,##0').format(_num(value))} ج.م';


  String _dateTime(dynamic value) {
    final date = DateTime.tryParse('${value ?? ''}');
    if (date == null) return '—';
    return '${DateFormat('d MMMM yyyy', 'ar').format(date)} • ${DateFormat('h:mm a', 'ar').format(date)}';
  }

  // ══════════════ اللقطات المحفوظة (ExecutiveCockpitSnapshots) ══════════════
  Future<void> _saveSnapshot() async {
    setState(() => _snapshotBusy = true);
    try {
      await _service.saveSnapshot(
        period: _period,
        branchId: _branchId,
        from: _customFrom,
        to: _customTo,
      );
      if (mounted) _message('تم حفظ لقطة من لوحة القيادة الحالية');
    } catch (error) {
      if (mounted) {
        _message(
          error.toString().contains('SNAPSHOTS_TABLE_MISSING')
              ? 'جدول اللقطات غير مُنشأ بعد في قاعدة البيانات'
              : 'تعذر حفظ اللقطة',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _snapshotBusy = false);
    }
  }

  Future<void> _showSnapshots() async {
    setState(() => _snapshotBusy = true);
    try {
      final result = await _service.listSnapshots();
      if (!mounted) return;
      final items = _list(result['Items']);
      final available = result['Available'] == true;
      await showModalBottomSheet<void>(
        context: context,
        builder: (_) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('اللقطات المحفوظة',
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w900)),
                const SizedBox(height: 10),
                if (!available)
                  Text(
                      'جدول اللقطات غير مُنشأ بعد — تُتاح الميزة بعد تشغيل سكربت إنشاء الجدول في قاعدة البيانات',
                      style: TextStyle(fontSize: 12))
                else if (items.isEmpty)
                  Text('لا توجد لقطات محفوظة بعد',
                      style: TextStyle(fontSize: 12))
                else
                  ...items.map((item) => ListTile(
                        leading: const Icon(Icons.bookmark_rounded, color: AppColors.goldDark),
                        title: Text('${item['Title'] ?? ''}',
                            style: TextStyle(fontSize: 12.5)),
                        subtitle: Text(
                            '${item['PeriodLabel'] ?? ''} — بواسطة ${item['CreatedBy'] ?? ''} — ${_dateTime(item['CreatedAt'])}',
                            style: TextStyle(fontSize: 11.5)),
                        onTap: () async {
                          Navigator.of(context).pop();
                          final detail = await _service
                              .getSnapshot(_int(item['SnapshotId']));
                          if (!mounted) return;
                          final payload = _map(detail['Data']);
                          showDialog<void>(
                            context: context,
                            builder: (_) => AlertDialog(
                              title: Text('${item['Title'] ?? ''}',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800)),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${payload['Story'] ?? ''}',
                                      style: TextStyle(fontSize: 12)),
                                  const SizedBox(height: 10),
                                  Text(
                                      'المبيعات: ${_money(_map(payload['Sales'])['Value'])}',
                                      style: TextStyle(fontSize: 12)),
                                  Text(
                                      'صافي الربح: ${_money(_map(payload['Net'])['Value'])}',
                                      style: TextStyle(fontSize: 12)),
                                  Text(
                                      'رصيد الخزائن: ${_money(payload['CashBalance'])}',
                                      style: TextStyle(fontSize: 12)),
                                ],
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: Text('إغلاق',
                                      style: TextStyle()),
                                ),
                              ],
                            ),
                          );
                        },
                      )),
              ],
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted) _message('تعذر تحميل اللقطات المحفوظة', error: true);
    } finally {
      if (mounted) setState(() => _snapshotBusy = false);
    }
  }

  // ══════════════ صف مفتاح/قيمة داخل بطاقة ══════════════

  Widget _kvRow(String label, String value, {bool bold = false}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bold
            ? AppColors.gold.withValues(alpha: _isDark ? 0.10 : 0.13)
            : (_isDark
                ? Colors.white.withValues(alpha: 0.03)
                : AppPalette.slate50),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(
            color: bold
                ? AppColors.gold.withValues(alpha: 0.40)
                : AppColors.divider(_isDark)),
      ),
      child: Row(children: [
        Expanded(
          child: Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
                  color: AppColors.text(_isDark))),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(value,
              textAlign: TextAlign.end,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: bold
                      ? (_isDark ? AppColors.gold : AppColors.navy)
                      : AppColors.text(_isDark))),
        ),
      ]),
    );
  }

  Widget _cardBox(List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: _whiteCard(
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: children),
      ),
    );
  }

  // ══════════════ قائمة الدخل المصغرة (MiniPl) ══════════════
  Widget _miniPl() {
    final pl = _map(_data?['MiniPl']);
    if (pl.isEmpty) return const SizedBox.shrink();
    final target = _map(pl['ProfitTarget']);
    return _cardBox([
      _kvRow('إجمالي الإيرادات', _money(pl['TotalRevenue'])),
      _kvRow('تكلفة البضاعة المباعة', _money(pl['TotalCOGS'])),
      _kvRow('إجمالي الربح', _money(pl['GrossProfit']), bold: true),
      _kvRow('هامش الربح الإجمالي', '${_num(pl['GrossProfitMargin']).toStringAsFixed(1)}%'),
      _kvRow('المصروفات التشغيلية', _money(pl['TotalOperatingExpenses'])),
      _kvRow('صافي الربح', _money(pl['NetProfit']), bold: true),
      _kvRow('هامش صافي الربح', '${_num(pl['NetProfitMargin']).toStringAsFixed(1)}%'),
      _kvRow('مرتجعات الفترة', _money(_map(_data?['Sales'])['Returns'])),
      if (target.isNotEmpty)
        _kvRow('هدف الربح',
            target['Achieved'] == true
                ? 'محقق — ${target['Label'] ?? ''}'
                : 'غير محقق — المتبقي ${_money(target['Remaining'])} للوصول إلى ${target['Label'] ?? ''}'),
    ]);
  }

  // ══════════════ أعمار الذمم والمستحقات (Aging) ══════════════
  Widget _aging() {
    final aging = _map(_data?['Aging']);
    if (aging.isEmpty) return const SizedBox.shrink();
    List<Widget> buckets(List<Map<String, dynamic>> rows) => rows
        .map((row) => _kvRow('${row['Label'] ?? ''}',
            '${_money(row['Amount'])} (${_int(row['Count'])})'))
        .toList();
    return _cardBox([
      _kvRow('إجمالي مستحقات العملاء', _money(aging['ReceivablesTotal']), bold: true),
      ...buckets(_list(aging['Receivables'])),
      const SizedBox(height: 6),
      _kvRow('إجمالي مستحقات الموردين', _money(aging['PayablesTotal']), bold: true),
      ...buckets(_list(aging['Payables'])),
      const SizedBox(height: 6),
      _kvRow('أكبر المدينين', '', bold: true),
      ..._list(aging['TopDebtors']).map((row) => _kvRow(
          '${row['Name'] ?? ''}', _money(row['Remaining']))),
    ]);
  }

  // ══════════════ التغطية التشغيلية (Coverage) ══════════════
  Widget _coverage() {
    final quotations = _map(_data?['Quotations']);
    final inventory = _map(_data?['Inventory']);
    final jobOrders = _map(_data?['JobOrders']);
    final deliveries = _map(_data?['Deliveries']);
    final marketing = _map(_data?['Marketing']);
    final b2b = _map(_data?['B2bBlock']);
    final hr = _map(_data?['Hr']);
    final pending = _map(_data?['Pending']);
    final ignored = (_data?['BranchIgnoredSections'] is List)
        ? (_data!['BranchIgnoredSections'] as List).map((e) => '$e').toList()
        : <String>[];
    Widget block(String key, String title, List<Widget> rows) {
      if (ignored.contains(key)) return const SizedBox.shrink();
      if (rows.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: AppColors.goldDark)),
          ...rows,
          const SizedBox(height: 6),
        ]),
      );
    }

    return _cardBox([
      block('quotations', 'عروض الأسعار', [
        _kvRow('إجمالي الفترة', '${_int(quotations['Total'])}'),
        _kvRow('تم تحويلها لفواتير', '${_int(quotations['Converted'])}'),
        _kvRow('نسبة التحويل من القرارات', '${_num(quotations['ConversionPct']).toStringAsFixed(1)}%'),
        _kvRow('مرسلة بانتظار الرد', '${_int(quotations['SentAwaiting'])}'),
        _kvRow('مقبولة دون تحويل', '${_int(quotations['AcceptedNotConverted'])}'),
        _kvRow('قيمة المقبولة دون تحويل', _money(quotations['AcceptedNotConvertedValue'])),
        _kvRow('تنتهي خلال 7 أيام', '${_int(quotations['ExpiringSoon'])}'),
      ]),
      block('inventory', 'المخزون', [
        _kvRow('قيمة المخزون', _money(inventory['StockValue'])),
        _kvRow('أصناف نافدة', '${_int(inventory['OutCount'])}'),
        _kvRow('أصناف منخفضة (1–5)', '${_int(inventory['LowCount'])}'),
        _kvRow('أصناف راكدة منذ 90 يومًا', '${_int(inventory['DeadCount'])}'),
        _kvRow('قيمة الأصناف الراكدة', _money(inventory['DeadValue'])),
      ]),
      block('joborders', 'أوامر الشغل', [
        _kvRow('مفتوحة', '${_int(jobOrders['Open'])}'),
        _kvRow('متأخرة', '${_int(jobOrders['Overdue'])}'),
        _kvRow('بها بدائل', '${_int(jobOrders['WithAlternatives'])}'),
        _kvRow('سُلّمت في الفترة', '${_int(jobOrders['DeliveredInPeriod'])}'),
      ]),
      block('deliveries', 'التسليمات', [
        _kvRow('مخططة في الفترة', '${_int(deliveries['Planned'])}'),
        _kvRow('مكتملة', '${_int(deliveries['Completed'])}'),
        _kvRow('متأخرة عن موعدها', '${_int(deliveries['OverduePlanned'])}'),
        _kvRow('نسبة الاكتمال', '${_num(deliveries['CompletionPct']).toStringAsFixed(1)}%'),
        _kvRow('التزام الدفعات بالمواعيد', '${_num(deliveries['PunctualityPct']).toStringAsFixed(1)}%'),
        _kvRow('في الصيانة حاليًا', '${_int(_map(deliveries['Outcomes'])['MaintenanceInLoop'])}'),
      ]),
      block('marketing', 'التسويق', [
        _kvRow('عملاء محتملون جدد', '${_int(marketing['NewLeads'])}'),
        _kvRow('فرص بيع', '${_int(marketing['Opportunities'])}'),
        _kvRow('عملاء جدد', '${_int(marketing['NewCustomers'])}'),
        _kvRow('مصروفات الإعلانات', _money(marketing['AdSpend'])),
        _kvRow('تكلفة العميل المحتمل', _money(marketing['CostPerLead'])),
        _kvRow('أفضل حملة', '${marketing['TopCampaign'] ?? '—'}'),
        _kvRow('أفضل مصدر', '${marketing['TopSource'] ?? '—'}'),
      ]),
      block('b2b', 'طلبات الشركات (B2B)', [
        _kvRow('إجمالي الفترة', '${_int(b2b['Total'])}'),
        _kvRow('قيد الانتظار الآن', '${_int(b2b['PendingNow'])}'),
        _kvRow('تحولت لعروض/فواتير', '${_int(b2b['Converted'])}'),
        _kvRow('نسبة التحويل', '${_num(b2b['ConversionPct']).toStringAsFixed(1)}%'),
        _kvRow('قيمة المحولة', _money(b2b['ConvertedValue'])),
      ]),
      block('hr', 'الموارد البشرية', [
        _kvRow('موظفون نشطون', '${_int(hr['Active'])}'),
        _kvRow('في إجازة', '${_int(hr['OnLeave'])}'),
        _kvRow('حضور اليوم', '${_int(hr['PresentToday'])} / ${_int(hr['AttendanceBasis'])}'),
        _kvRow('متأخرون اليوم', '${_int(hr['LateToday'])}'),
        _kvRow('تكلفة أجور هذا الشهر', _money(hr['PayrollMonthCost'])),
        _kvRow('قروض نشطة', '${_int(hr['ActiveLoans'])}'),
      ]),
      block('pending', 'قرارات واعتمادات معلقة', [
        _kvRow('طلبات تعديل فواتير', '${_int(pending['InvoiceEdits'])}'),
        _kvRow('اعتمادات إغلاق فواتير', '${_int(pending['ClosureApprovals'])}'),
        _kvRow('طلبات تغيير أسعار', '${_int(pending['PriceChangeRequests'])}'),
        _kvRow('تصاريح تسليم', '${_int(pending['DeliveryPermits'])}'),
      ]),
    ]);
  }
}

class _ExecutiveTrendPainter extends CustomPainter {
  final List<Map<String, dynamic>> rows;
  final double maxValue;
  final bool isDark;

  const _ExecutiveTrendPainter({
    required this.rows,
    required this.maxValue,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (rows.isEmpty || size.width <= 0 || size.height <= 0) return;
    const left = 8.0;
    const right = 8.0;
    const top = 6.0;
    const bottom = 28.0;
    final chartWidth = size.width - left - right;
    final chartHeight = size.height - top - bottom;
    final gridPaint = Paint()
      ..color = (isDark ? Colors.white : AppColors.navy).withValues(alpha: 0.08)
      ..strokeWidth = 1;
    for (var index = 0; index <= 4; index++) {
      final y = top + chartHeight * index / 4;
      canvas.drawLine(
          Offset(left, y), Offset(size.width - right, y), gridPaint);
    }
    final series = <(String, Color)>[
      ('Sales', AppColors.goldDark),
      ('Collected', AppColors.success),
      ('Purchases', AppColors.navyLight),
    ];
    final step = rows.length <= 1 ? chartWidth : chartWidth / (rows.length - 1);
    for (final entry in series) {
      final path = Path();
      for (var index = 0; index < rows.length; index++) {
        final value = _number(rows[index][entry.$1]);
        final x = left + step * index;
        final y = top + chartHeight * (1 - value / math.max(maxValue, 1));
        if (index == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
        canvas.drawCircle(Offset(x, y), 2.5, Paint()..color = entry.$2);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = entry.$2
          ..strokeWidth = 2.2
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    for (var index = 0; index < rows.length; index += 2) {
      final painter = TextPainter(
        text: TextSpan(
          text: '${rows[index]['Label'] ?? ''}',
          style: TextStyle(
            color: isDark ? Colors.white60 : AppColors.lightTextSecondary,
            fontSize: 11,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: 48);
      final x = (left + step * index - painter.width / 2)
          .clamp(0.0, size.width - painter.width);
      painter.paint(canvas, Offset(x, size.height - bottom + 8));
    }
  }

  static double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse('${value ?? ''}') ?? 0;
  }

  @override
  bool shouldRepaint(covariant _ExecutiveTrendPainter oldDelegate) =>
      oldDelegate.rows != rows ||
      oldDelegate.maxValue != maxValue ||
      oldDelegate.isDark != isDark;
}
