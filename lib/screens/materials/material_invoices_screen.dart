import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/materials_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import 'material_invoice_form_screen.dart';
import 'materials_common.dart';

/// فواتير شراء الخامات — للأدمن ومدير الحسابات والمحاسب
/// وصلاحية المصنع فقط، والإنشاء والتعديل والإلغاء للأدمن
/// والمصنع. مرشحات الفترة وحالة الاستلام والبحث كما في بلازور.
class MaterialInvoicesScreen extends StatefulWidget {
  final int userId;
  final String username;
  final bool openNewOnStart;
  final Map<String, dynamic>? debugSnapshot;

  const MaterialInvoicesScreen({
    super.key,
    required this.userId,
    required this.username,
    this.openNewOnStart = false,
    this.debugSnapshot,
  });

  @override
  State<MaterialInvoicesScreen> createState() => _MaterialInvoicesScreenState();
}

class _MaterialInvoicesScreenState extends State<MaterialInvoicesScreen> {
  final MaterialsService _service = MaterialsService();
  final TextEditingController _search = TextEditingController();

  Map<String, dynamic> _data = {};
  List<Map<String, dynamic>> _allInvoices = [];
  DateTime? _from;
  DateTime? _to;
  bool? _received;
  bool _loading = true;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  List<Map<String, dynamic>> get _invoices => mList(_data['invoices']);
  bool get _canWrite => matPerm(_data, 'canWritePurchaseInvoices');

