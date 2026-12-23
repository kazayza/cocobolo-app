import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/materials_service.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import 'materials_common.dart';

/// نموذج فاتورة شراء خامات: مورّد (بحث وإضافة سريعة بجواره)
/// ومخزن خامات وجهة وبنود بأسعارها، شراء مباشر أو اختيار من
/// طلب شراء معتمد بسقف متبقيه تفصيليًا. الإنشاء والتعديل
/// والإلغاء للأدمن وصلاحية المصنع، وغيرهما أو الفاتورة
/// المستلَمة/الملغاة للعرض فقط. الإجماليات يحسبها الخادم.
class MaterialInvoiceFormScreen extends StatefulWidget {
  final int userId;
  final String username;
  final int? invoiceId;

  /// إنشاء من طلب شراء معتمد بعينه (من تفاصيل الطلب).
  final int? purchaseRequestId;
  final Map<String, dynamic>? debugSnapshot;

  const MaterialInvoiceFormScreen({
    super.key,
    required this.userId,
    required this.username,
    this.invoiceId,
    this.purchaseRequestId,
    this.debugSnapshot,
  });

  @override
  State<MaterialInvoiceFormScreen> createState() =>
      _MaterialInvoiceFormScreenState();
}

class _InvoiceLineDraft {
  int? materialId;
  String materialLabel = '';
  int? allocationId;
  String allocationLabel = '';
  double? allocationCap;
  double? lastPrice;
  final TextEditingController quantity = TextEditingController();
  final TextEditingController unit = TextEditingController();
  final TextEditingController unitPrice = TextEditingController();
  final TextEditingController notes = TextEditingController();

  double get lineTotal =>
      (double.tryParse(quantity.text.trim()) ?? 0) *
      (double.tryParse(unitPrice.text.trim()) ?? 0);

  void dispose() {
    quantity.dispose();
    unit.dispose();
    unitPrice.dispose();
    notes.dispose();
  }
}

