import 'package:flutter/material.dart';
import '../../widgets/app_snackbar.dart';
import 'package:intl/intl.dart';

import '../../services/app_colors.dart';
import '../../services/commission_service.dart';
import '../../services/design_tokens.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/employee_picker.dart';
import '../../widgets/identity_dialog.dart';
import '../../widgets/month_picker.dart';
import 'commission_form_screen.dart';

/// العمولات — تكليفات عمولة على فواتير بيع لموظفين، بمرشحات
/// الشهر والموظف والحالة، وملخص شهر لكل موظف، واعتماد فردي أو
/// جماعي للشهر. الحقول والتدفق من عقد الـAPI ونموذج
/// CommissionAssignment في بلازور (لا شاشة عاملة هناك)، والهوية
/// «الكلاسي الهادئ»: مرساة كحلية بخط ذهبي شعري، والأسعار
/// بالذهبي، وعنصر ذهبي ممتلئ واحد هو زر الإنشاء العائم.
/// كل فشل ظاهر برسالة الخادم مع إعادة محاولة — لا ابتلاع صامت،
/// ولا أرقام احتياطية: الإجماليات محسوبة من صفوف الـAPI نفسها.
class CommissionsScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط: صفوف وملخصات جاهزة
  /// بدل الجلب من الشبكة (نفس نمط debugAppointments في الرئيسية).
  final Map<String, dynamic>? debugSnapshot;

  const CommissionsScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<CommissionsScreen> createState() => _CommissionsScreenState();
}

class _CommissionsScreenState extends State<CommissionsScreen> {
  final CommissionService _service = CommissionService();
  final PermissionService _perms = PermissionService();
  final NumberFormat _moneyFmt = NumberFormat('#,##0.00');

  String _mode = 'list'; // list | monthly
  String? _month = formatMonthValue(DateTime.now().year, DateTime.now().month);
  EmployeeOption? _employee;
  String _status = 'all'; // all | approved | pending

