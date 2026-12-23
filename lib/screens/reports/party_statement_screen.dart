import 'dart:async';
import 'dart:io';

import 'package:excel/excel.dart' as excel;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/party_statement_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/design_kit.dart';
import '../invoice/invoice_details_screen.dart';
import '../manufacturing/manufacturing_common.dart';

/// كشف حساب العملاء والموردين — مرآة شاشة بلازور
/// /reports/party-statement (الشكل النهائي 2026-12-22) بلغة
/// فرع design/tokens: مرساة كحلية بخط ذهبي شعري، بطاقات
/// منظمة على الكريمي، وبلاطات حالة بأعداد حقيقية من الخادم.
/// تبويبا «عملاء/موردون» وعرضا «كشف حساب/تقرير الأرصدة»،
/// بحث فقط بلا اقتراحات عند الفتح أو تبديل التبويب، رصيد جارٍ
/// بعد كل حركة (الموجب «عليه» والسالب «له» والصفر «مسدد»)،
/// ترتيب عرض «بترتيب التاريخ» افتراضيًا أو «تجميع بالفاتورة»
/// مع إعادة حساب الرصيد الجاري على ترتيب العرض، فلاتر مدة
/// وفاتورة تعيد حساب رصيد المعروض، والتصدير والواتساب على
/// حسب الفلتر وترتيب العرض المحددين، والرسوم المحصلة بالخزنة
/// حركة دائنة بشارة «رسوم». البوابة للأدمن ومدير الحسابات
/// والمحاسب بصيغتي دوره فقط، مفروضة خادميًا قبل أي رصيد.
class PartyStatementScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const PartyStatementScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<PartyStatementScreen> createState() => _PartyStatementScreenState();
}

class _PartyStatementScreenState extends State<PartyStatementScreen> {
  final PartyStatementService _service = PartyStatementService();
  final PermissionService _perms = PermissionService();
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;

  String _kind = 'Customer';
  String _view = 'statement';
  DateTime? _from;
  DateTime? _to;
  int? _branchId;
  bool _onlyWithBalance = true;

  List<Map<String, dynamic>> _branches = [];
  List<Map<String, dynamic>> _results = [];
  Map<String, dynamic>? _selected;
  Map<String, dynamic>? _statement;
  List<Map<String, dynamic>> _balances = [];

  String? _ageFilter;
  int? _invoiceFilter;

  /// ترتيب العرض (قرار المالك 2026-12-22): الافتراضي بترتيب
  /// التاريخ، أو تجميع كل فاتورة ودفعاتها ورسومها تحتها.
  bool _groupByInvoice = false;

  bool _busy = false;
  bool _exporting = false;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;
  bool get _allowed => _isDebug || _perms.canViewPartyStatement;
  bool get _isSupplier => _kind == 'Supplier';
  bool get _hasFilter => _ageFilter != null || _invoiceFilter != null;

  static final NumberFormat _moneyFormat =
      NumberFormat('#,##0.00', 'en_US');

  String _money(dynamic v) => _moneyFormat.format(mNum(v));

  String _balanceLabel(double balance) =>
      balance > 0 ? 'عليه' : balance < 0 ? 'له' : 'مسدد';

  /// «1,000.00 عليه» — والصفر «0.00 مسدد» كما في بلازور.
  String _signed(dynamic v) {
    final balance = mNum(v);
    if (balance == 0) return '0.00 مسدد';
    return '${_money(balance.abs())} ${_balanceLabel(balance)}';
  }

  List<Map<String, dynamic>> get _movements =>
      mList(_statement?['movements']);
  List<Map<String, dynamic>> get _invoices => mList(_statement?['invoices']);
  List<Map<String, dynamic>> get _aging => mList(_statement?['aging']);

  /// الحركات بعد فلتري المدة والفاتورة (كما في بلازور).
  List<Map<String, dynamic>> get _filteredMovements {
    var list = _movements;
    if (_invoiceFilter != null) {
      list = list
          .where((m) => mInt(m['transactionId']) == _invoiceFilter)
          .toList();
    }
    if (_ageFilter != null) {
      final bucket = _aging.firstWhere(
        (a) => mStr(a['label']) == _ageFilter,
        orElse: () => <String, dynamic>{},
      );
      final ids = (bucket['invoiceIds'] is List)
          ? (bucket['invoiceIds'] as List).map(mInt).toSet()
          : <int>{};
      list = list
          .where((m) => ids.contains(mInt(m['transactionId'])))
          .toList();
    }
    return list;
  }

  /// سطر ترتيب العرض كما في بلازور حرفيًا.
  String get _viewModeLabel => _groupByInvoice
      ? 'العرض: تجميع بالفاتورة'
      : 'العرض: بترتيب التاريخ';

