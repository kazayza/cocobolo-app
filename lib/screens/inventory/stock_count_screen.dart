import 'package:flutter/material.dart';
import '../../widgets/app_snackbar.dart';
import 'dart:ui' as ui;
import '../../features/home/widgets/staggered_reveal.dart';
import '../../services/app_colors.dart';
import '../../services/app_haptics.dart';
import '../../services/design_tokens.dart';
import '../../widgets/design_kit.dart';
import '../../services/theme_service.dart';
import '../../services/inventory_service.dart';

import '../../widgets/app_drawer.dart';
/// الجرد المخزني - مطابق بلازور Inventory/StockCount.razor
/// يقارن كمية النظام مع الفعلية ويعمل تسويات تلقائية
/// تصميم بهوية فلاتر navy+gold
class StockCountScreen extends StatefulWidget {
  final int userId;
  final String username;

  const StockCountScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<StockCountScreen> createState() => _StockCountScreenState();
}

class _StockCountScreenState extends State<StockCountScreen> {
  bool _loading = true;
  bool _savingDraft = false;
  bool _finalizing = false;
  List<dynamic> _branches = [];
  List<dynamic> _warehouses = [];
  List<dynamic> _allWarehouses = [];

  int? _selectedBranchId;
  int? _selectedWarehouseId;
  final _notesCtrl = TextEditingController();
  final _lineSearchCtrl = TextEditingController();
  String _lineQuery = '';
  bool _diffOnly = false;

  List<_CountLine> _lines = [];
  List<dynamic> _recentCounts = [];
  int? _stockCountId;

  bool get _isDark => ThemeService().isDarkMode;

