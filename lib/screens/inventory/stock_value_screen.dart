import 'package:flutter/material.dart';
import 'dart:ui' as ui;
import 'package:intl/intl.dart' hide TextDirection;
import '../../features/home/widgets/staggered_reveal.dart';
import '../../services/app_colors.dart';
import '../../services/app_haptics.dart';
import '../../services/design_tokens.dart';
import '../../widgets/design_kit.dart';
import '../../services/theme_service.dart';
import '../../services/inventory_service.dart';


import '../../widgets/app_drawer.dart';
/// قيمة المخزون - مطابق بلازور Inventory/StockValue.razor
/// تقييم مالي: تكلفة + بيع متوقعة + ربح حسب الفرع/المخزن/باقة السعر
/// تصميم بهوية فلاتر navy+gold
class StockValueScreen extends StatefulWidget {
  final int userId;
  final String username;

  const StockValueScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<StockValueScreen> createState() => _StockValueScreenState();
}

class _StockValueScreenState extends State<StockValueScreen> {
  bool _loading = true;
  bool _busy = false;
  List<dynamic> _branches = [];
  List<dynamic> _warehouses = [];
  List<dynamic> _allWarehouses = [];
  List<dynamic> _rows = [];
  Map<String, dynamic> _summary = {
    'TotalCostValue': 0,
    'TotalSaleValue': 0,
    'TotalExpectedProfit': 0,
    'TotalProducts': 0,
    'TotalQuantity': 0,
    'WarehousesCount': 0,
  };

  int? _branchId;
  int? _warehouseId;
  String _tier = 'Premium'; // Premium | CClass | Elite

  bool get _isDark => ThemeService().isDarkMode;

  @override
  void initState() {
    super.initState();
    _loadLookups();
    _loadData();
  }

  Future<void> _loadLookups() async {
    try {
      final branches = await InventoryService.getBranches();
      final warehouses = await InventoryService.getAllWarehouses();
      if (mounted) setState(() {
        _branches = branches;
        _warehouses = warehouses;
        _allWarehouses = warehouses;
      });
    } catch (_) {}
  }

  Future<void> _onBranchChanged(int? branchId) async {
    setState(() {
      _branchId = branchId;
      _warehouseId = null;
    });
    if (branchId != null) {
      final wh = await InventoryService.getWarehouses(branchId: branchId);
      if (mounted) setState(() => _warehouses = wh);
    } else {
      setState(() => _warehouses = _allWarehouses);
    }
    _loadData();
  }

  String? _error;

