import 'dart:async';
import '../widgets/app_snackbar.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../widgets/design_kit.dart';
import '../services/delivery_service.dart';
import '../services/theme_service.dart';
import '../widgets/app_states.dart';
import '../widgets/record_delivery_dialog.dart';
import 'delivery_details_screen.dart';
import 'purchase_receipts_screen.dart';

import '../widgets/app_drawer.dart';
class DeliveryTrackingScreen extends StatefulWidget {
  final int userId;
  final String username;

  const DeliveryTrackingScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<DeliveryTrackingScreen> createState() => _DeliveryTrackingScreenState();
}

class _DeliveryTrackingScreenState extends State<DeliveryTrackingScreen> {
  final DeliveryService _service = DeliveryService();
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _employees = <Map<String, dynamic>>[];
  Map<String, dynamic> _stats = <String, dynamic>{};
  Map<String, dynamic> _capabilities = <String, dynamic>{};
  bool _loading = true;
  bool _loadingMore = false;
  bool _busy = false;
  bool _exporting = false;
  String? _error;
  String _status = 'overdue';
  String _dateType = 'due';
  String _debt = 'all';
  DateTime? _from;
  DateTime? _to;
  int _page = 1;
  bool _hasMore = false;
  Timer? _debounce;

  bool get _isDark => ThemeService().isDarkMode;
  bool _can(String name) => _capabilities[name] == true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Map<String, dynamic> _map(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  int _int(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }

  double _num(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse('${value ?? ''}') ?? 0;
  }

  Future<void> _load({bool append = false}) async {
    if (append) {
      if (!_hasMore || _loadingMore) return;
      setState(() => _loadingMore = true);
    } else {
      setState(() {
        _loading = true;
        _error = null;
        _page = 1;
      });
    }
    try {
      final data = await _service.getDeliveries(
        status: _status,
        search: _searchController.text.trim().isEmpty
            ? null
            : _searchController.text.trim(),
        dateFrom: _from,
        dateTo: _to,
        dateFilterType: _dateType,
        debt: _debt,
        page: append ? _page + 1 : 1,
      );
      final incoming = ((data['rows'] as List?) ?? const [])
          .map<Map<String, dynamic>>(_map)
          .toList();
      final pagination = _map(data['pagination']);
      if (!mounted) return;
      setState(() {
        if (append) {
          _rows.addAll(incoming);
          _page++;
        } else {
          _rows = incoming;
          _page = _int(pagination['page']).clamp(1, 999999).toInt();
        }
        _stats = _map(data['stats']);
        _capabilities = _map(data['capabilities']);
        _hasMore = pagination['hasMore'] == true;
        _loading = false;
        _loadingMore = false;
      });
      if (_can('canEditFull') && _employees.isEmpty) {
        try {
          _employees = await _service.getEmployees();
          if (mounted) setState(() {});
        } catch (_) {}
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _error = error.toString();
      });
    }
  }

