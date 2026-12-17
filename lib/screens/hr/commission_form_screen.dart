import 'package:flutter/material.dart';
import '../../widgets/app_snackbar.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../services/app_colors.dart';
import '../../services/commission_service.dart';
import '../../services/design_tokens.dart';
import '../../services/invoice_service.dart';
import '../../services/theme_service.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/employee_picker.dart';
import '../../widgets/month_picker.dart';

/// إضافة عمولة — تكليف عمولة موظف على فاتورة بيع: الموظف،
/// والفاتورة بالبحث، وشهر العمولة، والنسبة المئوية. قيمة الفاتورة
/// تُملأ من إجمالي الفاتورة المختارة وقابلة للتعديل، ومبلغ
/// العمولة يُحسب أمام المستخدم (القيمة × النسبة) لأن الخادم لا
/// يحسبه: ما يُرسل هو ما يُحفظ. الهوية «الكلاسي الهادئ» وزر
/// الحفظ الذهبي هو العنصر الممتلئ الوحيد في الشاشة.
class CommissionFormScreen extends StatefulWidget {
  final int userId;
  final String username;
  final String? initialMonth;

  const CommissionFormScreen({
    super.key,
    required this.userId,
    required this.username,
    this.initialMonth,
  });

  @override
  State<CommissionFormScreen> createState() => _CommissionFormScreenState();
}

class _CommissionFormScreenState extends State<CommissionFormScreen> {
  final CommissionService _service = CommissionService();
  final NumberFormat _moneyFmt = NumberFormat('#,##0.00');
  final TextEditingController _rateCtrl = TextEditingController();
  final TextEditingController _amountCtrl = TextEditingController();

  EmployeeOption? _employee;
  Map<String, dynamic>? _invoice;
  String? _month;
  bool _saving = false;
  bool _submitted = false;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  double _num(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

  int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

  double? get _rate => double.tryParse(_rateCtrl.text.trim());
  double? get _amount => double.tryParse(_amountCtrl.text.trim());

  double? get _commissionAmount {
    final rate = _rate;
    final amount = _amount;
    if (rate == null || amount == null) return null;
    return amount * rate / 100;
  }

  @override
  void initState() {
    super.initState();
    _month = widget.initialMonth ??
        formatMonthValue(DateTime.now().year, DateTime.now().month);
    _rateCtrl.addListener(_refresh);
    _amountCtrl.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _rateCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  String? get _employeeError =>
      _submitted && _employee == null ? 'اختر الموظف صاحب العمولة' : null;

  String? get _invoiceError =>
      _submitted && _invoice == null ? 'اختر فاتورة البيع' : null;

  String? get _monthError =>
      _submitted && parseMonthValue(_month) == null
          ? 'اختر شهر العمولة'
          : null;

  String? get _rateError {
    if (!_submitted) return null;
    final rate = _rate;
    if (rate == null) return 'أدخل نسبة العمولة';
    if (rate <= 0 || rate > 100) return 'النسبة بين صفر ومئة';
    return null;
  }

  String? get _amountError {
    if (!_submitted) return null;
    final amount = _amount;
    if (amount == null) return 'أدخل قيمة الفاتورة';
    if (amount <= 0) return 'قيمة الفاتورة أكبر من صفر';
    return null;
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
  }

  Future<void> _pickInvoice() async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.classicCard(_isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _InvoicePickerSheet(),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _invoice = picked;
      _amountCtrl.text = _num(picked['GrandTotal']).toStringAsFixed(2);
    });
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    AppSnackbar.show(context, message, type: AppSnackbar.typeFor(error
            ? AppColors.classicError(_isDark)
            : AppColors.classicSuccess(_isDark)), backgroundColor: error
            ? AppColors.classicError(_isDark)
            : AppColors.classicSuccess(_isDark));
  }

