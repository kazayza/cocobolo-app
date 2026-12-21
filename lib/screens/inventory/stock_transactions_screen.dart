import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../constants.dart';
import '../../features/home/widgets/staggered_reveal.dart';
import '../../services/app_colors.dart';
import '../../services/app_haptics.dart';
import '../../services/design_tokens.dart';
import '../../widgets/design_kit.dart';
import '../../services/inventory_service.dart';
import '../../services/theme_service.dart';
import '../../core/auth/session_service.dart';

import '../../widgets/app_drawer.dart';

/// حركة المخزون — بنفس بنية الشاشات المعتمدة (العملاء/الليدز):
/// هيدر كحلي مدمج بملخص الحركة، بحث حبة بيضاء وزر فلاتر بجواره
/// يفتح ورقة منسقة بكل الفلاتر الحقيقية وقوائم قابلة للبحث،
/// رقائق فلاتر نشطة كاملة، طرق عرض كروت/شبكة/مضغوط محفوظة،
/// وكارت أبيض منظم بشارة دخول/خروج وكمية موقعة وشبكة موسومة
/// بكل البيانات والفارغ مخفي. لا خط مفروض أبدًا — خط إعدادات
/// أحمد وحجمه يمشيان في كل نص.
class StockTransactionsScreen extends StatefulWidget {
  final int userId;
  final String username;

  const StockTransactionsScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<StockTransactionsScreen> createState() =>
      _StockTransactionsScreenState();
}

class _StockTransactionsScreenState extends State<StockTransactionsScreen> {
  final _searchController = TextEditingController();
  final _productSearchController = TextEditingController();
  Timer? _debounce;
  bool _loading = true;
  String? _error;
  List<dynamic> _items = [];
  List<dynamic> _branches = [];
  List<dynamic> _warehouses = [];
  Map<String, dynamic>? _selectedProduct;
  int? _branchId;
  int? _warehouseId;
  String? _referenceType;
  DateTime? _dateFrom;
  DateTime? _dateTo;

  // طريقة العرض: cards | grid | compact — اختيار محفوظ
  String _viewMode = 'cards';
  static const _viewModeKey = 'stock_transactions_view_mode';

  bool get _isDark => ThemeService().isDarkMode;

  int get _inQuantity => _items
      .where((item) => '${item['TransactionType']}' == 'In')
      .fold(0, (sum, item) => sum + _int(item['Quantity']));
  int get _outQuantity => _items
      .where((item) => '${item['TransactionType']}' != 'In')
      .fold(0, (sum, item) => sum + _int(item['Quantity']));
  int get _netQuantity => _inQuantity - _outQuantity;

  bool get _hasActiveFilters =>
      _selectedProduct != null ||
      _branchId != null ||
      _warehouseId != null ||
      _referenceType != null ||
      _dateFrom != null ||
      _dateTo != null ||
      _searchController.text.trim().isNotEmpty;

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
    _productSearchController.dispose();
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

