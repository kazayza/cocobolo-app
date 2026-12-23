import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/materials_service.dart';
import '../../widgets/design_kit.dart';
import 'materials_common.dart';

/// نموذج طلب شراء خامات: الجهة الطالبة والسبب ومخزن الوجهة،
/// وبنود موزعة على جوب أوردرات عملاء أو مخزون عام ومجموع
/// التوزيع يساوي المطلوب. الحفظ مسودة، والإرسال من التفاصيل
/// إلى صلاحية المصنع. كميات فقط بلا أسعار.
class MaterialRequestFormScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// طلب قائم للتعديل (مسودة الطالب أو مراجعة المصنع).
  final int? requestId;
  final Map<String, dynamic>? debugSnapshot;

  const MaterialRequestFormScreen({
    super.key,
    required this.userId,
    required this.username,
    this.requestId,
    this.debugSnapshot,
  });

  @override
  State<MaterialRequestFormScreen> createState() =>
      _MaterialRequestFormScreenState();
}

class _AllocDraft {
  int? executionOrderId;
  String label;
  final TextEditingController quantity;

  _AllocDraft({
    this.executionOrderId,
    this.label = 'مخزون عام',
    String quantity = '',
  }) : quantity = TextEditingController(text: quantity);

  void dispose() => quantity.dispose();
}

class _LineDraft {
  int? materialId;
  String materialLabel = '';
  final TextEditingController unit = TextEditingController();
  final TextEditingController quantity = TextEditingController();
  final TextEditingController notes = TextEditingController();
  final List<_AllocDraft> allocations = [_AllocDraft()];

  void dispose() {
    quantity.dispose();
    unit.dispose();
    notes.dispose();
    for (final alloc in allocations) {
      alloc.dispose();
    }
  }
}

