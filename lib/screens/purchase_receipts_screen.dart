import 'dart:async';
import '../widgets/app_snackbar.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../services/app_colors.dart';
import '../services/purchase_receipt_service.dart';
import '../services/theme_service.dart';
import '../services/design_tokens.dart';
import '../widgets/app_states.dart';
import '../widgets/design_kit.dart';
import 'invoice/invoice_details_screen.dart';
import 'job_order_details_screen.dart';

import '../widgets/app_drawer.dart';
/// استلامات الشراء بلغة «طلب إذن» المرجع المعتمد من أحمد
/// (2026-12-28): شريط نافي بأيقونة ذهبية وكبسولة ذهبية، هيرو
/// متدرج بقيمة ذهبية كبيرة وصندوق وحبوب زجاجية، كروت بيضاء
/// بأقسام وبلاطات مختارها نافي بحد ذهبي، مدخلات slate بتركيز
/// ذهبي، وأزرار ذهبية. فلاتر التاريخ تترتب عموديًا عند الخط
/// الكبير حتى لا يحدث أوفر فلو.
class PurchaseReceiptsScreen extends StatefulWidget {
  final int userId;
  final String username;
  final int? initialTransactionId;

  const PurchaseReceiptsScreen({
    super.key,
    required this.userId,
    required this.username,
    this.initialTransactionId,
  });

  @override
  State<PurchaseReceiptsScreen> createState() => _PurchaseReceiptsScreenState();
}

class _PurchaseReceiptsScreenState extends State<PurchaseReceiptsScreen> {
  final PurchaseReceiptService _service = PurchaseReceiptService();
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _rows = <Map<String, dynamic>>[];
  Map<String, dynamic> _stats = <String, dynamic>{};
  Map<String, dynamic> _capabilities = <String, dynamic>{};
  bool _loading = true;
  bool _loadingMore = false;
  bool _busy = false;
  String? _error;
  String _status = 'all';
  String _dateType = 'DueDate';
  DateTime? _from;
  DateTime? _to;
  int _page = 1;
  bool _hasMore = false;
  Timer? _debounce;
  bool _openedInitial = false;

