import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/materials_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import 'materials_common.dart';

/// استلام شراء الخامات — فواتير بانتظار الاستلام بكميات فقط،
/// بلا أي سعر ولا إجمالي، لأمين مخزن الخامات وصلاحية المصنع
/// والأدمن. الاستلام يدخل الخامات إلى المخزن مرة واحدة.
class MaterialReceiptsScreen extends StatefulWidget {
  final int userId;
  final String username;
  final Map<String, dynamic>? debugSnapshot;

  const MaterialReceiptsScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<MaterialReceiptsScreen> createState() => _MaterialReceiptsScreenState();
}

class _MaterialReceiptsScreenState extends State<MaterialReceiptsScreen> {
  final MaterialsService _service = MaterialsService();
  final TextEditingController _search = TextEditingController();

  List<Map<String, dynamic>> _receipts = [];
  bool _loading = true;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  List<Map<String, dynamic>> get _filtered {
    final needle = _search.text.trim();
    if (needle.isEmpty) return _receipts;
    return _receipts
        .where(
          (r) =>
              mStr(r['invoiceNumber']).contains(needle) ||
              mStr(r['partyName']).contains(needle) ||
              mStr(r['warehouseName']).contains(needle),
        )
        .toList();
  }

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _receipts = mList(snapshot['receipts']);
      _loading = false;
    } else {
      _load();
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
      final data = await _service.getReceipts();
      if (!mounted) return;
      setState(() {
        _receipts = mList(data['receipts']);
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

  Future<void> _openReceipt(Map<String, dynamic> receipt) async {
    final received = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _MaterialReceiptDetailScreen(
          invoiceId: mInt(receipt['invoiceId']),
        ),
      ),
    );
    if (received == true && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final filtered = _filtered;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.materialsReceipts),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'استلام شراء الخامات',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _load,
          ),
        ],
      ),
      body: MatListBody(
        loading: _loading,
        error: _error,
        isEmpty: filtered.isEmpty,
        emptyMessage: 'لا توجد فواتير شراء خامات بانتظار الاستلام',
        emptyIcon: Icons.move_to_inbox_rounded,
        onRefresh: _load,
        children: [
          mAnchor(
            context,
            icon: Icons.move_to_inbox_rounded,
            title: 'استلام شراء الخامات',
            subtitle: 'فواتير بانتظار الاستلام بكمياتها فقط، '
                'والاستلام يدخلها إلى مخزن الخامات',
          ),
          const SizedBox(height: AppSpacing.md),
          MStatTile(
            label: 'بانتظار الاستلام',
            count: _receipts.length,
            icon: Icons.hourglass_top_rounded,
            color: AppColors.classicWarning(isDark),
            selected: true,
          ),
          const SizedBox(height: AppSpacing.md),
          MSearchBar(
            controller: _search,
            hint: 'بحث برقم الفاتورة أو المورّد أو المخزن',
            onSearch: () => setState(() {}),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpacing.md),
          for (final receipt in filtered) ...[
            MatCard(
              icon: Icons.move_to_inbox_rounded,
              title: mStr(receipt['invoiceNumber']),
              badge: StatusBadge(
                label: 'بانتظار الاستلام',
                color: AppColors.classicWarning(isDark),
                icon: Icons.hourglass_top_rounded,
                small: true,
              ),
              lines: [
                mInfoLine(
                  context,
                  isDark,
                  'المورّد',
                  mStr(receipt['partyName'], '—'),
                ),
                mInfoLine(
                  context,
                  isDark,
                  'المخزن',
                  mStr(receipt['warehouseName'], '—'),
                ),
                mInfoLine(
                  context,
                  isDark,
                  'التاريخ',
                  mDate(receipt['invoiceDate']),
                ),
                mInfoLine(
                  context,
                  isDark,
                  'البنود',
                  '${mInt(receipt['linesCount'])}',
                ),
              ],
              onTap: () => _openReceipt(receipt),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}

/// تفاصيل استلام فاتورة: بنود بكميات فقط وملاحظات استلام وتأكيد.
class _MaterialReceiptDetailScreen extends StatefulWidget {
  final int invoiceId;

  const _MaterialReceiptDetailScreen({required this.invoiceId});

  @override
  State<_MaterialReceiptDetailScreen> createState() =>
      _MaterialReceiptDetailScreenState();
}

class _MaterialReceiptDetailScreenState
    extends State<_MaterialReceiptDetailScreen> {
  final MaterialsService _service = MaterialsService();
  final TextEditingController _notes = TextEditingController();

  Map<String, dynamic> _receipt = {};
  bool _loading = true;
  bool _busy = false;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  List<Map<String, dynamic>> get _lines => mList(_receipt['lines']);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getReceipt(widget.invoiceId);
      if (!mounted) return;
      setState(() {
        _receipt = mMap(data['receipt']);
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

  Future<void> _receive() async {
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.move_to_inbox_rounded,
      title: 'استلام الفاتورة',
      message: 'ستُستلم فاتورة شراء الخامات '
          '${mStr(_receipt['invoiceNumber'])} وتدخل بنودها إلى مخزن '
          '«${mStr(_receipt['warehouseName'])}». الاستلام مرة واحدة.',
      confirmLabel: 'استلام وإدخال إلى المخزن',
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _service.receiveInvoice(
        widget.invoiceId,
        notes: _notes.text,
      );
      if (!mounted) return;
      matSnack(context, mStr(result['message'], 'تم الاستلام بنجاح'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) matSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'استلام ${mStr(_receipt['invoiceNumber'])}',
      ),
      body: MatListBody(
        loading: _loading,
        error: _error,
        isEmpty: false,
        emptyMessage: '',
        emptyIcon: Icons.move_to_inbox_rounded,
        onRefresh: _load,
        children: [
          mAnchor(
            context,
            icon: Icons.move_to_inbox_rounded,
            title: 'فاتورة بانتظار الاستلام',
            subtitle: '${mStr(_receipt['invoiceNumber'])} — '
                '${mStr(_receipt['partyName'])}',
          ),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                mInfoLine(
                  context,
                  isDark,
                  'المورّد',
                  mStr(_receipt['partyName'], '—'),
                ),
                mInfoLine(
                  context,
                  isDark,
                  'المخزن',
                  mStr(_receipt['warehouseName'], '—'),
                ),
                mInfoLine(
                  context,
                  isDark,
                  'تاريخ الفاتورة',
                  mDate(_receipt['invoiceDate']),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          matSectionTitle(
            context,
            icon: Icons.list_alt_rounded,
            title: 'بنود الاستلام',
            subtitle: 'كميات فقط',
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final line in _lines) ...[
            MatCard(
              icon: Icons.category_rounded,
              title:
                  '${mStr(line['materialCode'])} — ${mStr(line['materialName'])}',
              lines: [
                mInfoLine(
                  context,
                  isDark,
                  'الكمية',
                  '${mQty(line['quantity'])} ${mStr(line['unit'])}',
                  strong: true,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          AppCard(
            child: MTextField(
              label: 'ملاحظات الاستلام',
              controller: _notes,
              maxLines: 2,
              hint: 'تم الاستلام وإدخال الخامات إلى المخزن',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          MActionButton(
            label: 'استلام وإدخال إلى المخزن',
            icon: Icons.move_to_inbox_rounded,
            color: AppColors.classicSuccess(isDark),
            busy: _busy,
            onTap: _receive,
          ),
        ],
      ),
    );
  }
}
