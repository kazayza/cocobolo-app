import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/network/api_client.dart';
import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../services/payment_service.dart';
import '../services/permission_service.dart';
import '../services/theme_service.dart';
import '../widgets/app_drawer.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/design_kit.dart';
import 'invoice/invoice_details_screen.dart';

/// المدفوعات — مطابقة الويب (قائمة بيومى 2026-12-27):
/// قائمة سندات قبض بيع افتراضيًا وتبويب صرف شراء ببوابته، بحث فوري
/// وفلاتر وإحصاءات بنفس النطاق، سجل فاتورة كامل شامل السلفة مميزة،
/// نموذج إضافة/تعديل كامل بشرائح 70/20/10 ومنتقي خزينة ضيق، وسند
/// قبض/صرف بالطباعة والمشاركة. أعلام القدرة من الخادم والفرض خادمي.
class PaymentsScreen extends StatefulWidget {
  final int userId;
  final String username;
  final String initialType;
  final int? transactionId;
  final String? invoiceReference;

  const PaymentsScreen({
    super.key,
    this.userId = 0,
    required this.username,
    this.initialType = 'Sale',
    this.transactionId,
    this.invoiceReference,
  });

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

const _monthNames = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

String _arabicDateTime(dynamic v) {
  if (v == null) return '—';
  final dt = DateTime.tryParse(v.toString());
  if (dt == null) return v.toString();
  final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
  final period = dt.hour < 12 ? 'ص' : 'م';
  final minute = dt.minute.toString().padLeft(2, '0');
  return '${dt.day} ${_monthNames[dt.month - 1]} ${dt.year} • $hour:$minute $period';
}

String _arabicDate(dynamic v) {
  if (v == null) return '—';
  final dt = DateTime.tryParse(v.toString());
  if (dt == null) return v.toString();
  return '${dt.day} ${_monthNames[dt.month - 1]} ${dt.year}';
}

double _numOf(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

class _PaymentsScreenState extends State<PaymentsScreen> {
  final PaymentService _service = PaymentService.instance;
  final PermissionService _perms = PermissionService();
  final TextEditingController _searchCtrl = TextEditingController();
  final _moneyFmt = NumberFormat('#,##0.00');
  Timer? _debounce;
  int _loadSeq = 0;

  String _type = 'Sale';
  int? _transactionId;
  List<dynamic> _items = [];
  Map<String, dynamic> _stats = {};
  Map<String, dynamic>? _partySummary;
  Map<String, dynamic> _capabilities = {};
  List<Map<String, dynamic>> _boxes = [];
  int _totalCount = 0;
  int _page = 1;
  static const int _pageSize = 25;
  bool _loading = true;
  String? _error;
  String? _statsError;

  String _view = 'payments'; // payments | due | promises
  List<dynamic> _dueItems = [];
  List<dynamic> _promiseItems = [];
  int _dueOverdue = 0;
  int _promiseOverdue = 0;
  int _promiseDueToday = 0;
  bool _dueLoading = false;
  bool _promisesLoading = false;
  String? _dueError;
  String? _promisesError;

  String? _method;
  int? _cashBoxId;
  DateTime? _from;
  DateTime? _to;

  bool get _isDark => ThemeService().isDarkMode;
  bool get _isPurchase => _type == 'Purchase';

  bool get _canViewPayments =>
      _perms.isAdmin || _perms.canView(FormNames.payments);

  bool get _canViewPurchaseTab =>
      _capabilities['canViewPurchaseTab'] == true ||
      _perms.isAdmin ||
      _perms.isAccountManagerExact ||
      _perms.isAccountExact;

  bool _cap(String key, bool fallback) =>
      _capabilities.containsKey(key) ? _capabilities[key] == true : fallback;

  bool get _canCreate => _cap(
    _isPurchase ? 'canCreatePurchase' : 'canCreateSale',
    _perms.isAdmin ||
        _perms.canAdd(FormNames.payments) ||
        _perms.isAccountManagerExact ||
        _perms.isAccountExact ||
        (!_isPurchase && _perms.isSales),
  );

  bool _canEditPayment(bool isPurchase) => _cap(
    isPurchase ? 'canEditPurchase' : 'canEditSale',
    _perms.isAdmin ||
        _perms.canEdit(FormNames.payments) ||
        _perms.isAccountManagerExact ||
        _perms.isAccountExact ||
        (!isPurchase && _perms.isSales),
  );

  bool get _canDeletePayment =>
      _cap('canDelete', _perms.isAdmin || _perms.canDelete(FormNames.payments));

  String _money(dynamic v) => _moneyFmt.format(_numOf(v));
  String _dayParam(DateTime? d) =>
      d == null ? '' : DateFormat('yyyy-MM-dd').format(d);

  @override
  void initState() {
    super.initState();
    _transactionId = widget.transactionId;
    _type = widget.initialType == 'Purchase' && _canViewPurchaseTab
        ? 'Purchase'
        : 'Sale';
    if (_canViewPayments) {
      _loadBoxes();
      _load();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBoxes() async {
    try {
      final boxes = await _service.getCashboxes(type: _type);
      if (mounted) setState(() => _boxes = boxes);
    } on ApiException catch (e) {
      if (mounted) _showMsg(e.message);
    } catch (_) {
      if (mounted) _showMsg('تعذر تحميل قائمة الخزائن');
    }
  }

  Future<void> _load() async {
    if (!_canViewPayments) return;
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getPayments(
        type: _type,
        search: _searchCtrl.text,
        from: _from == null ? null : _dayParam(_from),
        to: _to == null ? null : _dayParam(_to),
        method: _method,
        cashBoxId: _cashBoxId,
        transactionId: _transactionId,
        page: _page,
        pageSize: _pageSize,
      );
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _items = (data['items'] as List?) ?? [];
        _totalCount = (data['totalCount'] as num?)?.toInt() ?? _items.length;
        _partySummary = data['partySummary'] is Map
            ? Map<String, dynamic>.from(data['partySummary'] as Map)
            : null;
        if (data['capabilities'] is Map) {
          _capabilities = Map<String, dynamic>.from(
            data['capabilities'] as Map,
          );
        }
        _loading = false;
      });
      // فشل الإحصاءات لا يخفي القائمة
      try {
        final stats = await _service.getStats(
          type: _type,
          search: _searchCtrl.text,
          from: _from == null ? null : _dayParam(_from),
          to: _to == null ? null : _dayParam(_to),
          method: _method,
          cashBoxId: _cashBoxId,
          transactionId: _transactionId,
        );
        if (mounted && seq == _loadSeq) {
          setState(() {
            _stats = stats;
            _statsError = null;
          });
        }
      } on ApiException catch (e) {
        if (mounted && seq == _loadSeq) {
          setState(() => _statsError = e.message);
        }
      } catch (_) {
        if (mounted && seq == _loadSeq) {
          setState(() => _statsError = 'تعذر تحميل الإحصاءات');
        }
      }
    } on ApiException catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = 'فشل الاتصال بالخادم';
        _loading = false;
      });
    }
  }

  void _showMsg(String message) => AppSnackbar.show(context, message);

  void _applyFilters() {
    _page = 1;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.payments),
      backgroundColor: AppColors.background(_isDark),
      appBar: AppBar(
        leading: const AppDrawerMenuButton(),
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'مدفوعات الفواتير',
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800, color: Colors.white),
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _load),
        ],
      ),
      floatingActionButton: _canViewPayments && _canCreate
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'تسجيل دفعة جديدة',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              onPressed: _openAddForm,
            )
          : null,
      body: !_canViewPayments
          ? const Center(
              child: AppEmpty(
                icon: Icons.lock_rounded,
                message: 'لا توجد صلاحية عرض المدفوعات',
                hint: 'يلزم ادعاء عرض المدفوعات أو دور المدير',
              ),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: [
                  _anchorHeader(),
                  const SizedBox(height: 14),
                  _statsStrip(),
                  if (_statsError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'تعذر تحميل الإحصاءات: $_statsError',
                      style: TextStyle(color: AppColors.error, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _typeTabs(),
                  const SizedBox(height: 12),
                  _viewTabs(),
                  if (_transactionId != null) ...[
                    const SizedBox(height: 12),
                    _invoiceFilterBanner(),
                  ],
                  if (_view == 'payments') ...[
                    const SizedBox(height: 12),
                    _filtersCard(),
                    if (_partySummary != null) ...[
                      const SizedBox(height: 12),
                      _partySummaryCard(),
                    ],
                    const SizedBox(height: 12),
                    _listBody(),
                    if (_totalCount > _pageSize) _pager(),
                  ] else if (_view == 'due') ...[
                    const SizedBox(height: 12),
                    _dueBody(),
                  ] else ...[
                    const SizedBox(height: 12),
                    _promisesBody(),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _anchorHeader() {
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
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.payments_rounded,
                color: AppColors.gold,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _isPurchase ? 'سندات صرف الشراء' : 'سندات قبض البيع',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              '${_money(_stats['TotalAmount'])} ج',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: AppColors.gold,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _transactionId != null
                ? 'سجل مدفوعات الفاتورة الكامل شامل السلفة المطبقة — $_totalCount دفعة'
                : 'إجمالي $_totalCount دفعة في النطاق الحالي (باستثناء السلف المطبقة)',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: Colors.white.withValues(alpha: 0.75)),
          ),
        ],
      ),
    );
  }

  Widget _statsStrip() {
    return Row(
      children: [
        Expanded(
          child: AppStatCard(
            label: 'اليوم (${(_stats['TodayCount'] as num?)?.toInt() ?? 0})',
            value: '${_money(_stats['TodayAmount'])} ج',
            color: AppColors.navy,
            icon: Icons.today_rounded,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: AppStatCard(
            label:
                'هذا الشهر (${(_stats['MonthCount'] as num?)?.toInt() ?? 0})',
            value: '${_money(_stats['MonthAmount'])} ج',
            color: AppColors.goldDark,
            icon: Icons.calendar_month_rounded,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: AppStatCard(
            label: 'خزائن في النطاق',
            value: '${(_stats['CashBoxesCount'] as num?)?.toInt() ?? 0}',
            color: AppColors.navy,
            icon: Icons.account_balance_wallet_rounded,
          ),
        ),
      ],
    );
  }

  Widget _typeTabs() {
    if (!_canViewPurchaseTab) return const SizedBox.shrink();
    return Row(
      children: [
        Expanded(child: _tabButton('Sale', 'قبض بيع', Icons.receipt_rounded)),
        const SizedBox(width: 10),
        Expanded(
          child: _tabButton('Purchase', 'صرف شراء', Icons.shopping_bag_rounded),
        ),
      ],
    );
  }

  Widget _tabButton(String type, String label, IconData icon) {
    final selected = _type == type;
    final isDark = _isDark;
    return Material(
      color: selected ? AppColors.navy : AppColors.surface(isDark),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () {
          if (_type == type) return;
          setState(() {
            _type = type;
            _page = 1;
            _transactionId = null;
          });
          _loadBoxes();
          _load();
          if (_view == 'due') _loadDue();
          if (_view == 'promises') _loadPromises();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected
                    ? AppColors.gold
                    : AppColors.textSecondary(isDark),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : AppColors.text(isDark),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _invoiceFilterBanner() {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          const Icon(
            Icons.filter_alt_rounded,
            color: AppColors.goldDark,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'سجل مدفوعات فاتورة ${widget.invoiceReference ?? ''} فقط، شامل السلفة المطبقة مميزة',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          TextButton.icon(
            icon: const Icon(Icons.close_rounded, size: 18),
            label: const Text('إزالة الفلتر'),
            onPressed: () {
              setState(() => _transactionId = null);
              _applyFilters();
            },
          ),
        ],
      ),
    );
  }

  InputDecoration _fieldDeco(String label, {IconData? icon}) {
    return InputDecoration(
      labelText: label,
      prefixIcon: icon == null ? null : Icon(icon),
      filled: true,
      fillColor: AppColors.inputFill(_isDark),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide.none,
      ),
    );
  }

  Widget _filtersCard() {
    final isDark = _isDark;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSectionHeader(
            title: 'البحث والفلاتر',
            icon: Icons.filter_alt_rounded,
            trailing: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: isDark ? AppColors.gold : AppColors.navy,
              ),
              onPressed: () {
                setState(() {
                  _searchCtrl.clear();
                  _method = null;
                  _cashBoxId = null;
                  _from = null;
                  _to = null;
                });
                _applyFilters();
              },
              child: const Text('إعادة تعيين'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchCtrl,
            decoration: _fieldDeco(
              _isPurchase
                  ? 'بحث برقم السند أو الفاتورة أو المورد أو هاتفه أو العميل المرتبط'
                  : 'بحث برقم السند أو الفاتورة أو العميل أو هاتفه',
              icon: Icons.search_rounded,
            ),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(
                const Duration(milliseconds: 500),
                _applyFilters,
              );
            },
            onSubmitted: (_) => _applyFilters(),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _method,
                  isExpanded: true,
                  decoration: _fieldDeco('طريقة الدفع'),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('الكل'),
                    ),
                    ...PaymentService.selectableMethods.map(
                      (m) => DropdownMenuItem<String>(
                        value: m['value'],
                        child: Text(m['label']!),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _method = v);
                    _applyFilters();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: _cashBoxId,
                  isExpanded: true,
                  decoration: _fieldDeco('الخزينة'),
                  items: [
                    const DropdownMenuItem<int>(
                      value: null,
                      child: Text('الكل'),
                    ),
                    ..._boxes.map(
                      (b) => DropdownMenuItem<int>(
                        value: (b['CashBoxID'] as num?)?.toInt(),
                        child: Text(_boxLabel(b)),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _cashBoxId = v);
                    _applyFilters();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _dateButton('من', _from, (d) => _from = d)),
              const SizedBox(width: 12),
              Expanded(child: _dateButton('إلى', _to, (d) => _to = d)),
            ],
          ),
        ],
      ),
    );
  }

  String _boxLabel(Map<String, dynamic> b) {
    final branch = (b['BranchName'] ?? '').toString();
    final name = '${b['CashBoxName'] ?? ''}';
    return branch.isEmpty ? name : '$name — $branch';
  }

  Widget _dateButton(
    String label,
    DateTime? value,
    void Function(DateTime?) assign,
  ) {
    return OutlinedButton.icon(
      icon: const Icon(Icons.date_range_rounded, size: 18),
      label: Flexible(
        child: Text(
          value == null ? '$label: الكل' : '$label: ${_arabicDate(value)}',
          overflow: TextOverflow.ellipsis,
        ),
      ),
      onPressed: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: value ?? DateTime.now(),
          firstDate: DateTime(2020),
          lastDate: DateTime(2100),
        );
        if (picked == null) return;
        setState(() => assign(picked));
        _applyFilters();
      },
    );
  }

  Widget _partySummaryCard() {
    final s = _partySummary!;
    final invoices = (s['invoices'] as List?) ?? [];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AppSectionHeader(
            title: 'ملخص نتائج البحث (كل النتائج)',
            icon: Icons.summarize_rounded,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              StatusBadge(
                label: 'فواتير: ${s['invoiceCount'] ?? 0}',
                color: AppColors.navy,
                small: true,
              ),
              StatusBadge(
                label: 'الإجمالي: ${_money(s['grandTotal'])} ج',
                color: AppColors.goldDark,
                small: true,
              ),
              StatusBadge(
                label: 'المدفوع: ${_money(s['paidAmount'])} ج',
                color: AppColors.success,
                small: true,
              ),
              StatusBadge(
                label: 'المتبقي: ${_money(s['remaining'])} ج',
                color: AppColors.error,
                small: true,
              ),
            ],
          ),
          Builder(
            builder: (_) {
              final first = invoices.isNotEmpty
                  ? Map<String, dynamic>.from(invoices.first as Map)
                  : null;
              final partyId = (first?['PartyID'] as num?)?.toInt();
              if (partyId == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: OutlinedButton.icon(
                  onPressed: () => _sharePartyStatement(partyId),
                  icon: const Icon(Icons.picture_as_pdf_rounded),
                  label: const Text('كشف حساب الطرف PDF'),
                ),
              );
            },
          ),
          if (s['invoicesTruncated'] == true) ...[
            const SizedBox(height: 8),
            const Text(
              'الإجماليات من كل النتائج، والمعروض أحدث 50 فاتورة فقط. ضيّق البحث لعرض الباقي.',
            ),
          ],
          for (final raw in invoices) ...[
            const SizedBox(height: 8),
            Builder(
              builder: (_) {
                final inv = Map<String, dynamic>.from(raw as Map);
                return Row(
                  children: [
                    Expanded(
                      child: Text(
                        'فاتورة ${inv['ReferenceNumber'] ?? '—'} — ${inv['PartyName'] ?? '—'}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Text(
                      '${_money(inv['PaidAmount'])} / ${_money(inv['GrandTotal'])} ج',
                    ),
                    const SizedBox(width: 8),
                    InvoiceStatusBadge(status: '${inv['InvoiceStatus'] ?? ''}'),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _viewTabs() {
    Widget tab(String view, String label, IconData icon, int badge) {
      final selected = _view == view;
      return Expanded(
        child: Material(
          color: selected ? AppColors.gold : AppColors.surface(_isDark),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: () {
              if (_view == view) return;
              setState(() => _view = view);
              if (view == 'due') _loadDue();
              if (view == 'promises') _loadPromises();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: selected ? AppColors.navy : null),
                  const SizedBox(width: 6),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        badge > 0 ? '$label ($badge)' : label,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: selected ? AppColors.navy : null,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tab('payments', 'المدفوعات', Icons.payments_rounded, 0),
        const SizedBox(width: 8),
        tab('due', 'تحصيلات مستحقة', Icons.schedule_rounded, _dueOverdue),
        const SizedBox(width: 8),
        tab(
          'promises',
          'وعود الدفع',
          Icons.event_available_rounded,
          _promiseOverdue + _promiseDueToday,
        ),
      ],
    );
  }

  Future<void> _loadDue() async {
    setState(() {
      _dueLoading = true;
      _dueError = null;
    });
    try {
      final data = await _service.getDueCollections(
        type: _type,
        search: _searchCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _dueItems = (data['items'] as List?) ?? [];
        _dueOverdue = (data['overdueCount'] as num?)?.toInt() ?? 0;
        _dueLoading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _dueError = e.message;
          _dueLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _dueError = 'فشل الاتصال بالخادم';
          _dueLoading = false;
        });
      }
    }
  }

  Future<void> _loadPromises() async {
    setState(() {
      _promisesLoading = true;
      _promisesError = null;
    });
    try {
      final data = await _service.getPromises(type: _type);
      if (!mounted) return;
      setState(() {
        _promiseItems = (data['items'] as List?) ?? [];
        _promiseOverdue = (data['overdueCount'] as num?)?.toInt() ?? 0;
        _promiseDueToday = (data['dueTodayCount'] as num?)?.toInt() ?? 0;
        _promisesLoading = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _promisesError = e.message;
          _promisesLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _promisesError = 'فشل الاتصال بالخادم';
          _promisesLoading = false;
        });
      }
    }
  }

  String _waDigits(String phone) {
    var digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.startsWith('0')) digits = '20${digits.substring(1)}';
    return digits;
  }

  Future<void> _whatsAppReminder(Map<String, dynamic> row) async {
    final phone = '${row['PartyPhone'] ?? ''}'.trim().isNotEmpty
        ? '${row['PartyPhone']}'
        : '${row['PartyPhone2'] ?? ''}';
    final digits = _waDigits(phone);
    if (digits.length < 10) {
      _showMsg('لا يوجد رقم هاتف صالح للطرف');
      return;
    }
    final message = _isPurchase
        ? 'مرحبًا ${row['PartyName'] ?? ''}، بخصوص فاتورة ${row['ReferenceNumber'] ?? ''} المتبقي علينا ${_money(row['Remaining'])} ج، وهنرتب السداد قريبًا إن شاء الله.'
        : 'مرحبًا ${row['PartyName'] ?? ''}، تذكير بالمبلغ المتبقي على فاتورة ${row['ReferenceNumber'] ?? ''}: ${_money(row['Remaining'])} ج. شكرًا لتعاونكم.';
    final uri = Uri.parse(
      'https://wa.me/$digits?text=${Uri.encodeComponent(message)}',
    );
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) _showMsg('تعذر فتح واتساب');
  }

  Widget _dueBody() {
    if (_dueLoading) return const AppLoading();
    if (_dueError != null) {
      return AppEmpty(
        icon: Icons.error_outline_rounded,
        message: _dueError!,
        hint: 'اضغط إعادة المحاولة',
        onRefresh: _loadDue,
        refreshLabel: 'إعادة المحاولة',
      );
    }
    if (_dueItems.isEmpty) {
      return const AppEmpty(
        icon: Icons.task_alt_rounded,
        message: 'لا توجد تحصيلات مستحقة',
        hint: 'كل فواتير هذا النوع مسددة',
      );
    }
    return Column(
      children: [
        for (final raw in _dueItems) ...[
          _dueCard(Map<String, dynamic>.from(raw as Map)),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _dueCard(Map<String, dynamic> row) {
    final overdue = row['IsOverdue'] == true;
    final days = (row['DaysToDue'] as num?)?.toInt();
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${row['PartyName'] ?? '—'}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              StatusBadge(
                label: overdue
                    ? 'متأخرة ${days == null ? '' : '${-days} يوم'}'
                    : (days == null
                          ? 'بلا موعد استحقاق'
                          : days == 0
                          ? 'تستحق اليوم'
                          : 'بعد $days يوم'),
                color: overdue ? AppColors.error : AppColors.goldDark,
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 2,
            children: [
              _infoCell('الفاتورة', '${row['ReferenceNumber'] ?? '—'}'),
              _infoCell('تاريخ الفاتورة', _arabicDate(row['TransactionDate'])),
              _infoCell('الاستحقاق', _arabicDate(row['DueDate'])),
              _infoCell('الإجمالي', '${_money(row['GrandTotal'])} ج'),
              _infoCell('المدفوع', '${_money(row['PaidAmount'])} ج'),
              _infoCell('المتبقي', '${_money(row['Remaining'])} ج'),
              if ('${row['PartyPhone'] ?? ''}'.isNotEmpty)
                _infoCell(
                  'الهاتف',
                  '',
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      '${row['PartyPhone']}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _whatsAppReminder(row),
                  icon: const Icon(Icons.chat_rounded, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('تذكير واتساب'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _canCreate
                      ? () => _openAddFormFor(row)
                      : null,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('تسجيل دفعة'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _canCreate ? () => _addPromise(row) : null,
                  icon: const Icon(Icons.event_available_rounded, size: 18),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('وعد دفع'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openAddFormFor(Map<String, dynamic> row) async {
    final paymentId = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => PaymentFormScreen(
          username: widget.username,
          type: _type,
          preselectedTransactionId: (row['TransactionID'] as num?)?.toInt(),
        ),
      ),
    );
    if (!mounted) return;
    await _load();
    await _loadDue();
    if (paymentId != null && mounted) await _showReceiptById(paymentId);
  }

  Future<void> _addPromise(Map<String, dynamic> row) async {
    final amountCtrl = TextEditingController(
      text: _numOf(row['Remaining']).toStringAsFixed(2),
    );
    final notesCtrl = TextEditingController();
    var date = DateTime.now().add(const Duration(days: 7));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('وعد دفع جديد'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'فاتورة ${row['ReferenceNumber'] ?? ''} — ${row['PartyName'] ?? ''} — المتبقي ${_money(row['Remaining'])} ج',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'مبلغ الوعد *',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_month_rounded),
                title: Text(_arabicDate(date.toIso8601String())),
                trailing: const Icon(Icons.edit_calendar_rounded),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: date,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 730)),
                  );
                  if (picked != null) setDialogState(() => date = picked);
                },
              ),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'ملاحظات',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('تراجع'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ الوعد'),
            ),
          ],
        ),
      ),
    );
    final amount = double.tryParse(amountCtrl.text.trim()) ?? 0;
    final notes = notesCtrl.text.trim();
    amountCtrl.dispose();
    notesCtrl.dispose();
    if (confirmed != true || !mounted) return;
    try {
      await _service.createPromise(
        transactionId: (row['TransactionID'] as num).toInt(),
        promiseDate: DateFormat('yyyy-MM-dd').format(date),
        amount: amount,
        notes: notes,
      );
      if (!mounted) return;
      _showMsg('تم تسجيل وعد الدفع');
      await _loadPromises();
    } on ApiException catch (e) {
      if (mounted) _showMsg(e.message);
    } catch (_) {
      if (mounted) _showMsg('تعذر تسجيل وعد الدفع');
    }
  }

  Widget _promisesBody() {
    if (_promisesLoading) return const AppLoading();
    if (_promisesError != null) {
      return AppEmpty(
        icon: Icons.error_outline_rounded,
        message: _promisesError!,
        hint: 'اضغط إعادة المحاولة',
        onRefresh: _loadPromises,
        refreshLabel: 'إعادة المحاولة',
      );
    }
    if (_promiseItems.isEmpty) {
      return const AppEmpty(
        icon: Icons.event_available_rounded,
        message: 'لا توجد وعود دفع',
        hint: 'سجّل وعدًا من تبويب التحصيلات المستحقة',
      );
    }
    return Column(
      children: [
        if (_promiseOverdue > 0 || _promiseDueToday > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Wrap(
              spacing: 8,
              children: [
                if (_promiseOverdue > 0)
                  StatusBadge(
                    label: 'وعود متأخرة: $_promiseOverdue',
                    color: AppColors.error,
                    small: true,
                  ),
                if (_promiseDueToday > 0)
                  StatusBadge(
                    label: 'تستحق اليوم: $_promiseDueToday',
                    color: AppColors.goldDark,
                    small: true,
                  ),
              ],
            ),
          ),
        for (final raw in _promiseItems) ...[
          _promiseCard(Map<String, dynamic>.from(raw as Map)),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _promiseCard(Map<String, dynamic> row) {
    final status = '${row['Status'] ?? 'Pending'}';
    final overdue = row['IsOverdue'] == true;
    final dueToday = row['IsDueToday'] == true;
    final statusLabel = status == 'Fulfilled'
        ? 'تم الوفاء'
        : status == 'Cancelled'
        ? 'ملغي'
        : overdue
        ? 'متأخر'
        : dueToday
        ? 'يستحق اليوم'
        : 'قائم';
    final statusColor = status == 'Fulfilled'
        ? AppColors.success
        : status == 'Cancelled'
        ? AppColors.textSecondary(_isDark)
        : overdue
        ? AppColors.error
        : AppColors.goldDark;
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${row['PartyName'] ?? '—'}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              StatusBadge(label: statusLabel, color: statusColor, small: true),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 2,
            children: [
              _infoCell('الفاتورة', '${row['ReferenceNumber'] ?? '—'}'),
              _infoCell('تاريخ الوعد', _arabicDate(row['PromiseDate'])),
              _infoCell('مبلغ الوعد', '${_money(row['Amount'])} ج'),
              _infoCell('متبقي الفاتورة', '${_money(row['Remaining'])} ج'),
              _infoCell('سجّله', '${row['CreatedBy'] ?? '—'}'),
              if ('${row['Notes'] ?? ''}'.trim().isNotEmpty)
                _infoCell('ملاحظات', '${row['Notes']}'),
            ],
          ),
          if (status == 'Pending') ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _canCreate
                        ? () => _openAddFormFor(row)
                        : null,
                    icon: const Icon(Icons.payments_rounded, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('تسجيل الدفعة'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _setPromiseStatus(row, 'Fulfilled'),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('تم الوفاء'),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _setPromiseStatus(row, 'Cancelled'),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('إلغاء الوعد'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _setPromiseStatus(
    Map<String, dynamic> row,
    String status,
  ) async {
    try {
      await _service.updatePromise(
        (row['PromiseID'] as num).toInt(),
        status: status,
      );
      if (!mounted) return;
      _showMsg(status == 'Fulfilled' ? 'تم تسجيل الوفاء بالوعد' : 'تم إلغاء الوعد');
      await _loadPromises();
    } on ApiException catch (e) {
      if (mounted) _showMsg(e.message);
    } catch (_) {
      if (mounted) _showMsg('تعذر تحديث وعد الدفع');
    }
  }

  Future<void> _sharePartyStatement(int partyId) async {
    try {
      final data = await _service.getPartyStatement(
        partyId: partyId,
        type: _type,
      );
      final party = Map<String, dynamic>.from(data['party'] as Map);
      final totals = Map<String, dynamic>.from(data['totals'] as Map);
      final invoices = (data['invoices'] as List?) ?? [];
      final payments = (data['payments'] as List?) ?? [];
      final regular = await PdfGoogleFonts.tajawalRegular();
      final bold = await PdfGoogleFonts.tajawalBold();
      final document = pw.Document();
      pw.Widget line(String label, String value) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5),
        child: pw.Row(
          children: [
            pw.SizedBox(
              width: 130,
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
              'كشف حساب ${party['PartyName'] ?? ''}',
              style: pw.TextStyle(font: bold, fontSize: 16),
            ),
            pw.SizedBox(height: 6),
            if ('${party['Phone'] ?? ''}'.isNotEmpty)
              line('الهاتف', '${party['Phone']}'),
            if ('${party['City'] ?? ''}'.isNotEmpty)
              line('المدينة', '${party['City']}'),
            line('عدد الفواتير', '${totals['invoiceCount'] ?? 0}'),
            line('الإجمالي', '${_money(totals['grandTotal'])} ج'),
            line('المدفوع', '${_money(totals['paidAmount'])} ج'),
            line('المتبقي', '${_money(totals['remaining'])} ج'),
            pw.SizedBox(height: 12),
            pw.Text('الفواتير', style: pw.TextStyle(font: bold, fontSize: 13)),
            pw.SizedBox(height: 6),
            for (final raw in invoices)
              line(
                '${(raw as Map)['ReferenceNumber'] ?? '—'}',
                '${_arabicDate((raw as Map)['TransactionDate'])} — إجمالي ${_money((raw as Map)['GrandTotal'])} ج — مدفوع ${_money((raw as Map)['PaidAmount'])} ج — متبقي ${_money((raw as Map)['Remaining'])} ج',
              ),
            pw.SizedBox(height: 12),
            pw.Text('الدفعات', style: pw.TextStyle(font: bold, fontSize: 13)),
            pw.SizedBox(height: 6),
            for (final raw in payments)
              line(
                '${(raw as Map)['ReceiptNumber'] ?? '—'}',
                '${_arabicDate((raw as Map)['PaymentDate'])} — ${_money((raw as Map)['Amount'])} ج — ${(raw as Map)['PaymentMethodAr'] ?? ''} — فاتورة ${(raw as Map)['ReferenceNumber'] ?? ''}',
              ),
          ],
        ),
      );
      final bytes = await document.save();
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/party_statement_$partyId.pdf');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf')],
          subject: 'كشف حساب ${party['PartyName'] ?? ''}',
          text: 'كشف حساب ${party['PartyName'] ?? ''}',
        ),
      );
    } on ApiException catch (e) {
      if (mounted) _showMsg(e.message);
    } catch (_) {
      if (mounted) _showMsg('تعذر إنشاء كشف حساب الطرف');
    }
  }


  Widget _pager() {
    final pages = (_totalCount / _pageSize).ceil();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: _page > 1
                ? () {
                    setState(() => _page--);
                    _load();
                  }
                : null,
          ),
          Text('صفحة $_page من $pages'),
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: _page < pages
                ? () {
                    setState(() => _page++);
                    _load();
                  }
                : null,
          ),
        ],
      ),
    );
  }

  Widget _listBody() {
    if (_loading) return const AppLoading();
    if (_error != null) {
      return AppEmpty(
        icon: Icons.error_outline_rounded,
        message: _error!,
        hint: 'اضغط إعادة المحاولة',
        onRefresh: _load,
        refreshLabel: 'إعادة المحاولة',
      );
    }
    if (_items.isEmpty) {
      return const AppEmpty(
        icon: Icons.payments_rounded,
        message: 'لا توجد مدفوعات',
        hint: 'جرّب تعديل الفلاتر أو تغيير التبويب',
      );
    }
    return Column(
      children: [
        for (int i = 0; i < _items.length; i++) ...[
          _paymentCard(Map<String, dynamic>.from(_items[i] as Map)),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _infoCell(String label, String value, {Widget? child}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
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
          const SizedBox(height: 2),
          child ??
              Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _paymentCard(Map<String, dynamic> row) {
    final isDark = _isDark;
    final isPurchaseRow = row['TransactionType'] == 'Purchase';
    final isAdvance =
        row['IsAdvance'] == true || row['PaymentMethod'] == 'Advance';
    final canEdit = !isAdvance && _canEditPayment(isPurchaseRow);
    final canDelete = !isAdvance && _canDeletePayment;
    final phone = (row['PartyPhone'] ?? '').toString();
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: InkWell(
        onTap: () => _showReceipt(row),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: StatusBadge(
                    label: '${row['ReceiptNumber'] ?? ''}',
                    color: AppColors.goldDark,
                    icon: Icons.receipt_long_rounded,
                    small: true,
                  ),
                ),
                const SizedBox(width: 8),
                if (isAdvance)
                  const StatusBadge(
                    label: 'سلفة مطبقة على الفاتورة',
                    color: AppColors.goldDark,
                    small: true,
                  ),
                const Spacer(),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${_money(row['Amount'])} ج',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: AppColors.text(isDark),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _infoCell(
                    isPurchaseRow ? 'المورد' : 'العميل',
                    '${row['PartyName'] ?? '—'}',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _infoCell(
                    'الفاتورة',
                    '',
                    child: InkWell(
                      onTap: () => _openInvoice(row),
                      child: Text(
                        '${row['InvoiceReferenceNumber'] ?? '—'}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: isDark ? AppColors.gold : AppColors.navy,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _infoCell(
                    'الهاتف',
                    '',
                    child: phone.isEmpty
                        ? const Text(
                            '—',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          )
                        : Row(
                            children: [
                              const Icon(Icons.phone_rounded, size: 15),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    phone,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _infoCell(
                    'التاريخ والوقت',
                    _arabicDateTime(row['PaymentDate']),
                  ),
                ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _infoCell(
                    'إجمالي الفاتورة',
                    '${_money(row['InvoiceGrandTotal'])} ج',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _infoCell(
                    'المدفوع / المتبقي',
                    '${_money(row['InvoicePaidAmount'])} / ${_money(row['InvoiceRemaining'])} ج',
                  ),
                ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _infoCell(
                    'نسبة السداد التراكمية',
                    '${_numOf(row['Percentage']).toStringAsFixed(1)}%',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _infoCell(
                    'الطريقة',
                    row['PaymentMethodAr']?.toString() ??
                        PaymentService.methodLabel(
                          row['PaymentMethod']?.toString(),
                        ),
                  ),
                ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _infoCell('الخزينة', '${row['CashBoxName'] ?? '—'}'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _infoCell('المنشئ', '${row['CreatedBy'] ?? '—'}'),
                ),
              ],
            ),
            if (isPurchaseRow && (row['EmpName'] ?? '').toString().isNotEmpty)
              _infoCell('العميل المرتبط', '${row['EmpName']}'),
            if ((row['Notes'] ?? '').toString().trim().isNotEmpty)
              _infoCell('ملاحظات', '${row['Notes']}'),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.receipt_rounded, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('السند'),
                    ),
                    onPressed: () => _showReceipt(row),
                  ),
                ),
                if (canEdit) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.edit_rounded, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('تعديل'),
                      ),
                      onPressed: () => _openEditForm(row),
                    ),
                  ),
                ],
                if (canDelete) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                      ),
                      icon: const Icon(Icons.delete_rounded, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('إلغاء'),
                      ),
                      onPressed: () => _deletePayment(row),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openInvoice(Map<String, dynamic> row) {
    final id = (row['TransactionID'] as num?)?.toInt();
    if (id == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InvoiceDetailsScreen(
          transactionId: id,
          username: widget.username,
          invoiceType: row['TransactionType'] == 'Purchase'
              ? 'Purchase'
              : 'Sale',
        ),
      ),
    );
  }

  Future<void> _openAddForm() async {
    final paymentId = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) =>
            PaymentFormScreen(username: widget.username, type: _type),
      ),
    );
    if (!mounted) return;
    await _load();
    if (paymentId != null && mounted) {
      await _showReceiptById(paymentId);
    }
  }

  Future<void> _openEditForm(Map<String, dynamic> row) async {
    final paymentId = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => PaymentFormScreen(
          username: widget.username,
          type: row['TransactionType'] == 'Purchase' ? 'Purchase' : 'Sale',
          editing: row,
        ),
      ),
    );
    if (!mounted) return;
    await _load();
    if (paymentId != null && mounted) {
      await _showReceiptById(paymentId);
    }
  }

  Future<void> _deletePayment(Map<String, dynamic> row) async {
    final reasonCtrl = TextEditingController();
    String? reasonError;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('إلغاء الدفعة'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'سيتم حذف دفعة ${_money(row['Amount'])} ج نهائيًا مع حركتها في الخزينة، وإعادة حساب الفاتورة ${row['InvoiceReferenceNumber'] ?? ''}.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                decoration: InputDecoration(
                  labelText: 'سبب الإلغاء *',
                  errorText: reasonError,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('تراجع'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () {
                if (reasonCtrl.text.trim().isEmpty) {
                  setDialogState(() => reasonError = 'سبب الإلغاء مطلوب');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('إلغاء الدفعة'),
            ),
          ],
        ),
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (confirmed != true || !mounted) return;
    try {
      await _service.deletePayment(
        (row['PaymentID'] as num).toInt(),
        reason: reason,
      );
      if (!mounted) return;
      _showMsg('تم إلغاء الدفعة ورد قيمتها للخزينة');
      await _load();
    } on ApiException catch (e) {
      if (mounted) _showMsg(e.message);
    } catch (_) {
      if (mounted) _showMsg('تعذر إلغاء الدفعة');
    }
  }

  Future<void> _showReceipt(Map<String, dynamic> row) =>
      _showReceiptById((row['PaymentID'] as num).toInt());

  Future<void> _showReceiptById(int paymentId) async {
    Map<String, dynamic> receipt;
    try {
      receipt = await _service.getReceipt(paymentId);
    } on ApiException catch (e) {
      if (mounted) _showMsg(e.message);
      return;
    } catch (_) {
      if (mounted) _showMsg('تعذر تحميل السند');
      return;
    }
    if (!mounted) return;
    final payment = Map<String, dynamic>.from(
      (receipt['Payment'] as Map?) ?? {},
    );
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${receipt['ReceiptTypeAr'] ?? 'سند دفعة'}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _receiptLine('الشركة', '${receipt['CompanyName'] ?? 'COCOBOLO'}'),
              if ((receipt['CompanyTaxNumber'] ?? '').toString().isNotEmpty)
                _receiptLine('الرقم الضريبي', '${receipt['CompanyTaxNumber']}'),
              _receiptLine('رقم السند', '${receipt['ReceiptNumber'] ?? ''}'),
              _receiptLine(
                'التاريخ والوقت',
                _arabicDateTime(payment['PaymentDate']),
              ),
              _receiptLine('الطرف', '${payment['PartyName'] ?? '—'}'),
              if ((payment['PartyPhone'] ?? '').toString().isNotEmpty)
                _receiptLine('الهاتف', '${payment['PartyPhone']}'),
              if ((receipt['CustomerCity'] ?? '').toString().isNotEmpty)
                _receiptLine('المدينة', '${receipt['CustomerCity']}'),
              if ((receipt['CustomerEmail'] ?? '').toString().isNotEmpty)
                _receiptLine('البريد', '${receipt['CustomerEmail']}'),
              _receiptLine(
                'الفاتورة',
                '${payment['InvoiceReferenceNumber'] ?? '—'}',
              ),
              _receiptLine(
                'نسبة هذه الدفعة',
                '${_numOf(payment['Percentage']).toStringAsFixed(1)}% من الإجمالي',
              ),
              _receiptLine(
                'إجمالي الفاتورة',
                '${_money(payment['InvoiceGrandTotal'])} ج',
              ),
              _receiptLine(
                'المسدد شاملًا الدفعة',
                '${_money(payment['InvoicePaidAmount'])} ج',
              ),
              _receiptLine(
                'المتبقي',
                '${_money(payment['InvoiceRemaining'])} ج',
              ),
              _receiptLine(
                'طريقة الدفع',
                payment['PaymentMethodAr']?.toString() ??
                    PaymentService.methodLabel(
                      payment['PaymentMethod']?.toString(),
                    ),
              ),
              _receiptLine('الخزينة', '${payment['CashBoxName'] ?? '—'}'),
              _receiptLine('المنشئ', '${payment['CreatedBy'] ?? '—'}'),
              if ((payment['Notes'] ?? '').toString().trim().isNotEmpty)
                _receiptLine('ملاحظات', '${payment['Notes']}'),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  '${_money(payment['Amount'])} ج',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: AppColors.text(_isDark),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${receipt['AmountInWords'] ?? ''}',
                style: TextStyle(color: AppColors.textSecondary(_isDark)),
              ),
              const SizedBox(height: 14),
              const Row(
                children: [
                  Expanded(child: Text('توقيع المستلم: ................')),
                  Expanded(child: Text('توقيع المحاسب: ................')),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إغلاق'),
          ),
          TextButton.icon(
            icon: const Icon(Icons.share_rounded),
            label: const Text('مشاركة'),
            onPressed: () async {
              Navigator.pop(ctx);
              await _shareReceiptPdf(receipt, payment);
            },
          ),
          FilledButton.icon(
            icon: const Icon(Icons.print_rounded),
            label: const Text('طباعة'),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                final bytes = await _receiptPdfBytes(receipt, payment);
                await Printing.layoutPdf(onLayout: (_) async => bytes);
              } catch (_) {
                if (mounted) _showMsg('تعذر تجهيز طباعة السند');
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _receiptLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(color: AppColors.textSecondary(_isDark)),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Future<Uint8List> _receiptPdfBytes(
    Map<String, dynamic> receipt,
    Map<String, dynamic> payment,
  ) async {
    final regular = await PdfGoogleFonts.tajawalRegular();
    final bold = await PdfGoogleFonts.tajawalBold();
    final document = pw.Document();
    pw.Widget line(String label, String value) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 6),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 130,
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
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(26),
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text(
              '${receipt['CompanyName'] ?? 'COCOBOLO'}',
              style: pw.TextStyle(font: bold, fontSize: 16),
            ),
            if ((receipt['CompanyTaxNumber'] ?? '').toString().isNotEmpty)
              pw.Text(
                'الرقم الضريبي: ${receipt['CompanyTaxNumber']}',
                style: pw.TextStyle(font: regular, fontSize: 11),
              ),
            pw.Text(
              '${receipt['ReceiptTypeAr'] ?? ''} — ${receipt['ReceiptNumber'] ?? ''}',
              style: pw.TextStyle(font: bold, fontSize: 13),
            ),
            pw.SizedBox(height: 14),
            line('التاريخ والوقت', _arabicDateTime(payment['PaymentDate'])),
            line('الطرف', '${payment['PartyName'] ?? '—'}'),
            if ((payment['PartyPhone'] ?? '').toString().isNotEmpty)
              line('الهاتف', '${payment['PartyPhone']}'),
            if ((receipt['CustomerCity'] ?? '').toString().isNotEmpty)
              line('المدينة', '${receipt['CustomerCity']}'),
            if ((receipt['CustomerEmail'] ?? '').toString().isNotEmpty)
              line('البريد', '${receipt['CustomerEmail']}'),
            line('الفاتورة', '${payment['InvoiceReferenceNumber'] ?? '—'}'),
            line(
              'نسبة هذه الدفعة',
              '${_numOf(payment['Percentage']).toStringAsFixed(1)}% من الإجمالي',
            ),
            line(
              'إجمالي الفاتورة',
              '${_money(payment['InvoiceGrandTotal'])} ج',
            ),
            line(
              'المسدد شاملًا الدفعة',
              '${_money(payment['InvoicePaidAmount'])} ج',
            ),
            line('المتبقي', '${_money(payment['InvoiceRemaining'])} ج'),
            line(
              'طريقة الدفع',
              payment['PaymentMethodAr']?.toString() ??
                  PaymentService.methodLabel(
                    payment['PaymentMethod']?.toString(),
                  ),
            ),
            line('الخزينة', '${payment['CashBoxName'] ?? '—'}'),
            line('المنشئ', '${payment['CreatedBy'] ?? '—'}'),
            if ((payment['Notes'] ?? '').toString().trim().isNotEmpty)
              line('ملاحظات', '${payment['Notes']}'),
            pw.SizedBox(height: 14),
            pw.Text(
              '${_money(payment['Amount'])} ج',
              style: pw.TextStyle(font: bold, fontSize: 20),
            ),
            pw.Text(
              '${receipt['AmountInWords'] ?? ''}',
              style: pw.TextStyle(font: regular, fontSize: 11),
            ),
            pw.SizedBox(height: 24),
            pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                    'توقيع المستلم: ................',
                    style: pw.TextStyle(font: regular, fontSize: 11),
                  ),
                ),
                pw.Expanded(
                  child: pw.Text(
                    'توقيع المحاسب: ................',
                    style: pw.TextStyle(font: regular, fontSize: 11),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return document.save();
  }

  Future<void> _shareReceiptPdf(
    Map<String, dynamic> receipt,
    Map<String, dynamic> payment,
  ) async {
    try {
      final bytes = await _receiptPdfBytes(receipt, payment);
      final directory = await getApplicationDocumentsDirectory();
      final fileName =
          receipt['ReceiptNumber'] ?? 'payment_${payment['PaymentID']}';
      final file = File('${directory.path}/$fileName.pdf');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf')],
          subject: '${receipt['ReceiptTypeAr'] ?? 'سند دفعة'}',
          text:
              '${receipt['ReceiptTypeAr'] ?? 'سند دفعة'} — ${payment['PartyName'] ?? ''}',
        ),
      );
    } catch (_) {
      if (mounted) _showMsg('تعذر مشاركة السند');
    }
  }
}