  void _searchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _load);
  }

  Future<void> _confirm(Map<String, dynamic> row) async {
    // Item 4 (Pkg0): no amount figure is printed in this flow for any
    // user — the coverage banner inside the record dialog is the only
    // money surface, and the server nulls its figures for users without
    // amount permission (Blazor state-only text rule).
    final id = _int(row['TransactionID']);
    if (row['HasPendingPermissionRequest'] == true &&
        !_can('canOverrideRemaining')) {
      // Keep the dialog openable: the record dialog itself shows the
      // pending state and the coverage gate; do not block here.
    }
    Map<String, dynamic> details;
    try {
      details = await _service.getDelivery(id);
    } catch (error) {
      if (mounted) _message(error.toString(), error: true);
      return;
    }
    if (!mounted) return;
    final products = ((details['Products'] as List?) ?? const [])
        .map<Map<String, dynamic>>(_map)
        .toList();
    final saved = await showRecordDeliveryDialog(
      context,
      transactionId: id,
      products: products,
      employees: _employees,
      canSeeAmounts: _can('canSeeAmounts'),
      canEditFull: _can('canEditFull'),
      canOverrideRemaining: _can('canOverrideRemaining'),
      permissionGranted:
          details['LastPermissionAction'] == 'DeliveryPermissionGranted',
      initialEmployeeId: row['DeliveryEmployeeId'] is num
          ? (row['DeliveryEmployeeId'] as num).toInt()
          : null,
    );
    if (saved && mounted) await _load();
  }

  Future<void> _requestPermission(int id) async {
    await _run(() => _service.requestPermission(id));
  }

  Future<void> _grantPermission(Map<String, dynamic> row) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('منح إذن التسليم',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text(
          'السماح بتسليم ${row['ReferenceNumber'] ?? '#${row['TransactionID']}'} رغم وجود مبلغ متبقٍ؟',
          style: TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
            ),
            child: const Text('منح الإذن'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await _run(() => _service.grantPermission(_int(row['TransactionID'])));
    }
  }

  Future<void> _run(Future<Map<String, dynamic>> Function() action) async {
    setState(() => _busy = true);
    try {
      final result = await action();
      if (!mounted) return;
      _message('${result['message'] ?? 'تمت العملية بنجاح'}');
      await _load();
    } catch (error) {
      if (mounted) _message(error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDate(bool from) async {
    final date = await showDatePicker(
      context: context,
      initialDate: (from ? _from : _to) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (date == null) return;
    setState(() {
      if (from) {
        _from = date;
      } else {
        _to = date;
      }
    });
    await _load();
  }

  Future<void> _call(String? phone) async {
    if (phone == null || phone.trim().isEmpty) return;
    await launchUrl(Uri.parse('tel:${phone.trim()}'));
  }

  Future<void> _whatsapp(String? phone) async {
    if (phone == null || phone.trim().isEmpty) return;
    var value = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (value.startsWith('0')) value = '2$value';
    await launchUrl(Uri.parse('https://wa.me/$value'),
        mode: LaunchMode.externalApplication);
  }

  Future<void> _exportDailySheet() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final rows = await _service.getDailySheet(
        dateFrom: _from,
        dateTo: _to,
        search: _searchController.text.trim(),
      );
      final regularData =
          await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
      final boldData = await rootBundle.load('assets/fonts/Cairo-Bold.ttf');
      final regular = pw.Font.ttf(regularData);
      final bold = pw.Font.ttf(boldData);
      final document = pw.Document();
      document.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(24),
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        header: (_) => pw.Column(children: [
          pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('كشف التسليمات غير المسلّمة',
                    style: pw.TextStyle(
                        font: bold,
                        fontSize: 18,
                        color: const PdfColor.fromInt(0xFF13273F))),
                pw.Text(DateFormat('d MMMM yyyy • h:mm a', 'ar').format(DateTime.now()),
                    style: pw.TextStyle(font: regular, fontSize: 8)),
              ]),
          pw.Divider(color: const PdfColor.fromInt(0xFFDBBF74), thickness: 1.5),
        ]),
        build: (_) => [
          pw.TableHelper.fromTextArray(
            headers: [
              '#',
              'الفاتورة',
              'العميل',
              'الهاتف',
              'العنوان',
              'موعد التسليم',
              'البنود المستحقة',
              'الحالة',
              'المندوب'
            ],
            data: rows.asMap().entries.map((entry) {
              final row = entry.value;
              return [
                '${entry.key + 1}',
                '${row['ReferenceNumber'] ?? '#${row['TransactionID']}'}',
                '${row['PartyName'] ?? ''}',
                '${row['Phone'] ?? '—'}',
                '${row['Address'] ?? '—'}',
                _date(row['DueDate']),
                '${row['DueLinesSummary'] ?? ''}',
                _statusLabel('${row['DeliveryStatus'] ?? ''}'),
                '${row['DeliveryEmployeeName'] ?? '—'}',
              ];
            }).toList(),
            headerStyle:
                pw.TextStyle(font: bold, fontSize: 7, color: PdfColors.white),
            headerDecoration:
                const pw.BoxDecoration(color: PdfColor.fromInt(0xFF13273F)),
            cellStyle: pw.TextStyle(font: regular, fontSize: 6.5),
            cellAlignment: pw.Alignment.centerRight,
          ),
        ],
        footer: (_) => pw.Center(
          child: pw.Text('كشف تشغيلي بدون مبالغ مالية',
              style: pw.TextStyle(
                  font: regular, fontSize: 7, color: PdfColors.grey600)),
        ),
      ));
      final directory = await getApplicationDocumentsDirectory();
      final file = File(
          '${directory.path}/Delivery_Sheet_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.pdf');
      await file.writeAsBytes(await document.save(), flush: true);
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        text: 'كشف التسليمات غير المسلّمة',
      ));
    } catch (error) {
      if (mounted) _message('تعذر إنشاء الكشف: $error', error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _message(String text, {bool error = false}) {
    AppSnackbar.show(context, text, type: AppSnackbar.typeFor(error ? AppColors.error : AppColors.success), backgroundColor: error ? AppColors.error : AppColors.success);
  }

  bool get _largeFont => MediaQuery.textScalerOf(context).scale(10) > 12;

  InputDecoration _inputDecoration(
    String label,
    IconData icon, {
    String? hint,
  }) {
    return InputDecoration(
      labelText: label.isEmpty ? null : label,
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
    );
  }

  String get _statusFilterLabel => switch (_status) {
        'overdue' => 'متأخر',
        'today' => 'اليوم',
        'soon' => 'قريب',
        'delivered' => 'تم التسليم',
        _ => 'الكل',
      };

  dynamic get _statusFilterCount => switch (_status) {
        'overdue' => _stats['Overdue'],
        'today' => _stats['Today'],
        'soon' => _stats['Soon'],
        'delivered' => _stats['Delivered'],
        _ => _stats['TotalCount'],
      };

  Widget _goldCapsule(String label) {
    return Container(
      margin: const EdgeInsets.symmetric(
        vertical: AppSpacing.sm + 2,
        horizontal: AppSpacing.sm,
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
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w900,
            color: AppColors.navy,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: 'frmInvoiceDeliveryStatus'),
      backgroundColor: _isDark ? AppPalette.navyInk : AppPalette.slate100,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        leading: const AppDrawerMenuButton(),
        title: Row(
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.2),
                borderRadius: AppRadius.all(AppRadius.xs),
              ),
              child: const Icon(
                Icons.local_shipping_rounded,
                color: AppColors.gold,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'متابعة التسليمات',
                      maxLines: 1,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  Text(
                    'مركز التسليم',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: Colors.white70),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          _goldCapsule(_statusFilterLabel),
          if (_can('canViewPurchaseReceipts'))
            IconButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PurchaseReceiptsScreen(
                    userId: widget.userId,
                    username: widget.username,
                  ),
                ),
              ),
              icon: const Icon(Icons.inventory_rounded),
              tooltip: 'استلامات الشراء',
            ),
          if (_can('canPrint'))
            IconButton(
              onPressed: _exporting ? null : _exportDailySheet,
              icon: const Icon(Icons.picture_as_pdf_rounded),
              tooltip: 'كشف التسليمات',
            ),
          IconButton(
            onPressed: _busy ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
          ),
        ],
      ),
      body: Stack(children: [
        if (_loading)
          const AppLoading(message: 'جاري تحميل التسليمات')
        else if (_error != null)
          AppError(message: _error!, onRetry: _load)
        else
          RefreshIndicator(
            onRefresh: _load,
            child: CustomScrollView(slivers: [
              SliverToBoxAdapter(child: _hero()),
              SliverToBoxAdapter(child: _filters()),
              if (_rows.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: AppEmpty(
                    message: 'لا توجد تسليمات مطابقة',
                    hint: 'غيّر الفلاتر أو حدّث البيانات',
                    icon: Icons.local_shipping_outlined,
                    onRefresh: _load,
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    2,
                    AppSpacing.lg,
                    AppSpacing.xxl,
                  ),
                  sliver: SliverList.builder(
                    itemCount: _expandedRows().length + (_hasMore ? 1 : 0),
                    itemBuilder: (_, index) {
                      if (index == _expandedRows().length) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: _loadingMore
                                ? const CircularProgressIndicator()
                                : FilledButton.icon(
                                    onPressed: () => _load(append: true),
                                    icon:
                                        const Icon(Icons.expand_more_rounded),
                                    label: const Text(
                                      'تحميل المزيد',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13,
                                      ),
                                    ),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.gold,
                                      foregroundColor: AppColors.navy,
                                      minimumSize: const Size(180, 48),
                                      shape: RoundedRectangleBorder(
                                        borderRadius:
                                            AppRadius.all(AppRadius.lg),
                                      ),
                                    ),
                                  ),
                          ),
                        );
                      }
                      return _displayCard(_expandedRows()[index]);
                    },
                  ),
                ),
            ]),
          ),
        if (_busy || _exporting)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.28),
              child: const Center(child: CircularProgressIndicator()),
            ),
          ),
      ]),
    );
  }

  Widget _hero() {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'المواعيد، التحصيل، الأذونات، وتأكيد التسليم',
                      style: TextStyle(fontSize: 11.5, color: Colors.white70),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'تسليمات $_statusFilterLabel',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: AppColors.gold,
                        height: 1.15,
                      ),
                    ),
                    Text(
                      '${_int(_statusFilterCount)} تسليمة',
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
                      _can('canSeeAmounts')
                          ? _money(_stats['TotalRemaining'])
                          : '${_int(_stats['WithRemainingCount'])}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                    Text(
                      _can('canSeeAmounts')
                          ? 'المبلغ المتبقي'
                          : 'عليها مديونية',
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.gold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _stat('الكل', _stats['TotalCount'], Icons.list_alt_rounded,
                  'all'),
              _stat('متأخر', _stats['Overdue'], Icons.warning_rounded,
                  'overdue'),
              _stat('اليوم', _stats['Today'], Icons.today_rounded, 'today'),
              _stat('قريب', _stats['Soon'], Icons.schedule_rounded, 'soon'),
              _stat('تم التسليم', _stats['Delivered'],
                  Icons.check_circle_rounded, 'delivered'),
            ]),
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final pillWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  if (_can('canSeeAmounts')) ...[
                    SizedBox(
                      width: pillWidth,
                      child: _glassPill(
                        icon: Icons.receipt_long_rounded,
                        label: 'الإجمالي',
                        value: _money(_stats['TotalGrandTotal']),
                      ),
                    ),
                    SizedBox(
                      width: pillWidth,
                      child: _glassPill(
                        icon: Icons.payments_outlined,
                        label: 'المدفوع',
                        value: _money(_stats['TotalPaidAmount']),
                        isHighlighted: true,
                      ),
                    ),
                    SizedBox(
                      width: pillWidth,
                      child: _glassPill(
                        icon: Icons.hourglass_top_rounded,
                        label: 'المتبقي',
                        value: _money(_stats['TotalRemaining']),
                      ),
                    ),
                  ] else
                    SizedBox(
                      width: pillWidth,
                      child: _glassPill(
                        icon: Icons.lock_outline_rounded,
                        label: 'الفواتير التي عليها مديونية',
                        value: '${_int(_stats['WithRemainingCount'])}',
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

  Widget _stat(String label, dynamic value, IconData icon, String status) {
    final selected = _status == status;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: InkWell(
        onTap: () {
          setState(() => _status = status);
          _load();
        },
        borderRadius: AppRadius.all(AppRadius.md),
        child: Container(
          width: 104,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.navy
                : Colors.white.withValues(alpha: 0.07),
            borderRadius: AppRadius.all(AppRadius.md),
            border: Border.all(
              color: selected
                  ? AppColors.gold
                  : Colors.white.withValues(alpha: 0.12),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(children: [
            Icon(icon, color: AppColors.gold, size: 20),
            const SizedBox(height: 4),
            Text(
              '${_int(value)}',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
            ),
            if (selected) ...[
              const SizedBox(height: 4),
              const Icon(
                Icons.check_circle_rounded,
                size: 16,
                color: AppColors.gold,
              ),
            ],
          ]),
        ),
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

  Widget _filters() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: AppCard(
        color: _isDark ? AppPalette.slate800 : Colors.white,
        padding: const EdgeInsets.all(AppSpacing.lg),
        radius: AppRadius.xxl,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppSectionHeader(
              title: 'بحث وفلاتر التسليم',
              icon: Icons.filter_alt_rounded,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _searchController,
              onChanged: _searchChanged,
              decoration: _inputDecoration(
                '',
                Icons.search_rounded,
                hint: 'العميل، الهاتف، أو رقم الفاتورة',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _dateType,
                  decoration: _inputDecoration(
                      'نوع التاريخ', Icons.event_rounded),
                  items: const [
                    DropdownMenuItem(value: 'due', child: Text('موعد التسليم')),
                    DropdownMenuItem(
                        value: 'invoice', child: Text('تاريخ الفاتورة')),
                    DropdownMenuItem(
                        value: 'delivered', child: Text('تاريخ التسليم')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _dateType = value);
                    _load();
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _debt,
                  decoration: _inputDecoration(
                      'التحصيل', Icons.payments_outlined),
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('الكل')),
                    DropdownMenuItem(
                        value: 'remaining', child: Text('عليها متبقي')),
                    DropdownMenuItem(value: 'settled', child: Text('مسددة')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _debt = value);
                    _load();
                  },
                ),
              ),
            ]),
            const SizedBox(height: AppSpacing.sm),
            Row(children: [
              Expanded(child: _dateButton('من', _from, () => _pickDate(true))),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: _dateButton('إلى', _to, () => _pickDate(false))),
              if (_from != null || _to != null) ...[
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      setState(() {
                        _from = null;
                        _to = null;
                      });
                      _load();
                    },
                    icon: const Icon(Icons.filter_alt_off_rounded, size: 17),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('مسح التواريخ', maxLines: 1),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.all(AppRadius.md),
                        side: BorderSide(color: AppColors.divider(_isDark)),
                      ),
                    ),
                  ),
                ),
              ],
            ]),
          ],
        ),
      ),
    );
  }

  Widget _dateButton(String label, DateTime? date, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.all(AppRadius.md),
      child: InputDecorator(
        decoration: _inputDecoration(label, Icons.calendar_month_rounded),
        child: Text(
          date == null ? label : DateFormat('d MMMM yyyy', 'ar').format(date),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  // Item 8 (Pkg1): the tracking list renders one card per
  // (invoice x appointment) using row.Schedule.Groups — mirroring Blazor
  // SalesDeliveryStatus rows: a «موعد X من N» chip and the next
  // appointment line. Invoices with a single group render as before.
  List<Map<String, dynamic>> _expandedRows() {
    final out = <Map<String, dynamic>>[];
    for (final row in _rows) {
      final schedule = _map(row['Schedule']);
      final groups = ((schedule['Groups'] as List?) ?? const [])
          .map<Map<String, dynamic>>(_map)
          .toList();
      if (groups.length <= 1) {
        out.add({'row': row, 'group': groups.isEmpty ? null : groups.first, 'index': 1, 'count': groups.isEmpty ? 1 : groups.length, 'next': null});
      } else {
        for (var i = 0; i < groups.length; i++) {
          out.add({
            'row': row,
            'group': groups[i],
            'index': i + 1,
            'count': groups.length,
            'next': i + 1 < groups.length ? groups[i + 1] : null,
          });
        }
      }
    }
    return out;
  }

  Widget _displayCard(Map<String, dynamic> entry) {
    final row = _map(entry['row']);
    final group = entry['group'] == null ? null : _map(entry['group']);
    final count = _int(entry['count']);
    final index = _int(entry['index']);
    final next = entry['next'] == null ? null : _map(entry['next']);
    return _card(
      row,
      appointmentItems: <_InfoItem>[
        if (count > 1)
          _InfoItem('الموعد', '$index من $count', Icons.event_rounded,
              highlighted: true),
        if (group != null &&
            (count > 1 || row['HasPendingScheduleChangeRequest'] == true))
          _InfoItem('تاريخ الموعد', _date(group['DisplayDate']),
              Icons.calendar_month_rounded),
        if (next != null)
          _InfoItem('الموعد التالي', _date(next['DisplayDate']),
              Icons.next_plan_rounded),
        if (row['HasPendingScheduleChangeRequest'] == true)
          const _InfoItem('طلب تعديل موعد', 'قيد الانتظار',
              Icons.schedule_rounded),
      ],
    );
  }

  Widget _card(
    Map<String, dynamic> row, {
    List<_InfoItem> appointmentItems = const <_InfoItem>[],
  }) {
    final status = '${row['DeliveryStatus'] ?? 'upcoming'}';
    final delivered = status == 'delivered';
    final color = _statusColor(status);
    final remaining = _num(row['RemainingAmount']);
    final pending = row['HasPendingPermissionRequest'] == true;
    final showGrant = !delivered && pending && _can('canOverrideRemaining');
    final showConfirm = !delivered && _can('canConfirmDelivery');
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppCard(
        color: _isDark ? AppPalette.slate800 : Colors.white,
        padding: const EdgeInsets.all(AppSpacing.lg),
        radius: AppRadius.xxl,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.16),
                borderRadius: AppRadius.all(AppRadius.sm),
              ),
              child: Icon(
                delivered
                    ? Icons.check_circle_rounded
                    : Icons.local_shipping_rounded,
                color: AppColors.goldDark,
                size: 20,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${row['ClientName'] ?? '—'}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    '${row['ReferenceNumber'] ?? '#${row['TransactionID']}'}',
                    style: TextStyle(
                      color: AppColors.textSecondary(_isDark),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            StatusBadge(label: _statusLabel(status), color: color, small: true),
          ]),
          const SizedBox(height: AppSpacing.md),
          _infoGrid(<_InfoItem>[
            ...appointmentItems,
            _InfoItem('موعد التسليم', _date(row['DueDate']),
                Icons.event_rounded),
            _InfoItem(
              'مندوب التسليم',
              (row['DeliveryEmployeeName'] ?? '').toString().isEmpty
                  ? 'غير محدد'
                  : '${row['DeliveryEmployeeName']}',
              Icons.person_rounded,
            ),
            if ((row['Phone'] ?? '').toString().isNotEmpty)
              _InfoItem('الهاتف', '${row['Phone']}', Icons.call_rounded,
                  ltr: true),
            if (_can('canSeeAmounts'))
              _InfoItem(
                'التحصيل',
                remaining > 0 ? 'متبقي ${_money(remaining)}' : 'مسددة',
                Icons.payments_outlined,
                highlighted: remaining > 0,
              ),
            if (pending)
              const _InfoItem('إذن التسليم', 'إذن التسليم معلّق',
                  Icons.hourglass_top_rounded),
          ]),
          const SizedBox(height: AppSpacing.md),
          Row(children: [
            Expanded(
              child: _actionButton(
                label: 'التفاصيل',
                icon: const Icon(Icons.visibility_rounded, size: 18),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DeliveryDetailsScreen(
                      transactionId: _int(row['TransactionID']),
                      username: widget.username,
                    ),
                  ),
                ).then((_) => _load()),
              ),
            ),
            if ((row['Phone'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _actionButton(
                  label: 'اتصال',
                  icon: const Icon(Icons.call_rounded,
                      color: AppColors.success, size: 18),
                  onPressed: () => _call('${row['Phone']}'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: _actionButton(
                  label: 'واتساب',
                  icon: const FaIcon(
                    FontAwesomeIcons.whatsapp,
                    color: AppColors.whatsapp,
                    size: 18,
                  ),
                  onPressed: () => _whatsapp('${row['Phone']}'),
                ),
              ),
            ],
          ]),
          if (showGrant || showConfirm) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(children: [
              if (showGrant)
                Expanded(
                  child: _actionButton(
                    label: 'منح الإذن',
                    icon: const Icon(Icons.approval_rounded, size: 18),
                    onPressed: _busy ? null : () => _grantPermission(row),
                    goldBorder: true,
                  ),
                ),
              if (showGrant && showConfirm)
                const SizedBox(width: AppSpacing.sm),
              if (showConfirm)
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : () => _confirm(row),
                    icon: const Icon(Icons.check_circle_rounded, size: 18),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'تسليم',
                        maxLines: 1,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.gold,
                      foregroundColor: AppColors.navy,
                      disabledBackgroundColor: AppColors.gold,
                      disabledForegroundColor: AppColors.navy,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.all(AppRadius.md),
                      ),
                    ),
                  ),
                ),
            ]),
          ],
        ]),
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required Widget icon,
    required VoidCallback? onPressed,
    bool goldBorder = false,
  }) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: icon,
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, maxLines: 1),
      ),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.all(AppRadius.md),
          side: BorderSide(
            color: goldBorder
                ? AppColors.gold
                : AppColors.divider(_isDark),
          ),
        ),
      ),
    );
  }

  Widget _infoGrid(List<_InfoItem> items) {
    final visible =
        items.where((item) => item.value.trim().isNotEmpty).toList();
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
            for (final item in visible)
              SizedBox(width: cellWidth, child: _infoCell(item)),
          ],
        );
      },
    );
  }

  Widget _infoCell(_InfoItem item) {
    final value = Text(
      item.value,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w800,
        color: item.highlighted ? AppColors.gold : AppColors.text(_isDark),
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: item.highlighted
            ? AppColors.navy
            : (_isDark
                ? Colors.white.withValues(alpha: 0.03)
                : AppPalette.slate50),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(
          color:
              item.highlighted ? AppColors.gold : AppColors.divider(_isDark),
          width: item.highlighted ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(children: <Widget>[
            Icon(item.icon, size: 15, color: AppColors.gold),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                item.label,
                style: TextStyle(
                  fontSize: 11,
                  color: item.highlighted
                      ? Colors.white70
                      : AppColors.textSecondary(_isDark),
                ),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          if (item.ltr)
            Directionality(textDirection: TextDirection.ltr, child: value)
          else
            value,
        ],
      ),
    );
  }

  Color _statusColor(String status) => switch (status) {
        'delivered' => AppColors.success,
        'overdue' => AppColors.error,
        'today' => AppColors.warning,
        'soon' => AppColors.info,
        'returned' => AppStatus.editPending,
        _ => AppColors.goldDark,
      };

  String _statusLabel(String status) => switch (status) {
        'delivered' => 'تم التسليم',
        'overdue' => 'متأخر',
        'today' => 'اليوم',
        'soon' => 'خلال 3 أيام',
        'returned' => 'مرتجع',
        'partial' => 'جزئي',
        'pending' => 'قيد التسليم',
        _ => 'قادم',
      };

  String _money(dynamic value) =>
      '${NumberFormat('#,##0.00').format(_num(value))} ج.م';

  String _date(dynamic value) {
    final date = DateTime.tryParse('${value ?? ''}');
    return date == null
        ? 'غير محدد'
        : DateFormat('d MMMM yyyy', 'ar').format(date);
  }
}

class _InfoItem {
  final String label;
  final String value;
  final IconData icon;
  final bool ltr;
  final bool highlighted;

  const _InfoItem(this.label, this.value, this.icon,
      {this.ltr = false, this.highlighted = false});
}