  Future<void> _save() async {
    setState(() => _submitted = true);
    final parsed = parseMonthValue(_month);
    if (_employee == null ||
        _invoice == null ||
        parsed == null ||
        _rateError != null ||
        _amountError != null ||
        _commissionAmount == null) {
      return;
    }
    setState(() => _saving = true);
    try {
      final res = await _service.createCommission(
        transactionId: _int(_invoice!['TransactionID']),
        employeeId: _employee!.id,
        commissionMonth: parsed.month,
        commissionYear: parsed.year,
        transactionAmount: _amount!,
        commissionRate: _rate!,
        commissionAmount: double.parse(
          _commissionAmount!.toStringAsFixed(2),
        ),
        createdBy: widget.username,
      );
      if (!mounted) return;
      _snack(res['message']?.toString() ?? 'تم إضافة العمولة بنجاح');
      Navigator.pop(context, true);
    } catch (e) {
      _snack(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: AppColors.classicText(true),
        elevation: 0,
        centerTitle: true,
        title: Text(
          'عمولة جديدة',
          style: textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            color: AppColors.classicText(true),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          AppCard(
            color: AppColors.classicCard(isDark),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppSectionHeader(
                  title: 'بيانات العمولة',
                  subtitle: 'تكليف عمولة موظف على فاتورة بيع',
                  icon: Icons.percent_rounded,
                  accent: AppColors.classicGold(isDark),
                ),
                const SizedBox(height: 16),
                EmployeePickerField(
                  label: 'الموظف *',
                  selected: _employee,
                  hint: 'اختر الموظف...',
                  clearable: true,
                  onTap: _pickEmployee,
                  onClear: () => setState(() => _employee = null),
                ),
                if (_employeeError != null)
                  _errorText(isDark, _employeeError!),
                const SizedBox(height: 14),
                _invoiceField(isDark),
                if (_invoiceError != null) _errorText(isDark, _invoiceError!),
                const SizedBox(height: 14),
                MonthField(
                  label: 'شهر العمولة',
                  value: _month,
                  isRequired: true,
                  error: _monthError,
                  onChanged: (value) => setState(() => _month = value),
                ),
                const SizedBox(height: 14),
                _numberField(
                  isDark,
                  label: 'نسبة العمولة ٪ *',
                  controller: _rateCtrl,
                  hint: 'مثال: 2.5',
                  icon: Icons.percent_rounded,
                  error: _rateError,
                ),
                const SizedBox(height: 14),
                _numberField(
                  isDark,
                  label: 'قيمة الفاتورة (جـ) *',
                  controller: _amountCtrl,
                  hint: 'تُملأ من الفاتورة المختارة',
                  icon: Icons.receipt_long_rounded,
                  error: _amountError,
                ),
                const SizedBox(height: 16),
                _commissionPreview(isDark),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _saveButton(isDark),
        ],
      ),
    );
  }

  Widget _errorText(bool isDark, String message) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.classicError(isDark),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }

  Widget _invoiceField(bool isDark) {
    final textTheme = Theme.of(context).textTheme;
    final invoice = _invoice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'فاتورة البيع *',
          style: textTheme.labelLarge?.copyWith(
            color: AppColors.classicText2(isDark),
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        InkWell(
          onTap: _pickInvoice,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.classicInner(isDark),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.receipt_long_rounded,
                  size: 19,
                  color: AppColors.classicText2(isDark),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: invoice == null
                      ? Text(
                          'ابحث عن فاتورة بيع...',
                          style: textTheme.bodyLarge?.copyWith(
                            color: AppColors.classicHint(isDark),
                            fontSize: 14,
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${invoice['PartyName'] ?? '—'} — فاتورة #${_int(invoice['TransactionID'])}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodyLarge?.copyWith(
                                color: AppColors.classicText(isDark),
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'إجمالي الفاتورة ${_moneyFmt.format(_num(invoice['GrandTotal']))} جـ',
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.classicText2(isDark),
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                ),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppColors.classicText2(isDark),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _numberField(
    bool isDark, {
    required String label,
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    String? error,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textTheme.labelLarge?.copyWith(
            color: AppColors.classicText2(isDark),
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
          ],
          style: textTheme.bodyLarge?.copyWith(
            color: AppColors.classicText(isDark),
            fontSize: 14.5,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: textTheme.bodyMedium?.copyWith(
              color: AppColors.classicHint(isDark),
            ),
            prefixIcon: Icon(
              icon,
              size: 19,
              color: AppColors.classicText2(isDark),
            ),
            filled: true,
            fillColor: AppColors.classicInner(isDark),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: BorderSide(color: ThemeService().accentColor),
            ),
            errorText: error,
            errorStyle: textTheme.bodySmall?.copyWith(
              color: AppColors.classicError(isDark),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  /// مبلغ العمولة كما سيُحفظ: قيمة الفاتورة × النسبة، بالذهبي
  Widget _commissionPreview(bool isDark) {
    final textTheme = Theme.of(context).textTheme;
    final amount = _commissionAmount;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
          color: AppColors.classicGold(isDark).withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'مبلغ العمولة',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText2(isDark),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            amount == null ? '—' : '${_moneyFmt.format(amount)} جـ',
            style: textTheme.titleMedium?.copyWith(
              color: AppColors.price(isDark),
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  /// زر الحفظ — العنصر الذهبي الممتلئ الوحيد في الشاشة
  Widget _saveButton(bool isDark) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: AppColors.classicGoldGradient(isDark),
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _saving ? null : _save,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 52),
            alignment: Alignment.center,
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppColors.navy,
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.check_rounded,
                        size: 19,
                        color: AppColors.navy,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'حفظ العمولة',
                        style:
                            Theme.of(context).textTheme.labelLarge?.copyWith(
                                  color: AppColors.navy,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// ورقة بحث فواتير البيع — نفس نقطة قائمة الفواتير
/// (GET /api/transactions?type=Sale) ببحث الاسم أو الرقم أو
/// المرجع كما يدعمه الخادم.
class _InvoicePickerSheet extends StatefulWidget {
  const _InvoicePickerSheet();

  @override
  State<_InvoicePickerSheet> createState() => _InvoicePickerSheetState();
}

class _InvoicePickerSheetState extends State<_InvoicePickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  final NumberFormat _moneyFmt = NumberFormat('#,##0.00');
  List<Map<String, dynamic>> _invoices = [];
  bool _loading = true;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  double _num(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

  int _int(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

  String _date(dynamic v) {
    if (v == null) return '—';
    final dt = DateTime.tryParse(v.toString());
    if (dt == null) return v.toString();
    return DateFormat('yyyy/MM/dd').format(dt);
  }

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await InvoiceService.instance.list(
        type: 'Sale',
        filters: {
          'page': 1,
          'limit': 30,
          if (_searchCtrl.text.trim().isNotEmpty)
            'search': _searchCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      setState(() {
        _invoices = ((data['data'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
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

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.74,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                'اختر فاتورة البيع',
                style: textTheme.titleMedium?.copyWith(
                  color: AppColors.classicText(isDark),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _searchCtrl,
                autofocus: true,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                style: textTheme.bodyLarge?.copyWith(
                  color: AppColors.classicText(isDark),
                ),
                decoration: InputDecoration(
                  hintText: 'ابحث باسم العميل أو رقم الفاتورة...',
                  hintStyle: textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicHint(isDark),
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: AppColors.classicText2(isDark),
                  ),
                  suffixIcon: IconButton(
                    icon: Icon(
                      Icons.arrow_forward_rounded,
                      color: AppColors.classicGold(isDark),
                    ),
                    tooltip: 'بحث',
                    onPressed: _search,
                  ),
                  filled: true,
                  fillColor: AppColors.classicInner(isDark),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    borderSide:
                        BorderSide(color: ThemeService().accentColor),
                  ),
                ),
              ),
            ),
            Expanded(child: _body(isDark)),
          ],
        ),
      ),
    );
  }

  Widget _body(bool isDark) {
    if (_loading) {
      return const AppLoading(message: 'جارٍ تحميل الفواتير…');
    }
    if (_error != null) {
      return AppError(message: _error!, onRetry: _search);
    }
    if (_invoices.isEmpty) {
      return const AppEmpty(
        message: 'لا فواتير مطابقة',
        hint: 'جرّب اسم عميل أو رقم فاتورة آخر',
        icon: Icons.receipt_long_rounded,
      );
    }
    final textTheme = Theme.of(context).textTheme;
    return ListView.builder(
      itemCount: _invoices.length,
      itemBuilder: (context, index) {
        final invoice = _invoices[index];
        return ListTile(
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: isDark ? 0.18 : 0.15),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(
                color: AppColors.gold.withValues(alpha: 0.35),
              ),
            ),
            child: Icon(
              Icons.receipt_long_rounded,
              size: 19,
              color: AppColors.classicGold(isDark),
            ),
          ),
          title: Text(
            '${invoice['PartyName'] ?? '—'} — فاتورة #${_int(invoice['TransactionID'])}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodyLarge?.copyWith(
              color: AppColors.classicText(isDark),
              fontWeight: FontWeight.w600,
              fontSize: 14,
            ),
          ),
          subtitle: Text(
            'بتاريخ ${_date(invoice['TransactionDate'])}',
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.classicText2(isDark),
              fontSize: 12,
            ),
          ),
          trailing: Text(
            '${_moneyFmt.format(_num(invoice['GrandTotal']))} جـ',
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.price(isDark),
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
            ),
          ),
          onTap: () => Navigator.pop(context, invoice),
        );
      },
    );
  }
}