/// نموذج تسجيل/تعديل دفعة — شاشة كاملة بلغة تعديل عرض السعر:
/// بحث فاتورة، ملخص، شرائح 70/20/10، دفع سريع، تاريخ ووقت،
/// خزينة من المنتقي الضيق، تحذير تكرار، تأكيد قبل الحفظ.
class PaymentFormScreen extends StatefulWidget {
  final String username;
  final String type;
  final Map<String, dynamic>? editing;
  final int? preselectedTransactionId;

  const PaymentFormScreen({
    super.key,
    required this.username,
    required this.type,
    this.editing,
    this.preselectedTransactionId,
  });

  @override
  State<PaymentFormScreen> createState() => _PaymentFormScreenState();
}

class _PaymentFormScreenState extends State<PaymentFormScreen> {
  final PaymentService _service = PaymentService.instance;
  final _moneyFmt = NumberFormat('#,##0.00');
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();
  Timer? _debounce;
  int _searchSeq = 0;
  int _analysisSeq = 0;

  bool get _isDark => ThemeService().isDarkMode;
  bool get _isPurchase => widget.type == 'Purchase';
  bool get _isEdit => widget.editing != null;

  List<Map<String, dynamic>> _results = [];
  Map<String, dynamic>? _invoice;
  Map<String, dynamic>? _analysis;
  List<Map<String, dynamic>> _boxes = [];
  int? _cashBoxId;
  String _method = 'Cash';
  DateTime _when = DateTime.now();
  bool _loadingBoxes = true;
  bool _searching = false;
  bool _saving = false;
  String? _error;