  /// تجميع الحركات بالفاتورة كما في بلازور: المجموعات بترتيب
  /// تاريخ الفاتورة، وداخل المجموعة الفاتورة أولًا ثم دفعاتها
  /// ورسومها بترتيب التاريخ. الحركة بلا فاتورة (دفعة مقدمة)
  /// مجموعة وحدها في موضعها بالتاريخ.
  List<Map<String, dynamic>> _groupMovementsByInvoice(
    List<Map<String, dynamic>> list,
  ) {
    final groups = <String, List<(int, Map<String, dynamic>)>>{};
    for (var i = 0; i < list.length; i++) {
      final m = list[i];
      final txId = mInt(m['transactionId']);
      final key = txId > 0 ? 'tx$txId' : 'ref${mInt(m['refId'])}';
      groups.putIfAbsent(key, () => []).add((i, m));
    }
    String groupDate(List<(int, Map<String, dynamic>)> items) {
      final invoiceDates = items
          .where((x) => mBool(x.$2['isInvoice']))
          .map((x) => mStr(x.$2['date']))
          .toList()
        ..sort();
      if (invoiceDates.isNotEmpty) return invoiceDates.first;
      final dates = items.map((x) => mStr(x.$2['date'])).toList()..sort();
      return dates.first;
    }

    int groupTx(List<(int, Map<String, dynamic>)> items) => items
        .map((x) => mInt(x.$2['transactionId']) > 0
            ? mInt(x.$2['transactionId'])
            : 0x7fffffffffffffff)
        .reduce((a, b) => a < b ? a : b);
    final orderedGroups = groups.values.toList()
      ..sort((a, b) {
        final byDate = groupDate(a).compareTo(groupDate(b));
        if (byDate != 0) return byDate;
        final byTx = groupTx(a).compareTo(groupTx(b));
        if (byTx != 0) return byTx;
        return a.first.$1.compareTo(b.first.$1);
      });
    return [
      for (final items in orderedGroups)
        ...(items.toList()
              ..sort((a, b) {
                final bySort = mInt(a.$2['sortOrder'])
                    .compareTo(mInt(b.$2['sortOrder']));
                if (bySort != 0) return bySort;
                final byDate =
                    mStr(a.$2['date']).compareTo(mStr(b.$2['date']));
                if (byDate != 0) return byDate;
                final byRef =
                    mInt(a.$2['refId']).compareTo(mInt(b.$2['refId']));
                if (byRef != 0) return byRef;
                return a.$1.compareTo(b.$1);
              }))
            .map((x) => x.$2),
    ];
  }

  /// المعروض بالترتيب المختار: بترتيب التاريخ من الأقدم
  /// للأحدث، أو مجمعًا بالفاتورة. الرصيد الجاري يُعاد حسابه
  /// على ترتيب العرض عند التجميع أو وجود فلتر — من الصفر مع
  /// الفلتر، ومن الرصيد الافتتاحي بلا فلتر — حتى يكون رصيد
  /// المعروض والتصدير والواتساب على حسب المحدد، والختامي
  /// واحد في الوضعين.
  List<Map<String, dynamic>> get _displayMovements {
    final list = _filteredMovements;
    if (!_hasFilter && !_groupByInvoice) return list;
    final ordered =
        _groupByInvoice ? _groupMovementsByInvoice(list) : list;
    var running =
        _hasFilter ? 0.0 : mNum(_statement?['openingBalance']);
    return ordered.map((m) {
      running += mNum(m['debit']) - mNum(m['credit']);
      running = (running * 100).round() / 100;
      return {...m, 'runningBalance': running};
    }).toList();
  }

  double get _filteredDebit =>
      _filteredMovements.fold(0.0, (s, m) => s + mNum(m['debit']));
  double get _filteredCredit =>
      _filteredMovements.fold(0.0, (s, m) => s + mNum(m['credit']));
  double get _displayClosing => !_hasFilter
      ? mNum(_statement?['closingBalance'])
      : _filteredDebit - _filteredCredit;

  String? get _filterLabel {
    if (!_hasFilter || _statement == null) return null;
    final parts = <String>[];
    if (_ageFilter != null) parts.add('فلتر المدة: $_ageFilter');
    if (_invoiceFilter != null) {
      final inv = _invoices.firstWhere(
        (i) => mInt(i['transactionId']) == _invoiceFilter,
        orElse: () => <String, dynamic>{},
      );
      parts.add(
          'فلتر فاتورة: ${mStr(inv['reference'], '$_invoiceFilter')}');
    }
    return parts.join(' — ');
  }

  /// فواتير المعروض بالفلتر (للعدّادات والواتساب والتصدير).
  List<Map<String, dynamic>> get _displayInvoices {
    if (!_hasFilter) return _invoices;
    return _invoices.where((i) {
      if (_invoiceFilter != null &&
          mInt(i['transactionId']) != _invoiceFilter) {
        return false;
      }
      if (_ageFilter != null && mStr(i['ageLabel']) != _ageFilter) {
        return false;
      }
      return true;
    }).toList();
  }

  double get _displayOverdue {
    if (!_hasFilter) return mNum(_statement?['overdue']);
    return _displayInvoices
        .where((i) => !mBool(i['isSettled']) && mStr(i['ageLabel']) != 'حالي')
        .fold(0.0, (s, i) => s + mNum(i['remaining']));
  }

