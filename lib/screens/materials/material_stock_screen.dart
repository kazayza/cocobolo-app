import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/materials_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'materials_common.dart';

/// أرصدة الخامات وحركاتها — مخازن الخامات المعيّنة على فرع
/// المصنع فقط. أسعار الحركات وقيمة المخزون تصلان null لغير
/// الأدمن ومدير الحسابات والمحاسب فلا تُعرضان، وصلاحية المصنع
/// وأمين المخزن يريان الكميات وحدها كما في بلازور.
class MaterialStockScreen extends StatefulWidget {
  final int userId;
  final String username;
  final Map<String, dynamic>? debugSnapshot;

  const MaterialStockScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<MaterialStockScreen> createState() => _MaterialStockScreenState();
}

class _MaterialStockScreenState extends State<MaterialStockScreen> {
  final MaterialsService _service = MaterialsService();

  List<Map<String, dynamic>> _warehouses = [];
  int? _warehouseId;
  Map<String, dynamic> _stock = {};
  String _tab = 'levels';
  bool _loading = true;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  List<Map<String, dynamic>> get _levels => mList(_stock['levels']);
  List<Map<String, dynamic>> get _movements => mList(_stock['movements']);
  int get _lowCount => _levels.where((level) => mBool(level['isLow'])).length;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _warehouses = mList(snapshot['warehouses']);
      _warehouseId = _warehouses.isEmpty
          ? null
          : mInt(_warehouses.first['warehouseId']);
      _stock = mMap(snapshot['stock']);
      _loading = false;
    } else {
      _loadWarehouses();
    }
  }

  Future<void> _loadWarehouses() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getWarehouses();
      if (!mounted) return;
      setState(() {
        _warehouses = mList(data['warehouses']);
        _warehouseId ??= _warehouses.isEmpty
            ? null
            : mInt(_warehouses.first['warehouseId']);
      });
      await _loadStock();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadStock() async {
    if (widget.debugSnapshot != null) return;
    final warehouseId = _warehouseId;
    if (warehouseId == null) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getStock(warehouseId);
      if (!mounted) return;
      setState(() {
        _stock = data;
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

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final stockValue = _stock['stockValue'];
    final isLevels = _tab == 'levels';
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.materialsStock),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'أرصدة الخامات وحركاتها',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _loadStock,
          ),
        ],
      ),
      body: MatListBody(
        loading: _loading,
        error: _error,
        isEmpty: _warehouses.isEmpty ||
            (isLevels ? _levels.isEmpty : _movements.isEmpty),
        emptyMessage: _warehouses.isEmpty
            ? 'لا توجد مخازن خامات معيّنة بعد'
            : isLevels
                ? 'لا توجد أرصدة في هذا المخزن بعد.'
                : 'لا توجد حركات في هذا المخزن بعد.',
        emptyIcon: Icons.warehouse_rounded,
        onRefresh: _loadStock,
        children: [
          mAnchor(
            context,
            icon: Icons.warehouse_rounded,
            title: 'أرصدة الخامات وحركاتها',
            subtitle: 'أرصدة مخازن خامات المصنع المعيّنة وحركات الدخول '
                'والخروج عليها',
          ),
          const SizedBox(height: AppSpacing.md),
          if (_warehouses.isNotEmpty) ...[
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final warehouse in _warehouses)
                  MChip(
                    label: mStr(warehouse['warehouseName']),
                    icon: Icons.warehouse_rounded,
                    active: _warehouseId == mInt(warehouse['warehouseId']),
                    onTap: () {
                      setState(
                        () => _warehouseId = mInt(warehouse['warehouseId']),
                      );
                      _loadStock();
                    },
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: MStatTile(
                    label: 'الأرصدة',
                    count: _levels.length,
                    icon: Icons.inventory_2_rounded,
                    color: AppColors.classicGold(isDark),
                    selected: isLevels,
                    onTap: () => setState(() => _tab = 'levels'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: MStatTile(
                    label: 'الحركات',
                    count: _movements.length,
                    icon: Icons.swap_vert_rounded,
                    color: AppColors.classicInfo(isDark),
                    selected: !isLevels,
                    onTap: () => setState(() => _tab = 'movements'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: MStatTile(
                    label: 'رصيد منخفض',
                    count: _lowCount,
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.classicWarning(isDark),
                    selected: _lowCount > 0,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            MSegmented(
              options: const [
                ('levels', 'الأرصدة', Icons.inventory_2_rounded),
                ('movements', 'الحركات', Icons.swap_vert_rounded),
              ],
              value: _tab,
              onChanged: (value) => setState(() => _tab = value),
            ),
            const SizedBox(height: AppSpacing.md),
            if (stockValue != null) ...[
              MatCard(
                icon: Icons.account_balance_wallet_rounded,
                title: 'قيمة مخزون الخامات',
                lines: [
                  mInfoLine(
                    context,
                    isDark,
                    'القيمة بآخر سعر شراء',
                    matMoney(stockValue),
                    strong: true,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            if (isLevels)
              for (final level in _levels) ...[
                MatCard(
                  icon: Icons.category_rounded,
                  title:
                      '${mStr(level['materialCode'])} — ${mStr(level['materialName'])}',
                  badge: mBool(level['isLow'])
                      ? StatusBadge(
                          label: 'رصيد منخفض',
                          color: AppColors.classicWarning(isDark),
                          icon: Icons.warning_amber_rounded,
                          small: true,
                        )
                      : null,
                  lines: [
                    mInfoLine(
                      context,
                      isDark,
                      'الرصيد الحالي',
                      '${mQty(level['quantity'])} ${mStr(level['unit'])}',
                      strong: true,
                    ),
                    if (level['minLevel'] != null)
                      mInfoLine(
                        context,
                        isDark,
                        'الحد الأدنى',
                        '${mQty(level['minLevel'])} ${mStr(level['unit'])}',
                      ),
                    mInfoLine(
                      context,
                      isDark,
                      'آخر تحديث',
                      mDateTimeText(level['lastUpdatedAt']),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
              ]
            else
              for (final movement in _movements) ...[
                MatCard(
                  icon: mStr(movement['transactionType']) == 'In'
                      ? Icons.move_to_inbox_rounded
                      : Icons.outbox_rounded,
                  title:
                      '${mStr(movement['materialCode'])} — ${mStr(movement['materialName'])}',
                  badge: StatusBadge(
                    label: mStr(movement['transactionType']) == 'In'
                        ? 'دخول'
                        : 'خروج',
                    color: mStr(movement['transactionType']) == 'In'
                        ? AppColors.classicSuccess(isDark)
                        : AppColors.classicWarning(isDark),
                    icon: mStr(movement['transactionType']) == 'In'
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    small: true,
                  ),
                  lines: [
                    mInfoLine(
                      context,
                      isDark,
                      'الكمية',
                      '${mQty(movement['quantity'])} ${mStr(movement['unit'])}',
                      strong: true,
                    ),
                    mInfoLine(
                      context,
                      isDark,
                      'التاريخ',
                      mDateTimeText(movement['movementDate']),
                    ),
                    if (mStr(movement['referenceType']).isNotEmpty)
                      mInfoLine(
                        context,
                        isDark,
                        'المرجع',
                        _referenceText(movement),
                      ),
                    if (movement['unitPrice'] != null)
                      mInfoLine(
                        context,
                        isDark,
                        'سعر الوحدة',
                        matMoney(movement['unitPrice']),
                      ),
                    if (movement['totalAmount'] != null)
                      mInfoLine(
                        context,
                        isDark,
                        'الإجمالي',
                        matMoney(movement['totalAmount']),
                      ),
                    if (mStr(movement['notes']).isNotEmpty)
                      mInfoLine(
                        context,
                        isDark,
                        'ملاحظات',
                        mStr(movement['notes']),
                      ),
                    mInfoLine(
                      context,
                      isDark,
                      'المنفّذ',
                      mStr(movement['createdBy'], '—'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
          ],
        ],
      ),
    );
  }

  String _referenceText(Map<String, dynamic> movement) {
    final type = mStr(movement['referenceType']);
    final id = mInt(movement['referenceId']);
    final label = switch (type) {
      'MaterialPurchaseReceipt' => 'استلام فاتورة شراء خامات',
      'MaterialOpeningBalance' => 'رصيد افتتاحي',
      'MaterialIssue' => 'صرف خامات لمرحلة',
      'MaterialReturn' => 'مرتجع خامات',
      _ => type,
    };
    return id > 0 ? '$label #$id' : label;
  }
}