  String _money(dynamic v) => _moneyFmt.format(_numOf(v));
  double get _amount => double.tryParse(_amountCtrl.text.trim()) ?? 0;
  double get _remaining => _numOf(_analysis?['Remaining']);
  double get _grand => _numOf(_analysis?['GrandTotal']);

  @override
  void initState() {
    super.initState();
    if (_isEdit) {
      final row = widget.editing!;
      _invoice = {
        'TransactionID': row['TransactionID'],
        'ReferenceNumber': row['InvoiceReferenceNumber'],
        'PartyName': row['PartyName'],
        'PartyPhone': row['PartyPhone'],
        'GrandTotal': row['InvoiceGrandTotal'],
        'PaidAmount': row['InvoicePaidAmount'],
      };
      _amountCtrl.text = _numOf(row['Amount']).toStringAsFixed(2);
      _notesCtrl.text = '${row['Notes'] ?? ''}';
      _cashBoxId = (row['CashBoxID'] as num?)?.toInt();
      _method =
          PaymentService.selectableMethods.any(
            (m) => m['value'] == '${row['PaymentMethod'] ?? ''}',
          )
          ? '${row['PaymentMethod']}'
          : 'Cash';
      _when =
          DateTime.tryParse('${row['PaymentDate'] ?? ''}') ?? DateTime.now();
    }
    _loadBoxes();
    if (_invoice != null) {
      _loadAnalysis();
    } else if (widget.preselectedTransactionId != null) {
      _selectInvoice({'TransactionID': widget.preselectedTransactionId});
    } else {
      _searchInvoices('');
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBoxes() async {
    try {
      final boxes = await _service.getCashboxes(type: widget.type);
      if (!mounted) return;
      setState(() {
        _boxes = boxes;
        _loadingBoxes = false;
        // الافتراضية فقط تختار تلقائيًا — لا أول خزينة بصمت
        if (!_isEdit && _cashBoxId == null) {
          for (final b in boxes) {
            if (b['IsDefault'] == true) {
              _cashBoxId = (b['CashBoxID'] as num?)?.toInt();
              break;
            }
          }
        }
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _loadingBoxes = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingBoxes = false;
          _error = 'تعذر تحميل قائمة الخزائن';
        });
      }
    }
  }

  Future<void> _searchInvoices(String query) async {
    final seq = ++_searchSeq;
    setState(() => _searching = true);
    try {
      final results = await _service.searchInvoices(
        type: widget.type,
        search: query,
      );
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _results = results;
        _searching = false;
      });
      if (results.length == 1 && _invoice == null) {
        await _selectInvoice(results.first);
      }
    } on ApiException catch (e) {
      if (mounted && seq == _searchSeq) {
        setState(() {
          _searching = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted && seq == _searchSeq) {
        setState(() {
          _searching = false;
          _error = 'تعذر بحث الفواتير';
        });
      }
    }
  }

  Future<void> _selectInvoice(Map<String, dynamic> invoice) async {
    setState(() => _invoice = invoice);
    await _loadAnalysis();
  }

  Future<void> _loadAnalysis() async {
    final id = (_invoice?['TransactionID'] as num?)?.toInt();
    if (id == null) return;
    final seq = ++_analysisSeq;
    try {
      final data = await _service.getAnalysis(
        id,
        amount: _amount > 0 ? _amount : null,
        excludePaymentId: _isEdit
            ? (widget.editing!['PaymentID'] as num).toInt()
            : null,
        date: DateFormat('yyyy-MM-dd').format(_when),
      );
      if (!mounted || seq != _analysisSeq) return;
      setState(() {
        _analysis = data;
        _error = null;
        if (!_isEdit && _amountCtrl.text.trim().isEmpty) {
          _amountCtrl.text = _remaining.toStringAsFixed(2);
        }
      });
      // تحديث التوزيع بالمبلغ الافتراضي مرة واحدة
      if (_amount > 0 && data['CurrentPaymentAnalysis'] == null) {
        await _loadAnalysis();
      }
    } on ApiException catch (e) {
      if (mounted && seq == _analysisSeq) {
        setState(() => _error = e.message);
      }
    } catch (_) {
      if (mounted && seq == _analysisSeq) {
        setState(() => _error = 'تعذر تحميل تحليل الشرائح');
      }
    }
  }

  void _setAmount(double value) {
    final capped = value > _remaining ? _remaining : value;
    _amountCtrl.text = capped.toStringAsFixed(2);
    _loadAnalysis();
  }

  Future<void> _pickWhen() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_when),
    );
    if (!mounted) return;
    var picked = DateTime(
      date.year,
      date.month,
      date.day,
      time?.hour ?? _when.hour,
      time?.minute ?? _when.minute,
    );
    if (picked.isAfter(DateTime.now())) picked = DateTime.now();
    setState(() => _when = picked);
    _loadAnalysis();
  }

  Future<void> _save() async {
    final id = (_invoice?['TransactionID'] as num?)?.toInt();
    if (id == null) {
      AppSnackbar.show(context, 'اختر الفاتورة أولًا');
      return;
    }
    if (_amount <= 0) {
      AppSnackbar.show(context, 'أدخل مبلغًا أكبر من صفر');
      return;
    }
    if (_amount > _remaining + 0.001) {
      AppSnackbar.show(
        context,
        'المبلغ أكبر من المتبقي (${_money(_remaining)} ج)',
      );
      return;
    }
    if (_cashBoxId == null) {
      AppSnackbar.show(context, 'اختر الخزينة');
      return;
    }
    final duplicate = _analysis?['DuplicateSameDay'];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_isEdit ? 'تأكيد تعديل الدفعة' : 'تأكيد تسجيل الدفعة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_isPurchase ? 'صرف' : 'قبض'} ${_money(_amount)} ج — فاتورة ${_analysis?['ReferenceNumber'] ?? _invoice?['ReferenceNumber'] ?? ''}',
            ),
            const SizedBox(height: 6),
            Text(
              'الطرف: ${_analysis?['PartyName'] ?? _invoice?['PartyName'] ?? '—'}',
            ),
            Text('التاريخ والوقت: ${_arabicDateTime(_when)}'),
            if (duplicate is Map) ...[
              const SizedBox(height: 10),
              Text(
                'تنبيه: توجد دفعة بنفس المبلغ لهذه الفاتورة في اليوم نفسه. المتابعة ممكنة إن لم تكن مكررة.',
                style: TextStyle(color: AppColors.error),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('تراجع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تأكيد الحفظ'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _saving = true);
    try {
      int paymentId;
      if (_isEdit) {
        paymentId = (widget.editing!['PaymentID'] as num).toInt();
        await _service.updatePayment(
          paymentId,
          amount: _amount,
          cashBoxId: _cashBoxId!,
          paymentMethod: _method,
          paymentDate: _when.toIso8601String(),
          notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        );
      } else {
        final result = await _service.createPayment(
          type: widget.type,
          transactionId: id,
          amount: _amount,
          cashBoxId: _cashBoxId!,
          paymentMethod: _method,
          paymentDate: _when.toIso8601String(),
          notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        );
        paymentId = (result['paymentId'] as num?)?.toInt() ?? 0;
      }
      if (!mounted) return;
      AppSnackbar.show(
        context,
        _isEdit ? 'تم تعديل الدفعة بنجاح' : 'تم تسجيل الدفعة بنجاح',
      );
      Navigator.of(context).pop(paymentId == 0 ? null : paymentId);
    } on ApiException catch (e) {
      if (mounted) AppSnackbar.show(context, e.message);
    } catch (_) {
      if (mounted) AppSnackbar.show(context, 'تعذر حفظ الدفعة');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _deco(String label, {IconData? icon, String? helper}) {
    return InputDecoration(
      labelText: label,
      helperText: helper,
      prefixIcon: icon == null ? null : Icon(icon),
      filled: true,
      fillColor: AppColors.inputFill(_isDark),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        borderSide: BorderSide.none,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final analysis = _analysis;
    final tierAnalysis = analysis?['CurrentPaymentAnalysis'];
    final tiers = (analysis?['Tiers'] as List?) ?? [];
    final previous = (analysis?['PreviousPayments'] as List?) ?? [];
    final duplicate = analysis?['DuplicateSameDay'];
    final paidAfter = _numOf(analysis?['PaidBefore']) + _amount;
    final remainingAfter = _grand - paidAfter;
    return Scaffold(
      backgroundColor: AppColors.background(_isDark),
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          _isEdit
              ? 'تعديل دفعة'
              : (_isPurchase ? 'تسجيل دفعة صرف شراء' : 'تسجيل دفعة قبض بيع'),
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w800, color: Colors.white),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          if (_error != null) ...[
            AppCard(
              child: Row(
                children: [
                  Icon(Icons.error_outline_rounded, color: AppColors.error),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_error!)),
                  TextButton(
                    onPressed: () {
                      _loadBoxes();
                      if (_invoice != null) _loadAnalysis();
                    },
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (!_isEdit) ...[
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AppSectionHeader(
                    title: 'اختيار الفاتورة',
                    icon: Icons.receipt_long_rounded,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _searchCtrl,
                    decoration: _deco(
                      _isPurchase
                          ? 'بحث برقم الفاتورة أو المورد أو هاتفه أو العميل المرتبط'
                          : 'بحث برقم الفاتورة أو العميل أو هاتفه',
                      icon: Icons.search_rounded,
                    ),
                    onChanged: (v) {
                      _debounce?.cancel();
                      _debounce = Timer(
                        const Duration(milliseconds: 500),
                        () => _searchInvoices(v),
                      );
                    },
                    onSubmitted: _searchInvoices,
                  ),
                  const SizedBox(height: 10),
                  if (_searching)
                    const AppLoading()
                  else if (_results.isEmpty)
                    const Text('لا توجد فواتير بها متبقٍ مطابقة للبحث')
                  else
                    for (final inv in _results) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          _invoice?['TransactionID'] == inv['TransactionID']
                              ? Icons.check_circle_rounded
                              : Icons.receipt_rounded,
                          color: AppColors.goldDark,
                        ),
                        title: Text(
                          'فاتورة ${inv['ReferenceNumber'] ?? '—'} — ${inv['PartyName'] ?? '—'}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          'المتبقي ${_money(inv['Remaining'])} ج من ${_money(inv['GrandTotal'])} ج'
                          '${(inv['PartyPhone'] ?? '').toString().isNotEmpty ? ' • ${inv['PartyPhone']}' : ''}'
                          '${_isPurchase && (inv['EmpName'] ?? '').toString().isNotEmpty ? ' • العميل المرتبط: ${inv['EmpName']}' : ''}',
                        ),
                        onTap: () => _selectInvoice(inv),
                      ),
                      const Divider(height: 1),
                    ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_invoice != null && analysis != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: AppGradients.identityHeader,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(AppRadius.xl),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'فاتورة ${analysis['ReferenceNumber'] ?? _invoice!['ReferenceNumber'] ?? '—'} — ${analysis['PartyName'] ?? _invoice!['PartyName'] ?? '—'}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'المتبقي ${_money(_remaining)} ج',
                      style: const TextStyle(
                        color: AppColors.gold,
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'الإجمالي ${_money(_grand)} ج • المدفوع ${_money(analysis['PaidBefore'])} ج'
                    ' • رصيد الطرف ${_money(analysis['PartyBalance'])} ج',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                  if (_isPurchase &&
                      (analysis['EmpName'] ?? '').toString().isNotEmpty)
                    Text(
                      'العميل المرتبط: ${analysis['EmpName']}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AppSectionHeader(
                    title: 'بيانات الدفعة',
                    icon: Icons.payments_rounded,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final pct in [70, 20, 10])
                        ActionChip(
                          label: Text('$pct% من الإجمالي'),
                          onPressed: () => _setAmount(_grand * pct / 100),
                        ),
                      ActionChip(
                        label: const Text('المتبقي كاملًا'),
                        onPressed: () => _setAmount(_remaining),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: _deco(
                      'المبلغ *',
                      helper: 'المتبقي: ${_money(_remaining)} ج',
                    ),
                    onChanged: (_) {
                      setState(() {});
                      _debounce?.cancel();
                      _debounce = Timer(
                        const Duration(milliseconds: 600),
                        _loadAnalysis,
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  if (_amount > 0) ...[
                    LinearProgressIndicator(
                      value: _grand == 0
                          ? 0
                          : (paidAfter / _grand).clamp(0, 1).toDouble(),
                      color: AppColors.gold,
                      backgroundColor: AppColors.inputFill(_isDark),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'بعد الدفعة: المسدد ${_money(paidAfter)} ج'
                      ' (${_grand == 0 ? 0 : (paidAfter / _grand * 100).toStringAsFixed(1)}%)'
                      ' • المتبقي ${_money(remainingAfter < 0 ? 0 : remainingAfter)} ج',
                    ),
                  ],
                  if (duplicate is Map) ...[
                    const SizedBox(height: 8),
                    Text(
                      'تنبيه: توجد دفعة بنفس المبلغ لهذه الفاتورة في اليوم نفسه.',
                      style: TextStyle(color: AppColors.error),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _method,
                          isExpanded: true,
                          decoration: _deco('طريقة الدفع *'),
                          items: PaymentService.selectableMethods
                              .map(
                                (m) => DropdownMenuItem<String>(
                                  value: m['value'],
                                  child: Text(m['label']!),
                                ),
                              )
                              .toList(),
                          onChanged: (v) =>
                              setState(() => _method = v ?? 'Cash'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _cashBoxId,
                          isExpanded: true,
                          decoration: _deco('الخزينة *'),
                          items: _boxes
                              .map(
                                (b) => DropdownMenuItem<int>(
                                  value: (b['CashBoxID'] as num?)?.toInt(),
                                  child: Text(
                                    '${b['CashBoxName'] ?? ''}'
                                    '${(b['BranchName'] ?? '').toString().isNotEmpty ? ' — ${b['BranchName']}' : ''}',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _cashBoxId = v),
                        ),
                      ),
                    ],
                  ),
                  if (_loadingBoxes)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('جاري تحميل الخزائن...'),
                    )
                  else if (_boxes.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'لا توجد خزينة نشطة متاحة — راجع إعدادات الخزائن',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.schedule_rounded),
                    label: Flexible(
                      child: Text(
                        'التاريخ والوقت: ${_arabicDateTime(_when)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    onPressed: _pickWhen,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _notesCtrl,
                    decoration: _deco('ملاحظات (اختياري)'),
                    maxLines: 2,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AppSectionHeader(
                    title: 'شرائح السداد 70/20/10',
                    icon: Icons.pie_chart_rounded,
                  ),
                  const SizedBox(height: 10),
                  for (final raw in tiers) ...[
                    Builder(
                      builder: (_) {
                        final tier = Map<String, dynamic>.from(raw as Map);
                        final completion = _numOf(tier['CompletionPercentage']);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${tier['TierName'] ?? ''}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${_money(tier['AmountPaid'])} / ${_money(tier['Amount'])} ج',
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              LinearProgressIndicator(
                                value: (completion / 100)
                                    .clamp(0, 1)
                                    .toDouble(),
                                color: AppColors.gold,
                                backgroundColor: AppColors.inputFill(_isDark),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'المتبقي من الشريحة ${_money(tier['AmountRemaining'])} ج'
                                ' • اكتمال ${completion.toStringAsFixed(1)}%'
                                ' • ${tier['Status'] == 'Paid'
                                    ? 'مكتملة'
                                    : tier['Status'] == 'Partial'
                                    ? 'جزئية'
                                    : 'لم تبدأ'}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary(_isDark),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                  if (tierAnalysis is Map) ...[
                    const Divider(),
                    Text(
                      '${tierAnalysis['Description'] ?? ''}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    for (final raw
                        in (tierAnalysis['Allocations'] as List? ?? []))
                      Builder(
                        builder: (_) {
                          final alloc = Map<String, dynamic>.from(raw as Map);
                          return Text(
                            '${alloc['TierName']}: يوزع ${_money(alloc['AmountAllocated'])} ج — ${alloc['Note'] ?? ''}',
                          );
                        },
                      ),
                  ],
                ],
              ),
            ),
            if (previous.isNotEmpty) ...[
              const SizedBox(height: 12),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppSectionHeader(
                      title: 'الدفعات السابقة',
                      icon: Icons.history_rounded,
                    ),
                    const SizedBox(height: 8),
                    for (final raw in previous) ...[
                      Builder(
                        builder: (_) {
                          final pay = Map<String, dynamic>.from(raw as Map);
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              '${pay['ReceiptNumber'] ?? ''} — ${_money(pay['Amount'])} ج',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '${_arabicDateTime(pay['PaymentDate'])} • ${pay['PaymentMethodAr'] ?? ''}'
                              '${(pay['CashBoxName'] ?? '').toString().isNotEmpty ? ' • ${pay['CashBoxName']}' : ''}'
                              ' • ${pay['CreatedBy'] ?? ''}',
                            ),
                          );
                        },
                      ),
                      const Divider(height: 1),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
      bottomNavigationBar: _invoice == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.navy,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_rounded),
                  label: Text(
                    _isEdit ? 'حفظ التعديل' : 'تسجيل الدفعة',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                  onPressed: _saving ? null : _save,
                ),
              ),
            ),
    );
  }
}