  List<Map<String, dynamic>> _rows = [];
  List<Map<String, dynamic>> _monthlyRows = [];
  Map<String, dynamic>? _employeeSummary;
  bool _loading = true;
  bool _monthlyLoading = false;
  bool _monthlyLoaded = false;
  String? _error;
  String? _monthlyError;
  final Set<int> _busyIds = {};
  bool _approvingMonth = false;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  double _num(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

  int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

  String _money(dynamic v) => _moneyFmt.format(_num(v));

  /// النسبة كما حُفظت (مئوية): 2.5٪ لا 2.5000٪
  String _rate(dynamic v) {
    final n = _num(v);
    final text = n == n.roundToDouble()
        ? n.toStringAsFixed(0)
        : n
            .toStringAsFixed(4)
            .replaceAll(RegExp(r'0+$'), '')
            .replaceAll(RegExp(r'\.$'), '');
    return '$text٪';
  }

  String _date(dynamic v) {
    if (v == null) return '—';
    final dt = DateTime.tryParse(v.toString());
    if (dt == null) return v.toString();
    return DateFormat('yyyy/MM/dd').format(dt);
  }

  bool _isApproved(Map<String, dynamic> row) => row['ApprovedAt'] != null;

  List<Map<String, dynamic>> get _visibleRows => _rows.where((row) {
        if (_status == 'approved') return _isApproved(row);
        if (_status == 'pending') return !_isApproved(row);
        return true;
      }).toList();

  double get _totalCommission =>
      _rows.fold<double>(0, (sum, row) => sum + _num(row['CommissionAmount']));

  double get _approvedCommission => _rows
      .where(_isApproved)
      .fold<double>(0, (sum, row) => sum + _num(row['CommissionAmount']));

  double get _pendingCommission => _totalCommission - _approvedCommission;

  int get _pendingCount => _rows.where((row) => !_isApproved(row)).length;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _month = snapshot['month']?.toString() ?? _month;
      _rows = (snapshot['rows'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      _monthlyRows = (snapshot['monthly'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      _monthlyLoaded = true;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final parsed = parseMonthValue(_month);
    try {
      final rows = await _service.getCommissions(
        employeeId: _employee?.id,
        year: parsed?.year,
        month: parsed?.month,
      );
      Map<String, dynamic>? summary;
      if (_employee != null) {
        summary = await _service.getEmployeeSummary(
          _employee!.id,
          year: parsed?.year ?? DateTime.now().year,
        );
      }
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _employeeSummary = summary;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMonthly() async {
    if (_isDebug) return;
    final parsed = parseMonthValue(_month);
    if (parsed == null) {
      setState(() {
        _monthlyRows = [];
        _monthlyLoaded = true;
        _monthlyError = null;
      });
      return;
    }
    setState(() {
      _monthlyLoading = true;
      _monthlyError = null;
    });
    try {
      final rows = await _service.getMonthlySummary(
        year: parsed.year,
        month: parsed.month,
      );
      if (!mounted) return;
      setState(() {
        _monthlyRows = rows;
        _monthlyLoaded = true;
        _monthlyLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _monthlyError = e.toString();
        _monthlyLoading = false;
      });
    }
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    AppSnackbar.show(context, message, type: AppSnackbar.typeFor(error ? AppColors.classicError(_isDark) : AppColors.classicSuccess(_isDark)), backgroundColor: error ? AppColors.classicError(_isDark) : AppColors.classicSuccess(_isDark));
  }

  Future<void> _pickEmployee() async {
    final employees = await fetchActiveEmployeeOptions();
    if (!mounted) return;
    if (employees.isEmpty) {
      _snack('تعذر تحميل قائمة الموظفين', error: true);
      return;
    }
    final picked = await showEmployeePickerSheet(context, employees: employees);
    if (picked == null || !mounted) return;
    setState(() => _employee = picked);
    await _load();
  }

  Future<void> _openCreate() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CommissionFormScreen(
          userId: widget.userId,
          username: widget.username,
          initialMonth: _month,
        ),
      ),
    );
    if (created == true) {
      _snack('تمت إضافة العمولة');
      _monthlyLoaded = false;
      await _load();
      if (_mode == 'monthly') await _loadMonthly();
    }
  }

  Future<void> _approveRow(Map<String, dynamic> row) async {
    final id = _int(row['AssignmentID']);
    if (id <= 0 || _busyIds.contains(id)) return;
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.verified_rounded,
      title: 'اعتماد العمولة',
      subtitle: row['EmployeeName']?.toString(),
      message:
          'سيتم اعتماد عمولة ${row['EmployeeName'] ?? ''} بمبلغ ${_money(row['CommissionAmount'])} جـ عن فاتورة ${row['ClientName'] ?? ''}. متابعة؟',
      confirmLabel: 'اعتماد',
    );
    if (!confirmed || !mounted) return;
    setState(() => _busyIds.add(id));
    try {
      final res = await _service.approveCommission(
        id,
        approvedBy: widget.username,
      );
      _snack(res['message']?.toString() ?? 'تم اعتماد العمولة بنجاح');
      _monthlyLoaded = false;
      await _load();
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  Future<void> _approveMonth() async {
    final parsed = parseMonthValue(_month);
    if (parsed == null || _approvingMonth) return;
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.verified_rounded,
      title: 'اعتماد عمولات الشهر',
      subtitle: monthLabel(_month),
      message:
          'سيتم اعتماد كل العمولات قيد الاعتماد في ${monthLabel(_month)} وعددها $_pendingCount بمبلغ ${_money(_pendingCommission)} جـ. متابعة؟',
      confirmLabel: 'اعتماد الكل',
    );
    if (!confirmed || !mounted) return;
    setState(() => _approvingMonth = true);
    try {
      final res = await _service.approveMonthly(
        year: parsed.year,
        month: parsed.month,
        approvedBy: widget.username,
      );
      _snack(res['message']?.toString() ?? 'تم اعتماد كل عمولات الشهر بنجاح');
      _monthlyLoaded = false;
      await _load();
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _approvingMonth = false);
    }
  }

  Future<void> _deleteRow(Map<String, dynamic> row) async {
    final id = _int(row['AssignmentID']);
    if (id <= 0 || _busyIds.contains(id)) return;
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.delete_outline_rounded,
      title: 'حذف العمولة',
      subtitle: row['EmployeeName']?.toString(),
      message:
          'سيتم حذف عمولة ${row['EmployeeName'] ?? ''} بمبلغ ${_money(row['CommissionAmount'])} جـ نهائيًا. متابعة؟',
      confirmLabel: 'حذف',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busyIds.add(id));
    try {
      final res = await _service.deleteCommission(id);
      _snack(res['message']?.toString() ?? 'تم حذف العمولة بنجاح');
      _monthlyLoaded = false;
      await _load();
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.commissions),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: AppBar(
        leading: AppDrawerMenuButton(color: AppColors.classicText(true)),
        backgroundColor: AppColors.navy,
        foregroundColor: AppColors.classicText(true),
        elevation: 0,
        centerTitle: true,
        title: Text(
          'العمولات',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: AppColors.classicText(true),
              ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: () {
              _monthlyLoaded = false;
              _load();
              if (_mode == 'monthly') _loadMonthly();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.classicGold(isDark),
        onRefresh: () async {
          _monthlyLoaded = false;
          await _load();
          if (_mode == 'monthly') await _loadMonthly();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            _anchorHeader(isDark),
            const SizedBox(height: 12),
            _modeSwitcher(isDark),
            const SizedBox(height: 12),
            if (_mode == 'list') ..._listSection(isDark),
            if (_mode == 'monthly') ..._monthlySection(isDark),
          ],
        ),
      ),
      // العنصر الذهبي الممتلئ الوحيد في الشاشة: الإجراء الرئيس
      floatingActionButton: _perms.canAddCommissions
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
              icon: const Icon(Icons.add_rounded),
              label: Text(
                'عمولة جديدة',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              onPressed: _openCreate,
            )
          : null,
    );
  }

  /// مرساة الهوية: كحلي في الوضعين، خط ذهبي شعري يختمها،
  /// وحال الشهر الحالي بلا أي ملء ذهبي
  Widget _anchorHeader(bool isDark) {
    final textTheme = Theme.of(context).textTheme;
    final scope = _month == null ? 'كل الشهور' : monthLabel(_month);
    final subtitle = _loading
        ? 'جارٍ تحميل عمولات $scope…'
        : _pendingCount == 0
            ? '$scope — لا عمولات قيد الاعتماد'
            : '$scope — قيد الاعتماد: $_pendingCount بمبلغ ${_money(_pendingCommission)} جـ';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppGradients.identityHeader,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border(
          bottom: BorderSide(
            color: AppColors.gold.withValues(alpha: 0.55),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(
                color: AppColors.gold.withValues(alpha: 0.35),
              ),
            ),
            child: const Icon(
              Icons.percent_rounded,
              color: AppColors.gold,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'عمولات الموظفين',
                  style: textTheme.titleLarge?.copyWith(
                    color: AppColors.classicText(true),
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.goldLight,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeSwitcher(bool isDark) {
    return Container(
      height: 50,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Row(
        children: [
          _modePill(isDark, 'العمولات', Icons.view_list_rounded, 'list'),
          _modePill(
            isDark,
            'ملخص الشهر',
            Icons.calendar_month_rounded,
            'monthly',
          ),
        ],
      ),
    );
  }

  Widget _modePill(bool isDark, String label, IconData icon, String mode) {
    final active = _mode == mode;
    final gold = AppColors.classicGold(isDark);
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() => _mode = mode);
          if (mode == 'monthly' && !_monthlyLoaded) _loadMonthly();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: active
                ? AppColors.classicCard(isDark)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: active
                ? Border.all(color: gold.withValues(alpha: 0.55))
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? gold : AppColors.classicText2(isDark),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: active ? gold : AppColors.classicText2(isDark),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _listSection(bool isDark) {
    return [
      _filtersCard(isDark),
      const SizedBox(height: 12),
      if (_employee != null && _employeeSummary != null) ...[
        _employeeSummaryCard(isDark),
        const SizedBox(height: 12),
      ],
      if (_loading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: AppLoading(message: 'جارٍ تحميل العمولات…'),
        )
      else if (_error != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: AppError(message: _error!, onRetry: _load),
        )
      else ...[
        _statsRow(isDark),
        if (_perms.canApproveCommissions &&
            _month != null &&
            _pendingCount > 0) ...[
          const SizedBox(height: 12),
          _approveMonthButton(isDark),
        ],
        const SizedBox(height: 12),
        if (_visibleRows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: AppEmpty(
              message: 'لا توجد عمولات مطابقة',
              hint: 'غيّر الشهر أو الموظف أو الحالة، أو أضف عمولة جديدة',
              icon: Icons.percent_rounded,
              onRefresh: _load,
            ),
          )
        else
          for (final row in _visibleRows) ...[
            _commissionCard(isDark, row),
            const SizedBox(height: 10),
          ],
      ],
    ];
  }

  Widget _filtersCard(bool isDark) {
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MonthField(
            label: 'شهر العمولة',
            value: _month,
            hint: 'كل الشهور',
            clearable: true,
            onChanged: (value) {
              setState(() {
                _month = value;
                _monthlyLoaded = false;
              });
              _load();
            },
          ),
          const SizedBox(height: 12),
          EmployeePickerField(
            label: 'الموظف',
            selected: _employee,
            hint: 'كل الموظفين',
            clearable: true,
            onTap: _pickEmployee,
            onClear: () {
              setState(() {
                _employee = null;
                _employeeSummary = null;
              });
              _load();
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _statusChip(isDark, 'الكل', 'all'),
              const SizedBox(width: 8),
              _statusChip(isDark, 'قيد الاعتماد', 'pending'),
              const SizedBox(width: 8),
              _statusChip(isDark, 'معتمدة', 'approved'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusChip(bool isDark, String label, String value) {
    final active = _status == value;
    final gold = AppColors.classicGold(isDark);
    return GestureDetector(
      onTap: () => setState(() => _status = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? gold.withValues(alpha: isDark ? 0.16 : 0.12)
              : AppColors.classicInner(isDark),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: active
                ? gold.withValues(alpha: 0.6)
                : AppColors.classicBorder(isDark),
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: active ? gold : AppColors.classicText2(isDark),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
      ),
    );
  }

  /// ملخص الموظف المختار من الـAPI مباشرة (سنة الشهر المختار)
  Widget _employeeSummaryCard(bool isDark) {
    final summary = _employeeSummary!;
    final year = parseMonthValue(_month)?.year ?? DateTime.now().year;
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSectionHeader(
            title: 'ملخص ${_employee!.name} — $year',
            icon: Icons.person_rounded,
            accent: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 12),
          _summaryLine(
            isDark,
            'عدد العمليات',
            '${_int(summary['totalTransactions'])}',
          ),
          _summaryLine(
            isDark,
            'إجمالي المبيعات',
            '${_money(summary['totalSalesAmount'])} جـ',
          ),
          _summaryLine(
            isDark,
            'إجمالي العمولة',
            '${_money(summary['totalCommission'])} جـ',
            gold: true,
          ),
          _summaryLine(
            isDark,
            'المعتمدة',
            '${_money(summary['approvedCommission'])} جـ',
          ),
          _summaryLine(
            isDark,
            'قيد الاعتماد',
            '${_money(summary['pendingCommission'])} جـ',
          ),
        ],
      ),
    );
  }

  Widget _summaryLine(bool isDark, String label, String value,
      {bool gold = false}) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText2(isDark),
                fontSize: 13,
              ),
            ),
          ),
          Text(
            value,
            style: textTheme.bodyMedium?.copyWith(
              color: gold
                  ? AppColors.price(isDark)
                  : AppColors.classicText(isDark),
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  /// إجماليات نطاق المرشح الحالي محسوبة من صفوف الـAPI نفسها
  Widget _statsRow(bool isDark) {
    final stats = <(String, String, Color, IconData)>[
      (
        'إجمالي العمولات',
        '${_money(_totalCommission)} جـ',
        AppColors.price(isDark),
        Icons.percent_rounded,
      ),
      (
        'المعتمدة',
        '${_money(_approvedCommission)} جـ',
        AppColors.classicSuccess(isDark),
        Icons.verified_rounded,
      ),
      (
        'قيد الاعتماد',
        '${_money(_pendingCommission)} جـ',
        AppColors.classicWarning(isDark),
        Icons.hourglass_top_rounded,
      ),
      (
        'عدد العمليات',
        '${_rows.length}',
        AppColors.classicInfo(isDark),
        Icons.receipt_long_rounded,
      ),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: 2.6,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      children: [
        for (final s in stats)
          AppStatCard(label: s.$1, value: s.$2, color: s.$3, icon: s.$4),
      ],
    );
  }

  Widget _approveMonthButton(bool isDark) {
    final color = AppColors.classicSuccess(isDark);
    return Material(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: _approvingMonth ? null : _approveMonth,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_approvingMonth)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                )
              else
                Icon(Icons.verified_rounded, size: 18, color: color),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'اعتماد كل عمولات ${monthLabel(_month)} قيد الاعتماد ($_pendingCount)',
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: color,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _commissionCard(bool isDark, Map<String, dynamic> row) {
    final textTheme = Theme.of(context).textTheme;
    final approved = _isApproved(row);
    final id = _int(row['AssignmentID']);
    final busy = _busyIds.contains(id);
    final statusColor = approved
        ? AppColors.classicSuccess(isDark)
        : AppColors.classicWarning(isDark);
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  row['EmployeeName']?.toString() ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              StatusBadge(
                label: approved ? 'معتمدة' : 'قيد الاعتماد',
                color: statusColor,
                icon: approved
                    ? Icons.verified_rounded
                    : Icons.hourglass_top_rounded,
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${row['ClientName'] ?? '—'} — فاتورة #${_int(row['TransactionID'])} بتاريخ ${_date(row['TransactionDate'])}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.classicText2(isDark),
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.classicInner(isDark),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Row(
              children: [
                _amountCell(
                  isDark,
                  'قيمة الفاتورة',
                  '${_money(row['TransactionAmount'] ?? row['GrandTotal'])} جـ',
                ),
                _amountCell(isDark, 'النسبة', _rate(row['CommissionRate'])),
                _amountCell(
                  isDark,
                  'العمولة',
                  '${_money(row['CommissionAmount'])} جـ',
                  gold: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            approved
                ? 'اعتمدها ${row['ApprovedBy'] ?? '—'} بتاريخ ${_date(row['ApprovedAt'])} — أنشأها ${row['CreatedBy'] ?? '—'}'
                : 'أنشأها ${row['CreatedBy'] ?? '—'} بتاريخ ${_date(row['CreatedAt'])} — شهر ${arabicMonthNames[(_int(row['CommissionMonth']).clamp(1, 12)) - 1]} ${_int(row['CommissionYear'])}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.classicText2(isDark),
              fontSize: 11.5,
            ),
          ),
          if (!approved &&
              (_perms.canApproveCommissions ||
                  _perms.canDeleteCommissions)) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (_perms.canApproveCommissions)
                  Expanded(
                    child: _cardAction(
                      isDark,
                      label: 'اعتماد',
                      icon: Icons.verified_rounded,
                      color: AppColors.classicSuccess(isDark),
                      busy: busy,
                      onTap: () => _approveRow(row),
                    ),
                  ),
                if (_perms.canApproveCommissions &&
                    _perms.canDeleteCommissions)
                  const SizedBox(width: 8),
                if (_perms.canDeleteCommissions)
                  Expanded(
                    child: _cardAction(
                      isDark,
                      label: 'حذف',
                      icon: Icons.delete_outline_rounded,
                      color: AppColors.classicError(isDark),
                      busy: busy,
                      onTap: () => _deleteRow(row),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _amountCell(bool isDark, String label, String value,
      {bool gold = false}) {
    final textTheme = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.classicText2(isDark),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: textTheme.bodyMedium?.copyWith(
                color: gold
                    ? AppColors.price(isDark)
                    : AppColors.classicText(isDark),
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cardAction(
    bool isDark, {
    required String label,
    required IconData icon,
    required Color color,
    required bool busy,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: InkWell(
        onTap: busy ? null : onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                )
              else
                Icon(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: color,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _monthlySection(bool isDark) {
    final withCommissions = _monthlyRows
        .where((row) => _int(row['transactionsCount']) > 0)
        .toList();
    final totalSales = withCommissions.fold(
      0.0,
      (sum, row) => sum + _num(row['totalSales']),
    );
    final totalCommission = withCommissions.fold(
      0.0,
      (sum, row) => sum + _num(row['totalCommission']),
    );
    return [
      AppCard(
        color: AppColors.classicCard(isDark),
        padding: const EdgeInsets.all(12),
        child: MonthField(
          label: 'شهر الملخص',
          value: _month,
          hint: 'اختر الشهر',
          onChanged: (value) {
            setState(() {
              _month = value;
              _monthlyLoaded = false;
            });
            _loadMonthly();
            _load();
          },
        ),
      ),
      const SizedBox(height: 12),
      if (_month == null)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: AppEmpty(
            message: 'اختر شهرًا لعرض ملخصه',
            hint: 'ملخص الشهر يحتاج سنة وشهرًا محددين',
            icon: Icons.calendar_month_rounded,
          ),
        )
      else if (_monthlyLoading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: AppLoading(message: 'جارٍ تحميل ملخص الشهر…'),
        )
      else if (_monthlyError != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: AppError(message: _monthlyError!, onRetry: _loadMonthly),
        )
      else if (withCommissions.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: AppEmpty(
            message: 'لا عمولات في ${monthLabel(_month)}',
            hint: 'لم تُسجَّل أي عمولة لأي موظف في هذا الشهر',
            icon: Icons.percent_rounded,
            onRefresh: _loadMonthly,
          ),
        )
      else ...[
        AppCard(
          color: AppColors.classicCard(isDark),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSectionHeader(
                title: 'ملخص ${monthLabel(_month)}',
                subtitle:
                    'موظفون لهم عمولات هذا الشهر: ${withCommissions.length}',
                icon: Icons.summarize_rounded,
                accent: AppColors.classicGold(isDark),
              ),
              const SizedBox(height: 10),
              _summaryLine(
                isDark,
                'إجمالي المبيعات',
                '${_money(totalSales)} جـ',
              ),
              _summaryLine(
                isDark,
                'إجمالي العمولات',
                '${_money(totalCommission)} جـ',
                gold: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final row in withCommissions) ...[
          _monthlyRowCard(isDark, row),
          const SizedBox(height: 10),
        ],
      ],
    ];
  }

  Widget _monthlyRowCard(bool isDark, Map<String, dynamic> row) {
    final textTheme = Theme.of(context).textTheme;
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      onTap: () {
        setState(() {
          _employee = EmployeeOption(
            id: _int(row['EmployeeID']),
            name: row['FullName']?.toString() ?? '',
          );
          _mode = 'list';
        });
        _load();
      },
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: isDark ? 0.18 : 0.15),
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.gold.withValues(alpha: 0.35),
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              (row['FullName']?.toString() ?? '').isEmpty
                  ? '؟'
                  : row['FullName'].toString().substring(0, 1),
              style: textTheme.titleMedium?.copyWith(
                color: AppColors.classicGold(isDark),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row['FullName']?.toString() ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_int(row['transactionsCount'])} عملية — مبيعات ${_money(row['totalSales'])} جـ',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${_money(row['totalCommission'])} جـ',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.price(isDark),
                  fontSize: 14.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                'العمولة',
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
