import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/materials_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import 'materials_common.dart';

/// كتالوج الخامات — بحث بالكود أو الاسم، إضافة وتعديل وإيقاف
/// للأدمن وصلاحية المصنع وأمين مخزن الخامات، وقسم تعيين مخازن
/// الخامات (عرضه للأدمن ومدير الحسابات، والتعيين للأدمن فقط،
/// ومخازن فرع المصنع وحدها). الكود يولّد تلقائيًا عند الحفظ.
class MaterialCatalogScreen extends StatefulWidget {
  final int userId;
  final String username;
  final Map<String, dynamic>? debugSnapshot;

  const MaterialCatalogScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<MaterialCatalogScreen> createState() => _MaterialCatalogScreenState();
}

class _MaterialCatalogScreenState extends State<MaterialCatalogScreen> {
  final MaterialsService _service = MaterialsService();
  final TextEditingController _search = TextEditingController();

  Map<String, dynamic> _data = {};
  List<Map<String, dynamic>> _factoryWarehouses = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  List<Map<String, dynamic>> get _materials => mList(_data['materials']);
  bool get _canManage => matPerm(_data, 'canManageCatalog');
  bool get _canViewDesignation => matPerm(_data, 'canViewDesignation');
  bool get _isAdmin => matPerm(_data, 'isAdmin');

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _data = snapshot;
      _factoryWarehouses = mList(snapshot['factoryWarehouses']);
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
      final data = await _service.getCatalog(
        search: _search.text.trim().isEmpty ? null : _search.text.trim(),
      );
      var warehouses = <Map<String, dynamic>>[];
      if (matPerm(data, 'canViewDesignation')) {
        final factory = await _service.getFactoryWarehouses();
        warehouses = mList(factory['warehouses']);
      }
      if (!mounted) return;
      setState(() {
        _data = data;
        _factoryWarehouses = warehouses;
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

  Future<void> _editMaterial([Map<String, dynamic>? material]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _MaterialFormSheet(
        service: _service,
        material: material,
      ),
    );
    if (saved == true && mounted) _load();
  }

  Future<void> _toggleDesignation(Map<String, dynamic> warehouse) async {
    final designated = mBool(warehouse['isDesignated']);
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.warehouse_rounded,
      title: designated ? 'إلغاء تعيين المخزن' : 'تعيين مخزن خامات',
      message: designated
          ? 'سيُلغى تعيين «${mStr(warehouse['warehouseName'])}» مخزن خامات. '
              'لا يجوز ذلك إن كان له رصيد أو حركات خامات.'
          : 'سيُعيَّن «${mStr(warehouse['warehouseName'])}» مخزن خامات '
              'على فرع المصنع.',
      confirmLabel: designated ? 'إلغاء التعيين' : 'تعيين مخزن خامات',
      danger: designated,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final warehouseId = mInt(warehouse['warehouseId']);
      final result = designated
          ? await _service.undesignateWarehouse(warehouseId)
          : await _service.designateWarehouse(warehouseId);
      if (!mounted) return;
      matSnack(context, mStr(result['message'], 'تمت العملية بنجاح'));
      _load();
    } catch (e) {
      if (mounted) matSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final activeCount = _materials.where((m) => mBool(m['isActive'])).length;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.materialsCatalog),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'كتالوج الخامات',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _load,
          ),
        ],
      ),
      floatingActionButton: _canManage
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
              onPressed: () => _editMaterial(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('خامة جديدة'),
            )
          : null,
      body: MatListBody(
        loading: _loading,
        error: _error,
        isEmpty: _materials.isEmpty,
        emptyMessage: 'لا توجد خامات بعد',
        emptyIcon: Icons.category_rounded,
        onRefresh: _load,
        children: [
          mAnchor(
            context,
            icon: Icons.category_rounded,
            title: 'كتالوج الخامات',
            subtitle: 'خامات المصنع المستقلة: كود ووحدة وحد أدنى اختياري '
                'لإعادة الطلب',
          ),
          const SizedBox(height: AppSpacing.md),
          MSearchBar(
            controller: _search,
            hint: 'بحث بالكود أو الاسم',
            onSearch: _load,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: MStatTile(
                  label: 'الخامات',
                  count: _materials.length,
                  icon: Icons.category_rounded,
                  color: AppColors.classicGold(isDark),
                  selected: true,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: MStatTile(
                  label: 'نشطة',
                  count: activeCount,
                  icon: Icons.check_circle_rounded,
                  color: AppColors.classicSuccess(isDark),
                  selected: false,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: MStatTile(
                  label: 'موقوفة',
                  count: _materials.length - activeCount,
                  icon: Icons.pause_circle_rounded,
                  color: AppColors.classicWarning(isDark),
                  selected: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          for (final material in _materials) ...[
            MatCard(
              icon: Icons.category_rounded,
              title: mStr(material['name']),
              badge: StatusBadge(
                label: mBool(material['isActive']) ? 'نشطة' : 'موقوفة',
                color: mBool(material['isActive'])
                    ? AppColors.classicSuccess(isDark)
                    : AppColors.classicWarning(isDark),
                icon: mBool(material['isActive'])
                    ? Icons.check_circle_rounded
                    : Icons.pause_circle_rounded,
                small: true,
              ),
              lines: [
                mInfoLine(context, isDark, 'الكود', mStr(material['code'])),
                mInfoLine(context, isDark, 'الوحدة', mStr(material['unit'])),
                if (material['minLevel'] != null)
                  mInfoLine(
                    context,
                    isDark,
                    'الحد الأدنى',
                    '${mQty(material['minLevel'])} ${mStr(material['unit'])}',
                  ),
                if (mStr(material['notes']).isNotEmpty)
                  mInfoLine(context, isDark, 'ملاحظات', mStr(material['notes'])),
              ],
              onTap: _canManage ? () => _editMaterial(material) : null,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (_canViewDesignation) ...[
            const SizedBox(height: AppSpacing.sm),
            matSectionTitle(
              context,
              icon: Icons.warehouse_rounded,
              title: 'تعيين مخازن الخامات',
              subtitle: 'مخازن فرع المصنع وحدها، والتعيين وإلغاؤه للأدمن فقط',
            ),
            const SizedBox(height: AppSpacing.sm),
            if (_factoryWarehouses.isEmpty)
              const AppEmpty(
                message: 'لا توجد مخازن على فرع المصنع.',
                icon: Icons.warehouse_rounded,
              ),
            for (final warehouse in _factoryWarehouses) ...[
              MatCard(
                icon: Icons.warehouse_rounded,
                title: mStr(warehouse['warehouseName']),
                badge: StatusBadge(
                  label: mBool(warehouse['isDesignated'])
                      ? 'معيّن'
                      : 'غير معيّن',
                  color: mBool(warehouse['isDesignated'])
                      ? AppColors.classicSuccess(isDark)
                      : AppColors.classicWarning(isDark),
                  icon: mBool(warehouse['isDesignated'])
                      ? Icons.verified_rounded
                      : Icons.schedule_rounded,
                  small: true,
                ),
                lines: [
                  if (mStr(warehouse['location']).isNotEmpty)
                    mInfoLine(
                      context,
                      isDark,
                      'الموقع',
                      mStr(warehouse['location']),
                    ),
                  if (mStr(warehouse['designatedBy']).isNotEmpty)
                    mInfoLine(
                      context,
                      isDark,
                      'عيّنه',
                      mStr(warehouse['designatedBy']),
                    ),
                ],
                footer: _isAdmin
                    ? MActionButton(
                        label: mBool(warehouse['isDesignated'])
                            ? 'إلغاء التعيين'
                            : 'تعيين مخزن خامات',
                        icon: Icons.warehouse_rounded,
                        color: mBool(warehouse['isDesignated'])
                            ? AppColors.classicError(isDark)
                            : AppColors.classicGold(isDark),
                        busy: _busy,
                        onTap: () => _toggleDesignation(warehouse),
                      )
                    : null,
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ],
        ],
      ),
    );
  }
}

/// نموذج خامة: الاسم والوحدة والحد الأدنى والنشاط والملاحظات.
/// الكود عند الإنشاء يولّد تلقائيًا، وعند التعديل قابل للتحرير.
class _MaterialFormSheet extends StatefulWidget {
  final MaterialsService service;
  final Map<String, dynamic>? material;

  const _MaterialFormSheet({required this.service, this.material});

  @override
  State<_MaterialFormSheet> createState() => _MaterialFormSheetState();
}

class _MaterialFormSheetState extends State<_MaterialFormSheet> {
  late final TextEditingController _code;
  late final TextEditingController _name;
  late final TextEditingController _unit;
  late final TextEditingController _minLevel;
  late final TextEditingController _notes;
  late bool _isActive;
  bool _busy = false;

  bool get _isNew => widget.material == null;

  @override
  void initState() {
    super.initState();
    final material = widget.material ?? {};
    _code = TextEditingController(text: mStr(material['code']));
    _name = TextEditingController(text: mStr(material['name']));
    _unit = TextEditingController(text: mStr(material['unit']));
    _minLevel = TextEditingController(
      text: material['minLevel'] == null ? '' : mQty(material['minLevel']),
    );
    _notes = TextEditingController(text: mStr(material['notes']));
    _isActive = widget.material == null || mBool(material['isActive']);
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    _unit.dispose();
    _minLevel.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final body = <String, dynamic>{
        if (!_isNew) 'code': _code.text.trim(),
        'name': _name.text.trim(),
        'unit': _unit.text.trim(),
        'minLevel': _minLevel.text.trim().isEmpty
            ? null
            : double.tryParse(_minLevel.text.trim()),
        'isActive': _isActive,
        'notes': _notes.text.trim(),
      };
      final result = _isNew
          ? await widget.service.createMaterial(body)
          : await widget.service.updateMaterial(
              mInt(widget.material!['materialId']),
              body,
            );
      if (!mounted) return;
      matSnack(context, mStr(result['message'], 'تم الحفظ بنجاح'));
      Navigator.pop(context, true);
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
                icon: Icons.category_rounded,
                title: _isNew ? 'خامة جديدة' : 'تعديل خامة',
                subtitle: _isNew
                    ? 'يُولّد كود الخامة تلقائيًا عند الحفظ'
                    : 'الكود والاسم والوحدة والحد الأدنى',
              ),
              const SizedBox(height: AppSpacing.md),
              if (!_isNew) ...[
                MTextField(label: 'كود الخامة', controller: _code),
                const SizedBox(height: AppSpacing.md),
              ],
              MTextField(
                label: 'اسم الخامة',
                controller: _name,
                requiredMark: true,
              ),
              const SizedBox(height: AppSpacing.md),
              MTextField(
                label: 'وحدة القياس',
                controller: _unit,
                requiredMark: true,
                hint: 'مثال: لوح، متر، كيلو',
              ),
              const SizedBox(height: AppSpacing.md),
              MTextField(
                label: 'الحد الأدنى (اختياري)',
                controller: _minLevel,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                hint: 'نقطة إعادة الطلب',
              ),
              const SizedBox(height: AppSpacing.md),
              MTextField(label: 'ملاحظات', controller: _notes, maxLines: 2),
              const SizedBox(height: AppSpacing.md),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'الخامة نشطة',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w700,
                      ),
                ),
                value: _isActive,
                activeThumbColor: AppColors.gold,
                onChanged: (value) => setState(() => _isActive = value),
              ),
              const SizedBox(height: AppSpacing.sm),
              MActionButton(
                label: 'حفظ',
                icon: Icons.save_rounded,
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
