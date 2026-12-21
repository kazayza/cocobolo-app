import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:shared_preferences/shared_preferences.dart';
import '../../features/home/widgets/staggered_reveal.dart';
import '../../services/app_colors.dart';
import '../../services/app_haptics.dart';
import '../../services/design_tokens.dart';
import '../../widgets/design_kit.dart';
import '../../services/inventory_service.dart';
import '../../services/theme_service.dart';
import 'stock_entry_screen.dart';
import '../../widgets/app_drawer.dart';

/// أرصدة المخزون — بنفس بنية الشاشات المعتمدة (العملاء/الليدز):
/// هيدر كحلي مدمج ببلاطات حالة متداخلة هي نفسها الفلتر، بحث حبة
/// بيضاء وزرا فرع/مخزن بجواره يفتحان قوائم قابلة للبحث، طرق عرض
/// كروت/شبكة/مضغوط محفوظة، وكارت أبيض منظم بكل البيانات الحقيقية
/// في شبكة موسومة عمودين والفارغ مخفي. لا خط مفروض أبدًا — خط
/// إعدادات أحمد وحجمه يمشيان في كل نص.
class StockLevelsScreen extends StatefulWidget {
  final int userId;
  final String username;

  const StockLevelsScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<StockLevelsScreen> createState() => _StockLevelsScreenState();
}

