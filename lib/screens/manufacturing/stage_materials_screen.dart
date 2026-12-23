import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/manufacturing_service.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import 'manufacturing_common.dart';

/// الخامات المتوقعة لمرحلة — قائمة وإضافة وتعديل وحذف بتأكيد
/// عند سماح الخادم (canEdit: مسؤول المرحلة أو مخططها أو الأدمن،
/// ويُشعر المسؤول بالتغيير من الخادم). لا أسعار خامات هنا.
class StageMaterialsScreen extends StatefulWidget {
  final int stageId;
  final String stageName;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const StageMaterialsScreen({
    super.key,
    required this.stageId,
    required this.stageName,
    this.debugSnapshot,
  });

  @override
  State<StageMaterialsScreen> createState() => _StageMaterialsScreenState();
}

class _StageMaterialsScreenState extends State<StageMaterialsScreen> {
  final ManufacturingService _service = ManufacturingService();

  bool _canEdit = false;
  List<Map<String, dynamic>> _materials = [];
  bool _loading = true;
  String? _error;
  bool _changed = false;
  final Set<int> _busyIds = {};

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _apply(snapshot);
      _loading = false;
    } else {
      _load();
    }
  }

  void _apply(Map<String, dynamic> data) {
    _canEdit = mBool(data['canEdit']);
    _materials = mList(data['materials']);
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getStageMaterials(widget.stageId);
      if (!mounted) return;
      setState(() {
        _apply(data);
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

  Future<void> _addOrEdit([Map<String, dynamic>? existing]) async {
    if (_isDebug) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _MaterialDialog(
        service: _service,
        stageId: widget.stageId,
        stageName: widget.stageName,
        existing: existing,
      ),
    );
    if (saved == true) {
      _changed = true;
      await _load();
    }
  }

  Future<void> _delete(Map<String, dynamic> material) async {
    final requestId = mInt(material['requestId']);
    if (requestId <= 0 || _busyIds.contains(requestId)) return;
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.delete_outline_rounded,
      title: 'حذف الخامة المتوقعة',
      subtitle: widget.stageName,
      message:
          'سيتم حذف خامة ${mStr(material['materialName'])} من خامات المرحلة المتوقعة. متابعة؟',
      confirmLabel: 'حذف',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busyIds.add(requestId));
    try {
      final res = await _service.deleteStageMaterial(requestId);
      _changed = true;
      if (mounted) {
        mSnack(context, mStr(res['message'], 'تم حذف الخامة المتوقعة'));
      }
      await _load();
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(requestId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: AppColors.classicBg(isDark),
        appBar: mAppBar(
          context,
          title: 'الخامات المتوقعة',
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'تحديث',
              onPressed: _load,
            ),
          ],
        ),
        body: RefreshIndicator(
          color: AppColors.classicGold(isDark),
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              mAnchor(
                context,
                icon: Icons.inventory_2_rounded,
                title: 'خامات مرحلة ${widget.stageName}',
                subtitle: _loading
                    ? 'جارٍ تحميل الخامات المتوقعة…'
                    : '${_materials.length} خامة متوقعة'
                        '${_canEdit ? '' : ' — للعرض فقط'}',
              ),
              const SizedBox(height: 12),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: AppLoading(message: 'جارٍ تحميل الخامات…'),
                )
              else if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: AppError(message: _error!, onRetry: _load),
                )
              else if (_materials.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: AppEmpty(
                    message: 'لا توجد خامات متوقعة',
                    hint: _canEdit
                        ? 'أضف أول خامة متوقعة لهذه المرحلة'
                        : 'لم تُسجَّل خامات متوقعة لهذه المرحلة بعد',
                    icon: Icons.inventory_2_rounded,
                    onRefresh: _load,
                  ),
                )
              else
                for (final material in _materials) ...[
                  _materialCard(isDark, material),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        ),
        // العنصر الذهبي الممتلئ الوحيد: إضافة خامة
        floatingActionButton: _canEdit
            ? FloatingActionButton.extended(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy,
                icon: const Icon(Icons.add_rounded),
                label: Text(
                  'خامة جديدة',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: AppColors.navy,
                        fontWeight: FontWeight.w800,
                      ),
                ),
                onPressed: () => _addOrEdit(),
              )
            : null,
      ),
    );
  }

  Widget _materialCard(bool isDark, Map<String, dynamic> material) {
    final textTheme = Theme.of(context).textTheme;
    final requestId = mInt(material['requestId']);
    final busy = _busyIds.contains(requestId);
    final ownerName = mStr(material['ownerName']);
    final createdBy = mStr(material['createdBy']);
    final note = mStr(material['note']);
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: isDark ? 0.18 : 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(
                  Icons.inventory_2_rounded,
                  size: 19,
                  color: AppColors.classicGold(isDark),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  mStr(material['materialName'], 'خامة'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: StatusBadge(
                  label:
                      '${mQty(material['quantity'])} ${mStr(material['unit'])}',
                  color: AppColors.classicGold(isDark),
                  icon: Icons.scale_rounded,
                  small: true,
                ),
              ),
            ],
          ),
          if (ownerName.isNotEmpty || createdBy.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              [
                if (ownerName.isNotEmpty) 'مسؤول المرحلة: $ownerName',
                if (createdBy.isNotEmpty) 'سجّلها $createdBy',
              ].join(' — '),
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.classicText2(isDark),
                fontSize: 12,
              ),
            ),
          ],
          if (note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: AppColors.classicInner(isDark),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: AppColors.classicBorder(isDark)),
              ),
              child: Text(
                'ملاحظة: $note',
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
            ),
          ],
          if (_canEdit) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: MActionButton(
                    label: 'تعديل',
                    icon: Icons.edit_rounded,
                    color: AppColors.classicInfo(isDark),
                    busy: busy,
                    onTap: () => _addOrEdit(material),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MActionButton(
                    label: 'حذف',
                    icon: Icons.delete_outline_rounded,
                    color: AppColors.classicError(isDark),
                    busy: busy,
                    onTap: () => _delete(material),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// حوار إضافة/تعديل خامة متوقعة — تحقق بلازور نفسه:
/// اسم الخامة وكمية أكبر من صفر والوحدة.
class _MaterialDialog extends StatefulWidget {
  final ManufacturingService service;
  final int stageId;
  final String stageName;
  final Map<String, dynamic>? existing;

  const _MaterialDialog({
    required this.service,
    required this.stageId,
    required this.stageName,
    this.existing,
  });

  @override
  State<_MaterialDialog> createState() => _MaterialDialogState();
}

class _MaterialDialogState extends State<_MaterialDialog> {
  late final TextEditingController _name;
  late final TextEditingController _quantity;
  late final TextEditingController _unit;
  late final TextEditingController _note;
  String? _error;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _name = TextEditingController(text: mStr(existing?['materialName']));
    _quantity = TextEditingController(
      text: existing == null ? '' : mQty(existing['quantity']),
    );
    _unit = TextEditingController(text: mStr(existing?['unit']));
    _note = TextEditingController(text: mStr(existing?['note']));
  }

  @override
  void dispose() {
    _name.dispose();
    _quantity.dispose();
    _unit.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final quantity = double.tryParse(_quantity.text.trim());
    if (_name.text.trim().isEmpty ||
        quantity == null ||
        quantity <= 0 ||
        _unit.text.trim().isEmpty) {
      setState(() => _error = 'أدخل اسم الخامة وكمية أكبر من صفر والوحدة.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = _isEdit
          ? await widget.service.updateStageMaterial(
              mInt(widget.existing!['requestId']),
              materialName: _name.text.trim(),
              quantity: quantity,
              unit: _unit.text.trim(),
              note: _note.text,
            )
          : await widget.service.addStageMaterial(
              widget.stageId,
              materialName: _name.text.trim(),
              quantity: quantity,
              unit: _unit.text.trim(),
              note: _note.text,
            );
      if (!mounted) return;
      mSnack(
        context,
        mStr(res['message'],
            _isEdit ? 'تم تعديل الخامة المتوقعة' : 'تم تسجيل الخامة المتوقعة'),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return IdentityDialog(
      icon: Icons.inventory_2_rounded,
      title: _isEdit ? 'تعديل الخامة المتوقعة' : 'خامة متوقعة جديدة',
      subtitle: 'مرحلة ${widget.stageName}',
      errorText: _error,
      actions: [
        IdentityDialogAction(
          label: 'تراجع',
          onPressed: _saving ? null : () => Navigator.pop(context, false),
        ),
        IdentityDialogAction(
          label: _saving ? 'جارٍ الحفظ…' : 'حفظ',
          icon: Icons.save_rounded,
          filled: true,
          onPressed: _saving ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MTextField(
            label: 'اسم الخامة',
            controller: _name,
            hint: 'اسم الخامة المتوقعة',
            requiredMark: true,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: MTextField(
                  label: 'الكمية',
                  controller: _quantity,
                  hint: '0',
                  requiredMark: true,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: MTextField(
                  label: 'الوحدة',
                  controller: _unit,
                  hint: 'مثال: لوح، متر، كيلو',
                  requiredMark: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          MTextField(
            label: 'ملاحظة',
            controller: _note,
            hint: 'ملاحظة اختيارية',
            maxLines: 2,
          ),
        ],
      ),
    );
  }
}