  @override
  void initState() {
    super.initState();
    _loadLookups();
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    _lineSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLookups() async {
    setState(() => _loading = true);
    try {
      final branches = await InventoryService.getBranches();
      final warehouses = await InventoryService.getAllWarehouses();
      List<dynamic> recent = [];
      try {
        recent = await InventoryService.getStockCounts();
      } catch (_) {
        // قائمة الجردات الحديثة ثانوية — لا تُسقط الشاشة عند فشلها
        recent = [];
      }
      if (mounted) setState(() {
        _branches = branches;
        _allWarehouses = warehouses;
        _warehouses = [];
        _recentCounts = recent;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _onBranchChanged(int? branchId) async {
    setState(() {
      _selectedBranchId = branchId;
      _selectedWarehouseId = null;
      _warehouses = [];
      _lines = [];
      _stockCountId = null;
      _lineQuery = '';
      _diffOnly = false;
      _lineSearchCtrl.clear();
    });
    if (branchId != null) {
      final wh = await InventoryService.getWarehouses(branchId: branchId);
      if (mounted) setState(() => _warehouses = wh);
    }
  }

  Future<void> _loadWorkspace() async {
    if (_selectedWarehouseId == null) {
      AppSnackbar.show(context, 'اختيار المخزن مطلوب', type: AppSnackType.warning);
      return;
    }

    setState(() => _loading = true);
    try {
      // مساحة عمل الجرد من الخادم: بنود المخزن الحالية بلا منتجات العملاء
      final workspace = await InventoryService.getStockCountWorkspace(warehouseId: _selectedWarehouseId);
      final wh = _allWarehouses.firstWhere((w) => (w['WarehouseID'] ?? w['WarehouseId']) == _selectedWarehouseId, orElse: () => {'WarehouseName': '—'});
      final branchName = workspace['BranchNameAr'] ?? _branches.firstWhere((b) => (b['BranchId'] ?? b['BranchID']) == _selectedBranchId, orElse: () => null)?['BranchNameAr'] ?? '';
      final wsLines = (workspace['Lines'] as List?) ?? const [];

      if (mounted) setState(() {
        _stockCountId = null;
        _lines = wsLines.map((sl) {
          final m = Map<String, dynamic>.from(sl as Map);
          return _CountLine(
            productId: m['ProductId'] ?? m['ProductID'] ?? 0,
            productName: m['ProductName'] ?? '—',
            systemQty: m['SystemQty'] ?? 0,
            actualQty: m['ActualQty'] ?? m['SystemQty'] ?? 0,
            warehouseName: wh['WarehouseName'] ?? '—',
            branchNameAr: branchName,
          );
        }).toList();
        _lineQuery = '';
        _diffOnly = false;
        _lineSearchCtrl.clear();
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        AppSnackbar.show(context, 'فشل تحميل أصناف المخزن: $e', type: AppSnackType.error);
      }
    }
  }

  void _onActualQtyChanged(_CountLine line, int value) {
    setState(() {
      line.actualQty = value;
    });
  }

  Future<int?> _persistDraft() async {
    final id = await InventoryService.saveStockCountDraft(
      stockCountId: _stockCountId,
      branchId: _selectedBranchId!,
      warehouseId: _selectedWarehouseId!,
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      lines: _lines
          .map((l) => <String, dynamic>{
                'productId': l.productId,
                'systemQty': l.systemQty,
                'actualQty': l.actualQty,
                'notes': l.notes.isEmpty ? null : l.notes,
              })
          .toList(),
    );
    if (mounted) setState(() => _stockCountId = id);
    return id;
  }

  Future<void> _saveDraft() async {
    if (_selectedWarehouseId == null || _selectedBranchId == null || _lines.isEmpty) {
      AppSnackbar.show(context, 'حمّل أصناف المخزن أولاً', type: AppSnackType.warning);
      return;
    }
    setState(() => _savingDraft = true);
    try {
      // حفظ حقيقي في مستند جرد خادمي (مسودة) — لا نجاح إلا بعد رد الخادم
      final id = await _persistDraft();
      if (!mounted) return;
      AppSnackbar.show(context, 'تم حفظ مسودة الجرد رقم $id (${_lines.length} صنف)', type: AppSnackType.info);
      try {
        final recent = await InventoryService.getStockCounts();
        if (mounted) setState(() => _recentCounts = recent);
      } catch (_) {}
    } catch (e) {
      if (mounted) {
        AppSnackbar.show(context, 'فشل حفظ مسودة الجرد: $e', type: AppSnackType.error);
      }
    } finally {
      if (mounted) setState(() => _savingDraft = false);
    }
  }

  Future<void> _finalize() async {
    if (_lines.isEmpty) return;
    if (_selectedWarehouseId == null || _selectedBranchId == null) {
      AppSnackbar.show(context, 'حمّل أصناف المخزن أولاً', type: AppSnackType.warning);
      return;
    }

    setState(() => _finalizing = true);
    try {
      // الاعتماد ذرّي في الخادم: يُحفظ المستند أولًا ثم يُعتمد في معاملة
      // واحدة تعيد حساب الفرق مقابل الرصيد الحالي لحظة الاعتماد.
      final id = _stockCountId ?? await _persistDraft();
      if (id == null) throw const InventoryApiException('تعذر حفظ مستند الجرد');
      await InventoryService.finalizeStockCount(id);
      if (!mounted) return;
      AppSnackbar.show(context, 'تم اعتماد الجرد رقم $id وتنفيذ تسوياته', type: AppSnackType.success);
      setState(() {
        _lines = [];
        _stockCountId = null;
        _lineQuery = '';
        _diffOnly = false;
        _lineSearchCtrl.clear();
      });
      try {
        final recent = await InventoryService.getStockCounts();
        if (mounted) setState(() => _recentCounts = recent);
      } catch (_) {}
    } catch (e) {
      if (mounted) {
        AppSnackbar.show(context, 'فشل اعتماد الجرد: $e', type: AppSnackType.error);
      }
    } finally {
      if (mounted) setState(() => _finalizing = false);
    }
  }


  // ── عرض فقط: بحث داخل أصناف الجرد المحمّلة وفلتر «بها فرق» ──
  // لا يمسّ _lines ولا جسم الحفظ؛ المسودة/الاعتماد على كل الأصناف.
  List<_CountLine> get _visibleLines {
    final q = _lineQuery.trim().toLowerCase();
    return _lines.where((line) {
      if (_diffOnly && line.difference == 0) return false;
      if (q.isEmpty) return true;
      return line.productName.toLowerCase().contains(q) ||
          '${line.productId}'.contains(q);
    }).toList();
  }

  String get _branchLabel {
    for (final b in _branches) {
      if ((b['BranchId'] ?? b['BranchID']) == _selectedBranchId) {
        return '${b['BranchNameAr'] ?? b['BranchName'] ?? ''}';
      }
    }
    return 'اختر الفرع';
  }

  String get _warehouseLabel {
    for (final w in _warehouses) {
      if ((w['WarehouseID'] ?? w['WarehouseId']) == _selectedWarehouseId) {
        return '${w['WarehouseName'] ?? ''}';
      }
    }
    return 'اختر المخزن';
  }

  // حالة الجرد معرّبة عرضًا فقط — القيمة المنطقية كما هي من الخادم.
  String _statusLabel(dynamic status) {
    switch ('${status ?? 'Draft'}'.trim().toLowerCase()) {
      case 'draft':
        return 'مسودة';
      case 'finalized':
      case 'approved':
        return 'معتمد';
      case 'completed':
        return 'مكتمل';
      case 'cancelled':
      case 'canceled':
        return 'ملغي';
      case 'pending':
        return 'قيد الانتظار';
      default:
        return '${status ?? 'Draft'}';
    }
  }

  Color _statusColor(dynamic status) {
    switch ('${status ?? 'Draft'}'.trim().toLowerCase()) {
      case 'finalized':
      case 'approved':
      case 'completed':
        return AppColors.success;
      case 'cancelled':
      case 'canceled':
        return AppColors.error;
      case 'draft':
      case 'pending':
        return AppColors.gold;
      default:
        return AppColors.neutral;
    }
  }

  // تاريخ عربي في سطر واحد (أسماء شهور يدوية — لا اعتماد على تهيئة locale)
  String _formatCountDate(dynamic value) {
    if (value == null) return '';
    final dt = DateTime.tryParse(value.toString()) ?? DateTime.now();
    const months = [
      'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
      'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
    ];
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour < 12 ? 'ص' : 'م';
    return '${dt.day} ${months[dt.month - 1]} ${dt.year} • $hour12:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_StockCount'),
        backgroundColor: AppColors.classicBg(isDark),
        bottomNavigationBar: _lines.isEmpty ? null : _buildBottomBar(isDark),
        body: Stack(
          children: [
            CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                SliverToBoxAdapter(
                  child: StaggeredReveal(index: 0, child: _buildHeader(isDark)),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                  sliver: SliverToBoxAdapter(
                    child: _loading
                        ? const Padding(
                            padding: EdgeInsets.only(top: 48),
                            child: AppLoading(),
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final main = Column(
                                children: [
                                  StaggeredReveal(
                                    index: 1,
                                    child: _buildSetupCard(isDark),
                                  ),
                                  if (_lines.isNotEmpty) ...[
                                    const SizedBox(height: 14),
                                    StaggeredReveal(
                                      index: 2,
                                      child: _buildLinesCard(isDark),
                                    ),
                                  ],
                                ],
                              );
                              final side = Column(
                                children: [
                                  StaggeredReveal(
                                    index: 3,
                                    child: _buildSummaryCard(isDark),
                                  ),
                                  const SizedBox(height: 12),
                                  StaggeredReveal(
                                    index: 4,
                                    child: _buildRecentCard(isDark),
                                  ),
                                ],
                              );
                              if (constraints.maxWidth < 780) {
                                return Column(
                                  children: [
                                    main,
                                    const SizedBox(height: 14),
                                    side,
                                  ],
                                );
                              }
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(flex: 2, child: main),
                                  const SizedBox(width: 12),
                                  Expanded(child: side),
                                ],
                              );
                            },
                          ),
                  ),
                ),
              ],
            ),
            if (_savingDraft || _finalizing)
              AppBusyOverlay(
                text: _finalizing
                    ? 'جاري اعتماد الجرد...'
                    : 'جاري حفظ المسودة...',
              ),
          ],
        ),
      ),
    );
  }

  // ── الهيدر الكحلي المدمج: عنوان + بلاطات ملخص (بلاطة الفرق فلتر) ──
  Widget _buildHeader(bool isDark) {
    final topPad = MediaQuery.of(context).padding.top;
    final diffCount = _lines.where((line) => line.difference != 0).length;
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
                      'الجرد المخزني',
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
                        'قارن الرصيد المسجل بالكمية الفعلية واعتمد فروق الجرد كتسويات موثقة.',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _headerTile(
                  icon: Icons.category_outlined,
                  label: 'أصناف الجرد',
                  value: '${_lines.length}',
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _headerTile(
                  icon: Icons.difference_rounded,
                  label: 'أصناف بها فرق',
                  value: '$diffCount',
                  selected: _diffOnly,
                  onTap: _lines.isEmpty
                      ? null
                      : () {
                          AppHaptics.selection();
                          setState(() => _diffOnly = !_diffOnly);
                        },
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: _headerTile(
                  icon: Icons.history_rounded,
                  label: 'جردات حديثة',
                  value: '${_recentCounts.length}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerTile({
    required IconData icon,
    required String label,
    required String value,
    bool selected = false,
    VoidCallback? onTap,
  }) {
    final tile = AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      decoration: BoxDecoration(
        color: selected
            ? AppColors.gold.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected
              ? AppColors.gold
              : Colors.white.withValues(alpha: 0.14),
          width: selected ? 1.5 : 1,
        ),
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
                    style: TextStyle(
                      color: selected ? Colors.white : Colors.white70,
                      fontSize: 11,
                      fontWeight:
                          selected ? FontWeight.w900 : FontWeight.w600,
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
                  color: selected ? AppColors.goldLight : Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return tile;
    return GestureDetector(onTap: onTap, child: tile);
  }

  Widget _buildSetupCard(bool isDark) {
    final scaler = MediaQuery.textScalerOf(context).scale(1);
    return InventorySection(
      title: 'إعداد الجرد',
      subtitle:
          'اختر الفرع والمخزن ثم حمّل أصناف المخزن الحالية. الجرد هنا يخص منتجات المعرض فقط.',
      icon: Icons.fact_check_rounded,
      color: AppColors.gold,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final branch = _PickField(
                label: 'الفرع *',
                value: _branchLabel,
                icon: Icons.business_rounded,
                isDark: isDark,
                onTap: () {
                  AppHaptics.tap();
                  _showPickSheet<int?>(
                    context,
                    isDark: isDark,
                    title: 'الفرع *',
                    options: [
                      (null, 'اختر الفرع'),
                      ..._branches.map(
                        (b) => (
                          (b['BranchId'] ?? b['BranchID']) as int?,
                          '${b['BranchNameAr'] ?? b['BranchName'] ?? ''}',
                        ),
                      ),
                    ],
                    current: _selectedBranchId,
                    onSelected: (v) => _onBranchChanged(v),
                  );
                },
              );
              final warehouse = _PickField(
                label: 'المخزن *',
                value: _warehouseLabel,
                icon: Icons.warehouse_rounded,
                isDark: isDark,
                onTap: _warehouses.isEmpty
                    ? null
                    : () {
                        AppHaptics.tap();
                        _showPickSheet<int?>(
                          context,
                          isDark: isDark,
                          title: 'المخزن *',
                          options: [
                            (null, 'اختر المخزن'),
                            ..._warehouses.map(
                              (w) => (
                                (w['WarehouseID'] ?? w['WarehouseId'])
                                    as int?,
                                '${w['WarehouseName'] ?? ''}',
                              ),
                            ),
                          ],
                          current: _selectedWarehouseId,
                          onSelected: (v) =>
                              setState(() => _selectedWarehouseId = v),
                        );
                      },
              );
              if (constraints.maxWidth < 420 || scaler > 1.35) {
                return Column(
                  children: [
                    branch,
                    const SizedBox(height: 10),
                    warehouse,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: branch),
                  const SizedBox(width: 10),
                  Expanded(child: warehouse),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notesCtrl,
            maxLines: 2,
            style: TextStyle(
              fontSize: 13,
              color: AppColors.classicText(isDark),
            ),
            decoration: inventoryInputDecoration(
              context,
              label: 'ملاحظات الجرد',
              icon: Icons.notes_rounded,
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor:
                    isDark ? AppColors.darkCard : AppColors.navy,
                foregroundColor: Colors.white,
                side: isDark
                    ? BorderSide(
                        color: AppColors.gold.withValues(alpha: 0.45),
                      )
                    : null,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _selectedWarehouseId == null
                  ? null
                  : () {
                      AppHaptics.tap();
                      _loadWorkspace();
                    },
              icon: const Icon(Icons.download_rounded, size: 17),
              label: Flexible(child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'تحميل أصناف المخزن',
                  maxLines: 1,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              )),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLinesCard(bool isDark) {
    final wh = _allWarehouses.firstWhere(
      (w) => (w['WarehouseID'] ?? w['WarehouseId']) == _selectedWarehouseId,
      orElse: () => {'WarehouseName': '—'},
    );
    final branchName = _branches.firstWhere(
          (b) => (b['BranchId'] ?? b['BranchID']) == _selectedBranchId,
          orElse: () => null,
        )?['BranchNameAr'] ??
        '';
    final subtitle = [
      '${wh['WarehouseName']}',
      if ('$branchName'.trim().isNotEmpty) '$branchName',
    ].join(' • ');
    final visible = _visibleLines;
    return InventorySection(
      title: 'أصناف الجرد',
      subtitle: subtitle,
      icon: Icons.inventory_2_rounded,
      color: AppColors.gold,
      trailing: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: StatusBadge(
        label: '${visible.length} / ${_lines.length}',
        color: AppColors.gold,
        small: true,
      )),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppColors.classicInner(isDark),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: TextField(
              controller: _lineSearchCtrl,
              onChanged: (v) => setState(() => _lineQuery = v),
              style: TextStyle(
                fontSize: 13.5,
                color: AppColors.classicText(isDark),
              ),
              decoration: InputDecoration(
                hintText: 'بحث في أصناف الجرد...',
                hintStyle: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.classicHint(isDark),
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: AppColors.classicGold(isDark),
                  size: 20,
                ),
                suffixIcon: _lineQuery.isEmpty
                    ? null
                    : IconButton(
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: AppColors.classicText2(isDark),
                        ),
                        onPressed: () {
                          AppHaptics.selection();
                          _lineSearchCtrl.clear();
                          setState(() => _lineQuery = '');
                        },
                      ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                'لا توجد أصناف مطابقة للبحث الحالي',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.classicHint(isDark),
                ),
              ),
            )
          else
            for (var i = 0; i < visible.length; i++)
              StaggeredReveal(
                index: i > 5 ? 5 : i,
                child: _CountLineCard(
                  key: ValueKey('count-line-${visible[i].productId}'),
                  line: visible[i],
                  isDark: isDark,
                  onQtyChanged: (v) => _onActualQtyChanged(visible[i], v),
                ),
              ),
        ],
      ),
    );
  }

  // شريط سفلي ثابت: إلغاء / مسودة / اعتماد — نفس الشروط والم_handlers
  Widget _buildBottomBar(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        border: Border(
          top: BorderSide(color: AppColors.classicBorder(isDark)),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.08),
            blurRadius: 14,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.classicError(isDark),
                    side: BorderSide(
                      color: AppColors.classicError(isDark)
                          .withValues(alpha: 0.55),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    AppHaptics.tap();
                    setState(() {
                      _lines = [];
                      _stockCountId = null;
                      _lineQuery = '';
                      _diffOnly = false;
                      _lineSearchCtrl.clear();
                    });
                  },
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: Flexible(child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'إلغاء / مسح',
                      maxLines: 1,
                      style:
                          TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                    ),
                  )),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        isDark ? AppColors.darkCard : AppColors.navy,
                    foregroundColor: Colors.white,
                    side: isDark
                        ? BorderSide(
                            color: AppColors.gold.withValues(alpha: 0.45),
                          )
                        : null,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _savingDraft
                      ? null
                      : () {
                          AppHaptics.tap();
                          _saveDraft();
                        },
                  icon: const Icon(Icons.save_rounded, size: 16),
                  label: Flexible(child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _savingDraft ? 'جاري الحفظ...' : 'حفظ مسودة',
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  )),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.navy,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _finalizing
                      ? null
                      : () {
                          AppHaptics.tap();
                          _finalize();
                        },
                  icon: const Icon(Icons.fact_check_rounded, size: 16),
                  label: Flexible(child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _finalizing ? 'جاري الاعتماد...' : 'اعتماد الجرد',
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  )),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCard(bool isDark) {
    final scaler = MediaQuery.textScalerOf(context).scale(1);
    final tiles = [
      InventoryMetricCard(
        icon: Icons.category_outlined,
        label: 'عدد الأصناف',
        value: '${_lines.length}',
        color: AppColors.navy,
      ),
      InventoryMetricCard(
        icon: Icons.difference_rounded,
        label: 'أصناف بها فرق',
        value: '${_lines.where((l) => l.difference != 0).length}',
        color: AppColors.gold,
      ),
    ];
    return InventorySection(
      title: 'ملخص سريع',
      icon: Icons.analytics_rounded,
      color: AppColors.gold,
      child: scaler > 1.5
          ? Column(
              children: [
                tiles[0],
                const SizedBox(height: 8),
                tiles[1],
              ],
            )
          : Row(
              children: [
                Expanded(child: tiles[0]),
                const SizedBox(width: 8),
                Expanded(child: tiles[1]),
              ],
            ),
    );
  }

  Widget _buildRecentCard(bool isDark) {
    return InventorySection(
      title: 'آخر الجردات',
      icon: Icons.history_rounded,
      color: AppColors.navy,
      child: _recentCounts.isEmpty
          ? Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.classicInner(isDark),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.classicBorder(isDark)),
              ),
              child: Text(
                'لا توجد مستندات جرد حتى الآن',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.classicText2(isDark),
                ),
              ),
            )
          : Column(
              children: [
                for (final c in _recentCounts.take(5))
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: AppColors.classicInner(isDark),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: AppColors.classicBorder(isDark),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${c['WarehouseName'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.classicText(isDark),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                [
                                  if ('${c['BranchNameAr'] ?? ''}'
                                      .trim()
                                      .isNotEmpty)
                                    '${c['BranchNameAr']}',
                                  if (_formatCountDate(c['CountDate'])
                                      .isNotEmpty)
                                    _formatCountDate(c['CountDate']),
                                ].join(' • '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.classicHint(isDark),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: StatusBadge(
                          label: _statusLabel(c['Status'] ?? 'Draft'),
                          color: _statusColor(c['Status'] ?? 'Draft'),
                          small: true,
                        )),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}


class _CountLine {
  final int productId;
  final String productName;
  final int systemQty;
  int actualQty;
  final String warehouseName;
  final String branchNameAr;
  String notes = '';

  _CountLine({required this.productId, required this.productName, required this.systemQty, required this.actualQty, required this.warehouseName, required this.branchNameAr});

  int get difference => actualQty - systemQty;
}


class _CountLineCard extends StatefulWidget {
  final _CountLine line;
  final bool isDark;
  final Function(int) onQtyChanged;

  const _CountLineCard({
    super.key,
    required this.line,
    required this.isDark,
    required this.onQtyChanged,
  });

  @override
  State<_CountLineCard> createState() => _CountLineCardState();
}

class _CountLineCardState extends State<_CountLineCard> {
  late final TextEditingController _actualCtrl;

  @override
  void initState() {
    super.initState();
    _actualCtrl = TextEditingController(text: '${widget.line.actualQty}');
  }

  @override
  void didUpdateWidget(_CountLineCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.line, widget.line)) {
      _actualCtrl.text = '${widget.line.actualQty}';
    }
  }

  @override
  void dispose() {
    _actualCtrl.dispose();
    super.dispose();
  }

  Color _diffColor(int diff, bool isDark) {
    if (diff > 0) return AppColors.classicSuccess(isDark);
    if (diff < 0) return AppColors.classicError(isDark);
    return AppColors.classicText2(isDark);
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    final isDark = widget.isDark;
    final scaler = MediaQuery.textScalerOf(context).scale(1);
    final cells = <(IconData, String, String)>[
      if (line.warehouseName.trim().isNotEmpty &&
          line.warehouseName.trim() != '—')
        (Icons.warehouse_rounded, 'المخزن', line.warehouseName),
      if (line.branchNameAr.trim().isNotEmpty)
        (Icons.business_rounded, 'الفرع', line.branchNameAr),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  line.productName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: AppColors.classicText(isDark),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Directionality(
                textDirection: ui.TextDirection.ltr,
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: StatusBadge(
                  label: '#${line.productId}',
                  color: AppColors.gold,
                  small: true,
                )),
              ),
            ],
          ),
          if (cells.isNotEmpty) ...[
            const SizedBox(height: 10),
            _infoGrid(cells, isDark),
          ],
          const SizedBox(height: 11),
          // شبكة نظام/فعلي/فرق متجاوبة: الحقل الفعلي ينمو مع العرض،
          // وعند خط كبير أو عرض ضيق ينفصل عموديًا بعرض كامل.
          LayoutBuilder(
            builder: (context, constraints) {
              final system = _qtyBox(
                'نظام',
                '${line.systemQty}',
                isDark ? AppColors.goldLight : AppColors.navy,
                isDark,
              );
              final diff = _qtyBox(
                'فرق',
                '${line.difference}',
                _diffColor(line.difference, isDark),
                isDark,
              );
              final actual = TextField(
                controller: _actualCtrl,
                keyboardType: TextInputType.number,
                textDirection: ui.TextDirection.ltr,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText(isDark),
                ),
                decoration: InputDecoration(
                  labelText: 'فعلي',
                  labelStyle: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.classicText2(isDark),
                  ),
                  floatingLabelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.classicGold(isDark),
                  ),
                  filled: true,
                  fillColor: AppColors.classicCard(isDark),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        BorderSide(color: AppColors.classicBorder(isDark)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        BorderSide(color: AppColors.classicBorder(isDark)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        const BorderSide(color: AppColors.gold, width: 1.4),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 12,
                  ),
                ),
                onChanged: (v) => widget.onQtyChanged(int.tryParse(v) ?? 0),
              );
              if (constraints.maxWidth < 340 || scaler > 1.45) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: system),
                        const SizedBox(width: 8),
                        Expanded(child: diff),
                      ],
                    ),
                    const SizedBox(height: 8),
                    actual,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: system),
                  const SizedBox(width: 8),
                  Expanded(flex: 2, child: actual),
                  const SizedBox(width: 8),
                  Expanded(child: diff),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _qtyBox(String label, String val, Color c, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      decoration: BoxDecoration(
        color: c.withValues(alpha: isDark ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: 0.22)),
      ),
      child: Column(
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
              child: Text(
                val,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 15,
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

  Widget _infoGrid(List<(IconData, String, String)> cells, bool isDark) {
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

  Widget _infoCell((IconData, String, String) cell, bool isDark) {
    final (icon, label, value) = cell;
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
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicText(isDark),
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