  Future<void> _loadData() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // قيمة المخزون تُحسب خادميًا فقط (GET /api/inventory/stock-value —
      // مرآة GetStockValueAsync): أسعار الشراء محجوبة عن أغلب الأدوار في
      // واجهة المنتجات، فأي حساب محلي كان يخرج أصفارًا مضللة. الشاشة
      // مقصورة خادميًا على المدير ومدير الحسابات، وخطأ 403 يظهر بصدق.
      final result = await InventoryService.getStockValue(
        branchId: _branchId,
        warehouseId: _warehouseId,
        priceTier: _tier,
      );
      final rows = (result['rows'] as List?) ?? const [];
      final summary = result['summary'];
      if (mounted) setState(() {
        _rows = rows;
        if (summary is Map) {
          _summary = Map<String, dynamic>.from(summary);
        }
      });
    } catch (e) {
      debugPrint('StockValue error: $e');
      if (mounted) setState(() {
        _rows = [];
        _error = e is InventoryApiException && e.statusCode == 403
            ? 'غير مصرح لك بعرض قيمة المخزون — الشاشة مقصورة على المدير ومدير الحسابات'
            : 'فشل تحميل قيمة المخزون: $e';
      });
    } finally {
      if (mounted) setState(() {
        _loading = false;
        _busy = false;
      });
    }
  }

  String _fmt(dynamic v) {
    if (v == null) return '0';
    try {
      final numericValue = v is num ? v : double.tryParse('$v') ?? 0;
      return NumberFormat('#,###').format(numericValue);
    } catch (_) {
      return '$v';
    }
  }


  String get _branchLabel {
    for (final b in _branches) {
      if ((b['BranchId'] ?? b['BranchID']) == _branchId) {
        return '${b['BranchNameAr'] ?? b['BranchName'] ?? ''}';
      }
    }
    return 'كل الفروع';
  }

  String get _warehouseLabel {
    for (final w in _warehouses) {
      if ((w['WarehouseID'] ?? w['WarehouseId']) == _warehouseId) {
        return '${w['WarehouseName'] ?? ''}';
      }
    }
    return 'كل المخازن';
  }

  String get _tierLabel {
    switch (_tier) {
      case 'CClass':
        return 'ستاندرد';
      case 'Elite':
        return 'إيليت';
      default:
        return 'بريميوم';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_StockValue'),
        backgroundColor: AppColors.classicBg(isDark),
        body: RefreshIndicator(
          color: AppColors.gold,
          onRefresh: _loadData,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: StaggeredReveal(index: 0, child: _buildHeader(isDark)),
              ),
              SliverToBoxAdapter(
                child: StaggeredReveal(index: 1, child: _buildFilters(isDark)),
              ),
              if (_loading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: AppLoading(),
                )
              else if (_error != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: AppEmpty(
                    message: _error!,
                    hint: 'تحقق من الصلاحية ثم أعد المحاولة',
                    icon: Icons.lock_outline_rounded,
                    onRefresh: _loadData,
                  ),
                )
              else if (_rows.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: AppEmpty(
                    message: 'لا توجد بيانات قيمة مخزون',
                    hint: 'جرب تغيير الفلاتر',
                    icon: Icons.attach_money_rounded,
                    onRefresh: _loadData,
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 24),
                  sliver: SliverList.builder(
                    itemCount: _rows.length,
                    itemBuilder: (_, i) => StaggeredReveal(
                      index: i > 5 ? 5 : i + 2 > 5 ? 5 : i + 2,
                      child: _ValueRowCard(
                        row: _rows[i],
                        isDark: isDark,
                        fmt: _fmt,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ── الهيدر الكحلي المدمج: عنوان + بلاطات تكلفة/بيع/ربح + عدّادات ──
  Widget _buildHeader(bool isDark) {
    final topPad = MediaQuery.of(context).padding.top;
    final profit = _summary['TotalExpectedProfit'];
    final profitNum =
        profit is num ? profit : double.tryParse('$profit') ?? 0;
    return Container(
      padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: AppGradients.identityHeader,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const AppDrawerMenuButton(color: Colors.white),
              Expanded(
                child: Column(
                  children: [
                    const Text(
                      'قيمة المخزون',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Container(
                      width: 34,
                      height: 3,
                      margin: const EdgeInsets.only(top: 4),
                      decoration: BoxDecoration(
                        color: AppColors.gold,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'تقييم مالي للمخزون: قيمة التكلفة وقيمة البيع المتوقعة — حسب الفلاتر وباقة السعر',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
              Tooltip(
                message: 'تحديث',
                child: GestureDetector(
                  onTap: () {
                    AppHaptics.tap();
                    _loadData();
                  },
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border:
                          Border.all(color: Colors.white.withValues(alpha: 0.35)),
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                    child: const Icon(
                      Icons.refresh_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _headerTile(
                  icon: Icons.payments_outlined,
                  label: 'إجمالي قيمة التكلفة',
                  value: _fmt(_summary['TotalCostValue']),
                  valueColor: AppColors.goldLight,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _headerTile(
                  icon: Icons.sell_outlined,
                  label: 'إجمالي قيمة البيع',
                  value: _fmt(_summary['TotalSaleValue']),
                  valueColor: Colors.white,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _headerTile(
                  icon: profitNum >= 0
                      ? Icons.trending_up_rounded
                      : Icons.trending_down_rounded,
                  label: 'الربح المتوقع',
                  value: _fmt(_summary['TotalExpectedProfit']),
                  valueColor: profitNum >= 0
                      ? AppColors.successLight
                      : AppColors.errorLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${_summary['TotalProducts']} صنف • ${_summary['TotalQuantity']} وحدة • ${_summary['WarehousesCount']} مخزن • ${_rows.length} سجل',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _headerTile({
    required IconData icon,
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: AppColors.goldLight),
              const SizedBox(width: 4),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Directionality(
            textDirection: ui.TextDirection.ltr,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  color: valueColor,
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // فلاتر فرع/مخزن/باقة سعر بورق بحث — تنفصل عموديًا عند خط كبير
  Widget _buildFilters(bool isDark) {
    final scaler = MediaQuery.textScalerOf(context).scale(1);
    final branch = _PickField(
      label: 'الفرع',
      value: _branchLabel,
      icon: Icons.business_rounded,
      isDark: isDark,
      onTap: () {
        AppHaptics.tap();
        _showPickSheet<int?>(
          context,
          isDark: isDark,
          title: 'الفرع',
          options: [
            (null, 'كل الفروع'),
            ..._branches.map(
              (b) => (
                (b['BranchId'] ?? b['BranchID']) as int?,
                '${b['BranchNameAr'] ?? b['BranchName'] ?? ''}',
              ),
            ),
          ],
          current: _branchId,
          onSelected: (v) => _onBranchChanged(v),
        );
      },
    );
    final warehouse = _PickField(
      label: 'المخزن',
      value: _warehouseLabel,
      icon: Icons.warehouse_rounded,
      isDark: isDark,
      onTap: () {
        AppHaptics.tap();
        _showPickSheet<int?>(
          context,
          isDark: isDark,
          title: 'المخزن',
          options: [
            (null, 'كل المخازن'),
            ..._warehouses.map(
              (w) => (
                (w['WarehouseID'] ?? w['WarehouseId']) as int?,
                '${w['WarehouseName'] ?? ''}',
              ),
            ),
          ],
          current: _warehouseId,
          onSelected: (v) {
            setState(() => _warehouseId = v);
            _loadData();
          },
        );
      },
    );
    final tier = _PickField(
      label: 'باقة السعر',
      value: _tierLabel,
      icon: Icons.sell_outlined,
      isDark: isDark,
      onTap: () {
        AppHaptics.tap();
        _showPickSheet<String>(
          context,
          isDark: isDark,
          title: 'باقة السعر',
          options: const [
            ('Premium', 'بريميوم'),
            ('CClass', 'ستاندرد'),
            ('Elite', 'إيليت'),
          ],
          current: _tier,
          onSelected: (v) {
            setState(() => _tier = v);
            _loadData();
          },
        );
      },
    );
    final refresh = FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.navy,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
        ),
      ),
      onPressed: _busy
          ? null
          : () {
              AppHaptics.tap();
              _loadData();
            },
      icon: _busy
          ? const SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.navy,
              ),
            )
          : const Icon(Icons.refresh_rounded, size: 16),
      label: Flexible(child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          _busy ? 'جاري...' : 'تحديث',
          maxLines: 1,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900),
        ),
      )),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.classicBorder(isDark)),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: 0.06),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 760 && scaler <= 1.3) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: branch),
                  const SizedBox(width: 10),
                  Expanded(child: warehouse),
                  const SizedBox(width: 10),
                  Expanded(child: tier),
                  const SizedBox(width: 10),
                  refresh,
                ],
              );
            }
            if (constraints.maxWidth >= 400 && scaler <= 1.35) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: branch),
                      const SizedBox(width: 10),
                      Expanded(child: warehouse),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: tier),
                      const SizedBox(width: 10),
                      Expanded(child: refresh),
                    ],
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                branch,
                const SizedBox(height: 10),
                warehouse,
                const SizedBox(height: 10),
                tier,
                const SizedBox(height: 10),
                refresh,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ValueRowCard extends StatelessWidget {
  final Map<String, dynamic> row;
  final bool isDark;
  final String Function(dynamic) fmt;

  const _ValueRowCard({
    required this.row,
    required this.isDark,
    required this.fmt,
  });

  @override
  Widget build(BuildContext context) {
    final profit = (row['ExpectedProfit'] ?? 0).toDouble();
    final profitColor = profit >= 0
        ? AppColors.classicSuccess(isDark)
        : AppColors.classicError(isDark);
    final warehouse = '${row['WarehouseName'] ?? ''}'.trim();
    final branch = '${row['BranchNameAr'] ?? ''}'.trim();
    final cells = <(IconData, String, String, bool)>[
      if (warehouse.isNotEmpty && warehouse != '—')
        (Icons.warehouse_rounded, 'المخزن', warehouse, false),
      if (branch.isNotEmpty && branch != '—')
        (Icons.business_rounded, 'الفرع', branch, false),
      (
        Icons.inventory_2_outlined,
        'الكمية',
        '${row['Quantity']}',
        true,
      ),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.classicBorder(isDark)),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: AppColors.gold),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              '${row['ProductName'] ?? ''}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: AppColors.classicText(isDark),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Directionality(
                            textDirection: ui.TextDirection.ltr,
                            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: StatusBadge(
                              label: '${row['Quantity']}',
                              color: AppColors.gold,
                              icon: Icons.inventory_2_outlined,
                              small: true,
                            )),
                          ),
                        ],
                      ),
                      if (cells.isNotEmpty) ...[
                        const SizedBox(height: 11),
                        Divider(
                          height: 1,
                          color: AppColors.classicBorder(isDark),
                        ),
                        const SizedBox(height: 11),
                        _infoGrid(cells, isDark),
                      ],
                      const SizedBox(height: 11),
                      // شبكة قيم موسومة عمودين — القيم LTR ولا فيضان
                      _valueGrid(isDark),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: profitColor.withValues(
                            alpha: isDark ? 0.16 : 0.10,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: profitColor.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              profit >= 0
                                  ? Icons.trending_up_rounded
                                  : Icons.trending_down_rounded,
                              size: 16,
                              color: profitColor,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 2,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    'الربح المتوقع',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: profitColor,
                                    ),
                                  ),
                                  Directionality(
                                    textDirection: ui.TextDirection.ltr,
                                    child: Text(
                                      '${fmt(profit)} ج',
                                      maxLines: 1,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w900,
                                        color: profitColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _valueGrid(bool isDark) {
    final navyInk = isDark ? AppColors.goldLight : AppColors.navy;
    final values = <(String, String, Color)>[
      ('تكلفة الوحدة', fmt(row['UnitCost']), AppColors.classicGold(isDark)),
      ('قيمة التكلفة', fmt(row['CostValue']), navyInk),
      (
        'سعر البيع',
        fmt(row['UnitSalePrice']),
        AppColors.classicSuccess(isDark),
      ),
      ('قيمة البيع', fmt(row['SaleValue']), AppColors.classicSuccess(isDark)),
    ];
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _valBox(values[0], isDark)),
            const SizedBox(width: 8),
            Expanded(child: _valBox(values[1], isDark)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _valBox(values[2], isDark)),
            const SizedBox(width: 8),
            Expanded(child: _valBox(values[3], isDark)),
          ],
        ),
      ],
    );
  }

  Widget _valBox((String, String, Color) cell, bool isDark) {
    final (label, val, c) = cell;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: c.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: 0.20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: AppColors.classicText2(isDark),
            ),
          ),
          const SizedBox(height: 2),
          Directionality(
            textDirection: ui.TextDirection.ltr,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                val,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w900,
                  color: c,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoGrid(
    List<(IconData, String, String, bool)> cells,
    bool isDark,
  ) {
    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 2) {
      final pair = cells.skip(i).take(2).toList();
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _infoCell(pair[0], isDark)),
              if (pair.length == 2) ...[
                VerticalDivider(
                  width: 22,
                  thickness: 1,
                  color: AppColors.classicBorder(isDark),
                ),
                Expanded(child: _infoCell(pair[1], isDark)),
              ] else
                const Spacer(),
            ],
          ),
        ),
      );
      if (i + 2 < cells.length) {
        rows.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Divider(height: 1, color: AppColors.classicBorder(isDark)),
          ),
        );
      }
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }

  Widget _infoCell((IconData, String, String, bool) cell, bool isDark) {
    final (icon, label, value, ltr) = cell;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.classicText2(isDark)),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.classicHint(isDark),
                ),
              ),
              const SizedBox(height: 2),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Directionality(
                  textDirection: ltr ? ui.TextDirection.ltr : ui.TextDirection.rtl,
                  child: Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.start,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── حقل اختيار بورقة بحث (بديل القوائم المنسدلة الضيقة) ──
class _PickField extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final bool isDark;
  final VoidCallback? onTap;

  const _PickField({
    required this.label,
    required this.value,
    required this.icon,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.classicInner(isDark),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: AppColors.classicBorder(isDark)),
          ),
          child: Row(
            children: [
              Icon(icon, size: 19, color: AppColors.classicGold(isDark)),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.classicText2(isDark),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: AppColors.classicText2(isDark),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _showPickSheet<T>(
  BuildContext context, {
  required bool isDark,
  required String title,
  required List<(T, String)> options,
  required T current,
  required ValueChanged<T> onSelected,
}) {
  final searchCtrl = TextEditingController();
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final q = searchCtrl.text.trim();
        final visible = q.isEmpty
            ? options
            : options.where((o) => o.$2.contains(q)).toList();
        return Container(
          decoration: BoxDecoration(
            color: AppColors.classicCard(isDark),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            16 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.classicBorder(isDark),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: AppColors.classicText(isDark),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.classicInner(isDark),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.classicBorder(isDark)),
                ),
                child: TextField(
                  controller: searchCtrl,
                  onChanged: (_) => setSheetState(() {}),
                  style: TextStyle(
                    fontSize: 13.5,
                    color: AppColors.classicText(isDark),
                  ),
                  decoration: InputDecoration(
                    hintText: 'ابحث في الخيارات...',
                    hintStyle: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.classicHint(isDark),
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: AppColors.classicGold(isDark),
                      size: 20,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    'لا توجد خيارات مطابقة',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.classicHint(isDark),
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: visible.length,
                    itemBuilder: (_, i) {
                      final (value, label) = visible[i];
                      final selected = value == current;
                      return ListTile(
                        title: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight:
                                selected ? FontWeight.w900 : FontWeight.w600,
                            color: AppColors.classicText(isDark),
                          ),
                        ),
                        trailing: selected
                            ? Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.classicGold(isDark),
                                size: 20,
                              )
                            : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 12),
                        onTap: () {
                          AppHaptics.selection();
                          Navigator.pop(ctx);
                          onSelected(value);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    ),
  ).whenComplete(searchCtrl.dispose);
}