class _MaterialInvoiceFormScreenState
    extends State<MaterialInvoiceFormScreen> {
  final MaterialsService _service = MaterialsService();
  final TextEditingController _supplierInvoiceNumber =
      TextEditingController();
  final TextEditingController _discount = TextEditingController(text: '0');
  final TextEditingController _notes = TextEditingController();

  Map<String, dynamic> _permissions = {};
  List<Map<String, dynamic>> _materials = [];
  List<Map<String, dynamic>> _warehouses = [];
  List<Map<String, dynamic>> _approvedRequests = [];

  String _invoiceNumber = '';
  String _status = 'Open';
  bool _isReceived = false;
  int _attachmentsCount = 0;
  int? _partyId;
  String _partyName = '';
  int? _warehouseId;
  String _warehouseName = '';
  DateTime _invoiceDate = DateTime.now();
  DateTime? _dueDate;
  int? _purchaseRequestId;
  String _purchaseRequestNumber = '';
  final List<_InvoiceLineDraft> _lines = [_InvoiceLineDraft()];

  bool _loading = true;
  bool _busy = false;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isNew => widget.invoiceId == null;
  bool get _canWrite => mBool(_permissions['canWritePurchaseInvoices']);
  bool get _readOnly =>
      !_canWrite || (!_isNew && (_isReceived || _status == 'Cancelled'));
  double get _total => _lines.fold(0, (sum, line) => sum + line.lineTotal);
  double get _discountValue => double.tryParse(_discount.text.trim()) ?? 0;
  double get _grandTotal => _total - _discountValue;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _permissions = mMap(snapshot['permissions']);
      _materials = mList(snapshot['materials']);
      _warehouses = mList(snapshot['warehouses']);
      _invoiceNumber = mStr(snapshot['invoiceNumber'], 'MAT-2026-00001');
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _supplierInvoiceNumber.dispose();
    _discount.dispose();
    _notes.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final catalog = await _service.getCatalog();
      final warehouses = await _service.getWarehouses();
      if (!mounted) return;
      setState(() {
        _permissions = mMap(catalog['permissions']);
        _materials = mList(catalog['materials'])
            .where((m) => mBool(m['isActive']))
            .toList();
        _warehouses = mList(warehouses['warehouses']);
      });
      if (_canWrite) {
        final approved = await _service.getRequests(status: 'Approved');
        final partial =
            await _service.getRequests(status: 'PartiallyApproved');
        if (!mounted) return;
        setState(() {
          _approvedRequests = [
            ...mList(approved['requests']),
            ...mList(partial['requests']),
          ].where((r) => mNum(r['remainingApprovedTotal']) > 0).toList();
        });
      }
      if (_isNew) {
        if (_canWrite) {
          final next = await _service.getNextInvoiceNumber();
          if (!mounted) return;
          setState(() => _invoiceNumber = mStr(next['invoiceNumber']));
        }
        if (widget.purchaseRequestId != null) {
          await _applyApprovedRequest(widget.purchaseRequestId!);
        }
      } else {
        final data = await _service.getInvoice(widget.invoiceId!);
        if (!mounted) return;
        setState(() => _permissions = mMap(data['permissions']));
        _fillFrom(mMap(data['invoice']));
      }
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _fillFrom(Map<String, dynamic> invoice) {
    _invoiceNumber = mStr(invoice['invoiceNumber']);
    _status = mStr(invoice['status'], 'Open');
    _isReceived = mBool(invoice['isReceived']);
    _attachmentsCount = mInt(invoice['attachmentsCount']);
    _partyId = mInt(invoice['partyId']);
    _partyName = mStr(invoice['partyName']);
    _warehouseId = mInt(invoice['warehouseId']);
    _warehouseName = mStr(invoice['warehouseName']);
    _invoiceDate =
        DateTime.tryParse(mStr(invoice['invoiceDate'])) ?? DateTime.now();
    _dueDate = invoice['dueDate'] == null
        ? null
        : DateTime.tryParse(mStr(invoice['dueDate']));
    _supplierInvoiceNumber.text = mStr(invoice['supplierInvoiceNumber']);
    _discount.text = mQty(invoice['discountAmount']);
    _notes.text = mStr(invoice['notes']);
    _purchaseRequestId = invoice['purchaseRequestId'] == null
        ? null
        : mInt(invoice['purchaseRequestId']);
    _purchaseRequestNumber = mStr(invoice['purchaseRequestNumber']);
    for (final line in _lines) {
      line.dispose();
    }
    _lines.clear();
    for (final raw in mList(invoice['lines'])) {
      final line = _InvoiceLineDraft()
        ..materialId = mInt(raw['materialId'])
        ..materialLabel =
            '${mStr(raw['materialCode'])} — ${mStr(raw['materialName'])}'
        ..allocationId = raw['purchaseRequestAllocationId'] == null
            ? null
            : mInt(raw['purchaseRequestAllocationId'])
        ..allocationLabel = mStr(raw['allocationLabel'])
        ..allocationCap = raw['allocationRemainingCap'] == null
            ? null
            : mNum(raw['allocationRemainingCap']);
      line.quantity.text = mQty(raw['quantity']);
      line.unit.text = mStr(raw['unit']);
      line.unitPrice.text = mQty(raw['unitPrice']);
      line.notes.text = mStr(raw['notes']);
      _lines.add(line);
    }
    if (_lines.isEmpty) _lines.add(_InvoiceLineDraft());
  }

  /// اختيار من طلب شراء معتمد: بنود بمتبقي كل توزيع ومخزن الطلب.
  Future<void> _applyApprovedRequest(int requestId) async {
    final data = await _service.getRequest(requestId);
    if (!mounted) return;
    final request = mMap(data['request']);
    setState(() {
      _purchaseRequestId = requestId;
      _purchaseRequestNumber = mStr(request['requestNumber']);
      if (request['warehouseId'] != null) {
        _warehouseId = mInt(request['warehouseId']);
        _warehouseName = mStr(request['warehouseName']);
      }
      for (final line in _lines) {
        line.dispose();
      }
      _lines.clear();
      for (final rawLine in mList(request['lines'])) {
        for (final alloc in mList(rawLine['allocations'])) {
          final remaining = mNum(alloc['remainingApproved']);
          if (remaining <= 0) continue;
          final line = _InvoiceLineDraft()
            ..materialId = mInt(rawLine['materialId'])
            ..materialLabel =
                '${mStr(rawLine['materialCode'])} — ${mStr(rawLine['materialName'])}'
            ..allocationId = mInt(alloc['allocationId'])
            ..allocationLabel = mStr(alloc['label'])
            ..allocationCap = remaining;
          line.quantity.text = mQty(remaining);
          line.unit.text = mStr(rawLine['unit']);
          _lines.add(line);
        }
      }
      if (_lines.isEmpty) _lines.add(_InvoiceLineDraft());
    });
    for (final line in _lines) {
      if (line.materialId != null) _loadLastPrice(line);
    }
  }

  Future<void> _loadLastPrice(_InvoiceLineDraft line) async {
    try {
      final data = await _service.getLastPrice(line.materialId!);
      if (!mounted) return;
      setState(() {
        line.lastPrice = data['lastPurchasePrice'] == null
            ? null
            : mNum(data['lastPurchasePrice']);
      });
    } catch (_) {
      // تلميح قراءة فقط؛ فشله لا يعطل الفاتورة
    }
  }

  Future<void> _pickSupplier() async {
    final initial = await _service.searchSuppliers();
    if (!mounted) return;
    final picked = await matPick(
      context,
      title: 'اختيار المورّد',
      items: mList(initial['suppliers']),
      labelOf: (s) => mStr(s['partyName']),
      subtitleOf: (s) => [
        if (mStr(s['phone']).isNotEmpty) mStr(s['phone']),
        if (mStr(s['city']).isNotEmpty) mStr(s['city']),
      ].join(' — '),
      searchHint: 'ابحث باسم المورّد أو هاتفه',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _partyId = mInt(picked['partyId']);
      _partyName = mStr(picked['partyName']);
    });
  }

  Future<void> _quickSupplier() async {
    final supplier = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _QuickSupplierSheet(service: _service),
    );
    if (supplier == null || !mounted) return;
    setState(() {
      _partyId = mInt(supplier['partyId']);
      _partyName = mStr(supplier['partyName']);
    });
  }

  Future<void> _pickWarehouse() async {
    final picked = await matPick(
      context,
      title: 'مخزن الخامات الوجهة',
      items: _warehouses,
      labelOf: (w) => mStr(w['warehouseName']),
      subtitleOf: (w) => mStr(w['location']),
      searchHint: 'بحث باسم المخزن',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _warehouseId = mInt(picked['warehouseId']);
      _warehouseName = mStr(picked['warehouseName']);
    });
  }

  Future<void> _pickApprovedRequest() async {
    final picked = await matPick(
      context,
      title: 'اختيار من طلب شراء معتمد',
      items: _approvedRequests,
      labelOf: (r) =>
          '${mStr(r['requestNumber'])} — ${mStr(r['requestingDepartment'])}',
      subtitleOf: (r) =>
          'المتبقي القابل للشراء ${mQty(r['remainingApprovedTotal'])}'
          '${mStr(r['warehouseName']).isEmpty ? '' : ' — ${mStr(r['warehouseName'])}'}',
      searchHint: 'بحث برقم الطلب أو الجهة الطالبة',
    );
    if (picked == null || !mounted) return;
    await _applyApprovedRequest(mInt(picked['requestId']));
  }

  Future<void> _pickMaterial(_InvoiceLineDraft line) async {
    final picked = await matPick(
      context,
      title: 'اختيار الخامة',
      items: _materials,
      labelOf: (m) => '${mStr(m['code'])} — ${mStr(m['name'])}',
      subtitleOf: (m) => 'الوحدة: ${mStr(m['unit'])}',
      searchHint: 'بحث بالكود أو الاسم',
    );
    if (picked == null || !mounted) return;
    setState(() {
      line.materialId = mInt(picked['materialId']);
      line.materialLabel = '${mStr(picked['code'])} — ${mStr(picked['name'])}';
      line.unit.text = mStr(picked['unit']);
      line.allocationId = null;
      line.allocationLabel = '';
      line.allocationCap = null;
    });
    _loadLastPrice(line);
  }

  Future<void> _save() async {
    final body = <String, dynamic>{
      'partyId': _partyId,
      'warehouseId': _warehouseId,
      'invoiceDate': mApiDate(_invoiceDate),
      'supplierInvoiceNumber': _supplierInvoiceNumber.text.trim(),
      'dueDate': _dueDate == null ? null : mApiDate(_dueDate!),
      'discountAmount': _discountValue,
      'notes': _notes.text.trim(),
      'purchaseRequestId': _purchaseRequestId,
      'lines': [
        for (final line in _lines)
          {
            'materialId': line.materialId,
            'quantity': double.tryParse(line.quantity.text.trim()),
            'unit': line.unit.text.trim(),
            'unitPrice': double.tryParse(line.unitPrice.text.trim()),
            'notes': line.notes.text.trim(),
            'purchaseRequestAllocationId': line.allocationId,
          },
      ],
    };
    setState(() => _busy = true);
    try {
      final result = _isNew
          ? await _service.createInvoice(body)
          : await _service.updateInvoice(widget.invoiceId!, body);
      if (!mounted) return;
      matSnack(context, mStr(result['message'], 'تم حفظ الفاتورة'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) matSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.cancel_rounded,
      title: 'إلغاء الفاتورة',
      message: 'ستُلغى فاتورة شراء الخامات $_invoiceNumber. '
          'لا يمكن إلغاء فاتورة مستلَمة.',
      confirmLabel: 'إلغاء الفاتورة',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final result = await _service.cancelInvoice(widget.invoiceId!);
      if (!mounted) return;
      matSnack(context, mStr(result['message'], 'أُلغيت الفاتورة'));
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
        title: _isNew
            ? 'فاتورة شراء خامات جديدة'
            : 'فاتورة شراء الخامات $_invoiceNumber',
      ),
      body: _loading
          ? Center(
              child: CircularProgressIndicator(
                color: AppColors.classicGold(isDark),
              ),
            )
          : _error != null
              ? AppError(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.xl,
                  ),
                  children: [
                    mAnchor(
                      context,
                      icon: Icons.receipt_long_rounded,
                      title: 'فاتورة شراء خامات',
                      subtitle: _invoiceNumber.isEmpty
                          ? 'رقم الفاتورة يولّد عند الحفظ'
                          : 'رقم الفاتورة: $_invoiceNumber',
                      trailing: _isNew
                          ? null
                          : matInvoiceStatusBadge(isDark, {
                              'status': _status,
                              'isReceived': _isReceived,
                            }),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (_readOnly) ...[
                      MatCard(
                        icon: Icons.visibility_rounded,
                        title: _isReceived
                            ? 'هذه الفاتورة مستلَمة — العرض للاطّلاع فقط.'
                            : _status == 'Cancelled'
                                ? 'هذه الفاتورة ملغاة — العرض للاطّلاع فقط.'
                                : 'صلاحيتك للعرض فقط دون إنشاء أو تعديل.',
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: MatPickerField(
                                  label: 'المورّد',
                                  value: _partyName,
                                  hint: 'ابحث باسم المورّد أو هاتفه',
                                  icon: Icons.storefront_rounded,
                                  requiredMark: true,
                                  onTap: _readOnly ? null : _pickSupplier,
                                ),
                              ),
                              if (!_readOnly) ...[
                                const SizedBox(width: AppSpacing.sm),
                                MChip(
                                  label: 'مورد جديد',
                                  icon: Icons.person_add_rounded,
                                  active: false,
                                  onTap: _quickSupplier,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          MatPickerField(
                            label: 'مخزن الخامات الوجهة',
                            value: _warehouseName,
                            hint: 'اختيار مخزن خامات معيّن',
                            icon: Icons.warehouse_rounded,
                            requiredMark: true,
                            onTap: _readOnly ? null : _pickWarehouse,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: MDateField(
                                  label: 'تاريخ الفاتورة *',
                                  value: _invoiceDate,
                                  onChanged: _readOnly
                                      ? (_) {}
                                      : (value) => setState(
                                            () => _invoiceDate =
                                                value ?? _invoiceDate,
                                          ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: MDateField(
                                  label: 'تاريخ الاستحقاق',
                                  value: _dueDate,
                                  clearable: true,
                                  onChanged: _readOnly
                                      ? (_) {}
                                      : (value) =>
                                          setState(() => _dueDate = value),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          MTextField(
                            label: 'رقم فاتورة المورّد',
                            controller: _supplierInvoiceNumber,
                          ),
                          if (_purchaseRequestNumber.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.md),
                            mInfoLine(
                              context,
                              isDark,
                              'رقم الطلب على الفاتورة',
                              _purchaseRequestNumber,
                              strong: true,
                            ),
                          ],
                          if (!_isNew) ...[
                            const SizedBox(height: AppSpacing.sm),
                            mInfoLine(
                              context,
                              isDark,
                              'المرفق',
                              _attachmentsCount > 0
                                  ? 'مرفق ($_attachmentsCount)'
                                  : 'بلا مرفق',
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (!_readOnly && _isNew) ...[
                      Row(
                        children: [
                          Expanded(
                            child: MActionButton(
                              label: 'اختيار من طلب شراء معتمد',
                              icon: Icons.assignment_turned_in_rounded,
                              color: AppColors.classicSuccess(isDark),
                              busy: _busy,
                              onTap: _approvedRequests.isEmpty
                                  ? null
                                  : _pickApprovedRequest,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: MActionButton(
                              label: 'شراء مباشر دون طلب',
                              icon: Icons.receipt_long_rounded,
                              color: AppColors.classicInfo(isDark),
                              busy: _busy,
                              onTap: () => setState(() {
                                _purchaseRequestId = null;
                                _purchaseRequestNumber = '';
                                for (final line in _lines) {
                                  line.allocationId = null;
                                  line.allocationLabel = '';
                                  line.allocationCap = null;
                                }
                              }),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    matSectionTitle(
                      context,
                      icon: Icons.list_alt_rounded,
                      title: 'بنود الفاتورة',
                      subtitle: _purchaseRequestId == null
                          ? 'شراء مباشر دون طلب'
                          : 'سقف فاتورة الشراء هو المتبقي المعتمد لكل توزيع',
                      trailing: _readOnly
                          ? null
                          : MChip(
                              label: 'إضافة بند',
                              icon: Icons.add_rounded,
                              active: false,
                              onTap: () => setState(
                                () => _lines.add(_InvoiceLineDraft()),
                              ),
                            ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (var i = 0; i < _lines.length; i++) ...[
                      _lineCard(_lines[i], i),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          mInfoLine(
                            context,
                            isDark,
                            'مجموع البنود',
                            matMoney(_total),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          MTextField(
                            label: 'الخصم',
                            controller: _discount,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          mInfoLine(
                            context,
                            isDark,
                            'الإجمالي النهائي',
                            matMoney(_grandTotal),
                            strong: true,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          MTextField(
                            label: 'ملاحظات',
                            controller: _notes,
                            maxLines: 2,
                          ),
                        ],
                      ),
                    ),
                    if (!_readOnly) ...[
                      const SizedBox(height: AppSpacing.md),
                      MActionButton(
                        label: _isNew ? 'حفظ الفاتورة' : 'حفظ التعديلات',
                        icon: Icons.save_rounded,
                        color: AppColors.classicGold(isDark),
                        busy: _busy,
                        onTap: _save,
                      ),
                    ],
                    if (!_isNew &&
                        _canWrite &&
                        !_isReceived &&
                        _status != 'Cancelled') ...[
                      const SizedBox(height: AppSpacing.sm),
                      MActionButton(
                        label: 'إلغاء الفاتورة',
                        icon: Icons.cancel_rounded,
                        color: AppColors.classicError(isDark),
                        busy: _busy,
                        onTap: _cancel,
                      ),
                    ],
                  ],
                ),
    );
  }

  Widget _lineCard(_InvoiceLineDraft line, int index) {
    final isDark = _isDark;
    final quantity = double.tryParse(line.quantity.text.trim()) ?? 0;
    final overCap =
        line.allocationCap != null && quantity > line.allocationCap!;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: matSectionTitle(
                  context,
                  icon: Icons.category_rounded,
                  title: 'بند ${index + 1}',
                ),
              ),
              if (!_readOnly && _lines.length > 1)
                IconButton(
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.classicError(isDark),
                  ),
                  tooltip: 'حذف البند',
                  onPressed: () => setState(() {
                    _lines.removeAt(index).dispose();
                  }),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          MatPickerField(
            label: 'الخامة',
            value: line.materialLabel,
            hint: 'اختيار خامة من الكتالوج',
            icon: Icons.category_rounded,
            requiredMark: true,
            onTap: _readOnly ? null : () => _pickMaterial(line),
          ),
          if (line.allocationLabel.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            mInfoLine(
              context,
              isDark,
              'التوزيع المعتمد',
              line.allocationLabel,
            ),
          ],
          if (line.allocationCap != null)
            mInfoLine(
              context,
              isDark,
              'سقف المتبقي المعتمد للفاتورة',
              mQty(line.allocationCap),
              strong: true,
            ),
          if (overCap)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 17,
                    color: AppColors.classicError(isDark),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'الكمية تتجاوز سقف التوزيع',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.classicError(isDark),
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: MTextField(
                  label: 'الكمية',
                  controller: line.quantity,
                  requiredMark: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: MTextField(label: 'الوحدة', controller: line.unit),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: MTextField(
                  label: 'سعر الوحدة',
                  controller: line.unitPrice,
                  requiredMark: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          if (line.lastPrice != null) ...[
            const SizedBox(height: AppSpacing.sm),
            mInfoLine(
              context,
              isDark,
              'آخر سعر شراء',
              matMoney(line.lastPrice),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          mInfoLine(
            context,
            isDark,
            'إجمالي البند',
            matMoney(line.lineTotal),
            strong: true,
          ),
          const SizedBox(height: AppSpacing.sm),
          MTextField(label: 'ملاحظات البند', controller: line.notes),
        ],
      ),
    );
  }
}

/// إضافة مورّد خامات سريع بجانب حقل المورّد كما في بلازور:
/// الاسم والهاتف والعنوان والرقم الضريبي والرصيد الافتتاحي ونوعه.
class _QuickSupplierSheet extends StatefulWidget {
  final MaterialsService service;

  const _QuickSupplierSheet({required this.service});

  @override
  State<_QuickSupplierSheet> createState() => _QuickSupplierSheetState();
}

class _QuickSupplierSheetState extends State<_QuickSupplierSheet> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _address = TextEditingController();
  final TextEditingController _taxNumber = TextEditingController();
  final TextEditingController _openingBalance = TextEditingController();
  String _balanceType = 'C';
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _taxNumber.dispose();
    _openingBalance.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final result = await widget.service.createQuickSupplier({
        'partyName': _name.text.trim(),
        'phone': _phone.text.trim(),
        'address': _address.text.trim(),
        'taxNumber': _taxNumber.text.trim(),
        'openingBalance': _openingBalance.text.trim().isEmpty
            ? null
            : double.tryParse(_openingBalance.text.trim()),
        'balanceType': _balanceType,
      });
      if (!mounted) return;
      matSnack(context, mStr(result['message'], 'أُضيف المورّد'));
      Navigator.pop(context, mMap(result['supplier']));
    } catch (e) {
      if (mounted) matSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.lg,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              matSectionTitle(
                context,
                icon: Icons.person_add_rounded,
                title: 'مورد خامات جديد',
                subtitle: 'يُختار في الفاتورة فور إضافته',
              ),
              const SizedBox(height: AppSpacing.md),
              MTextField(
                label: 'اسم المورد',
                controller: _name,
                requiredMark: true,
              ),
              const SizedBox(height: AppSpacing.md),
              MTextField(
                label: 'الهاتف',
                controller: _phone,
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: AppSpacing.md),
              MTextField(label: 'العنوان', controller: _address),
              const SizedBox(height: AppSpacing.md),
              MTextField(label: 'الرقم الضريبي', controller: _taxNumber),
              const SizedBox(height: AppSpacing.md),
              MTextField(
                label: 'الرصيد الافتتاحي',
                controller: _openingBalance,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              MDropdown(
                label: 'نوع الرصيد',
                value: _balanceType == 'D' ? 'مدين — لنا عنده' : 'دائن — له عندنا',
                options: const ['دائن — له عندنا', 'مدين — لنا عنده'],
                onChanged: (value) => setState(
                  () => _balanceType =
                      value != null && value.startsWith('مدين') ? 'D' : 'C',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              MActionButton(
                label: 'إضافة المورّد واختياره',
                icon: Icons.person_add_rounded,
                color: AppColors.classicGold(isDark),
                busy: _busy,
                onTap: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