  int get _pendingCount => _allInvoices
      .where(
        (i) => !mBool(i['isReceived']) && mStr(i['status']) != 'Cancelled',
      )
      .length;
  int get _receivedCount =>
      _allInvoices.where((i) => mBool(i['isReceived'])).length;
  double get _grandTotal => _invoices.fold(
        0,
        (sum, i) => sum + mNum(i['grandTotal']),
      );

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _data = snapshot;
      _allInvoices = _invoices;
      _loading = false;
    } else {
      _load();
      if (widget.openNewOnStart) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _newInvoice());
      }
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.debugSnapshot != null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.getInvoices(
          search: _search.text.trim().isEmpty ? null : _search.text.trim(),
          from: _from == null ? null : mApiDate(_from!),
          to: _to == null ? null : mApiDate(_to!),
          received: _received,
        ),
        _service.getInvoices(),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0];
        _allInvoices = mList(results[1]['invoices']);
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

  Future<void> _newInvoice() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => MaterialInvoiceFormScreen(
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
    if (saved == true && mounted) _load();
  }

  Future<void> _openInvoice(Map<String, dynamic> invoice) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MaterialInvoiceFormScreen(
          userId: widget.userId,
          username: widget.username,
          invoiceId: mInt(invoice['invoiceId']),
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.materialsInvoices),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'فواتير شراء الخامات',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _load,
          ),
        ],
      ),
      floatingActionButton: _canWrite
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
              onPressed: _newInvoice,
              icon: const Icon(Icons.add_rounded),
              label: const Text('فاتورة شراء جديدة'),
            )
          : null,
      body: MatListBody(
        loading: _loading,
        error: _error,
        isEmpty: _invoices.isEmpty,
        emptyMessage: 'لا توجد فواتير شراء خامات مطابقة',
        emptyIcon: Icons.receipt_long_rounded,
        onRefresh: _load,
        children: [
          mAnchor(
            context,
            icon: Icons.receipt_long_rounded,
            title: 'فواتير شراء الخامات',
            subtitle: 'شراء خامات المصنع من مورّديها إلى مخازن الخامات '
                'المعيّنة، مباشرة أو بسقف طلب معتمد',
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: MStatTile(
                  label: 'الفواتير',
                  count: _allInvoices.length,
                  icon: Icons.receipt_long_rounded,
                  color: AppColors.classicGold(isDark),
                  selected: _received == null,
                  onTap: () {
                    setState(() => _received = null);
                    _load();
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: MStatTile(
                  label: 'بانتظار الاستلام',
                  count: _pendingCount,
                  icon: Icons.hourglass_top_rounded,
                  color: AppColors.classicWarning(isDark),
                  selected: _received == false,
                  onTap: () {
                    setState(() => _received = false);
                    _load();
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: MStatTile(
                  label: 'مستلَمة',
                  count: _receivedCount,
                  icon: Icons.move_to_inbox_rounded,
                  color: AppColors.classicSuccess(isDark),
                  selected: _received == true,
                  onTap: () {
                    setState(() => _received = true);
                    _load();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          MSearchBar(
            controller: _search,
            hint: 'بحث برقم الفاتورة أو المورّد أو رقم الطلب',
            onSearch: _load,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: MDateField(
                  label: 'من تاريخ',
                  value: _from,
                  clearable: true,
                  onChanged: (value) {
                    setState(() => _from = value);
                    _load();
                  },
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: MDateField(
                  label: 'إلى تاريخ',
                  value: _to,
                  clearable: true,
                  onChanged: (value) {
                    setState(() => _to = value);
                    _load();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              MChip(
                label: 'الكل',
                active: _received == null,
                onTap: () {
                  setState(() => _received = null);
                  _load();
                },
              ),
              MChip(
                label: 'بانتظار الاستلام',
                active: _received == false,
                onTap: () {
                  setState(() => _received = false);
                  _load();
                },
              ),
              MChip(
                label: 'مستلَمة',
                active: _received == true,
                onTap: () {
                  setState(() => _received = true);
                  _load();
                },
              ),
              if (_from != null || _to != null || _search.text.isNotEmpty)
                MChip(
                  label: 'مسح الكل',
                  icon: Icons.clear_rounded,
                  active: false,
                  onTap: () {
                    setState(() {
                      _from = null;
                      _to = null;
                      _search.clear();
                    });
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (_invoices.isNotEmpty) ...[
            MatCard(
              icon: Icons.account_balance_wallet_rounded,
              title: 'إجمالي الفواتير المعروضة',
              lines: [
                mInfoLine(
                  context,
                  isDark,
                  'الإجمالي النهائي',
                  matMoney(_grandTotal),
                  strong: true,
                ),
                mInfoLine(
                  context,
                  isDark,
                  'الفواتير',
                  '${_invoices.length}',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          for (final invoice in _invoices) ...[
            MatCard(
              icon: Icons.receipt_long_rounded,
              title: mStr(invoice['invoiceNumber']),
              badge: matInvoiceStatusBadge(isDark, invoice),
              lines: [
                mInfoLine(
                  context,
                  isDark,
                  'المورّد',
                  mStr(invoice['partyName'], '—'),
                ),
                mInfoLine(
                  context,
                  isDark,
                  'المخزن',
                  mStr(invoice['warehouseName'], '—'),
                ),
                mInfoLine(
                  context,
                  isDark,
                  'التاريخ',
                  mDate(invoice['invoiceDate']),
                ),
                mInfoLine(
                  context,
                  isDark,
                  'البنود',
                  '${mInt(invoice['linesCount'])}',
                ),
                if (mStr(invoice['purchaseRequestNumber']).isNotEmpty)
                  mInfoLine(
                    context,
                    isDark,
                    'رقم الطلب على الفاتورة',
                    mStr(invoice['purchaseRequestNumber']),
                  ),
                mInfoLine(
                  context,
                  isDark,
                  'المرفق',
                  mInt(invoice['attachmentsCount']) > 0
                      ? 'مرفق (${mInt(invoice['attachmentsCount'])})'
                      : 'بلا مرفق',
                ),
                mInfoLine(
                  context,
                  isDark,
                  'الإجمالي النهائي',
                  matMoney(invoice['grandTotal']),
                  strong: true,
                ),
              ],
              onTap: () => _openInvoice(invoice),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}