  int _int(dynamic value) =>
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
      await _loadTransactions(keepLoading: true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _loadTransactions({bool keepLoading = false}) async {
    if (!keepLoading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final product = _selectedProduct;
      final rawProductId = product?['ProductID'] ?? product?['ProductId'];
      final productId = rawProductId is int
          ? rawProductId
          : int.tryParse('${rawProductId ?? ''}');
      final items = await InventoryService.getTransactions(
        productId: productId,
        warehouseId: _warehouseId,
        branchId: _branchId,
        referenceType: _referenceType,
        search: _searchController.text.trim(),
        startDate: _dateFrom == null
            ? null
            : DateFormat('yyyy-MM-dd').format(_dateFrom!),
        endDate:
            _dateTo == null ? null : DateFormat('yyyy-MM-dd').format(_dateTo!),
      );
      if (!mounted) return;
      setState(() {
        _items = items;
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
      await _loadTransactions();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  void _searchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _loadTransactions);
  }

  Future<List<dynamic>> _searchProducts(String query) async {
    if (query.trim().length < 2) return const [];
    final response = await http.get(
      Uri.parse('$baseUrl/api/products').replace(
        queryParameters: {'search': query.trim()},
      ),
      headers: SessionService.instance.authHeaders,
    );
    if (response.statusCode != 200) return const [];
    final decoded = jsonDecode(response.body);
    if (decoded is List) return decoded;
    if (decoded is Map && decoded['data'] is List) {
      return decoded['data'] as List;
    }
    return const [];
  }

  Future<void> _pickProduct() async {
    final products = await _searchProducts(_productSearchController.text);
    if (!mounted) return;
    if (products.isEmpty) return;
    final isDark = _isDark;
    final searchCtrl = TextEditingController();
    final product = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final q = searchCtrl.text.trim();
          final visible = q.isEmpty
              ? products
              : products.where((p) {
                  final item = Map<String, dynamic>.from(p as Map);
                  final text =
                      '${item['ProductName'] ?? ''} ${item['ProductID'] ?? item['ProductId'] ?? ''}';
                  return text.contains(q);
                }).toList();
          return Container(
            height: MediaQuery.sizeOf(ctx).height * 0.65,
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.classicBorder(isDark),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.inventory_2_rounded,
                            color: AppColors.classicGold(isDark),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'تصفية بمنتج',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: AppColors.classicText(isDark),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        decoration: BoxDecoration(
                          color: AppColors.classicInner(isDark),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.classicBorder(isDark),
                          ),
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
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 13,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: visible.isEmpty
                      ? Center(
                          child: Text(
                            'لا توجد خيارات مطابقة',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.classicHint(isDark),
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 18),
                          itemCount: visible.length,
                          itemBuilder: (_, index) {
                            final item = Map<String, dynamic>.from(
                              visible[index] as Map,
                            );
                            final selected =
                                _selectedProduct != null &&
                                '${_selectedProduct!['ProductID'] ?? _selectedProduct!['ProductId']}' ==
                                    '${item['ProductID'] ?? item['ProductId']}';
                            return ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                              leading: Icon(
                                Icons.inventory_2_outlined,
                                color: selected
                                    ? AppColors.classicGold(isDark)
                                    : AppColors.classicText2(isDark),
                              ),
                              title: Text(
                                item['ProductName'] ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: selected
                                      ? FontWeight.w900
                                      : FontWeight.w700,
                                  color: AppColors.classicText(isDark),
                                ),
                              ),
                              subtitle: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Directionality(
                                  textDirection: ui.TextDirection.ltr,
                                  child: Text(
                                    'كود ${item['ProductID'] ?? item['ProductId']}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.classicText2(isDark),
                                    ),
                                  ),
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
                                Navigator.pop(ctx, item);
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
    );
    searchCtrl.dispose();
    if (product != null) {
      setState(() {
        _selectedProduct = product;
        _productSearchController.text = product['ProductName'] ?? '';
      });
      _loadTransactions();
    }
  }

  void _resetFilters() {
    setState(() {
      _branchId = null;
      _warehouseId = null;
      _referenceType = null;
      _selectedProduct = null;
      _dateFrom = null;
      _dateTo = null;
      _searchController.clear();
      _productSearchController.clear();
    });
    _bootstrap();
  }

  String _referenceLabel(String? value) => switch (value) {
    'OpeningBalance' => 'رصيد افتتاحي',
    'ShowroomSupply' => 'إدخال للمخزن',
    'FactoryReceive' => 'استلام من المصنع',
    'Adjustment' => 'تسوية مخزنية',
    'WarehouseTransferOut' => 'تحويل صادر',
    'WarehouseTransferIn' => 'تحويل وارد',
    'SaleInvoice' => 'فاتورة بيع',
    'SaleInvoiceEdit' => 'تعديل فاتورة بيع',
    'PurchaseInvoice' => 'فاتورة شراء',
    'PurchaseInvoiceReceipt' => 'استلام فاتورة شراء',
    'PurchaseInvoiceEdit' => 'تعديل فاتورة شراء',
    'PurchaseInvoiceCancel' => 'إلغاء فاتورة شراء',
    _ => value ?? 'غير محدد',
  };

  String _v(Map<String, dynamic> item, String key) =>
      '${item[key] ?? ''}'.trim();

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

  /// تاريخ الحركة بصيغة عربية مقروءة في سطر واحد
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
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_StockTransactions'),
        backgroundColor: AppColors.classicBg(isDark),
        body: SafeArea(
          top: false,
          child: RefreshIndicator(
            color: AppColors.gold,
            onRefresh: _loadTransactions,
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
                if (!_loading && _error == null && _items.isNotEmpty)
                  SliverToBoxAdapter(
                    child: StaggeredReveal(
                      index: 2,
                      child: _buildResultsBar(isDark),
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
                else if (_items.isEmpty)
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
                            336 +
                            ((MediaQuery.textScalerOf(context).scale(1) - 1)
                                    .clamp(0.0, 0.9) *
                                220),
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => StaggeredReveal(
                          index: index + 3,
                          child: _buildGridCard(
                            Map<String, dynamic>.from(_items[index] as Map),
                            isDark,
                          ),
                        ),
                        childCount: _items.length,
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
                                  Map<String, dynamic>.from(
                                    _items[index] as Map,
                                  ),
                                  isDark,
                                )
                              : _buildCard(
                                  Map<String, dynamic>.from(
                                    _items[index] as Map,
                                  ),
                                  isDark,
                                ),
                        ),
                        childCount: _items.length,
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

  // ── الهيدر الكحلي المدمج: عنوان + ملخص الحركة ──
  Widget _buildHeader(bool isDark) {
    final topPad = MediaQuery.of(context).padding.top;
    return Stack(
      children: [
        Container(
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
                          'حركة المخزون',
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
                            'سجل حركة المخزون',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.goldLight,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Text(
                            'تابع عمليات الدخول والخروج والتحويل وربط كل حركة بمصدرها وموقعها.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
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
                      _loadTransactions();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // ملخص الحركة: عدد الحركات / داخل / خارج / صافي
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _summaryTile(
                        icon: Icons.receipt_long_outlined,
                        label: 'عدد الحركات',
                        value: '${_items.length}',
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: _summaryTile(
                        icon: Icons.south_rounded,
                        label: 'كميات داخلة',
                        value: '$_inQuantity',
                        color: AppColors.successLight,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: _summaryTile(
                        icon: Icons.north_rounded,
                        label: 'كميات خارجة',
                        value: '$_outQuantity',
                        color: AppColors.errorLight,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: _summaryTile(
                        icon: Icons.balance_rounded,
                        label: 'صافي الحركة',
                        value: '$_netQuantity',
                        color: AppColors.goldLight,
                      ),
                    ),
                  ],
                ),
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

  Widget _summaryTile({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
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
          Icon(icon, size: 17, color: color),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                color: color,
                fontSize: 18,
                fontWeight: FontWeight.w900,
                height: 1.1,
              ),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════
  // FILTER SECTION — بحث حبة بيضاء + زر فلاتر بجواره
  // ══════════════════════════════════════════════
  Widget _buildFilterSection(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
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
                onChanged: _searchChanged,
                onSubmitted: (_) => _loadTransactions(),
                style: TextStyle(
                  fontSize: 13.5,
                  color: AppColors.classicText(isDark),
                ),
                decoration: InputDecoration(
                  hintText: 'المنتج، المخزن، الملاحظات أو المرجع',
                  hintStyle: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.classicHint(isDark),
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: AppColors.classicGold(isDark),
                    size: 21,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'فلاتر الحركة',
            child: GestureDetector(
              onTap: () {
                AppHaptics.tap();
                _showFiltersSheet(isDark);
              },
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
                        color: _hasActiveFilters
                            ? AppColors.gold
                            : AppColors.classicBorder(isDark),
                      ),
                    ),
                    child: Icon(
                      Icons.tune_rounded,
                      color: AppColors.classicText(isDark),
                      size: 22,
                    ),
                  ),
                  if (_hasActiveFilters)
                    PositionedDirectional(
                      top: -4,
                      end: -4,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: AppColors.gold,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.classicBg(isDark),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── ورقة الفلاتر المنسقة: منتج/فرع/مخزن/نوع/من-إلى ──
  void _showFiltersSheet(bool isDark) {
    var sheetAlive = true;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          void refreshSheet() {
            if (sheetAlive) setSheetState(() {});
          }

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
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
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: AppColors.classicBorder(isDark),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Icon(
                        Icons.filter_alt_outlined,
                        color: AppColors.classicGold(isDark),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'فلاتر الحركة',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: AppColors.classicText(isDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'استخدم أكثر من فلتر للوصول للحركة المطلوبة.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.classicText2(isDark),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // منتج محدد — بحث ثم اختيار من القائمة كما كان
                  Text(
                    _selectedProduct == null
                        ? 'منتج محدد'
                        : '${_selectedProduct!['ProductName'] ?? 'المنتج'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.classicText2(isDark),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    constraints: const BoxConstraints(minHeight: 52),
                    decoration: BoxDecoration(
                      color: AppColors.classicInner(isDark),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.classicBorder(isDark),
                      ),
                    ),
                    child: TextField(
                      controller: _productSearchController,
                      onSubmitted: (_) async {
                        await _pickProduct();
                        refreshSheet();
                      },
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AppColors.classicText(isDark),
                      ),
                      decoration: InputDecoration(
                        hintText: 'اكتب للبحث',
                        hintStyle: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.classicHint(isDark),
                        ),
                        prefixIcon: Icon(
                          Icons.inventory_2_rounded,
                          color: AppColors.classicGold(isDark),
                          size: 20,
                        ),
                        suffixIcon: _selectedProduct == null
                            ? IconButton(
                                onPressed: () async {
                                  AppHaptics.tap();
                                  await _pickProduct();
                                  refreshSheet();
                                },
                                icon: const Icon(
                                  Icons.manage_search_rounded,
                                ),
                              )
                            : IconButton(
                                onPressed: () {
                                  AppHaptics.selection();
                                  setState(() {
                                    _selectedProduct = null;
                                    _productSearchController.clear();
                                  });
                                  refreshSheet();
                                  _loadTransactions();
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _sheetField(
                    isDark: isDark,
                    icon: Icons.business_rounded,
                    label: 'الفرع',
                    value: _selectedBranchName ?? 'كل الفروع',
                    onTap: () => _showSearchablePick<int?>(
                      isDark: isDark,
                      title: 'الفرع',
                      options: [
                        (null, 'كل الفروع', Icons.business_rounded),
                        ..._branches.map(
                          (branch) => (
                            (branch['BranchId'] ?? branch['BranchID'])
                                as int?,
                            '${branch['BranchNameAr'] ?? branch['BranchName'] ?? ''}',
                            Icons.business_rounded,
                          ),
                        ),
                      ],
                      current: _branchId,
                      onSelected: (value) async {
                        await _changeBranch(value);
                        refreshSheet();
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  _sheetField(
                    isDark: isDark,
                    icon: Icons.warehouse_rounded,
                    label: 'المخزن',
                    value: _selectedWarehouseName ?? 'كل المخازن',
                    onTap: () => _showSearchablePick<int?>(
                      isDark: isDark,
                      title: 'المخزن',
                      options: [
                        (null, 'كل المخازن', Icons.warehouse_rounded),
                        ..._warehouses.map(
                          (warehouse) => (
                            (warehouse['WarehouseID'] ??
                                    warehouse['WarehouseId'])
                                as int?,
                            '${warehouse['WarehouseName'] ?? ''}',
                            Icons.warehouse_rounded,
                          ),
                        ),
                      ],
                      current: _warehouseId,
                      onSelected: (value) {
                        setState(() => _warehouseId = value);
                        refreshSheet();
                        _loadTransactions();
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  _sheetField(
                    isDark: isDark,
                    icon: Icons.label_outline_rounded,
                    label: 'نوع الحركة',
                    value: _referenceType == null
                        ? 'كل الأنواع'
                        : _referenceLabel(_referenceType),
                    onTap: () => _showSearchablePick<String?>(
                      isDark: isDark,
                      title: 'نوع الحركة',
                      options: [
                        (null, 'كل الأنواع', Icons.label_outline_rounded),
                        ...[
                          'OpeningBalance',
                          'ShowroomSupply',
                          'FactoryReceive',
                          'Adjustment',
                          'WarehouseTransferOut',
                          'WarehouseTransferIn',
                          'SaleInvoice',
                          'PurchaseInvoice',
                          'PurchaseInvoiceReceipt',
                        ].map(
                          (value) => (
                            value as String?,
                            _referenceLabel(value),
                            Icons.label_outline_rounded,
                          ),
                        ),
                      ],
                      current: _referenceType,
                      onSelected: (value) {
                        setState(() => _referenceType = value);
                        refreshSheet();
                        _loadTransactions();
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _sheetField(
                          isDark: isDark,
                          icon: Icons.event_rounded,
                          label: 'من تاريخ',
                          value: _dateFrom == null
                              ? 'غير محدد'
                              : DateFormat(
                                  'yyyy/MM/dd',
                                ).format(_dateFrom!),
                          onTap: () async {
                            await _pickDate(true);
                            refreshSheet();
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _sheetField(
                          isDark: isDark,
                          icon: Icons.event_rounded,
                          label: 'إلى تاريخ',
                          value: _dateTo == null
                              ? 'غير محدد'
                              : DateFormat('yyyy/MM/dd').format(_dateTo!),
                          onTap: () async {
                            await _pickDate(false);
                            refreshSheet();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.classicError(isDark),
                      side: BorderSide(
                        color: AppColors.classicError(
                          isDark,
                        ).withValues(alpha: 0.45),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () {
                      AppHaptics.tap();
                      Navigator.pop(ctx);
                      _resetFilters();
                    },
                    icon: const Icon(Icons.filter_alt_off_rounded, size: 19),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('مسح الفلاتر', maxLines: 1),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(() => sheetAlive = false);
  }

  Widget _sheetField({
    required bool isDark,
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: () {
        AppHaptics.tap();
        onTap();
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.classicInner(isDark),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.classicBorder(isDark)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.classicGold(isDark)),
            const SizedBox(width: 10),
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
                    maxLines: 1,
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
            Icon(
              Icons.expand_more_rounded,
              size: 20,
              color: AppColors.classicText2(isDark),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate(bool from) async {
    final value = from ? _dateFrom : _dateTo;
    final date = await showDatePicker(
      context: context,
      initialDate: value ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (date == null) return;
    AppHaptics.selection();
    setState(() {
      if (from) {
        _dateFrom = date;
      } else {
        _dateTo = date;
      }
    });
    _loadTransactions();
  }

  // ── ورقة اختيار قابلة للبحث (فرع / مخزن / نوع) ──
  void _showSearchablePick<T>({
    required bool isDark,
    required String title,
    required List<(T, String, IconData)> options,
    required T current,
    required ValueChanged<T> onSelected,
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

  // ── شرائح الفلاتر النشطة الكاملة ──
  Widget _buildActiveChips(bool isDark) {
    if (!_hasActiveFilters) return const SizedBox(height: 4);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            if (_searchController.text.trim().isNotEmpty)
              _activeChip(
                label: '"${_searchController.text.trim()}"',
                isDark: isDark,
                onRemove: () {
                  _searchController.clear();
                  setState(() {});
                  _loadTransactions();
                },
              ),
            if (_selectedProduct != null)
              _activeChip(
                label:
                    '${_selectedProduct!['ProductName'] ?? 'المنتج'}',
                isDark: isDark,
                onRemove: () {
                  setState(() {
                    _selectedProduct = null;
                    _productSearchController.clear();
                  });
                  _loadTransactions();
                },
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
                  _loadTransactions();
                },
              ),
            if (_referenceType != null)
              _activeChip(
                label: _referenceLabel(_referenceType),
                isDark: isDark,
                onRemove: () {
                  setState(() => _referenceType = null);
                  _loadTransactions();
                },
              ),
            if (_dateFrom != null)
              _activeChip(
                label:
                    'من تاريخ ${DateFormat('yyyy/MM/dd').format(_dateFrom!)}',
                isDark: isDark,
                onRemove: () {
                  setState(() => _dateFrom = null);
                  _loadTransactions();
                },
              ),
            if (_dateTo != null)
              _activeChip(
                label:
                    'إلى تاريخ ${DateFormat('yyyy/MM/dd').format(_dateTo!)}',
                isDark: isDark,
                onRemove: () {
                  setState(() => _dateTo = null);
                  _loadTransactions();
                },
              ),
            GestureDetector(
              onTap: () {
                AppHaptics.tap();
                _resetFilters();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.classicError(
                    isDark,
                  ).withValues(alpha: isDark ? 0.18 : 0.08),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: AppColors.classicError(
                      isDark,
                    ).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.restart_alt_rounded,
                      size: 13,
                      color: AppColors.classicError(isDark),
                    ),
                    const SizedBox(width: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'مسح الكل',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.classicError(isDark),
                        ),
                      ),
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
  Widget _buildResultsBar(bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          Flexible(
            child: Text(
              'الحركات المسجلة',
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
                '${_items.length} حركة',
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
            'تعذر تحميل الحركات',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: errorColor,
            ),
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
            Icons.history_toggle_off_rounded,
            size: 50,
            color: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 10),
          Text(
            'لا توجد حركات مطابقة',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 14,
              color: AppColors.classicText(isDark),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'غيّر الفلاتر أو نطاق التاريخ ثم أعد المحاولة.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              color: AppColors.classicText2(isDark),
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════
  // بطاقة الحركة — شبكة موسومة بكل البيانات، والفارغ مخفي
  // ══════════════════════════════════════════════

  /// خلايا شبكة المعلومات بكل الحقول الحقيقية، والفارغة مخفية.
  List<(IconData, String, String, bool)> _cells(Map<String, dynamic> item) {
    final code = _v(item, 'ProductID');
    final branch = _v(item, 'BranchNameAr').isNotEmpty
        ? _v(item, 'BranchNameAr')
        : _v(item, 'BranchName');
    final reference = _v(item, 'ReferenceID');
    return [
      if (code.isNotEmpty) (Icons.tag_rounded, 'الكود', '#$code', true),
      if (_v(item, 'WarehouseName').isNotEmpty)
        (
          Icons.warehouse_rounded,
          'المخزن',
          _v(item, 'WarehouseName'),
          false,
        ),
      if (branch.isNotEmpty) (Icons.business_rounded, 'الفرع', branch, false),
      (
        Icons.label_outline_rounded,
        'نوع الحركة',
        _referenceLabel(item['ReferenceType']?.toString()),
        false,
      ),
      if (reference.isNotEmpty)
        (Icons.link_rounded, 'المرجع', reference, true),
      if (_v(item, 'CreatedBy').isNotEmpty)
        (Icons.person_outline_rounded, 'المنشئ', _v(item, 'CreatedBy'), false),
    ];
  }

  Widget _directionTile(bool incoming, Color color, double size, bool isDark) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(size * 0.28),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Icon(
        incoming ? Icons.south_rounded : Icons.north_rounded,
        color: color,
        size: size * 0.5,
      ),
    );
  }

  Widget _directionBadge(bool incoming, Color color, bool isDark) {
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
          Icon(
            incoming ? Icons.south_rounded : Icons.north_rounded,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              incoming ? 'دخول' : 'خروج',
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
          Icons.event_rounded,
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

  String _signedQuantity(Map<String, dynamic> item, bool incoming) {
    final quantity = _int(item['Quantity']);
    return incoming ? '+$quantity' : '−$quantity';
  }

  Widget _buildCard(Map<String, dynamic> item, bool isDark) {
    final incoming = '${item['TransactionType']}' == 'In';
    final color = incoming
        ? AppColors.classicSuccess(isDark)
        : AppColors.classicError(isDark);
    final name = _v(item, 'ProductName').isEmpty
        ? 'منتج بدون اسم'
        : _v(item, 'ProductName');
    final date = _fmtDate(item['TransactionDate']);
    final notes = _v(item, 'Notes');
    final cells = _cells(item);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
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
                // شريط لون الاتجاه على حافة البداية
                Container(width: 4, color: color),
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
                            _directionTile(incoming, color, 50, isDark),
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
                            // صندوق الكمية الموقعة وشارة الاتجاه
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: color.withValues(
                                  alpha: isDark ? 0.16 : 0.08,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Directionality(
                                      textDirection: ui.TextDirection.ltr,
                                      child: Text(
                                        _signedQuantity(item, incoming),
                                        maxLines: 1,
                                        style: TextStyle(
                                          color: color,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w900,
                                          height: 1.1,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  _directionBadge(incoming, color, isDark),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (cells.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Divider(
                            height: 1,
                            color: AppColors.classicBorder(isDark),
                          ),
                          const SizedBox(height: 12),
                          _buildInfoGrid(cells, isDark),
                        ],
                        if (notes.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.classicInner(isDark),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              notes,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.classicText(isDark),
                              ),
                            ),
                          ),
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
  Widget _buildGridCard(Map<String, dynamic> item, bool isDark) {
    final incoming = '${item['TransactionType']}' == 'In';
    final color = incoming
        ? AppColors.classicSuccess(isDark)
        : AppColors.classicError(isDark);
    final name = _v(item, 'ProductName').isEmpty
        ? 'منتج بدون اسم'
        : _v(item, 'ProductName');
    final date = _fmtDate(item['TransactionDate']);
    final notes = _v(item, 'Notes');
    final code = _v(item, 'ProductID');
    final branch = _v(item, 'BranchNameAr').isNotEmpty
        ? _v(item, 'BranchNameAr')
        : _v(item, 'BranchName');
    final reference = _v(item, 'ReferenceID');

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
        border: Border.all(color: AppColors.classicBorder(isDark)),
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
            Container(height: 4, color: color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        _directionTile(incoming, color, 38, isDark),
                        const Spacer(),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _directionBadge(incoming, color, isDark),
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
                    const SizedBox(height: 4),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Directionality(
                          textDirection: ui.TextDirection.ltr,
                          child: Text(
                            _signedQuantity(item, incoming),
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
                    ),
                    const SizedBox(height: 8),
                    Divider(
                      height: 1,
                      color: AppColors.classicBorder(isDark),
                    ),
                    const SizedBox(height: 8),
                    if (date.isNotEmpty) line(Icons.event_rounded, date),
                    line(
                      Icons.label_outline_rounded,
                      _referenceLabel(item['ReferenceType']?.toString()),
                    ),
                    if (code.isNotEmpty)
                      line(Icons.tag_rounded, '#$code', ltr: true),
                    if (_v(item, 'WarehouseName').isNotEmpty)
                      line(
                        Icons.warehouse_rounded,
                        'المخزن: ${_v(item, 'WarehouseName')}',
                      ),
                    if (branch.isNotEmpty)
                      line(Icons.business_rounded, 'الفرع: $branch'),
                    if (reference.isNotEmpty)
                      line(Icons.link_rounded, 'مرجع $reference'),
                    if (_v(item, 'CreatedBy').isNotEmpty)
                      line(
                        Icons.person_outline_rounded,
                        _v(item, 'CreatedBy'),
                      ),
                    const Spacer(),
                    if (notes.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.classicInner(isDark),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          notes,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.classicText(isDark),
                          ),
                        ),
                      ),
                    ],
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
  Widget _buildCompactRow(Map<String, dynamic> item, bool isDark) {
    final incoming = '${item['TransactionType']}' == 'In';
    final color = incoming
        ? AppColors.classicSuccess(isDark)
        : AppColors.classicError(isDark);
    final name = _v(item, 'ProductName').isEmpty
        ? 'منتج بدون اسم'
        : _v(item, 'ProductName');
    final date = _fmtDate(item['TransactionDate']);
    final sub = [
      _referenceLabel(item['ReferenceType']?.toString()),
      if (_v(item, 'WarehouseName').isNotEmpty) _v(item, 'WarehouseName'),
    ].join(' • ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.classicBorder(isDark)),
        ),
        child: Row(
          children: [
            _directionTile(incoming, color, 42, isDark),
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
                  child: Directionality(
                    textDirection: ui.TextDirection.ltr,
                    child: Text(
                      _signedQuantity(item, incoming),
                      maxLines: 1,
                      style: TextStyle(
                        color: color,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    incoming ? 'دخول' : 'خروج',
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