class _MaterialRequestFormScreenState
    extends State<MaterialRequestFormScreen> {
  final MaterialsService _service = MaterialsService();
  final TextEditingController _department = TextEditingController();
  final TextEditingController _reason = TextEditingController();

  Map<String, dynamic> _options = {};
  int? _warehouseId;
  String _warehouseName = '';
  String _requestNumber = '';
  final List<_LineDraft> _lines = [_LineDraft()];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isNew => widget.requestId == null;
  List<Map<String, dynamic>> get _materials => mList(_options['materials']);
  List<Map<String, dynamic>> get _warehouses => mList(_options['warehouses']);
  List<Map<String, dynamic>> get _jobOrders => mList(_options['jobOrders']);

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _options = snapshot;
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _department.dispose();
    _reason.dispose();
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
      final options = await _service.getRequestOptions();
      if (!mounted) return;
      setState(() => _options = options);
      final requestId = widget.requestId;
      if (requestId != null) {
        final data = await _service.getRequest(requestId);
        if (!mounted) return;
        _fillFrom(mMap(data['request']));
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

  void _fillFrom(Map<String, dynamic> request) {
    _requestNumber = mStr(request['requestNumber']);
    _department.text = mStr(request['requestingDepartment']);
    _reason.text = mStr(request['reason']);
    _warehouseId = request['warehouseId'] == null
        ? null
        : mInt(request['warehouseId']);
    _warehouseName = mStr(request['warehouseName']);
    for (final line in _lines) {
      line.dispose();
    }
    _lines.clear();
    for (final raw in mList(request['lines'])) {
      final line = _LineDraft()
        ..materialId = mInt(raw['materialId'])
        ..materialLabel =
            '${mStr(raw['materialCode'])} — ${mStr(raw['materialName'])}'
        ..unit.text = mStr(raw['unit']);
      line.quantity.text = mQty(raw['requestedQuantity']);
      line.notes.text = mStr(raw['notes']);
      line.allocations.clear();
      for (final alloc in mList(raw['allocations'])) {
        line.allocations.add(
          _AllocDraft(
            executionOrderId: alloc['executionOrderId'] == null
                ? null
                : mInt(alloc['executionOrderId']),
            label: mStr(alloc['label'], 'مخزون عام'),
            quantity: mQty(alloc['requestedQuantity']),
          ),
        );
      }
      if (line.allocations.isEmpty) line.allocations.add(_AllocDraft());
      _lines.add(line);
    }
    if (_lines.isEmpty) _lines.add(_LineDraft());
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

  Future<void> _pickMaterial(_LineDraft line) async {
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
    });
  }

  Future<void> _pickAllocation(_AllocDraft alloc) async {
    final items = <Map<String, dynamic>>[
      {'executionOrderId': null, 'label': 'مخزون عام'},
      ..._jobOrders,
    ];
    final picked = await matPick(
      context,
      title: 'التوزيع على جوب أوردر أو مخزون عام',
      items: items,
      labelOf: (j) => mStr(j['label']),
      searchHint: 'بحث برقم الجوب أوردر أو العميل',
    );
    if (picked == null || !mounted) return;
    setState(() {
      alloc.executionOrderId = picked['executionOrderId'] == null
          ? null
          : mInt(picked['executionOrderId']);
      alloc.label = mStr(picked['label'], 'مخزون عام');
    });
  }

  Future<void> _save({required bool submitAfter}) async {
    final body = <String, dynamic>{
      'requestingDepartment': _department.text.trim(),
      'reason': _reason.text.trim(),
      'warehouseId': _warehouseId,
      'lines': [
        for (final line in _lines)
          {
            'materialId': line.materialId,
            'requestedQuantity': double.tryParse(line.quantity.text.trim()),
            'unit': line.unit.text.trim(),
            'notes': line.notes.text.trim(),
            'allocations': [
              for (final alloc in line.allocations)
                {
                  'executionOrderId': alloc.executionOrderId,
                  'requestedQuantity':
                      double.tryParse(alloc.quantity.text.trim()),
                },
            ],
          },
      ],
    };
    setState(() => _busy = true);
    try {
      final result = _isNew
          ? await _service.createRequest(body)
          : await _service.updateRequest(widget.requestId!, body);
      if (!mounted) return;
      matSnack(context, mStr(result['message'], 'تم حفظ الطلب'));
      if (submitAfter) {
        final submitted =
            await _service.submitRequest(mInt(result['requestId']));
        if (!mounted) return;
        matSnack(context, mStr(submitted['message'], 'أُرسل الطلب'));
      }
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
            ? 'طلب شراء خامات جديد'
            : 'طلب شراء الخامات $_requestNumber',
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
                      icon: Icons.assignment_rounded,
                      title: 'طلب شراء خامات',
                      subtitle: 'استكمال خامات جوب أوردرات جارية ومخزون عام',
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          MTextField(
                            label: 'الجهة الطالبة',
                            controller: _department,
                            requiredMark: true,
                            hint: 'مثال: قسم النجارة',
                          ),
                          const SizedBox(height: AppSpacing.md),
                          MTextField(
                            label: 'السبب',
                            controller: _reason,
                            maxLines: 2,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          MatPickerField(
                            label: 'مخزن الخامات الوجهة',
                            value: _warehouseName,
                            hint: 'اختيار مخزن خامات معيّن',
                            icon: Icons.warehouse_rounded,
                            onTap: _pickWarehouse,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    matSectionTitle(
                      context,
                      icon: Icons.list_alt_rounded,
                      title: 'بنود الطلب وتوزيعها',
                      subtitle: 'مجموع توزيع البند يساوي كميته المطلوبة',
                      trailing: MChip(
                        label: 'إضافة بند',
                        icon: Icons.add_rounded,
                        active: false,
                        onTap: () => setState(() => _lines.add(_LineDraft())),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (var i = 0; i < _lines.length; i++) ...[
                      _lineCard(_lines[i], i),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: MActionButton(
                            label: 'حفظ مسودة',
                            icon: Icons.save_rounded,
                            color: AppColors.classicGold(isDark),
                            busy: _busy,
                            onTap: () => _save(submitAfter: false),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: MActionButton(
                            label: 'حفظ وإرسال للمصنع',
                            icon: Icons.send_rounded,
                            color: AppColors.classicInfo(isDark),
                            busy: _busy,
                            onTap: () => _save(submitAfter: true),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
    );
  }

  Widget _lineCard(_LineDraft line, int index) {
    final isDark = _isDark;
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
              if (_lines.length > 1)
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
            onTap: () => _pickMaterial(line),
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: MTextField(
                  label: 'الكمية المطلوبة',
                  controller: line.quantity,
                  requiredMark: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: MTextField(
                  label: 'الوحدة',
                  controller: line.unit,
                  hint: 'من الكتالوج',
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          matSectionTitle(
            context,
            icon: Icons.account_tree_rounded,
            title: 'التوزيع',
            subtitle: 'جوب أوردر + مخزون عام',
            trailing: MChip(
              label: 'توزيع على جوب أوردر آخر',
              icon: Icons.add_rounded,
              active: false,
              onTap: () => setState(() => line.allocations.add(_AllocDraft())),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (var j = 0; j < line.allocations.length; j++) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: MatPickerField(
                    label: 'التوزيع ${j + 1}',
                    value: line.allocations[j].label,
                    hint: 'مخزون عام أو جوب أوردر',
                    icon: Icons.account_tree_rounded,
                    onTap: () => _pickAllocation(line.allocations[j]),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 2,
                  child: MTextField(
                    label: 'الكمية',
                    controller: line.allocations[j].quantity,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                if (line.allocations.length > 1)
                  IconButton(
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.classicError(isDark),
                    ),
                    tooltip: 'حذف التوزيع',
                    onPressed: () => setState(() {
                      line.allocations.removeAt(j).dispose();
                    }),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          _allocationSumLine(line),
          const SizedBox(height: AppSpacing.sm),
          MTextField(label: 'ملاحظات البند', controller: line.notes),
        ],
      ),
    );
  }

  Widget _allocationSumLine(_LineDraft line) {
    final isDark = _isDark;
    final requested = double.tryParse(line.quantity.text.trim()) ?? 0;
    final allocated = line.allocations.fold<double>(
      0,
      (sum, alloc) => sum + (double.tryParse(alloc.quantity.text.trim()) ?? 0),
    );
    final balanced = (allocated - requested).abs() < 0.0005;
    return Row(
      children: [
        Icon(
          balanced ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
          size: 17,
          color: balanced
              ? AppColors.classicSuccess(isDark)
              : AppColors.classicWarning(isDark),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'مجموع التوزيع ${mQty(allocated)} من المطلوب ${mQty(requested)}'
            '${balanced ? '' : ' — يجب أن يتساويا'}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
          ),
        ),
      ],
    );
  }
}