class _StockLevelsScreenState extends State<StockLevelsScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  bool _loading = true;
  String? _error;
  List<dynamic> _branches = [];
  List<dynamic> _warehouses = [];
  List<dynamic> _levels = [];
  int? _branchId;
  int? _warehouseId;
  String _stockFilter = 'all';

  // طريقة العرض: cards | grid | compact — اختيار محفوظ
  String _viewMode = 'cards';
  static const _viewModeKey = 'stock_levels_view_mode';

  bool get _isDark => ThemeService().isDarkMode;

  List get _rows {
    final query = _searchController.text.trim().toLowerCase();
    return _levels
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((row) {
          final quantity = _toInt(row['Quantity']);
          if (_stockFilter == 'available' && quantity <= 0) return false;
          if (_stockFilter == 'low' && (quantity <= 0 || quantity > 5)) {
            return false;
          }
          if (_stockFilter == 'out' && quantity != 0) return false;
          if (query.isEmpty) return true;
          final text = [
            row['ProductName'],
            row['ProductDescription'],
            row['ProductID'],
            row['WarehouseName'],
            row['BranchNameAr'],
          ].join(' ').toLowerCase();
          return text.contains(query);
        })
        .toList();
  }

  int get _totalQuantity =>
      _levels.fold(0, (sum, row) => sum + _toInt(row['Quantity']));
  int get _availableCount =>
      _levels.where((row) => _toInt(row['Quantity']) > 0).length;
  int get _lowCount => _levels
      .where((row) => _toInt(row['Quantity']) > 0 && _toInt(row['Quantity']) <= 5)
      .length;
  int get _outCount =>
      _levels.where((row) => _toInt(row['Quantity']) == 0).length;

  bool get _hasActiveFilters =>
      _branchId != null ||
      _warehouseId != null ||
      _stockFilter != 'all' ||
      _searchController.text.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadViewMode();
    _bootstrap();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadViewMode() async {
    final prefs = await SharedPreferences.getInstance();
    final vm = prefs.getString(_viewModeKey);
    if (vm != null && ['cards', 'grid', 'compact'].contains(vm) && mounted) {
      setState(() => _viewMode = vm);
    }
  }

  Future<void> _setViewMode(String mode) async {
    AppHaptics.selection();
    setState(() => _viewMode = mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_viewModeKey, mode);
  }

  int _toInt(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('$value') ?? 0;

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<List<dynamic>>([
        InventoryService.getBranches(),
        InventoryService.getWarehouses(),
      ]);
      if (!mounted) return;
      _branches = results[0];
      _warehouses = results[1];
      await _loadLevels(keepLoading: true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _loadLevels({bool keepLoading = false}) async {
    if (!keepLoading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final levels = await InventoryService.getStockLevels(
        branchId: _branchId,
        warehouseId: _warehouseId,
      );
      if (!mounted) return;
      setState(() {
        _levels = levels;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _changeBranch(int? value) async {
    setState(() {
      _branchId = value;
      _warehouseId = null;
      _warehouses = [];
    });
    try {
      final warehouses = await InventoryService.getWarehouses(branchId: value);
      if (!mounted) return;
      setState(() => _warehouses = warehouses);
      await _loadLevels();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() {});
    });
  }

  void _resetFilters() {
    setState(() {
      _branchId = null;
      _warehouseId = null;
      _stockFilter = 'all';
      _searchController.clear();
    });
    _bootstrap();
  }

  String _v(Map<String, dynamic> row, String key) =>
      '${row[key] ?? ''}'.trim();

  String? get _selectedBranchName {
    for (final branch in _branches) {
      final id = branch['BranchId'] ?? branch['BranchID'];
      if (id == _branchId) {
        return '${branch['BranchNameAr'] ?? branch['BranchName'] ?? ''}';
      }
    }
    return null;
  }

  String? get _selectedWarehouseName {
    for (final warehouse in _warehouses) {
      final id = warehouse['WarehouseID'] ?? warehouse['WarehouseId'];
      if (id == _warehouseId) return '${warehouse['WarehouseName'] ?? ''}';
    }
    return null;
  }

  /// آخر تحديث بصيغة عربية مقروءة في سطر واحد
  /// (مثال: 21 ديسمبر 2026 • 1:49 ص).
  String _fmtDate(dynamic v) {
    if (v == null || '$v'.trim().isEmpty) return '';
    final raw = '$v'.trim();
    DateTime? dt = DateTime.tryParse(raw);
    if (dt == null) {
      for (final pattern in const [
        'M/d/yyyy h:mm:ss a',
        'M/d/yyyy h:mm a',
        'yyyy/MM/dd HH:mm:ss',
        'yyyy/MM/dd HH:mm',
        'd/M/yyyy HH:mm',
        'yyyy-MM-dd',
      ]) {
        try {
          dt = DateFormat(pattern).parseStrict(raw);
          break;
        } catch (_) {}
      }
    }
    if (dt == null) return raw;
    final local = dt.toLocal();
    const months = [
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour < 12 ? 'ص' : 'م';
    return '${local.day} ${months[local.month - 1]} ${local.year} • $hour12:$minute $period';
  }

  // ══════════════════════════════════════════════
  // البناء: هيدر كحلي مدمج + بحث/فلاتر + قائمة بثلاث طرق عرض
  // ══════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final rows = _rows;

    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_StockLevels'),
        backgroundColor: AppColors.classicBg(isDark),
        // زر إضافة رصيد الذهبي بعرض الشاشة كما في الصورة المعتمدة،
        // بنفس وجهته الأصلية والرجوع محدّثًا كما كان.
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy,
                elevation: 3,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: () async {
                AppHaptics.tap();
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => StockEntryScreen(
                      userId: widget.userId,
                      username: widget.username,
                    ),
                  ),
                );
                _loadLevels();
              },
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'إضافة رصيد',
                      maxLines: 1,
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Icon(
                      Icons.add_box_rounded,
                      color: AppColors.navy,
                      size: 21,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: RefreshIndicator(
            color: AppColors.gold,
            onRefresh: _loadLevels,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: StaggeredReveal(index: 0, child: _buildHeader(isDark)),
                ),
                SliverToBoxAdapter(
                  child: StaggeredReveal(
                    index: 1,
                    child: _buildFilterSection(isDark),
                  ),
                ),
                SliverToBoxAdapter(child: _buildActiveChips(isDark)),
                if (!_loading && _error == null && rows.isNotEmpty)
                  SliverToBoxAdapter(
                    child: StaggeredReveal(
                      index: 2,
                      child: _buildResultsBar(rows.length, isDark),
                    ),
                  ),
                if (_loading)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: AppLoading()),
                  )
                else if (_error != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                      child: _errorCard(isDark),
                    ),
                  )
                else if (rows.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                      child: _emptyCard(isDark),
                    ),
                  )
                else if (_viewMode == 'grid')
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        // يكبر مع مقياس خط الإعدادات حتى لا يفيض المحتوى
                        mainAxisExtent:
                            262 +
                            ((MediaQuery.textScalerOf(context).scale(1) - 1)
                                    .clamp(0.0, 0.9) *
                                160),
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => StaggeredReveal(
                          index: index + 3,
                          child: _buildGridCard(
                            Map<String, dynamic>.from(rows[index] as Map),
                            isDark,
                          ),
                        ),
                        childCount: rows.length,
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => StaggeredReveal(
                          index: index + 3,
                          child: _viewMode == 'compact'
                              ? _buildCompactRow(
                                  Map<String, dynamic>.from(rows[index] as Map),
                                  isDark,
                                )
                              : _buildCard(
                                  Map<String, dynamic>.from(rows[index] as Map),
                                  isDark,
                                ),
                        ),
                        childCount: rows.length,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── الهيدر الكحلي المدمج: عنوان + بلاطات الحالة متداخلة ──
  Widget _buildHeader(bool isDark) {
    final topPad = MediaQuery.of(context).padding.top;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, 54),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: AppGradients.identityHeader,
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(28),
                ),
              ),
              child: Row(
                children: [
                  const AppDrawerMenuButton(color: Colors.white),
                  Expanded(
                    child: Column(
                      children: [
                        const Text(
                          'أرصدة المخزون',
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
                            'جميع المنتجات والأرصدة الحالية',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  _headerCircleButton(
                    icon: Icons.refresh_rounded,
                    tooltip: 'تحديث',
                    busy: _loading,
                    onTap: () {
                      AppHaptics.tap();
                      _loadLevels();
                    },
                  ),
                ],
              ),
            ),
            // خط ذهبي شعري على حافة الهيدر السفلية
            PositionedDirectional(
              start: 28,
              end: 28,
              bottom: 0,
              child: Container(
                height: 2,
                color: AppColors.gold.withValues(alpha: 0.55),
              ),
            ),
            // بلاطات الحالة متداخلة فوق حافة الهيدر كما في الصورة —
            // هي نفسها فلتر الحالة، بلا تكرار
            PositionedDirectional(
              start: 16,
              end: 16,
              bottom: -40,
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _statTile(
                        value: 'all',
                        label: 'الكل',
                        count: '${_levels.length}',
                        subValue:
                            '${NumberFormat('#,###').format(_totalQuantity)} وحدة',
                        dotColor: AppColors.gold,
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: _statTile(
                        value: 'available',
                        label: 'متاح',
                        count: '$_availableCount',
                        dotColor: AppColors.classicSuccess(isDark),
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: _statTile(
                        value: 'low',
                        label: 'منخفض',
                        count: '$_lowCount',
                        dotColor: AppColors.classicWarning(isDark),
                        isDark: isDark,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: _statTile(
                        value: 'out',
                        label: 'نفد',
                        count: '$_outCount',
                        dotColor: AppColors.classicError(isDark),
                        isDark: isDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 52),
      ],
    );
  }

  Widget _headerCircleButton({
    required IconData icon,
    required String tooltip,
    bool busy = false,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: busy ? null : onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
            color: Colors.white.withValues(alpha: 0.06),
          ),
          child: busy
              ? const Padding(
                  padding: EdgeInsets.all(11),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.goldLight,
                  ),
                )
              : Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }

  Widget _statTile({
    required String value,
    required String label,
    required String count,
    String? subValue,
    required Color dotColor,
    required bool isDark,
  }) {
    final selected = _stockFilter == value;
    return GestureDetector(
      onTap: () {
        AppHaptics.selection();
        setState(() => _stockFilter = value);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.navy
              : AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppColors.gold.withValues(alpha: 0.65)
                : AppColors.classicBorder(isDark),
            width: selected ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: selected
                            ? Colors.white
                            : AppColors.classicText2(isDark),
                        fontSize: 11,
                        fontWeight: selected
                            ? FontWeight.w900
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                count,
                maxLines: 1,
                style: TextStyle(
                  color: selected
                      ? Colors.white
                      : AppColors.classicText(isDark),
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                ),
              ),
            ),
            const SizedBox(height: 2),
            // سطر ثابت الارتفاع حتى تتساوى البلاطات الأربع
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                subValue ?? ' ',
                maxLines: 1,
                style: TextStyle(
                  color: selected
                      ? AppColors.goldLight
                      : AppColors.classicHint(isDark),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Container(
              width: 22,
              height: 3,
              margin: const EdgeInsets.only(top: 5),
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.gold
                    : AppColors.classicBorder(isDark),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════
  // FILTER SECTION — بحث حبة بيضاء + فرع/مخزن بجواره
  // ══════════════════════════════════════════════
  Widget _buildFilterSection(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
      child: Row(
        children: [
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              decoration: BoxDecoration(
                color: AppColors.classicCard(isDark),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.classicBorder(isDark)),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.06),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: TextField(
                controller: _searchController,
                onChanged: _onSearch,
                style: TextStyle(
                  fontSize: 13.5,
                  color: AppColors.classicText(isDark),
                ),
                decoration: InputDecoration(
                  hintText: 'ابحث باسم المنتج، الكود أو المخزن...',
                  hintStyle: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.classicHint(isDark),
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: AppColors.classicGold(isDark),
                    size: 21,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: AppColors.classicText2(isDark),
                          ),
                          onPressed: () {
                            AppHaptics.selection();
                            _searchController.clear();
                            setState(() {});
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _filterIconButton(
            icon: Icons.business_rounded,
            tooltip: 'الفرع',
            badge: _branchId != null,
            isDark: isDark,
            onTap: () {
              AppHaptics.tap();
              _showBranchPick(isDark);
            },
          ),
          const SizedBox(width: 8),
          _filterIconButton(
            icon: Icons.warehouse_rounded,
            tooltip: 'المخزن',
            badge: _warehouseId != null,
            isDark: isDark,
            onTap: () {
              AppHaptics.tap();
              _showWarehousePick(isDark);
            },
          ),
          if (_hasActiveFilters) ...[
            const SizedBox(width: 8),
            _filterIconButton(
              icon: Icons.filter_alt_off_rounded,
              tooltip: 'إعادة ضبط الفلاتر',
              badge: false,
              isDark: isDark,
              iconColor: AppColors.classicError(isDark),
              onTap: () {
                AppHaptics.tap();
                _resetFilters();
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _filterIconButton({
    required IconData icon,
    required String tooltip,
    required bool badge,
    required bool isDark,
    Color? iconColor,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.classicCard(isDark),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: badge
                      ? AppColors.gold
                      : AppColors.classicBorder(isDark),
                ),
              ),
              child: Icon(
                icon,
                color: iconColor ?? AppColors.classicText(isDark),
                size: 22,
              ),
            ),
            if (badge)
              PositionedDirectional(
                top: -4,
                end: -4,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: AppColors.gold,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.classicBg(isDark)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── ورقة اختيار قابلة للبحث (فرع / مخزن) ──
  void _showSearchablePick({
    required bool isDark,
    required String title,
    required List<(int?, String, IconData)> options,
    required int? current,
    required ValueChanged<int?> onSelected,
  }) {
    final searchCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final q = searchCtrl.text.trim();
          final visible = q.isEmpty
              ? options
              : options.where((o) => o.$2.contains(q)).toList();
          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.8,
            ),
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
            ),
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              20 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.classicBorder(isDark),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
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
                  constraints: const BoxConstraints(minHeight: 48),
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
                      contentPadding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      'لا توجد خيارات مطابقة',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.classicHint(isDark),
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: visible.length,
                      itemBuilder: (_, index) {
                        final (value, label, icon) = visible[index];
                        final selected = current == value;
                        return ListTile(
                          leading: Icon(
                            icon,
                            color: selected
                                ? AppColors.classicGold(isDark)
                                : AppColors.classicText2(isDark),
                            size: 20,
                          ),
                          title: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: selected
                                  ? FontWeight.w900
                                  : FontWeight.w600,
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
                          onTap: () {
                            AppHaptics.selection();
                            Navigator.pop(ctx);
                            onSelected(value);
                          },
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      ),
    ).whenComplete(searchCtrl.dispose);
  }

  void _showBranchPick(bool isDark) {
    _showSearchablePick(
      isDark: isDark,
      title: 'الفرع',
      options: [
        (null, 'كل الفروع', Icons.business_rounded),
        ..._branches.map(
          (branch) => (
            (branch['BranchId'] ?? branch['BranchID']) as int?,
            '${branch['BranchNameAr'] ?? branch['BranchName'] ?? ''}',
            Icons.business_rounded,
          ),
        ),
      ],
      current: _branchId,
      onSelected: _changeBranch,
    );
  }

  void _showWarehousePick(bool isDark) {
    _showSearchablePick(
      isDark: isDark,
      title: 'المخزن',
      options: [
        (null, 'كل المخازن', Icons.warehouse_rounded),
        ..._warehouses.map(
          (warehouse) => (
            (warehouse['WarehouseID'] ?? warehouse['WarehouseId']) as int?,
            '${warehouse['WarehouseName'] ?? ''}',
            Icons.warehouse_rounded,
          ),
        ),
      ],
      current: _warehouseId,
      onSelected: (value) {
        setState(() => _warehouseId = value);
        _loadLevels();
      },
    );
  }

  // ── شرائح الفلاتر النشطة ──
  Widget _buildActiveChips(bool isDark) {
    if (!_hasActiveFilters) return const SizedBox(height: 4);
    const stockLabels = {
      'available': 'متاح',
      'low': 'منخفض',
      'out': 'نفد',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (_stockFilter != 'all')
              _activeChip(
                label: stockLabels[_stockFilter] ?? _stockFilter,
                isDark: isDark,
                onRemove: () => setState(() => _stockFilter = 'all'),
              ),
            if (_branchId != null)
              _activeChip(
                label: _selectedBranchName ?? 'كل الفروع',
                isDark: isDark,
                onRemove: () => _changeBranch(null),
              ),
            if (_warehouseId != null)
              _activeChip(
                label: _selectedWarehouseName ?? 'كل المخازن',
                isDark: isDark,
                onRemove: () {
                  setState(() => _warehouseId = null);
                  _loadLevels();
                },
              ),
            if (_searchController.text.trim().isNotEmpty)
              _activeChip(
                label: '"${_searchController.text.trim()}"',
                isDark: isDark,
                onRemove: () {
                  _searchController.clear();
                  setState(() {});
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _activeChip({
    required String label,
    required bool isDark,
    required VoidCallback onRemove,
  }) {
    final ink = AppColors.classicGold(isDark);
    return Container(
      margin: const EdgeInsetsDirectional.only(end: 6),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: isDark ? 0.16 : 0.09),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: ink.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: () {
              AppHaptics.selection();
              onRemove();
            },
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: ink.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.close_rounded, size: 10, color: ink),
            ),
          ),
        ],
      ),
    );
  }

  // ── شريط النتائج: العنوان والعدد وطريقة العرض ──
  Widget _buildResultsBar(int count, bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          Flexible(
            child: Text(
              'قائمة المنتجات',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: AppColors.classicText(isDark),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.gold.withValues(alpha: 0.16)
                  : AppColors.navy.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$count سجل',
                maxLines: 1,
                style: TextStyle(
                  color: isDark ? AppColors.goldLight : AppColors.navy,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // مبدّل العرض ينكمش كله عند ضيق العرض وكبر الخط
          Flexible(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Container(
                  padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _viewToggleBtn(
                  'cards',
                  Icons.view_agenda_rounded,
                  'كروت',
                  isDark,
                ),
                _viewToggleBtn(
                  'grid',
                  Icons.grid_view_rounded,
                  'شبكة',
                  isDark,
                ),
                _viewToggleBtn(
                  'compact',
                  Icons.view_list_rounded,
                  'مضغوط',
                  isDark,
                ),
              ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _viewToggleBtn(String mode, IconData icon, String label, bool isDark) {
    final sel = _viewMode == mode;
    return GestureDetector(
      onTap: () => _setViewMode(mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: sel
              ? (isDark
                    ? AppColors.gold.withValues(alpha: 0.22)
                    : AppColors.navy)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: sel
                  ? AppColors.goldLight
                  : AppColors.classicText2(isDark),
            ),
            const SizedBox(width: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  color: sel
                      ? (isDark ? AppColors.goldLight : Colors.white)
                      : AppColors.classicText2(isDark),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorCard(bool isDark) {
    final errorColor = AppColors.classicError(isDark);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: errorColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          Icon(Icons.error_outline_rounded, color: errorColor, size: 40),
          const SizedBox(height: 8),
          Text(
            'تعذر تحميل الأرصدة',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w800, color: errorColor),
          ),
          if (_error != null) ...[
            const SizedBox(height: 4),
            Text(
              _error!,
              style: TextStyle(
                fontSize: 11,
                color: AppColors.classicText2(isDark),
              ),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: errorColor),
            onPressed: () {
              AppHaptics.tap();
              _bootstrap();
            },
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('إعادة المحاولة', maxLines: 1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.inventory_2_outlined,
            size: 50,
            color: AppColors.classicHint(isDark),
          ),
          const SizedBox(height: 10),
          Text(
            'لا توجد منتجات مطابقة للبحث أو الفلتر',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: AppColors.classicText(isDark),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'جرّب تغيير خيارات البحث أو إعادة ضبط الفلاتر.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: AppColors.classicText2(isDark),
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════
  // بطاقة الرصيد — شبكة موسومة بكل البيانات، والفارغ مخفي
  // ══════════════════════════════════════════════

  (Color, String, IconData) _statusOf(int quantity, bool isDark) {
    if (quantity == 0) {
      return (
        AppColors.classicError(isDark),
        'نفد',
        Icons.remove_circle_outline_rounded,
      );
    }
    if (quantity <= 5) {
      return (
        AppColors.classicWarning(isDark),
        'منخفض',
        Icons.warning_amber_rounded,
      );
    }
    return (
      AppColors.classicSuccess(isDark),
      'متاح',
      Icons.check_circle_rounded,
    );
  }

  /// خلايا شبكة المعلومات بكل الحقول الحقيقية، والفارغة مخفية.
  List<(IconData, String, String, bool)> _cells(Map<String, dynamic> row) {
    final code = _v(row, 'ProductID');
    return [
      if (code.isNotEmpty) (Icons.tag_rounded, 'الكود', '#$code', true),
      if (_v(row, 'WarehouseName').isNotEmpty)
        (Icons.warehouse_rounded, 'المخزن', _v(row, 'WarehouseName'), false),
      if (_v(row, 'BranchNameAr').isNotEmpty)
        (Icons.business_rounded, 'الفرع', _v(row, 'BranchNameAr'), false),
      if (_v(row, 'ProductDescription').isNotEmpty)
        (
          Icons.notes_rounded,
          'الوصف',
          _v(row, 'ProductDescription'),
          false,
        ),
    ];
  }

  Widget _productTile(double size, bool isDark) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(size * 0.28),
        border: isDark
            ? Border.all(color: AppColors.gold.withValues(alpha: 0.45))
            : null,
      ),
      child: Icon(
        Icons.inventory_2_rounded,
        color: AppColors.goldLight,
        size: size * 0.52,
      ),
    );
  }

  Widget _statusBadge(Color color, String label, IconData icon, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dateLine(String date, bool isDark) {
    return Row(
      children: [
        Icon(
          Icons.schedule_rounded,
          size: 13,
          color: AppColors.classicHint(isDark),
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            date,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: AppColors.classicHint(isDark),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCard(Map<String, dynamic> row, bool isDark) {
    final quantity = _toInt(row['Quantity']);
    final (color, statusText, statusIcon) = _statusOf(quantity, isDark);
    final name = _v(row, 'ProductName').isEmpty
        ? 'منتج بدون اسم'
        : _v(row, 'ProductName');
    final date = _fmtDate(row['LastUpdatedAt']);
    final cells = _cells(row);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: quantity == 0
                ? color.withValues(alpha: 0.35)
                : AppColors.classicBorder(isDark),
          ),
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
                // شريط ذهبي على حافة البداية
                Container(width: 4, color: AppColors.gold),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _productTile(50, isDark),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.classicText(isDark),
                                    ),
                                  ),
                                  if (date.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    _dateLine(date, isDark),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            _statusBadge(color, statusText, statusIcon, isDark),
                          ],
                        ),
                        const SizedBox(height: 8),
                        // الكمية بارزة بلون الحالة
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  NumberFormat('#,###').format(quantity),
                                  maxLines: 1,
                                  style: TextStyle(
                                    color: color,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'وحدة',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.classicText2(isDark),
                              ),
                            ),
                          ],
                        ),
                        if (cells.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Divider(
                            height: 1,
                            color: AppColors.classicBorder(isDark),
                          ),
                          const SizedBox(height: 12),
                          _buildInfoGrid(cells, isDark),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── عرض الشبكة الغنية ──
  Widget _buildGridCard(Map<String, dynamic> row, bool isDark) {
    final quantity = _toInt(row['Quantity']);
    final (color, statusText, statusIcon) = _statusOf(quantity, isDark);
    final name = _v(row, 'ProductName').isEmpty
        ? 'منتج بدون اسم'
        : _v(row, 'ProductName');
    final date = _fmtDate(row['LastUpdatedAt']);
    final code = _v(row, 'ProductID');

    Widget line(IconData icon, String text, {bool ltr = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.classicText2(isDark)),
          const SizedBox(width: 5),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Directionality(
                textDirection: ltr
                    ? ui.TextDirection.ltr
                    : ui.TextDirection.rtl,
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: AppColors.classicText(isDark),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: quantity == 0
              ? color.withValues(alpha: 0.35)
              : AppColors.classicBorder(isDark),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(height: 4, color: AppColors.gold),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        _productTile(38, isDark),
                        const Spacer(),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _statusBadge(
                              color,
                              statusText,
                              statusIcon,
                              isDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.2,
                        fontWeight: FontWeight.w900,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Divider(
                      height: 1,
                      color: AppColors.classicBorder(isDark),
                    ),
                    const SizedBox(height: 8),
                    if (code.isNotEmpty)
                      line(Icons.tag_rounded, '#$code', ltr: true),
                    if (_v(row, 'WarehouseName').isNotEmpty)
                      line(
                        Icons.warehouse_rounded,
                        'المخزن: ${_v(row, 'WarehouseName')}',
                      ),
                    if (_v(row, 'BranchNameAr').isNotEmpty)
                      line(
                        Icons.business_rounded,
                        'الفرع: ${_v(row, 'BranchNameAr')}',
                      ),
                    if (_v(row, 'ProductDescription').isNotEmpty)
                      line(
                        Icons.notes_rounded,
                        _v(row, 'ProductDescription'),
                      ),
                    if (date.isNotEmpty) line(Icons.schedule_rounded, date),
                    const Spacer(),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              NumberFormat('#,###').format(quantity),
                              maxLines: 1,
                              style: TextStyle(
                                color: color,
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                height: 1.1,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'وحدة',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.classicText2(isDark),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── العرض المضغوط ──
  Widget _buildCompactRow(Map<String, dynamic> row, bool isDark) {
    final quantity = _toInt(row['Quantity']);
    final (color, statusText, _) = _statusOf(quantity, isDark);
    final name = _v(row, 'ProductName').isEmpty
        ? 'منتج بدون اسم'
        : _v(row, 'ProductName');
    final date = _fmtDate(row['LastUpdatedAt']);
    final sub = [
      if (_v(row, 'WarehouseName').isNotEmpty) _v(row, 'WarehouseName'),
      if (_v(row, 'BranchNameAr').isNotEmpty) _v(row, 'BranchNameAr'),
    ].join(' • ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: quantity == 0
                ? color.withValues(alpha: 0.35)
                : AppColors.classicBorder(isDark),
          ),
        ),
        child: Row(
          children: [
            _productTile(42, isDark),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: AppColors.classicText(isDark),
                    ),
                  ),
                  if (sub.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.classicHint(isDark),
                      ),
                    ),
                  ],
                  if (date.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    _dateLine(date, isDark),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    NumberFormat('#,###').format(quantity),
                    maxLines: 1,
                    style: TextStyle(
                      color: color,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                    ),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    statusText,
                    maxLines: 1,
                    style: TextStyle(
                      color: color,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoGrid(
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
        Icon(icon, size: 19, color: AppColors.classicText2(isDark)),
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
                  textDirection: ltr
                      ? ui.TextDirection.ltr
                      : ui.TextDirection.rtl,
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