  String get _periodLine {
    final from = _statement?['from'];
    final to = _statement?['to'];
    final period = (from != null || to != null)
        ? 'الفترة: ${from == null ? 'البداية' : mDate(from)} إلى '
            '${to == null ? 'اليوم' : mDate(to)}'
        : 'كل الحركات من أول يوم';
    final label = _filterLabel;
    final line = label == null ? period : '$period — $label';
    return (_hasFilter || _groupByInvoice)
        ? '$line — $_viewModeLabel'
        : line;
  }

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _kind = mStr(snapshot['kind'], _kind);
      _view = mStr(snapshot['view'], _view);
      _branches = mList(snapshot['branches']);
      _statement = snapshot['statement'] == null
          ? null
          : mMap(snapshot['statement']);
      _balances = mList(snapshot['balances']);
      _selected = snapshot['selected'] == null
          ? null
          : mMap(snapshot['selected']);
      _groupByInvoice = mBool(snapshot['groupByInvoice']);
    } else if (_allowed) {
      // بحث فقط: لا اقتراحات عند فتح الشاشة (قرار المالك).
      _loadBranches();
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _showError(Object e) {
    if (!mounted) return;
    AppSnackbar.show(context, e.toString(), type: AppSnackType.error);
  }

  Future<void> _loadBranches() async {
    try {
      final branches = await _service.getBranches();
      if (mounted) setState(() => _branches = branches);
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _setKind(String kind) async {
    if (_kind == kind) return;
    setState(() {
      _kind = kind;
      _selected = null;
      _statement = null;
      _balances = [];
      _results = [];
      _search.clear();
      _ageFilter = null;
      _invoiceFilter = null;
      _error = null;
    });
    if (_view == 'balances') await _loadBalances();
  }

  Future<void> _setView(String view) async {
    if (_view == view) return;
    setState(() => _view = view);
    if (view == 'balances') await _loadBalances();
  }

  void _onSearchChanged(String value) {
    setState(() {});
    if (_view != 'statement' || _isDebug) return;
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() => _results = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), _searchParties);
  }

  Future<void> _searchParties() async {
    if (_isDebug) return;
    if (_view == 'balances') {
      await _loadBalances();
      return;
    }
    final term = _search.text.trim();
    if (term.isEmpty) {
      setState(() => _results = []);
      return;
    }
    try {
      final results =
          await _service.searchParties(kind: _kind, search: term);
      if (mounted) setState(() => _results = results);
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _selectParty(Map<String, dynamic> party) async {
    setState(() => _selected = party);
    await _loadStatement();
  }

  Future<void> _loadStatement() async {
    final selected = _selected;
    if (selected == null || _isDebug) return;
    setState(() {
      _busy = true;
      _error = null;
      _ageFilter = null;
      _invoiceFilter = null;
    });
    try {
      final statement = await _service.getStatement(
        kind: _kind,
        partyId: mInt(selected['partyId']),
        from: _from,
        to: _to,
        branchId: _branchId,
      );
      if (!mounted) return;
      setState(() {
        _statement = statement;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _busy = false;
      });
    }
  }

  Future<void> _loadBalances() async {
    if (_isDebug) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final balances = await _service.getBalances(
        kind: _kind,
        search: _search.text.trim(),
        branchId: _branchId,
        onlyWithBalance: _onlyWithBalance,
      );
      if (!mounted) return;
      setState(() {
        _balances = balances;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _busy = false;
      });
    }
  }

  Future<void> _refresh() async {
    if (_view == 'balances') {
      await _loadBalances();
    } else if (_selected != null) {
      await _loadStatement();
    }
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = (isFrom ? _from : _to) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: isFrom ? 'من تاريخ' : 'إلى تاريخ',
      cancelText: 'تراجع',
      confirmText: 'اختيار',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _from = picked;
      } else {
        _to = picked;
      }
    });
  }

  void _openInvoice(int transactionId, {required bool purchase}) {
    if (transactionId <= 0) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => InvoiceDetailsScreen(
          transactionId: transactionId,
          username: widget.username,
          invoiceType: purchase ? 'Purchase' : 'Sale',
        ),
      ),
    );
  }

  // ═══ واتساب: ملخص نصي جاهز كما في بلازور حرفيًا ═══
  String? get _whatsAppLink {
    final statement = _statement;
    if (statement == null) return null;
    var digits = mStr(statement['phone']).replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10) return null;
    if (digits.startsWith('00')) {
      digits = digits.substring(2);
    } else if (digits.startsWith('0')) {
      digits = '2$digits';
    }
    final closing = _displayClosing;
    final balanceText = closing > 0
        ? 'الرصيد المستحق عليكم: ${_money(closing)} جنيه'
        : closing < 0
            ? 'رصيدكم لدينا: ${_money(-closing)} جنيه'
            : 'لا يوجد رصيد مستحق';
    final invoices = _displayInvoices;
    final open = invoices.where((i) => !mBool(i['isSettled'])).length;
    final settled = invoices.where((i) => mBool(i['isSettled'])).length;
    final shown = _displayMovements;
    final lastMovement = !_hasFilter
        ? statement['lastMovementDate']
        : (shown.isEmpty
            ? null
            : (shown.map((m) => mStr(m['date'])).toList()..sort()).last);
    final lines = <String>[
      'كشف حساب ${mStr(statement['partyName'])}',
      balanceText,
      if (_filterLabel != null) _filterLabel!,
      if (_hasFilter || _groupByInvoice) _viewModeLabel,
      'عدد الفواتير: ${invoices.length} (مفتوحة $open، مسددة $settled)',
      if (_displayOverdue > 0)
        'منه متأخر: ${_money(_displayOverdue)} جنيه',
      if (lastMovement != null) 'آخر حركة: ${mDate(lastMovement)}',
      'يسعدنا خدمتكم دائمًا.',
    ];
    return 'https://wa.me/$digits?text=${Uri.encodeComponent(lines.join('\n'))}';
  }

  Future<void> _openWhatsApp() async {
    final link = _whatsAppLink;
    if (link == null) return;
    final uri = Uri.parse(link);
    final launched =
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      AppSnackbar.show(context, 'تعذر فتح واتساب',
          type: AppSnackType.error);
    }
  }

  // ═══ تصدير Excel ومشاركته — نفس أعمدة بلازور ═══
  Future<void> _shareWorkbook(
    excel.Excel workbook,
    String fileName,
    String text,
  ) async {
    final bytes = workbook.save();
    if (bytes == null) throw StateError('تعذر إنشاء ملف Excel');
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(
            file.path,
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        text: text,
      ),
    );
  }

  Future<void> _exportStatementExcel() async {
    final statement = _statement;
    if (statement == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final workbook = excel.Excel.createExcel();
      final sheet = workbook['كشف حساب'];
      workbook.delete('Sheet1');
      final invoices = _displayInvoices;
      final open = invoices.where((i) => !mBool(i['isSettled'])).length;
      final settled =
          invoices.where((i) => mBool(i['isSettled'])).length;
      sheet.appendRow([
        excel.TextCellValue(
            'كشف حساب ${_isSupplier ? 'مورد' : 'عميل'}: ${mStr(statement['partyName'])}'),
      ]);
      sheet.appendRow([excel.TextCellValue(_periodLine)]);
      sheet.appendRow([
        excel.TextCellValue(
            'الفواتير: ${invoices.length} (مفتوحة $open، مسددة $settled) — '
            'الحركات المعروضة: ${_displayMovements.length}'),
      ]);
      sheet.appendRow([
        for (final h in [
          'التاريخ',
          'البيان',
          'المرجع',
          'مدين',
          'دائن',
          'الرصيد',
          'اتجاهه',
          'ملاحظات',
        ])
          excel.TextCellValue(h),
      ]);

      void row(
        String date,
        String kind,
        String reference,
        double debit,
        double credit,
        double balance,
        String notes,
      ) {
        sheet.appendRow([
          excel.TextCellValue(date),
          excel.TextCellValue(kind),
          excel.TextCellValue(reference),
          if (debit != 0)
            excel.DoubleCellValue(debit)
          else
            excel.TextCellValue(''),
          if (credit != 0)
            excel.DoubleCellValue(credit)
          else
            excel.TextCellValue(''),
          excel.DoubleCellValue(balance),
          excel.TextCellValue(_balanceLabel(balance)),
          excel.TextCellValue(notes),
        ]);
      }

      if (!_hasFilter) {
        final opening = mNum(statement['openingBalance']);
        row(
          statement['from'] == null ? '' : mDate(statement['from']),
          'رصيد افتتاحي',
          '',
          opening > 0 ? opening : 0,
          opening < 0 ? -opening : 0,
          opening,
          '',
        );
      }
      for (final m in _displayMovements) {
        row(
          mDate(m['date']),
          mStr(m['kind']),
          mStr(m['reference']),
          mNum(m['debit']),
          mNum(m['credit']),
          mNum(m['runningBalance']),
          mStr(m['notes']),
        );
      }
      sheet.appendRow([
        excel.TextCellValue(''),
        excel.TextCellValue(''),
        excel.TextCellValue('الإجمالي'),
        excel.DoubleCellValue(_filteredDebit),
        excel.DoubleCellValue(_filteredCredit),
        excel.DoubleCellValue(_displayClosing),
        excel.TextCellValue(_balanceLabel(_displayClosing)),
        excel.TextCellValue(''),
      ]);
      await _shareWorkbook(
        workbook,
        'كشف-حساب-${mStr(statement['partyName'])}.xlsx',
        'كشف حساب ${mStr(statement['partyName'])}',
      );
      if (mounted) {
        AppSnackbar.show(context, 'تم تجهيز ملف Excel بنجاح',
            type: AppSnackType.success);
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.show(context, 'تعذر التصدير: $e',
            type: AppSnackType.error);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportBalancesExcel() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final workbook = excel.Excel.createExcel();
      final sheet = workbook['الأرصدة'];
      workbook.delete('Sheet1');
      sheet.appendRow([
        excel.TextCellValue(_isSupplier ? 'أرصدة الموردين' : 'أرصدة العملاء'),
      ]);
      sheet.appendRow([excel.TextCellValue('')]);
      sheet.appendRow([
        for (final h in [
          'الاسم',
          'الهاتف',
          'الرصيد',
          'اتجاهه',
          'المتأخر',
          'آخر حركة',
        ])
          excel.TextCellValue(h),
      ]);
      for (final r in _balances) {
        sheet.appendRow([
          excel.TextCellValue(mStr(r['name'])),
          excel.TextCellValue(mStr(r['phone'])),
          excel.DoubleCellValue(mNum(r['balance'])),
          excel.TextCellValue(_balanceLabel(mNum(r['balance']))),
          excel.DoubleCellValue(mNum(r['overdue'])),
          excel.TextCellValue(
              r['lastMovementDate'] == null ? '' : mDate(r['lastMovementDate'])),
        ]);
      }
      sheet.appendRow([
        excel.TextCellValue('الإجمالي'),
        excel.TextCellValue(''),
        excel.DoubleCellValue(
            _balances.fold(0.0, (s, r) => s + mNum(r['balance']))),
        excel.TextCellValue(''),
        excel.DoubleCellValue(
            _balances.fold(0.0, (s, r) => s + mNum(r['overdue']))),
        excel.TextCellValue(''),
      ]);
      await _shareWorkbook(
        workbook,
        _isSupplier ? 'أرصدة-الموردين.xlsx' : 'أرصدة-العملاء.xlsx',
        _isSupplier ? 'أرصدة الموردين' : 'أرصدة العملاء',
      );
      if (mounted) {
        AppSnackbar.show(context, 'تم تجهيز ملف Excel بنجاح',
            type: AppSnackType.success);
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.show(context, 'تعذر التصدير: $e',
            type: AppSnackType.error);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.reportCustomerBalance),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'كشف حساب العملاء والموردين',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _busy ? null : _refresh,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.classicGold(isDark),
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            mAnchor(
              context,
              icon: Icons.account_balance_wallet_rounded,
              title: 'كشف حساب العملاء والموردين',
              subtitle:
                  'الرصيد الجاري بعد كل حركة، وتقرير الأرصدة، والتصدير، وملخص الواتساب.',
              trailing: (_statement != null && _view == 'statement')
                  ? _headerStats(isDark)
                  : null,
            ),
            const SizedBox(height: 14),
            if (!_allowed)
              _lockedCard(isDark)
            else ...[
              _filtersCard(isDark),
              const SizedBox(height: 14),
              if (_busy)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: AppLoading(message: 'جارٍ التحميل…'),
                )
              else if (_error != null)
                AppError(message: _error!, onRetry: _refresh)
              else if (_view == 'statement' && _statement != null)
                _statementCard(isDark)
              else if (_view == 'balances')
                _balancesCard(isDark)
              else
                _searchHintCard(isDark),
            ],
          ],
        ),
      ),
    );
  }

  Widget _headerStats(bool isDark) {
    Widget stat(String label, String value) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
                color: AppColors.gold.withValues(alpha: 0.45)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.classicText(true)
                          .withValues(alpha: 0.8),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              Text(
                value,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: AppColors.goldLight,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                    ),
              ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        stat(_hasFilter ? 'رصيد المعروض' : 'الرصيد الختامي',
            _signed(_displayClosing)),
        const SizedBox(height: 6),
        stat('المتأخر', _money(_displayOverdue)),
      ],
    );
  }

  Widget _card(bool isDark, Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.classicBorder(isDark)),
        ),
        child: child,
      );

  Widget _lockedCard(bool isDark) => _card(
        isDark,
        Column(
          children: [
            Icon(Icons.lock_rounded,
                size: 44, color: AppColors.classicGold(isDark)),
            const SizedBox(height: 10),
            Text(
              'غير مصرح',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              'كشف الحساب للأدمن ومدير الحسابات والمحاسب فقط.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText2(isDark),
                    height: 1.6,
                  ),
            ),
          ],
        ),
      );

  Widget _searchHintCard(bool isDark) => _card(
        isDark,
        Column(
          children: [
            Icon(Icons.receipt_long_rounded,
                size: 44, color: AppColors.classicGold(isDark)),
            const SizedBox(height: 10),
            Text(
              _isSupplier
                  ? 'ابحث عن المورد بالاسم أو الهاتف لعرض كشف حسابه.'
                  : 'ابحث عن العميل بالاسم أو الهاتف لعرض كشف حسابه.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText2(isDark),
                    height: 1.6,
                  ),
            ),
          ],
        ),
      );

  Widget _filtersCard(bool isDark) {
    return _card(
      isDark,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MSegmented(
            options: const [
              ('Customer', 'عملاء', Icons.people_rounded),
              ('Supplier', 'موردون', Icons.storefront_rounded),
            ],
            value: _kind,
            onChanged: _setKind,
          ),
          const SizedBox(height: 10),
          MSegmented(
            options: const [
              ('statement', 'كشف حساب', Icons.receipt_long_rounded),
              ('balances', 'تقرير الأرصدة', Icons.balance_rounded),
            ],
            value: _view,
            onChanged: _setView,
          ),
          const SizedBox(height: 14),
          MSearchBar(
            controller: _search,
            hint: 'اكتب الاسم أو رقم الهاتف',
            onSearch: _searchParties,
            onChanged: _onSearchChanged,
          ),
          const SizedBox(height: 6),
          Text(
            _isSupplier
                ? 'بحث المورد بالاسم أو الهاتف'
                : 'بحث العميل بالاسم أو الهاتف',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
          ),
          if (_view == 'statement' && _results.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final party in _results)
                  _resultChip(isDark, party),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _dateField(
                  isDark,
                  label: 'من تاريخ',
                  value: _from,
                  onTap: () => _pickDate(isFrom: true),
                  onClear: () => setState(() => _from = null),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _dateField(
                  isDark,
                  label: 'إلى تاريخ',
                  value: _to,
                  onTap: () => _pickDate(isFrom: false),
                  onClear: () => setState(() => _to = null),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _branchField(isDark),
          const SizedBox(height: 14),
          if (_view == 'statement')
            _goldButton(
              isDark,
              label: 'عرض الكشف',
              icon: Icons.receipt_long_rounded,
              onTap: (_selected == null || _busy) ? null : _loadStatement,
            )
          else
            Row(
              children: [
                Expanded(
                  child: MChip(
                    label: 'عليه رصيد فقط',
                    active: _onlyWithBalance,
                    icon: Icons.filter_alt_rounded,
                    onTap: () {
                      setState(
                          () => _onlyWithBalance = !_onlyWithBalance);
                      _loadBalances();
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _goldButton(
                    isDark,
                    label: 'تحديث',
                    icon: Icons.refresh_rounded,
                    onTap: _busy ? null : _loadBalances,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _resultChip(bool isDark, Map<String, dynamic> party) {
    final active = mInt(_selected?['partyId']) == mInt(party['partyId']);
    final gold = AppColors.classicGold(isDark);
    return Semantics(
      button: true,
      selected: active,
      label: mStr(party['name']),
      child: GestureDetector(
        onTap: () => _selectParty(party),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? gold.withValues(alpha: isDark ? 0.16 : 0.12)
                : AppColors.classicInner(isDark),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: active
                  ? gold.withValues(alpha: 0.6)
                  : AppColors.classicBorder(isDark),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mStr(party['name']),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: AppColors.classicText(isDark),
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              Text(
                mStr(party['phone'], '—'),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AppColors.classicText2(isDark),
                      fontSize: 11.5,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fieldShell(
    bool isDark, {
    required String label,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: AppColors.classicText2(isDark),
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 6),
        Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppColors.classicInner(isDark),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: AppColors.classicBorder(isDark)),
          ),
          child: child,
        ),
      ],
    );
  }

  Widget _dateField(
    bool isDark, {
    required String label,
    required DateTime? value,
    required VoidCallback onTap,
    required VoidCallback onClear,
  }) {
    return _fieldShell(
      isDark,
      label: label,
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                alignment: Alignment.centerRight,
                child: Text(
                  value == null ? 'yyyy/MM/dd' : mDate(value),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: value == null
                            ? AppColors.classicHint(isDark)
                            : AppColors.classicText(isDark),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ),
          ),
          if (value != null)
            IconButton(
              tooltip: 'مسح التاريخ',
              constraints:
                  const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: const Icon(Icons.close_rounded, size: 18),
              color: AppColors.classicText2(isDark),
              onPressed: onClear,
            )
          else
            Icon(Icons.calendar_month_rounded,
                size: 19, color: AppColors.classicGold(isDark)),
        ],
      ),
    );
  }

  Widget _branchField(bool isDark) {
    return _fieldShell(
      isDark,
      label: 'الفرع',
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int?>(
          value: _branchId,
          isExpanded: true,
          dropdownColor: AppColors.classicCard(isDark),
          icon: Icon(Icons.keyboard_arrow_down_rounded,
              color: AppColors.classicGold(isDark)),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText(isDark),
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
          items: [
            const DropdownMenuItem<int?>(
              value: null,
              child: Text('كل الفروع'),
            ),
            for (final branch in _branches)
              DropdownMenuItem<int?>(
                value: mInt(branch['branchId']),
                child: Text(mStr(branch['name'])),
              ),
          ],
          onChanged: (value) => setState(() => _branchId = value),
        ),
      ),
    );
  }

  /// الإجراء الرئيس الذهبي الممتلئ الوحيد في الشاشة.
  Widget _goldButton(
    bool isDark, {
    required String label,
    required IconData icon,
    required VoidCallback? onTap,
  }) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: enabled
            ? AppColors.gold
            : AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            alignment: Alignment.center,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 19,
                  color: enabled
                      ? AppColors.navy
                      : AppColors.classicHint(isDark),
                ),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: enabled
                            ? AppColors.navy
                            : AppColors.classicHint(isDark),
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionButton(
    bool isDark, {
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: AppColors.classicCard(isDark),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: color.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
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

  Widget _tile(
    bool isDark, {
    required String label,
    required String value,
    bool main = false,
    Color? valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: main
            ? AppColors.classicGold(isDark)
                .withValues(alpha: isDark ? 0.14 : 0.10)
            : AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
          color: main
              ? AppColors.classicGold(isDark).withValues(alpha: 0.6)
              : AppColors.classicBorder(isDark),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value,
              maxLines: 1,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: valueColor ?? AppColors.classicText(isDark),
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statementCard(bool isDark) {
    final statement = _statement!;
    final invoices = _invoices;
    final open = invoices.where((i) => !mBool(i['isSettled'])).length;
    final settled = invoices.where((i) => mBool(i['isSettled'])).length;
    final shown = _displayMovements;
    return _card(
      isDark,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            mStr(statement['partyName']),
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.classicText(isDark),
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
          ),
          const SizedBox(height: 3),
          Text(
            '${mStr(statement['phone'], '—')} — $_periodLine',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 12,
                  height: 1.5,
                ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _actionButton(
                isDark,
                label: _exporting ? 'جارٍ التجهيز…' : 'Excel',
                icon: Icons.table_view_rounded,
                color: AppColors.classicGold(isDark),
                onTap: _exporting ? null : _exportStatementExcel,
              ),
              if (_whatsAppLink != null)
                _actionButton(
                  isDark,
                  label: 'واتساب',
                  icon: Icons.chat_rounded,
                  color: AppColors.classicSuccess(isDark),
                  onTap: _openWhatsApp,
                ),
            ],
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.55,
            children: [
              _tile(isDark,
                  label: 'الرصيد الافتتاحي',
                  value: _signed(statement['openingBalance'])),
              _tile(isDark,
                  label: 'إجمالي مدين',
                  value: _money(statement['totalDebit'])),
              _tile(isDark,
                  label: 'إجمالي دائن',
                  value: _money(statement['totalCredit'])),
              _tile(isDark,
                  label: 'الرصيد الختامي',
                  value: _signed(statement['closingBalance']),
                  main: true),
              _tile(isDark,
                  label: 'المتأخر',
                  value: _money(statement['overdue']),
                  valueColor: mNum(statement['overdue']) > 0
                      ? AppColors.classicError(isDark)
                      : null),
              _tile(isDark,
                  label: 'آخر حركة',
                  value: statement['lastMovementDate'] == null
                      ? '—'
                      : mDate(statement['lastMovementDate'])),
            ],
          ),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.35,
            children: [
              _countTile(isDark, 'إجمالي الفواتير', '${invoices.length}'),
              _countTile(isDark, 'فواتير مفتوحة', '$open'),
              _countTile(isDark, 'فواتير مسددة', '$settled'),
              _countTile(isDark, 'الحركات المعروضة',
                  '${shown.length} من ${_movements.length}'),
            ],
          ),
          const SizedBox(height: 12),
          _viewFilterPanel(isDark),
          const SizedBox(height: 14),
          if (!_hasFilter) _openingRow(isDark, statement),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Text(
                _hasFilter
                    ? 'لا حركات مطابقة للفلتر المحدد.'
                    : 'لا حركات في الفترة المختارة.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicText2(isDark),
                    ),
              ),
            )
          else
            for (var i = 0; i < shown.length; i++)
              _movementRow(
                isDark,
                shown[i],
                groupEnd: _groupByInvoice &&
                    (i == shown.length - 1 ||
                        mInt(shown[i + 1]['transactionId']) !=
                            mInt(shown[i]['transactionId'])),
              ),
          const SizedBox(height: 10),
          _totalsRow(isDark, shown.length),
        ],
      ),
    );
  }

  /// لوحة «عرض الحركات والتصفية» كما في بلازور: أعمار الفواتير
  /// مرشحات مدة، وترتيب العرض، وفلتر الفاتورة، وحالة الفلتر.
  Widget _viewFilterPanel(bool isDark) {
    final gold = AppColors.classicGold(isDark);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.filter_alt_rounded, size: 19, color: gold),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'عرض الحركات والتصفية',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'اضغط كارت مدة للتصفية بها، واضغطه ثانية للإلغاء. '
            'التصدير والواتساب على حسب المعروض.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  height: 1.55,
                ),
          ),
          const SizedBox(height: 12),
          // أعمار الفواتير: كل بلاطة مرشح مدة بضغطة، وثانية للإلغاء
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final bucket in _aging) _ageTile(isDark, bucket),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'ترتيب العرض',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 6),
          MSegmented(
            options: const [
              ('chronological', 'بترتيب التاريخ',
                  Icons.calendar_month_rounded),
              ('grouped', 'تجميع بالفاتورة',
                  Icons.receipt_long_rounded),
            ],
            value: _groupByInvoice ? 'grouped' : 'chronological',
            onChanged: (value) =>
                setState(() => _groupByInvoice = value == 'grouped'),
          ),
          const SizedBox(height: 12),
          _invoiceFilterField(isDark),
          const SizedBox(height: 10),
          if (_hasFilter)
            _filterChip(isDark)
          else
            Text(
              'لا فلتر محدد — يعرض الكشف كاملًا '
              '${_groupByInvoice ? 'مجمعًا بالفاتورة' : 'بترتيب التاريخ'}.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    height: 1.55,
                  ),
            ),
        ],
      ),
    );
  }

  Widget _countTile(bool isDark, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
          color: AppColors.classicGold(isDark).withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.classicGold(isDark),
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ageTile(bool isDark, Map<String, dynamic> bucket) {
    final label = mStr(bucket['label']);
    final amount = mNum(bucket['amount']);
    final active = _ageFilter == label;
    final late = label != 'حالي' && amount > 0;
    final gold = AppColors.classicGold(isDark);
    return Semantics(
      button: true,
      selected: active,
      label: '$label: ${_money(amount)}، ${mInt(bucket['count'])} فاتورة',
      child: GestureDetector(
        onTap: () =>
            setState(() => _ageFilter = active ? null : label),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          constraints: const BoxConstraints(minHeight: 64, minWidth: 104),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? gold.withValues(alpha: isDark ? 0.16 : 0.12)
                : AppColors.classicCard(isDark),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: active
                  ? gold.withValues(alpha: 0.65)
                  : AppColors.classicBorder(isDark),
              width: active ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: AppColors.classicText2(isDark),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                _money(amount),
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: late
                          ? AppColors.classicError(isDark)
                          : AppColors.classicText(isDark),
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
              ),
              Text(
                '${mInt(bucket['count'])} فاتورة',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.classicText2(isDark),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _invoiceOptionLabel(Map<String, dynamic> inv) {
    final mirror = mBool(inv['isMirror']) ? ' (مرآة)' : '';
    final state = mBool(inv['isSettled'])
        ? 'مسددة'
        : 'متبقي ${_money(inv['remaining'])} — ${mStr(inv['ageLabel'])}';
    return '${mStr(inv['reference'], '—')}$mirror — '
        '${mDate(inv['date'])} — $state';
  }

  Widget _invoiceFilterField(bool isDark) {
    final selected = _invoiceFilter == null
        ? null
        : _invoices.firstWhere(
            (i) => mInt(i['transactionId']) == _invoiceFilter,
            orElse: () => <String, dynamic>{},
          );
    return _fieldShell(
      isDark,
      label: 'فلتر فاتورة',
      child: GestureDetector(
        onTap: _pickInvoiceFilter,
        behavior: HitTestBehavior.opaque,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          alignment: Alignment.centerRight,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  selected == null || selected.isEmpty
                      ? 'كل الفواتير'
                      : _invoiceOptionLabel(selected),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: selected == null
                            ? AppColors.classicHint(isDark)
                            : AppColors.classicText(isDark),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              Icon(Icons.keyboard_arrow_down_rounded,
                  color: AppColors.classicGold(isDark)),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickInvoiceFilter() async {
    final isDark = _isDark;
    final picked = await showModalBottomSheet<int?>(
      context: context,
      backgroundColor: AppColors.classicCard(isDark),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          children: [
            Text(
              'فلتر فاتورة',
              style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w900,
                  ),
            ),
            const SizedBox(height: 10),
            ListTile(
              minTileHeight: 52,
              leading: Icon(Icons.receipt_long_rounded,
                  color: AppColors.classicGold(isDark)),
              title: const Text('كل الفواتير'),
              trailing: _invoiceFilter == null
                  ? Icon(Icons.check_rounded,
                      color: AppColors.classicGold(isDark))
                  : null,
              onTap: () => Navigator.pop(sheetContext, -1),
            ),
            for (final inv in _invoices)
              ListTile(
                minTileHeight: 52,
                leading: Icon(
                  mBool(inv['isSettled'])
                      ? Icons.check_circle_rounded
                      : Icons.receipt_rounded,
                  color: mBool(inv['isSettled'])
                      ? AppColors.classicSuccess(isDark)
                      : AppColors.classicGold(isDark),
                ),
                title: Text(_invoiceOptionLabel(inv)),
                trailing: _invoiceFilter == mInt(inv['transactionId'])
                    ? Icon(Icons.check_rounded,
                        color: AppColors.classicGold(isDark))
                    : null,
                onTap: () =>
                    Navigator.pop(sheetContext, mInt(inv['transactionId'])),
              ),
          ],
        ),
      ),
    );
    if (!mounted || picked == null) return;
    setState(() => _invoiceFilter = picked < 0 ? null : picked);
  }

  Widget _filterChip(bool isDark) {
    final gold = AppColors.classicGold(isDark);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: gold.withValues(alpha: isDark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: gold.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.filter_alt_rounded, size: 18, color: gold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${_filterLabel ?? ''} — إجمالي المعروض مدين '
              '${_money(_filteredDebit)} / دائن ${_money(_filteredCredit)} / '
              'الرصيد ${_signed(_displayClosing)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    height: 1.55,
                  ),
            ),
          ),
          TextButton(
            onPressed: () => setState(() {
              _ageFilter = null;
              _invoiceFilter = null;
            }),
            child: Text(
              'إلغاء كل الفلاتر',
              style: TextStyle(
                color: AppColors.classicError(isDark),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _badgeText(Map<String, dynamic> m) {
    final kind = mStr(m['kind']);
    if (mBool(m['isInvoice'])) {
      return kind.startsWith('مرتجع') ? 'مرتجع' : 'فاتورة';
    }
    if (kind.startsWith('دفعة مقدمة')) return 'مقدمة';
    // الرسوم المحصلة بالخزنة شارتها «رسوم» كما في بلازور.
    return (mBool(m['isCharge']) || kind.endsWith('محصلة'))
        ? 'رسوم'
        : 'دفعة';
  }

  Widget _openingRow(bool isDark, Map<String, dynamic> statement) {
    final opening = mNum(statement['openingBalance']);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.classicGold(isDark)
            .withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
            color: AppColors.classicGold(isDark).withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          StatusBadge(
            label: 'افتتاحي',
            color: AppColors.classicGold(isDark),
            small: true,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'رصيد افتتاحي'
              '${statement['from'] == null ? '' : ' — ${mDate(statement['from'])}'}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
          Text(
            _signed(opening),
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: AppColors.classicText(isDark),
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                ),
          ),
        ],
      ),
    );
  }

  Widget _movementRow(
    bool isDark,
    Map<String, dynamic> m, {
    required bool groupEnd,
  }) {
    final isInvoice = mBool(m['isInvoice']);
    final debit = mNum(m['debit']);
    final credit = mNum(m['credit']);
    final transactionId = mInt(m['transactionId']);
    final linkedId = mInt(m['linkedTransactionId']);
    final gold = AppColors.classicGold(isDark);
    return Container(
      margin: EdgeInsets.only(bottom: groupEnd ? 10 : 6),
      decoration: BoxDecoration(
        color: isInvoice
            ? gold.withValues(alpha: isDark ? 0.10 : 0.07)
            : AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(
          color: groupEnd
              ? gold.withValues(alpha: 0.5)
              : AppColors.classicBorder(isDark),
          width: groupEnd ? 1.4 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: transactionId > 0
              ? () => _openInvoice(transactionId, purchase: _isSupplier)
              : null,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                12, 10, (isInvoice || !_groupByInvoice) ? 12 : 22, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusBadge(
                      label: _badgeText(m),
                      color: isInvoice
                          ? AppColors.gold
                          : _badgeText(m) == 'رسوم'
                              ? gold
                              : AppColors.classicSuccess(isDark),
                      filled: isInvoice,
                      small: true,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        mStr(m['kind']),
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(
                              color: AppColors.classicText(isDark),
                              fontSize: 13.5,
                              fontWeight: isInvoice
                                  ? FontWeight.w900
                                  : FontWeight.w700,
                              height: 1.45,
                            ),
                      ),
                    ),
                    Text(
                      mDate(m['date']),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: AppColors.classicText2(isDark),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ],
                ),
                if (mStr(m['reference']).isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    mStr(m['reference']),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.classicText2(isDark),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ],
                if (linkedId > 0)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () =>
                          _openInvoice(linkedId, purchase: false),
                      icon: const Icon(Icons.link_rounded, size: 16),
                      label: Text(
                          'فاتورة العميل ${mStr(m['linkedInvoiceReference'])}'),
                      style: TextButton.styleFrom(
                        foregroundColor: gold,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 2),
                        minimumSize: const Size(44, 44),
                        textStyle: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _amountCell(
                          isDark, 'مدين', debit == 0 ? '—' : _money(debit)),
                    ),
                    Expanded(
                      child: _amountCell(isDark, 'دائن',
                          credit == 0 ? '—' : _money(credit)),
                    ),
                    Expanded(
                      flex: 2,
                      child: _amountCell(
                        isDark,
                        'الرصيد',
                        _signed(m['runningBalance']),
                        strong: true,
                      ),
                    ),
                  ],
                ),
                if (mStr(m['notes']).isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    mStr(m['notes']),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.classicText2(isDark),
                          fontSize: 11.5,
                          height: 1.5,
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

  Widget _amountCell(
    bool isDark,
    String label,
    String value, {
    bool strong = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.classicText2(isDark),
                fontSize: 10,
                fontWeight: FontWeight.w800,
              ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(
            value,
            maxLines: 1,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText(isDark),
                  fontSize: strong ? 13.5 : 12.5,
                  fontWeight: strong ? FontWeight.w900 : FontWeight.w700,
                ),
          ),
        ),
      ],
    );
  }

  Widget _totalsRow(bool isDark, int shownCount) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(
              _hasFilter ? 'إجمالي المعروض ($shownCount حركة)' : 'الإجمالي',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                  ),
            ),
          ),
          Expanded(
              child: _amountCell(isDark, 'مدين', _money(_filteredDebit),
                  strong: true)),
          Expanded(
              child: _amountCell(isDark, 'دائن', _money(_filteredCredit),
                  strong: true)),
          Expanded(
            flex: 2,
            child: _amountCell(isDark, 'الرصيد', _signed(_displayClosing),
                strong: true),
          ),
        ],
      ),
    );
  }

  Widget _balancesCard(bool isDark) {
    final totalBalance =
        _balances.fold(0.0, (s, r) => s + mNum(r['balance']));
    final totalOverdue =
        _balances.fold(0.0, (s, r) => s + mNum(r['overdue']));
    return _card(
      isDark,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _isSupplier ? 'أرصدة الموردين' : 'أرصدة العملاء',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.classicText(isDark),
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
          ),
          const SizedBox(height: 3),
          Text(
            '${_balances.length} طرف — إجمالي الرصيد '
            '${_signed(totalBalance)} — المتأخر ${_money(totalOverdue)}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 12,
                  height: 1.55,
                ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: _actionButton(
              isDark,
              label: _exporting ? 'جارٍ التجهيز…' : 'Excel',
              icon: Icons.table_view_rounded,
              color: AppColors.classicGold(isDark),
              onTap: _exporting ? null : _exportBalancesExcel,
            ),
          ),
          const SizedBox(height: 14),
          if (_balances.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Text(
                'لا أرصدة مطابقة.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicText2(isDark),
                    ),
              ),
            )
          else
            for (final row in _balances) _balanceRow(isDark, row),
        ],
      ),
    );
  }

  Widget _balanceRow(bool isDark, Map<String, dynamic> row) {
    final overdue = mNum(row['overdue']);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () async {
            setState(() {
              _view = 'statement';
              _selected = {
                'partyId': mInt(row['partyId']),
                'name': mStr(row['name']),
                'phone': row['phone'],
              };
            });
            await _loadStatement();
          },
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        mStr(row['name']),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(
                              color: AppColors.classicText(isDark),
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                    ),
                    Text(
                      _signed(row['balance']),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: AppColors.classicText(isDark),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        mStr(row['phone'], '—'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.classicText2(isDark),
                              fontSize: 11.5,
                            ),
                      ),
                    ),
                    Text(
                      'المتأخر: ${overdue == 0 ? '—' : _money(overdue)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: overdue > 0
                                ? AppColors.classicError(isDark)
                                : AppColors.classicText2(isDark),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'آخر حركة: '
                      '${row['lastMovementDate'] == null ? '—' : mDate(row['lastMovementDate'])}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.classicText2(isDark),
                            fontSize: 11.5,
                          ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