  bool get _isDark => ThemeService().isDarkMode;
  bool get _largeFont => MediaQuery.textScalerOf(context).scale(10) > 12;
  bool _can(String key) => _capabilities[key] == true;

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
      final data = await _service.getReceipts(
        search: _searchController.text.trim().isEmpty
            ? null
            : _searchController.text.trim(),
        status: _status,
        dateFrom: _from,
        dateTo: _to,
        dateFilterType: _dateType,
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
      if (!_openedInitial &&
          widget.initialTransactionId != null &&
          widget.initialTransactionId! > 0) {
        _openedInitial = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showDetails(<String, dynamic>{
              'TransactionID': widget.initialTransactionId,
            });
          }
        });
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

  Future<void> _pickDate({required bool from}) async {
    final value = await showDatePicker(
      context: context,
      initialDate: (from ? _from : _to) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (value == null) return;
    setState(() {
      if (from) {
        _from = value;
      } else {
        _to = value;
      }
    });
    await _load();
  }

  Future<void> _confirm(Map<String, dynamic> row) async {
    if (!_can('canConfirmReceipt') || row['IsDelivered'] == true) return;
    final notesController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('تأكيد استلام فاتورة الشراء',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'سيتم إدخال جميع أصناف ${row['ReferenceNumber'] ?? '#${row['TransactionID']}'} إلى مخزن ${row['WarehouseName'] ?? ''}.',
              style: TextStyle(height: 1.5),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: notesController,
              maxLines: 3,
              style: TextStyle(),
              decoration:
                  _modernInputDecoration('ملاحظات الاستلام', Icons.edit_note_rounded),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('إلغاء', style: TextStyle()),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy),
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.inventory_rounded, size: 18),
            label: Text('تأكيد الاستلام', style: TextStyle()),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _service.confirmReceipt(
        id: _int(row['TransactionID']),
        notes: notesController.text.trim(),
      );
      if (!mounted) return;
      _toast('${result['message'] ?? 'تم الاستلام بنجاح'}', true);
      await _load();
    } catch (error) {
      if (mounted) _toast(error.toString(), false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message, bool success) {
    AppSnackbar.show(context, message, type: AppSnackbar.typeFor(success ? AppColors.success : AppColors.error), backgroundColor: success ? AppColors.success : AppColors.error);
  }

  void _openInvoice(Map<String, dynamic> row) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InvoiceDetailsScreen(
          transactionId: _int(row['TransactionID']),
          username: widget.username,
          invoiceType: 'Purchase',
        ),
      ),
    );
  }

  void _openJobOrder(Map<String, dynamic> row) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JobOrderDetailsScreen(
          userId: widget.userId,
          username: widget.username,
          transactionId: _int(row['TransactionID']),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_PurchaseReceiptStatus'),
        backgroundColor: _isDark ? AppPalette.navyInk : AppPalette.slate100,
        appBar: AppBar(
          leading: const AppDrawerMenuButton(),
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          title: Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.2),
                borderRadius: AppRadius.all(AppRadius.xs),
              ),
              child: const Icon(Icons.inventory_rounded,
                  color: AppColors.gold, size: 20),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('استلامات الشراء',
                      style:
                          TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                  Text('متابعة توريدات المعرض',
                      style: TextStyle(fontSize: 11, color: Colors.white70)),
                ],
              ),
            ),
          ]),
          actions: [
            IconButton(
              onPressed: _busy ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'تحديث',
            ),
            Container(
              margin: const EdgeInsets.symmetric(
                  vertical: AppSpacing.sm + 2, horizontal: AppSpacing.md),
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md, vertical: AppSpacing.xs),
              decoration: BoxDecoration(
                color: AppColors.gold,
                borderRadius: AppRadius.all(AppRadius.pill),
              ),
              alignment: Alignment.center,
              child: Text('${_int(_stats['PendingCount'])} بانتظار الاستلام',
                  style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: AppColors.navy)),
            ),
          ],
        ),
        body: Stack(
          children: [
            if (_loading)
              const AppLoading(message: 'جاري تحميل استلامات الشراء')
            else if (_error != null)
              AppError(message: _error!, onRetry: _load)
            else
              RefreshIndicator(
                onRefresh: _load,
                child: CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverToBoxAdapter(child: _header()),
                    SliverToBoxAdapter(child: _filters()),
                    if (_rows.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: AppEmpty(
                          message: 'لا توجد استلامات شراء',
                          hint: 'غيّر الفلاتر أو حدّث البيانات',
                          icon: Icons.inventory_2_outlined,
                          onRefresh: _load,
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg, 4, AppSpacing.lg, AppSpacing.xxl),
                        sliver: SliverList.builder(
                          itemCount: _rows.length + (_hasMore ? 1 : 0),
                          itemBuilder: (_, index) {
                            if (index == _rows.length) {
                              return Padding(
                                padding: const EdgeInsets.all(12),
                                child: Center(
                                  child: _loadingMore
                                      ? const CircularProgressIndicator()
                                      : OutlinedButton.icon(
                                          onPressed: () => _load(append: true),
                                          icon: const Icon(Icons.expand_more),
                                          label: const Text('تحميل المزيد'),
                                          style: _outlinedStyle(),
                                        ),
                                ),
                              );
                            }
                            return _receiptCard(_rows[index]);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            if (_busy)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.28),
                  child: const Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _card({required Widget child}) {
    return AppCard(
      color: _isDark ? AppPalette.slate800 : Colors.white,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: child,
    );
  }

  InputDecoration _modernInputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle:
          TextStyle(color: AppColors.textSecondary(_isDark), fontSize: 11.5),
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

  ButtonStyle _outlinedStyle({Color? color}) {
    final c = color ?? (_isDark ? AppColors.goldLight : AppColors.navy);
    return OutlinedButton.styleFrom(
      foregroundColor: c,
      side: BorderSide(color: color ?? AppColors.gold),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      shape: RoundedRectangleBorder(
          borderRadius: AppRadius.all(AppRadius.md)),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
    );
  }

  Widget _filterTile({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.all(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.md),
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
        child: Row(children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: AppColors.gold),
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(
            child: Text(label,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: selected ? Colors.white : AppColors.text(_isDark))),
          ),
          if (selected)
            const Icon(Icons.check_circle_rounded,
                size: 18, color: AppColors.gold),
        ]),
      ),
    );
  }

  Widget _glassPill({
    required IconData icon,
    required String label,
    required String value,
    bool highlighted = false,
    VoidCallback? onTap,
  }) {
    final child = Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 2, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: highlighted
            ? AppColors.gold.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.07),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(
          color: highlighted
              ? AppColors.gold.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.1),
        ),
      ),
      child: Row(children: [
        Icon(icon, size: 18, color: AppColors.gold),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(fontSize: 11, color: Colors.white70)),
              Text(value,
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
            ],
          ),
        ),
      ]),
    );
    if (onTap == null) return child;
    return InkWell(
        onTap: onTap, borderRadius: AppRadius.all(AppRadius.sm), child: child);
  }

  void _setStatus(String status) {
    setState(() => _status = status);
    _load();
  }

  Widget _header() {
    final canSeeAmounts = _can('canSeeAmounts');
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.lg),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: AppGradients.identityCard,
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          borderRadius: BorderRadius.circular(AppRadius.xxl),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: 0.25),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _setStatus('pending'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('بانتظار الاستلام',
                          style:
                              TextStyle(fontSize: 11.5, color: Colors.white70)),
                      const SizedBox(height: 2),
                      Text('${_int(_stats['PendingCount'])}',
                          style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w900,
                              color: AppColors.gold,
                              height: 1.15)),
                      const Text('تأكيد الاستلام وإضافة الأصناف إلى المخزون',
                          style:
                              TextStyle(fontSize: 12, color: Colors.white70)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              InkWell(
                onTap: () => _setStatus('all'),
                borderRadius: AppRadius.all(AppRadius.lg),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: AppRadius.all(AppRadius.lg),
                    border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12)),
                  ),
                  child: Column(children: [
                    Text('${_int(_stats['TotalCount'])}',
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            height: 1.1)),
                    const Text('الكل',
                        style: TextStyle(fontSize: 11, color: AppColors.gold)),
                  ]),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(builder: (context, constraints) {
            final pillWidth = _largeFont
                ? constraints.maxWidth
                : (constraints.maxWidth - 10) / 2;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              SizedBox(
                width: pillWidth,
                child: _glassPill(
                  icon: Icons.inventory_rounded,
                  label: 'تم الاستلام',
                  value: '${_int(_stats['ReceivedCount'])}',
                  highlighted: _status == 'received',
                  onTap: () => _setStatus('received'),
                ),
              ),
              SizedBox(
                width: pillWidth,
                child: _glassPill(
                  icon: Icons.warning_rounded,
                  label: 'متأخر',
                  value: '${_int(_stats['OverdueCount'])}',
                  highlighted: _status == 'overdue',
                  onTap: () => _setStatus('overdue'),
                ),
              ),
              if (canSeeAmounts) ...[
                SizedBox(
                  width: pillWidth,
                  child: _glassPill(
                      icon: Icons.payments_rounded,
                      label: 'الإجمالي',
                      value: _money(_stats['TotalGrandTotal'])),
                ),
                SizedBox(
                  width: pillWidth,
                  child: _glassPill(
                      icon: Icons.check_circle_rounded,
                      label: 'المدفوع',
                      value: _money(_stats['TotalPaidAmount'])),
                ),
                SizedBox(
                  width: pillWidth,
                  child: _glassPill(
                      icon: Icons.hourglass_top_rounded,
                      label: 'المتبقي',
                      value: _money(_stats['TotalRemaining']),
                      highlighted: true),
                ),
              ],
            ]);
          }),
        ]),
      ),
    );
  }

  Widget _filters() {
    const statuses = <(String, String, IconData)>[
      ('all', 'الكل', Icons.list_alt_rounded),
      ('pending', 'بانتظار الاستلام', Icons.pending_actions_rounded),
      ('received', 'تم الاستلام', Icons.inventory_rounded),
      ('overdue', 'متأخر', Icons.warning_rounded),
    ];
    const dateTypes = <(String, String)>[
      ('DueDate', 'موعد الاستلام'),
      ('InvoiceDate', 'تاريخ الفاتورة'),
      ('ReceivedDate', 'تاريخ الاستلام'),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.lg),
      child: _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppSectionHeader(
                title: 'بحث وفلاتر', icon: Icons.search_rounded),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _searchController,
              onChanged: _searchChanged,
              decoration: _modernInputDecoration(
                      'ابحث بالمورد أو الفاتورة أو المخزن',
                      Icons.search_rounded)
                  .copyWith(
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _searchController.clear();
                          _load();
                        },
                        icon: const Icon(Icons.clear_rounded),
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            LayoutBuilder(builder: (context, constraints) {
              final tileWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - AppSpacing.sm) / 2;
              return Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: [
                for (final (value, label, icon) in statuses)
                  SizedBox(
                    width: tileWidth,
                    child: _filterTile(
                      label: label,
                      icon: icon,
                      selected: _status == value,
                      onTap: () => _setStatus(value),
                    ),
                  ),
              ]);
            }),
            const SizedBox(height: AppSpacing.md),
            const AppSectionHeader(
                title: 'نوع التاريخ', icon: Icons.calendar_month_rounded),
            const SizedBox(height: AppSpacing.md),
            LayoutBuilder(builder: (context, constraints) {
              final tileWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - AppSpacing.sm) / 2;
              return Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: [
                for (final (value, label) in dateTypes)
                  SizedBox(
                    width: tileWidth,
                    child: _filterTile(
                      label: label,
                      selected: _dateType == value,
                      onTap: () {
                        setState(() => _dateType = value);
                        _load();
                      },
                    ),
                  ),
              ]);
            }),
            const SizedBox(height: AppSpacing.md),
            // التاريخ: جنب بعض في الخط العادي، وكل واحد سطر كامل
            // عند الخط الكبير أو العرض الضيق حتى لا يحدث أوفر فلو.
            LayoutBuilder(builder: (context, constraints) {
              final stacked = _largeFont || constraints.maxWidth < 340;
              final fromButton =
                  _dateButton('من', _from, () => _pickDate(from: true));
              final toButton =
                  _dateButton('إلى', _to, () => _pickDate(from: false));
              if (stacked) {
                return Column(children: [
                  fromButton,
                  const SizedBox(height: AppSpacing.sm),
                  toButton,
                ]);
              }
              return Row(children: [
                Expanded(child: fromButton),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: toButton),
              ]);
            }),
            if (_from != null || _to != null) ...[
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      _from = null;
                      _to = null;
                    });
                    _load();
                  },
                  icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                  label: const Text('مسح التاريخ'),
                  style: _outlinedStyle(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dateButton(String label, DateTime? date, VoidCallback onTap) {
    final selected = date != null;
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.all(AppRadius.md),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.md),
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
        child: Row(children: [
          Icon(
              selected
                  ? Icons.event_available_rounded
                  : Icons.calendar_month_rounded,
              size: 20,
              color: AppColors.gold),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: selected
                            ? Colors.white70
                            : AppColors.textSecondary(_isDark))),
                Text(selected ? _date(date) : 'اختر التاريخ',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color:
                            selected ? Colors.white : AppColors.text(_isDark))),
              ],
            ),
          ),
          if (selected)
            const Icon(Icons.check_circle_rounded,
                size: 18, color: AppColors.gold),
        ]),
      ),
    );
  }

  Widget _receiptCard(Map<String, dynamic> row) {
    final status = '${row['ReceiptStatus'] ?? ''}';
    final received = row['IsDelivered'] == true || status == 'تم الاستلام';
    final overdue = status == 'متأخر';
    final color = received
        ? AppColors.success
        : overdue
            ? AppColors.error
            : AppColors.warning;
    final actions = <Widget>[
      OutlinedButton.icon(
        onPressed: () => _showDetails(row),
        icon: const Icon(Icons.visibility_rounded, size: 18),
        label: const Text('التفاصيل'),
        style: _outlinedStyle(),
      ),
      OutlinedButton.icon(
        onPressed: () => _openJobOrder(row),
        icon: const Icon(Icons.factory_rounded, size: 18),
        label: const Text('أمر التوريد'),
        style: _outlinedStyle(),
      ),
      if (_can('canOpenInvoice'))
        OutlinedButton.icon(
          onPressed: () => _openInvoice(row),
          icon: const Icon(Icons.receipt_long_rounded, size: 18),
          label: const Text('الفاتورة'),
          style: _outlinedStyle(),
        ),
      if (!received && _can('canConfirmReceipt'))
        GoldButton(
          label: 'استلام',
          icon: Icons.inventory_rounded,
          onPressed: _busy ? null : () => _confirm(row),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.14),
                    borderRadius: AppRadius.all(AppRadius.md),
                  ),
                  child: Icon(
                      received
                          ? Icons.inventory_rounded
                          : Icons.local_shipping_rounded,
                      color: AppColors.goldDark),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${row['SupplierName'] ?? 'المصنع'}',
                          style: TextStyle(
                              color: AppColors.text(_isDark),
                              fontWeight: FontWeight.w900,
                              fontSize: 15)),
                      Text(
                          '${row['ReferenceNumber'] ?? '#${row['TransactionID']}'}',
                          style: TextStyle(
                              color: AppColors.textSecondary(_isDark),
                              fontSize: 11)),
                    ],
                  ),
                ),
                if (!_largeFont) _badge(status, color),
              ],
            ),
            if (_largeFont) ...[
              const SizedBox(height: AppSpacing.sm),
              _badge(status, color),
            ],
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: AppGradients.identityCard,
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('موعد الاستلام',
                            style: TextStyle(
                                fontSize: 11, color: Colors.white70)),
                        Text(_date(row['DueDate']),
                            style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: AppColors.gold)),
                        Text(status,
                            style: const TextStyle(
                                fontSize: 11.5, color: Colors.white70)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: AppRadius.all(AppRadius.md),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12)),
                    ),
                    child: Column(children: [
                      Text('${_int(row['ItemsCount'])}',
                          style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: Colors.white)),
                      const Text('صنف',
                          style:
                              TextStyle(fontSize: 11, color: AppColors.gold)),
                    ]),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _infoGrid([
              _infoCell('المخزن المستلم', '${row['WarehouseName'] ?? '—'}',
                  Icons.warehouse_rounded),
              _infoCell('الأصناف', '${_int(row['ItemsCount'])} صنف',
                  Icons.inventory_2_outlined),
              _infoCell('موعد الاستلام', _date(row['DueDate']),
                  Icons.calendar_month_rounded),
              if (_can('canSeeAmounts'))
                _infoCell('الإجمالي', _money(row['GrandTotal']),
                    Icons.payments_rounded),
            ]),
            const SizedBox(height: AppSpacing.md),
            LayoutBuilder(builder: (context, constraints) {
              final count = _largeFont ? 1 : actions.length;
              final width = count == 1
                  ? constraints.maxWidth
                  : (constraints.maxWidth - AppSpacing.sm * (count - 1)) /
                      count;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final action in actions)
                    SizedBox(width: width, child: action),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  Future<void> _showDetails(Map<String, dynamic> row) async {
    setState(() => _busy = true);
    try {
      final detail = await _service.getReceipt(_int(row['TransactionID']));
      if (!mounted) return;
      setState(() => _busy = false);
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: _isDark ? AppPalette.navyInk : AppPalette.slate100,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          maxChildSize: 0.94,
          builder: (_, controller) => ListView(
            controller: controller,
            padding: const EdgeInsets.all(AppSpacing.lg),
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
              const SizedBox(height: AppSpacing.lg),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: AppGradients.identityCard,
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.xxl),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('تفاصيل استلام',
                        style: TextStyle(fontSize: 11.5, color: Colors.white70)),
                    Text('${detail['ReferenceNumber'] ?? ''}',
                        style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: AppColors.gold)),
                    const SizedBox(height: AppSpacing.md),
                    LayoutBuilder(builder: (context, constraints) {
                      final pillWidth = _largeFont
                          ? constraints.maxWidth
                          : (constraints.maxWidth - 10) / 2;
                      return Wrap(spacing: 10, runSpacing: 10, children: [
                        SizedBox(
                          width: pillWidth,
                          child: _glassPill(
                              icon: Icons.calendar_month_rounded,
                              label: 'موعد الاستلام',
                              value: _date(detail['DueDate'])),
                        ),
                        SizedBox(
                          width: pillWidth,
                          child: _glassPill(
                              icon: Icons.info_rounded,
                              label: 'الحالة',
                              value: '${detail['ReceiptStatus'] ?? '—'}',
                              highlighted: true),
                        ),
                      ]);
                    }),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppSectionHeader(
                        title: 'بيانات الاستلام',
                        icon: Icons.inventory_rounded),
                    const SizedBox(height: AppSpacing.md),
                    _infoGrid([
                      _infoCell('المورد', '${detail['SupplierName'] ?? '—'}',
                          Icons.factory_rounded),
                      _infoCell('المخزن', '${detail['WarehouseName'] ?? '—'}',
                          Icons.warehouse_rounded),
                      _infoCell('موعد الاستلام', _date(detail['DueDate']),
                          Icons.calendar_month_rounded),
                      _infoCell('الحالة', '${detail['ReceiptStatus'] ?? '—'}',
                          Icons.info_rounded),
                      if (_can('canSeeAmounts')) ...[
                        _infoCell('الإجمالي', _money(detail['GrandTotal']),
                            Icons.payments_rounded),
                        _infoCell('المتبقي', _money(detail['RemainingAmount']),
                            Icons.hourglass_top_rounded),
                      ],
                    ]),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppSectionHeader(
                        title: 'الأصناف', icon: Icons.inventory_2_outlined),
                    const SizedBox(height: AppSpacing.md),
                    for (final raw in (detail['items'] as List? ?? const []))
                      Builder(builder: (_) {
                        final item = _map(raw);
                        return Container(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: _isDark
                                ? Colors.white.withValues(alpha: 0.03)
                                : AppPalette.slate50,
                            borderRadius: AppRadius.all(AppRadius.md),
                            border:
                                Border.all(color: AppColors.divider(_isDark)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.inventory_2_outlined,
                                  color: AppColors.goldDark),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${item['ProductName'] ?? '—'}',
                                        style: TextStyle(
                                            color: AppColors.text(_isDark),
                                            fontWeight: FontWeight.w800)),
                                    Text('الكمية: ${item['Quantity'] ?? 0}',
                                        style: TextStyle(
                                            color: AppColors.textSecondary(
                                                _isDark),
                                            fontSize: 11)),
                                    if (_can('canSeeAmounts'))
                                      Text(_money(item['TotalAmount']),
                                          style: const TextStyle(
                                              color: AppColors.goldDark,
                                              fontWeight: FontWeight.w900)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(error.toString(), false);
      }
    }
  }

  Widget _badge(String text, Color color) =>
      StatusBadge(label: text, color: color, small: true);

  Widget _infoCell(String label, String value, IconData icon) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
      decoration: BoxDecoration(
        color: _isDark
            ? Colors.white.withValues(alpha: 0.03)
            : AppPalette.slate50,
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.divider(_isDark)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.goldDark),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary(_isDark))),
                const SizedBox(height: 2),
                Text(value,
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text(_isDark))),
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
    return LayoutBuilder(builder: (context, constraints) {
      final cellWidth = _largeFont
          ? constraints.maxWidth
          : (constraints.maxWidth - AppSpacing.sm) / 2;
      return Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: [
        for (final cell in visible) SizedBox(width: cellWidth, child: cell),
      ]);
    });
  }

  String _money(dynamic value) =>
      '${NumberFormat('#,##0.00').format(_num(value))} ج.م';

  static const _monthNames = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];

  String _date(dynamic value) {
    final date = DateTime.tryParse('${value ?? ''}');
    return date == null
        ? 'غير محدد'
        : '${date.day} ${_monthNames[date.month - 1]} ${date.year}';
  }
}
