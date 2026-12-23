import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:excel/excel.dart' as excel;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants.dart';
import '../core/network/api_client.dart';
import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../widgets/design_kit.dart';
import '../services/permission_service.dart';
import '../services/theme_service.dart';
import 'add_product_screen.dart';
import 'inventory/stock_entry_screen.dart';
import 'price_list_screen.dart';
import 'product_details_screen.dart';

import '../widgets/app_drawer.dart';
class ProductsScreen extends StatefulWidget {
  final int userId;
  final String username;

  const ProductsScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final ApiClient _api = ApiClient.instance;
  final PermissionService _permissions = PermissionService();
  final TextEditingController _searchController = TextEditingController();

  List<dynamic> products = <dynamic>[];
  List<dynamic> productGroups = <dynamic>[];
  List<dynamic> pricingStatuses = <dynamic>[];
  List<dynamic> branches = <dynamic>[];
  List<dynamic> warehouses = <dynamic>[];
  List<dynamic> allWarehouses = <dynamic>[];
  Map<String, dynamic> productStats = <String, dynamic>{};

  bool loading = true;
  bool _isRefreshing = false;
  bool _isExporting = false;
  bool _showCostPrices = false;

  /// طيّ ترويسة القائمة عند التمرير (صقل التصميم المعتمد): تبقى
  /// ثابتةً فقط شريط البحث المصغّر وزر «منتج جديد»
  bool _headerCollapsed = false;
  String? _errorMessage;
  Timer? _searchDebounce;

  // طريقة العرض: الشبكة (grid) افتراضيًا بقرار المالك (2026-12-02)
  // أو بطاقات (cards) أو مدمجة (compact) — تُحفظ في تفضيلات الجهاز
  // وتُستعاد عند فتح الشاشة، ويبقى اختيار المستخدم المحفوظ محترمًا.
  String _viewMode = 'grid';

  String searchQuery = '';
  int? selectedGroupId;
  int? selectedStatusId;
  int? selectedBranchId;
  int? selectedWarehouseId;
  String ownershipFilter = 'all';
  String pricedFilter = 'all';

  bool get _isDark => ThemeService().isDarkMode;
  bool get _canAdd =>
      _permissions.canAdd(FormNames.productsAdd) &&
      !_permissions.isFactory &&
      !_permissions.isAccount;
  bool get _canEdit =>
      _permissions.canEdit(FormNames.productsAdd) || _permissions.isFactory;
  bool get _canDelete => _permissions.canDelete(FormNames.productsAdd);
  bool get _canOpenPriceList => _permissions.canViewPriceList;
  bool get _canExport =>
      _permissions.isAdmin || _permissions.isAccountManager;
  bool get _canStockEntry =>
      _permissions.isAdmin ||
      _permissions.isGeneralManager ||
      _permissions.isAccountManager ||
      _permissions.isWarehouse ||
      _permissions.canAdd(FormNames.stockEntry);
  bool get _canToggleCostPrices =>
      _permissions.canSeeFullProductPricing;
  bool get _displayCostPrices =>
      _permissions.canSeeCostOnlyProductPricing ||
      (_canToggleCostPrices && _showCostPrices);

  /// سطح البطاقات والأوراق السفلية: سطح الهوية نفسه الذي تستخدمه
  /// بطاقات الموظفين (في الليلي كارت «الكلاسي الهادئ» #11233A)
  Color get _cardColor => AppColors.surface(_isDark);
  Color get _textColor => AppColors.text(_isDark);
  Color get _secondaryTextColor => AppColors.textSecondary(_isDark);

  /// ألوان دلالية بدرجة الوضع الحالي: الفاتحة ليليًا والقاعدية نهاريًا
  /// (قانون الشارات) — من رموز AppColors وحدها.
  Color get _successColor =>
      _isDark ? AppColors.successLight : AppColors.success;
  Color get _warningColor =>
      _isDark ? AppColors.warningLight : AppColors.warning;
  Color get _errorColor => _isDark ? AppColors.errorLight : AppColors.error;
  Color get _infoColor => _isDark ? AppColors.infoLight : AppColors.info;

  /// خريطة لون حالة التسعير الوحيدة في الشاشة (تعريف واحد لكل حالة).
  Color _statusColor(String? statusName) {
    switch (statusName) {
      case 'Priced':
      case 'PriceApproved':
        return _successColor;
      case 'WaitingForPricing':
        return _warningColor;
      case 'PriceChangeRequested':
      case 'SalePriceChangeRequested':
      case 'CostChangeRequested':
        return _infoColor;
      case 'PriceRejected':
        return _errorColor;
      default:
        return _isDark ? AppColors.neutralLight : AppColors.neutral;
    }
  }

  int get _activeFilterCount {
    int count = 0;
    if (selectedGroupId != null) count++;
    if (selectedStatusId != null) count++;
    if (selectedBranchId != null) count++;
    if (selectedWarehouseId != null) count++;
    if (ownershipFilter != 'all') count++;
    if (pricedFilter != 'all') count++;
    return count;
  }

  @override
  void initState() {
    super.initState();
    _loadViewMode();
    _loadAll();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadViewMode() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString('products_view_mode');
    final String mode = (stored == 'compact' ||
            stored == 'grid' ||
            stored == 'cards')
        ? stored!
        : 'grid';
    if (mounted && mode != _viewMode) {
      setState(() => _viewMode = mode);
    }
  }

  Future<void> _setViewMode(String mode) async {
    setState(() => _viewMode = mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('products_view_mode', mode);
  }

  int? _asInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  double _asDouble(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().replaceAll(',', '')) ?? 0;
  }

  List<dynamic> _decodeList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map && decoded['data'] is List) {
      return List<dynamic>.from(decoded['data'] as List);
    }
    return <dynamic>[];
  }

  Map<String, dynamic> _decodeMap(dynamic decoded) {
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    return <String, dynamic>{};
  }

  Future<List<dynamic>> _fetchList(
    String path, {
    Map<String, dynamic>? query,
    bool forceRefresh = false,
  }) async {
    final response =
        await _api.get(path, query: query, forceRefresh: forceRefresh);
    return _decodeList(_api.decode(response));
  }

  Future<Map<String, dynamic>> _fetchMap(
    String path, {
    bool forceRefresh = false,
  }) async {
    final response = await _api.get(path, forceRefresh: forceRefresh);
    return _decodeMap(_api.decode(response));
  }

  Future<List<dynamic>> _fetchBranchesRaw({bool forceRefresh = false}) async {
    try {
      return await _fetchList(
        '/api/inventory/branches',
        forceRefresh: forceRefresh,
      );
    } catch (_) {
      return _fetchList('/api/lookups/branches', forceRefresh: forceRefresh);
    }
  }

  Future<List<dynamic>> _fetchWarehousesRaw({
    int? branchId,
    bool forceRefresh = false,
  }) {
    return _fetchList(
      '/api/inventory/warehouses/active',
      query: <String, dynamic>{'branchId': branchId},
      forceRefresh: forceRefresh,
    );
  }

  /// استعلام قائمة المنتجات الحالي (بحث + فلاتر) — مصدر واحد يُستخدم
  /// في الجلب وفي فحص وجود نسخة مخزنة قبل الفتح الفوري.
  Map<String, dynamic> _productsQuery() {
    return <String, dynamic>{
      'search': searchQuery.trim().isEmpty ? null : searchQuery.trim(),
      'groupId': selectedGroupId,
      'statusId': selectedStatusId,
      'ownership': ownershipFilter == 'all' ? null : ownershipFilter,
      'priced': pricedFilter == 'all' ? null : pricedFilter,
      'branchId': selectedBranchId,
      'warehouseId': selectedWarehouseId,
    };
  }

  Future<void> _loadAll() async {
    if (mounted) {
      setState(() {
        loading = true;
        _errorMessage = null;
      });
    }

    try {
      final List<dynamic> results = await Future.wait<dynamic>(<Future<dynamic>>[
        _fetchList('/api/products/groups'),
        _fetchList('/api/products/pricing-statuses'),
        _fetchBranchesRaw(),
        _fetchWarehousesRaw(),
        _fetchMap('/api/products/stats'),
      ]);

      if (!mounted) return;
      productGroups = results[0] as List<dynamic>;
      pricingStatuses = results[1] as List<dynamic>;
      branches = results[2] as List<dynamic>;
      allWarehouses = results[3] as List<dynamic>;
      warehouses = List<dynamic>.from(allWarehouses);
      productStats = results[4] as Map<String, dynamic>;

      // فتح فوري: إن وُجدت نسخة مخزنة من القائمة يعرضها الجلب الأول
      // فورًا بلا مؤشر تحميل، ثم ينطلق تحديث خلفي صامت بالبيانات
      // الحية يستبدلها دون أن يرى المستخدم أي تحميل.
      final bool hadCache =
          await _api.hasCached('/api/products', query: _productsQuery());
      await fetchProducts(showLoader: false, clearPreviousError: false);
      if (hadCache && mounted) {
        unawaited(_silentRefresh());
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        loading = false;
        _errorMessage = error.toString();
      });
    }
  }

  Future<void> fetchProductGroups({bool forceRefresh = false}) async {
    try {
      final List<dynamic> data = await _fetchList(
        '/api/products/groups',
        forceRefresh: forceRefresh,
      );
      if (mounted) setState(() => productGroups = data);
    } catch (error) {
      if (mounted) _showError('تعذر تحميل مجموعات المنتجات: $error');
    }
  }

  Future<void> fetchPricingStatuses({bool forceRefresh = false}) async {
    try {
      final List<dynamic> data = await _fetchList(
        '/api/products/pricing-statuses',
        forceRefresh: forceRefresh,
      );
      if (mounted) setState(() => pricingStatuses = data);
    } catch (error) {
      if (mounted) _showError('تعذر تحميل حالات التسعير: $error');
    }
  }

  Future<void> fetchStats({bool forceRefresh = false}) async {
    try {
      final Map<String, dynamic> data = await _fetchMap(
        '/api/products/stats',
        forceRefresh: forceRefresh,
      );
      if (mounted) setState(() => productStats = data);
    } catch (error) {
      if (mounted) _showError('تعذر تحديث الإحصائيات: $error');
    }
  }

  Future<void> fetchBranches({bool forceRefresh = false}) async {
    try {
      final List<dynamic> data =
          await _fetchBranchesRaw(forceRefresh: forceRefresh);
      if (mounted) setState(() => branches = data);
    } catch (error) {
      if (mounted) _showError('تعذر تحميل الفروع: $error');
    }
  }

  Future<void> fetchWarehouses({int? branchId, bool forceRefresh = false}) async {
    try {
      final List<dynamic> data = await _fetchWarehousesRaw(
        branchId: branchId,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        warehouses = data;
        if (branchId == null) {
          allWarehouses = List<dynamic>.from(data);
        }
      });
    } catch (error) {
      if (mounted) _showError('تعذر تحميل المخازن: $error');
    }
  }

  Future<void> fetchProducts({
    bool showLoader = true,
    bool clearPreviousError = true,
    bool forceRefresh = false,
    bool silent = false,
  }) async {
    if (mounted && showLoader) {
      setState(() {
        loading = true;
        if (clearPreviousError) _errorMessage = null;
      });
    }

    try {
      final List<dynamic> data = await _fetchList(
        '/api/products',
        query: _productsQuery(),
        forceRefresh: forceRefresh,
      );

      if (!mounted) return;
      setState(() {
        products = data;
        loading = false;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted) return;
      // التحديث الصامت لا يمحو بيانات معروضة ولا يعرض خطأ فوقها
      if (silent && products.isNotEmpty) return;
      setState(() {
        loading = false;
        _errorMessage = error.toString();
      });
    }
  }

  /// تحديث خلفي صامت بعد فتح فوري من الكاش: بيانات حية تستبدل
  /// المعروضة دون مؤشر تحميل ودون إزعاج عند فشل الشبكة.
  Future<void> _silentRefresh() async {
    await Future.wait<void>(<Future<void>>[
      fetchProducts(showLoader: false, forceRefresh: true, silent: true),
      fetchStats(forceRefresh: true),
    ]);
  }

  /// إبطال كاش المنتجات ثم إعادة الجلب حيًا — بعد أي إضافة أو تعديل
  /// أو حذف أو تغيير أسعار/أرصدة من الشاشات المتفرعة.
  Future<void> _invalidateAndRefresh() async {
    await _api.invalidateCache('/api/products');
    await Future.wait<void>(<Future<void>>[
      fetchProducts(showLoader: false, forceRefresh: true),
      fetchStats(forceRefresh: true),
    ]);
  }

  Future<void> _refreshAll() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      // السحب للتحديث يفرض بيانات حية دائمًا (لا نسخة مخزنة)
      await Future.wait<void>(<Future<void>>[
        fetchStats(forceRefresh: true),
        fetchProductGroups(forceRefresh: true),
        fetchPricingStatuses(forceRefresh: true),
        fetchBranches(forceRefresh: true),
        fetchWarehouses(branchId: selectedBranchId, forceRefresh: true),
      ]);
      await fetchProducts(showLoader: false, forceRefresh: true);
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  void _onSearch(String value) {
    setState(() => searchQuery = value);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 450),
      () => fetchProducts(),
    );
  }

  void clearAllFilters() {
    _searchDebounce?.cancel();
    setState(() {
      selectedGroupId = null;
      selectedStatusId = null;
      selectedBranchId = null;
      selectedWarehouseId = null;
      ownershipFilter = 'all';
      pricedFilter = 'all';
      searchQuery = '';
      _searchController.clear();
      warehouses = List<dynamic>.from(allWarehouses);
    });
    fetchProducts();
  }

  Future<void> _deleteProduct(int productId, String productName) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final textTheme = Theme.of(dialogContext).textTheme;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.delete_forever_rounded,
                  color: _errorColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'تأكيد حذف المنتج',
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'هل تريد حذف المنتج "$productName"؟\nهذا الإجراء لا يمكن التراجع عنه.',
            style: textTheme.bodyMedium?.copyWith(height: 1.6),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.delete_rounded, size: 18),
              label: const Text('حذف نهائي'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      final response = await _api.delete('/api/products/$productId');
      final dynamic decoded = _api.decode(response, allowEmpty: true);
      final bool success = decoded == null ||
          (decoded is Map && decoded['success'] == true);
      if (!success) {
        final String message = decoded is Map && decoded['message'] != null
            ? decoded['message'].toString()
            : 'تعذر حذف المنتج';
        throw StateError(message);
      }

      if (!mounted) return;
      _showSuccess('تم حذف المنتج بنجاح');
      await _invalidateAndRefresh();
    } catch (error) {
      if (mounted) _showError('تعذر حذف المنتج: $error');
    }
  }

  void _showError(String message) {
    _showMessage(
      message,
      color: AppColors.error,
      icon: Icons.error_outline_rounded,
    );
  }

  void _showSuccess(String message) {
    _showMessage(
      message,
      color: AppColors.success,
      icon: Icons.check_circle_outline_rounded,
    );
  }

  void _showMessage(
    String message, {
    required Color color,
    required IconData icon,
  }) {
    if (!mounted) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: <Widget>[
              Icon(icon, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ],
          ),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
  }

  void _showProductOptions(Map<String, dynamic> product) {
    final int productId =
        _asInt(product['ProductID'] ?? product['ProductId']) ?? 0;
    final String productName =
        (product['ProductName'] ?? 'منتج').toString();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        final textTheme = Theme.of(sheetContext).textTheme;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
              decoration: BoxDecoration(
                color: _cardColor,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.divider(_isDark),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: <Widget>[
                        _buildProductThumbnail(product, size: 54),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                productName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.titleSmall?.copyWith(
                                  color: _textColor,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'كود المنتج: $productId',
                                style: textTheme.bodySmall?.copyWith(
                                  color: _secondaryTextColor,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildOptionTile(
                      icon: Icons.visibility_rounded,
                      title: 'عرض التفاصيل',
                      subtitle: 'الصور والأسعار والمكونات وكل بيانات المنتج',
                      color: _isDark ? AppColors.gold : AppColors.goldDark,
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _openDetails(product);
                      },
                    ),
                    if (_canEdit)
                      _buildOptionTile(
                        icon: Icons.edit_rounded,
                        title: 'تعديل المنتج',
                        subtitle: 'تعديل البيانات والصور والأسعار المتاحة لك',
                        color: _infoColor,
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _openEdit(product);
                        },
                      ),
                    if (_permissions.canRequestPriceChange)
                      _buildOptionTile(
                        icon: Icons.price_change_rounded,
                        title: 'طلب تعديل سعر',
                        subtitle: 'فتح تفاصيل المنتج وإرسال طلب التسعير',
                        color: _warningColor,
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _openDetails(product);
                        },
                      ),
                    if (_canDelete)
                      _buildOptionTile(
                        icon: Icons.delete_outline_rounded,
                        title: 'حذف المنتج',
                        subtitle: 'حذف نهائي بعد التأكيد',
                        color: _errorColor,
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _deleteProduct(productId, productName);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildOptionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: color, size: 21),
      ),
      title: Text(
        title,
        style: textTheme.titleSmall?.copyWith(
          color: _textColor,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: textTheme.bodySmall?.copyWith(
          color: _secondaryTextColor,
          fontSize: 10,
        ),
      ),
      trailing: Icon(
        Icons.chevron_left_rounded,
        color: _secondaryTextColor,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_ProductList'),
        backgroundColor: AppColors.background(_isDark),
        appBar: AppBar(
          leading: const AppDrawerMenuButton(),
          title: Text(
            'إدارة المنتجات',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
          ),
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          elevation: 0,
          iconTheme: const IconThemeData(color: Colors.white),
          actions: <Widget>[
            // أيقونة «طلبات تعديل الأسعار» محذوفة من كل المداخل
            // المرئية بقرار المالك (2026-12-02) — الشاشة باقية
            // لمن يملك صلاحيتها.
            IconButton(
              tooltip: 'تحديث',
              onPressed: _isRefreshing ? null : _refreshAll,
              icon: _isRefreshing
                  ? const SizedBox(
                      width: 19,
                      height: 19,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: NotificationListener<ScrollNotification>(
          onNotification: (ScrollNotification notification) {
            // طيّ الترويسة بعد تجاوز ٩٠px من التمرير العمودي للقائمة
            if (notification.metrics.axis == Axis.vertical) {
              final bool collapsed = notification.metrics.pixels > 90;
              if (collapsed != _headerCollapsed) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    setState(() => _headerCollapsed = collapsed);
                  }
                });
              }
            }
            return false;
          },
          child: Column(
            children: <Widget>[
              // ثابت دائمًا: بحث مصغّر + تصفية + تبديل العرض + منتج جديد
              _buildCompactBar(),
              // ينطوي عند التمرير: بطاقة المرساة + تبويبات الحالات +
              // بانر نطاق المخزن (عند اختيار مخزن محدد فقط)
              AnimatedCrossFade(
                duration: const Duration(milliseconds: 220),
                sizeCurve: Curves.easeOut,
                crossFadeState: _headerCollapsed
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
                firstChild: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _buildAnchorCard(),
                    _buildStatTabs(),
                    if (selectedWarehouseId != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                        child: _buildScopeBanner(),
                      ),
                  ],
                ),
                secondChild: const SizedBox(width: double.infinity),
              ),
              Expanded(child: _buildProductsBody()),
            ],
          ),
        ),
      ),
    );
  }

  /// بطاقة المرساة الكحلية المدمجة — ثابتة أعلى الشاشة: العنوان ورقاقة
  /// الإجمالي الذهبية وسطر إحصاءات رفيع وزر «منتج جديد» الذهبي، وتحتها
  /// إجراءات الترويسة السابقة (قائمة الأسعار/إضافة رصيد/تصدير) كأزرار
  /// ممتلئة داخل البطاقة نفسها — لا زر عائم بعد الآن.
  Widget _buildAnchorCard() {
    final textTheme = Theme.of(context).textTheme;
    final int total = _statValue('total', products.length);
    final int priced = _statValue('priced', 0);
    final int unpriced = _statValue('unpriced', 0);
    final bool hasSecondaryActions =
        _canOpenPriceList || _canStockEntry || _canExport;

    return _StaggeredItem(
      index: 0,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        child: Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: AppGradients.identityHeader,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(AppRadius.xl),
            boxShadow: [
              BoxShadow(
                color: AppColors.navyDark.withValues(alpha: 0.25),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            child: Stack(
              children: [
                PositionedDirectional(
                  top: -34,
                  start: -34,
                  child: _anchorRing(80, 0.10),
                ),
                PositionedDirectional(
                  top: -60,
                  start: -60,
                  child: _anchorRing(132, 0.06),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      'كتالوج المنتجات',
                                      style: textTheme.titleMedium?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.gold,
                                        borderRadius: BorderRadius.circular(
                                            AppRadius.pill),
                                      ),
                                      child: Text(
                                        '$total منتج',
                                        style:
                                            textTheme.labelMedium?.copyWith(
                                          color: AppColors.navy,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      _anchorStat('إجمالي', total),
                                      _anchorStatSep(),
                                      _anchorStat('مسعّرة', priced),
                                      _anchorStatSep(),
                                      _anchorStat('بدون سعر', unpriced),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          if (_canAdd) ...[
                            const SizedBox(width: 10),
                            Material(
                              color: AppColors.gold,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: _openAddProduct,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 9,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.add_rounded,
                                        size: 17,
                                        color: AppColors.navy,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'منتج جديد',
                                        style:
                                            textTheme.labelLarge?.copyWith(
                                          color: AppColors.navy,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (hasSecondaryActions) ...[
                        const SizedBox(height: 10),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (_canOpenPriceList)
                                _anchorActionPill(
                                  label: 'قائمة الأسعار',
                                  icon: Icons.sell_rounded,
                                  onTap: _openPriceList,
                                ),
                              if (_canStockEntry)
                                _anchorActionPill(
                                  label: 'إضافة رصيد',
                                  icon: Icons.add_box_rounded,
                                  onTap: _openStockEntry,
                                ),
                              if (_canExport)
                                _anchorActionPill(
                                  label: _isExporting
                                      ? 'جاري التصدير'
                                      : 'تصدير Excel',
                                  icon: Icons.file_download_rounded,
                                  onTap: _isExporting ? null : _exportToExcel,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                PositionedDirectional(
                  bottom: 0,
                  start: 0,
                  end: 0,
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppColors.gold.withValues(alpha: 0.6),
                          AppColors.goldLight.withValues(alpha: 0.6),
                        ],
                      ),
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

  /// حلقة زخرفية ذهبية خافتة لبطاقة المرساة (حدّ خارجي فقط، بلا تعبئة)
  Widget _anchorRing(double size, double alpha) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.gold.withValues(alpha: alpha),
          width: 1.5,
        ),
      ),
    );
  }

  /// جزء إحصاء واحد في سطر بطاقة المرساة الرفيع: التسمية بيضاء خافتة
  /// والعدد ذهبي فاتح عريض، بحجم 11
  TextSpan _anchorStat(String label, int count) {
    final base = Theme.of(context).textTheme.labelSmall;
    return TextSpan(
      children: [
        TextSpan(
          text: '$label ',
          style: base?.copyWith(
            color: Colors.white.withValues(alpha: 0.7),
            fontSize: 11,
          ),
        ),
        TextSpan(
          text: '$count',
          style: base?.copyWith(
            color: AppColors.goldLight,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  /// فاصل نقطي بين إحصاءات سطر بطاقة المرساة
  TextSpan _anchorStatSep() {
    return TextSpan(
      text: '  ·  ',
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppColors.goldLight.withValues(alpha: 0.6),
            fontSize: 11,
          ),
    );
  }

  /// زر ممتلئ ثانوي على سطح البطاقة الكحلي: تعبئة بيضاء خافتة وحدّ
  /// خافت وأيقونة ذهبية فاتحة ونص أبيض.
  Widget _anchorActionPill({
    required String label,
    required IconData icon,
    required VoidCallback? onTap,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(AppRadius.pill),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.18),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: AppColors.goldLight),
              const SizedBox(width: 6),
              Text(
                label,
                style: textTheme.labelMedium?.copyWith(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// الشريط المصغّر الثابت أعلى القائمة (يبقى عند طيّ الترويسة):
  /// بحث + زر التصفية + تبديل العرض + زر «منتج جديد» الذهبي.
  /// حقل البحث هو نفسه حقل الشاشة (المتحكم نفسه) فلا تضيع الكتابة
  /// عند الطيّ والفتح.
  Widget _buildCompactBar() {
    final darkBorder = _isDark
        ? BorderSide(color: Colors.white.withValues(alpha: 0.12))
        : BorderSide.none;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      color: AppColors.surface(_isDark),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TextField(
              controller: _searchController,
              style: textTheme.bodyLarge?.copyWith(color: _textColor),
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'بحث بالاسم أو العميل أو كود المنتج',
                hintStyle: textTheme.bodyMedium?.copyWith(
                  color: _isDark
                      ? AppColors.textSecondary(_isDark)
                      : AppColors.textHint(_isDark),
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppColors.gold,
                  size: 20,
                ),
                suffixIcon: searchQuery.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'مسح البحث',
                        onPressed: () {
                          _searchController.clear();
                          _onSearch('');
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                filled: true,
                fillColor: _isDark
                    ? AppColors.card(_isDark)
                    : AppColors.inputFill(_isDark),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: darkBorder,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: darkBorder,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: ThemeService().accentColor),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _buildFilterButton(),
          const SizedBox(width: 8),
          _buildViewToggle(),
          if (_canAdd) ...<Widget>[
            const SizedBox(width: 8),
            Material(
              color: AppColors.gold,
              borderRadius: BorderRadius.circular(13),
              child: InkWell(
                onTap: _openAddProduct,
                borderRadius: BorderRadius.circular(13),
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.add_rounded,
                    color: AppColors.navy,
                    size: 24,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// تبويبات الحالات النصية بعدّادات — بنمط تبويبات شاشة الموظفين
  /// (نص + عدّاد، والنشط بخط ذهبي سفلي) بدل رقائق الإحصاء القديمة:
  /// الكل / مسعّرة / بدون سعر / منتجات المعرض
  Widget _buildStatTabs() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface(_isDark),
        border: Border(
          bottom: BorderSide(color: AppColors.divider(_isDark)),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _statTab(
              label: 'الكل',
              count: _statValue('total', products.length),
              active: pricedFilter == 'all' && ownershipFilter == 'all',
              onTap: () {
                setState(() {
                  pricedFilter = 'all';
                  ownershipFilter = 'all';
                });
                fetchProducts();
              },
            ),
          ),
          Expanded(
            child: _statTab(
              label: 'مسعرة',
              count: _statValue('priced', 0),
              active: pricedFilter == 'priced',
              onTap: () {
                setState(() => pricedFilter = 'priced');
                fetchProducts();
              },
            ),
          ),
          Expanded(
            child: _statTab(
              label: 'بدون سعر',
              count: _statValue('unpriced', 0),
              active: pricedFilter == 'unpriced',
              onTap: () {
                setState(() => pricedFilter = 'unpriced');
                fetchProducts();
              },
            ),
          ),
          Expanded(
            child: _statTab(
              label: 'المعرض',
              count: _statValue('showroom', 0),
              active: ownershipFilter == 'showroom',
              onTap: () {
                setState(() {
                  ownershipFilter =
                      ownershipFilter == 'showroom' ? 'all' : 'showroom';
                });
                fetchProducts();
              },
            ),
          ),
          if (_activeFilterCount > 0 || searchQuery.isNotEmpty)
            IconButton(
              tooltip: 'مسح الفلاتر',
              onPressed: clearAllFilters,
              icon: Icon(
                Icons.filter_alt_off_rounded,
                color: _errorColor,
                size: 19,
              ),
              constraints:
                  const BoxConstraints(minWidth: 40, minHeight: 40),
            ),
        ],
      ),
    );
  }

  Widget _statTab({
    required String label,
    required int count,
    required bool active,
    required VoidCallback onTap,
  }) {
    final Color activeColor =
        _isDark ? AppColors.gold : AppColors.goldDark;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: active ? activeColor : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: active ? activeColor : _secondaryTextColor,
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Text(
              '$count',
              style: TextStyle(
                color: active ? activeColor : _textColor,
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterButton() {
    final textTheme = Theme.of(context).textTheme;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _openFilters,
            borderRadius: BorderRadius.circular(13),
            child: Container(
              width: 44,
              height: 48,
              decoration: BoxDecoration(
                color: _activeFilterCount > 0
                    ? AppColors.gold.withValues(alpha: 0.13)
                    : AppColors.inputFill(_isDark),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: _activeFilterCount > 0
                      ? AppColors.gold.withValues(alpha: 0.55)
                      : AppColors.divider(_isDark),
                ),
              ),
              child: Icon(
                Icons.tune_rounded,
                color: _activeFilterCount > 0
                    ? (_isDark ? AppColors.gold : AppColors.goldDark)
                    : _secondaryTextColor,
              ),
            ),
          ),
        ),
        if (_activeFilterCount > 0)
          Positioned(
            top: -5,
            left: -5,
            child: Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.navy,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$_activeFilterCount',
                style: textTheme.labelSmall?.copyWith(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// مفتاح تبديل طريقة العرض: بطاقات / شبكة / مدمجة — بنمط الموظفين
  /// حرفيًا (حبة بحاويات دائرية؛ المختار ذهبي ليليًا وكحلي نهاريًا)
  /// ويُحفظ اختيار المستخدم في تفضيلات الجهاز.
  Widget _buildViewToggle() {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: _isDark ? AppColors.card(_isDark) : AppColors.inputFill(_isDark),
        borderRadius: BorderRadius.circular(999),
        border: _isDark
            ? Border.all(color: Colors.white.withValues(alpha: 0.12))
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _viewToggleButton(Icons.view_agenda_rounded, 'cards'),
          _viewToggleButton(Icons.grid_view_rounded, 'grid'),
          _viewToggleButton(Icons.view_list_rounded, 'compact'),
        ],
      ),
    );
  }

  Widget _viewToggleButton(IconData icon, String mode) {
    final selected = _viewMode == mode;
    return Material(
      color: selected
          ? (_isDark ? AppColors.gold : AppColors.navy)
          : Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _setViewMode(mode),
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(
            icon,
            size: 18,
            color: selected
                ? (_isDark ? AppColors.navy : Colors.white)
                : AppColors.textSecondary(_isDark),
          ),
        ),
      ),
    );
  }

  Widget _buildScopeBanner() {
    final bool scoped =
        selectedBranchId != null || selectedWarehouseId != null;
    final Color accent = scoped
        ? _infoColor
        : (_isDark ? AppColors.gold : AppColors.goldDark);
    final Color tint = scoped ? AppColors.info : AppColors.gold;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: tint.withValues(alpha: 0.22),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            scoped ? Icons.location_on_rounded : Icons.public_rounded,
            color: accent,
            size: 17,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              _getInventoryScopeDescription(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: _secondaryTextColor,
                    fontSize: 9.8,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  /// مبدّل عرض الأسعار (بيع/تكلفة) — بالصلاحية دائمًا، ويعيش الآن
  /// داخل ورقة الفلاتر بقرار التصميم المعتمد؛ يُستخدم بحالة مؤقتة
  /// داخل الورقة وبحالة الشاشة عند التطبيق
  Widget _priceModeSelector({
    required bool showCost,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.inputFill(_isDark),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.divider(_isDark)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _priceModeButton(
              label: 'أسعار البيع',
              icon: Icons.sell_rounded,
              selected: !showCost,
              onTap: () => onChanged(false),
            ),
          ),
          Expanded(
            child: _priceModeButton(
              label: 'أسعار التكلفة',
              icon: Icons.factory_rounded,
              selected: showCost,
              onTap: () => onChanged(true),
            ),
          ),
        ],
      ),
    );
  }

  Widget _priceModeButton({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final Color selectedBg = _isDark ? AppColors.gold : AppColors.navy;
    final Color selectedFg = _isDark ? AppColors.navy : Colors.white;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected ? selectedBg : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              icon,
              size: 16,
              color: selected ? selectedFg : _secondaryTextColor,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: selected ? selectedFg : _secondaryTextColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openFilters() async {
    int? tempGroupId = selectedGroupId;
    int? tempStatusId = selectedStatusId;
    int? tempBranchId = selectedBranchId;
    int? tempWarehouseId = selectedWarehouseId;
    String tempOwnership = ownershipFilter;
    String tempPriced = pricedFilter;
    bool tempShowCost = _showCostPrices;

    final bool? applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: StatefulBuilder(
            builder: (BuildContext context, StateSetter sheetSetState) {
              final textTheme = Theme.of(context).textTheme;
              final List<dynamic> availableWarehouses = tempBranchId == null
                  ? allWarehouses
                  : allWarehouses.where((dynamic warehouse) {
                      final int? branchId = _asInt(
                        warehouse['BranchId'] ?? warehouse['BranchID'],
                      );
                      return branchId == null || branchId == tempBranchId;
                    }).toList();

              final bool warehouseExists = tempWarehouseId == null ||
                  availableWarehouses.any((dynamic warehouse) =>
                      _asInt(warehouse['WarehouseID'] ??
                          warehouse['WarehouseId']) ==
                      tempWarehouseId);
              if (!warehouseExists) tempWarehouseId = null;

              return SafeArea(
                top: false,
                child: Container(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.88,
                  ),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    10,
                    16,
                    16 + MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  decoration: BoxDecoration(
                    color: _cardColor,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(25),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.divider(_isDark),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: <Widget>[
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: AppColors.gold.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.tune_rounded,
                              color:
                                  _isDark ? AppColors.gold : AppColors.goldDark,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'تصفية المنتجات',
                                  style: textTheme.titleMedium?.copyWith(
                                    color: _textColor,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'يمكن دمج أكثر من فلتر للوصول للنتيجة المطلوبة',
                                  style: textTheme.bodySmall?.copyWith(
                                    color: _secondaryTextColor,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetContext),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Flexible(
                        child: SingleChildScrollView(
                          child: Column(
                            children: <Widget>[
                              _filterDropdown<int>(
                                label: 'مجموعة المنتج',
                                icon: Icons.category_rounded,
                                value: tempGroupId,
                                items: productGroups
                                    .map<DropdownMenuItem<int>>(
                                        (dynamic group) {
                                  return DropdownMenuItem<int>(
                                    value: _asInt(group['ProductGroupID'] ??
                                        group['ProductGroupId']),
                                    child: Text(
                                      (group['GroupName'] ?? '').toString(),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  );
                                }).toList(),
                                onChanged: (int? value) => sheetSetState(
                                  () => tempGroupId = value,
                                ),
                              ),
                              _filterDropdown<int>(
                                label: 'حالة التسعير',
                                icon: Icons.flag_rounded,
                                value: tempStatusId,
                                items: pricingStatuses
                                    .map<DropdownMenuItem<int>>(
                                        (dynamic status) {
                                  return DropdownMenuItem<int>(
                                    value: _asInt(status['PricingStatusID'] ??
                                        status['StatusID']),
                                    child: Text(
                                      _statusName(
                                        (status['StatusName'] ?? '').toString(),
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  );
                                }).toList(),
                                onChanged: (int? value) => sheetSetState(
                                  () => tempStatusId = value,
                                ),
                              ),
                              _filterDropdown<String>(
                                label: 'نوع الملكية',
                                icon: Icons.store_rounded,
                                value: tempOwnership,
                                includeAll: false,
                                items: <DropdownMenuItem<String>>[
                                  const DropdownMenuItem<String>(
                                    value: 'all',
                                    child: Text('كل المنتجات'),
                                  ),
                                  const DropdownMenuItem<String>(
                                    value: 'showroom',
                                    child: Text('منتجات المعرض'),
                                  ),
                                  const DropdownMenuItem<String>(
                                    value: 'linked',
                                    child: Text('مرتبطة بعميل'),
                                  ),
                                ],
                                onChanged: (String? value) {
                                  if (value != null) {
                                    sheetSetState(
                                      () => tempOwnership = value,
                                    );
                                  }
                                },
                              ),
                              _filterDropdown<String>(
                                label: 'حالة السعر',
                                icon: Icons.price_check_rounded,
                                value: tempPriced,
                                includeAll: false,
                                items: <DropdownMenuItem<String>>[
                                  const DropdownMenuItem<String>(
                                    value: 'all',
                                    child: Text('الكل'),
                                  ),
                                  const DropdownMenuItem<String>(
                                    value: 'priced',
                                    child: Text('مسعرة'),
                                  ),
                                  const DropdownMenuItem<String>(
                                    value: 'unpriced',
                                    child: Text('بدون سعر'),
                                  ),
                                ],
                                onChanged: (String? value) {
                                  if (value != null) {
                                    sheetSetState(() => tempPriced = value);
                                  }
                                },
                              ),
                              _filterDropdown<int>(
                                label: 'الفرع',
                                icon: Icons.business_rounded,
                                value: tempBranchId,
                                items: branches
                                    .map<DropdownMenuItem<int>>(
                                        (dynamic branch) {
                                  return DropdownMenuItem<int>(
                                    value: _asInt(branch['BranchId'] ??
                                        branch['BranchID']),
                                    child: Text(
                                      (branch['BranchNameAr'] ??
                                              branch['BranchName'] ??
                                              '')
                                          .toString(),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  );
                                }).toList(),
                                onChanged: (int? value) => sheetSetState(() {
                                  tempBranchId = value;
                                  tempWarehouseId = null;
                                }),
                              ),
                              _filterDropdown<int>(
                                label: 'المخزن',
                                icon: Icons.warehouse_rounded,
                                value: tempWarehouseId,
                                items: availableWarehouses
                                    .map<DropdownMenuItem<int>>(
                                        (dynamic warehouse) {
                                  return DropdownMenuItem<int>(
                                    value: _asInt(warehouse['WarehouseID'] ??
                                        warehouse['WarehouseId']),
                                    child: Text(
                                      (warehouse['WarehouseName'] ?? '')
                                          .toString(),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  );
                                }).toList(),
                                onChanged: (int? value) => sheetSetState(
                                  () => tempWarehouseId = value,
                                ),
                              ),
                              // مبدّل البيع/التكلفة — بالصلاحية، وانتقل
                              // إلى ورقة الفلاتر بقرار التصميم المعتمد
                              if (_canToggleCostPrices) ...<Widget>[
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    'عرض الأسعار في القائمة',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: _secondaryTextColor,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 7),
                                _priceModeSelector(
                                  showCost: tempShowCost,
                                  onChanged: (bool value) => sheetSetState(
                                    () => tempShowCost = value,
                                  ),
                                ),
                                const SizedBox(height: 4),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => sheetSetState(() {
                                tempGroupId = null;
                                tempStatusId = null;
                                tempBranchId = null;
                                tempWarehouseId = null;
                                tempOwnership = 'all';
                                tempPriced = 'all';
                                tempShowCost = false;
                              }),
                              icon: const Icon(
                                Icons.filter_alt_off_rounded,
                                size: 18,
                              ),
                              label: Text(
                                'إعادة ضبط',
                                style: textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.navy,
                                foregroundColor: Colors.white,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 13),
                              ),
                              onPressed: () =>
                                  Navigator.pop(sheetContext, true),
                              icon: const Icon(Icons.check_rounded, size: 19),
                              label: Text(
                                'تطبيق الفلاتر',
                                style: textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );

    if (applied != true || !mounted) return;
    setState(() {
      selectedGroupId = tempGroupId;
      selectedStatusId = tempStatusId;
      selectedBranchId = tempBranchId;
      selectedWarehouseId = tempWarehouseId;
      ownershipFilter = tempOwnership;
      pricedFilter = tempPriced;
      _showCostPrices = tempShowCost;
      warehouses = tempBranchId == null
          ? List<dynamic>.from(allWarehouses)
          : allWarehouses.where((dynamic warehouse) {
              final int? branchId =
                  _asInt(warehouse['BranchId'] ?? warehouse['BranchID']);
              return branchId == null || branchId == tempBranchId;
            }).toList();
    });
    await fetchProducts();
  }

  Widget _filterDropdown<T>({
    required String label,
    required IconData icon,
    required T? value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
    bool includeAll = true,
  }) {
    final List<DropdownMenuItem<T>> effectiveItems = <DropdownMenuItem<T>>[
      if (includeAll)
        DropdownMenuItem<T>(
          value: null,
          child: const Text('الكل'),
        ),
      ...items,
    ];
    final bool valueExists = value == null ||
        effectiveItems.any((DropdownMenuItem<T> item) => item.value == value);
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<T>(
        value: valueExists ? value : null,
        isExpanded: true,
        items: effectiveItems,
        onChanged: onChanged,
        icon: const Icon(Icons.keyboard_arrow_down_rounded),
        dropdownColor: _cardColor,
        style: textTheme.bodyMedium?.copyWith(
          color: _textColor,
          fontSize: 12.5,
        ),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: textTheme.bodySmall?.copyWith(
            color: _secondaryTextColor,
            fontSize: 11.5,
          ),
          prefixIcon: Icon(
            icon,
            color: _isDark ? AppColors.gold : AppColors.goldDark,
            size: 19,
          ),
          filled: true,
          fillColor: AppColors.inputFill(_isDark),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: BorderSide(color: AppColors.divider(_isDark)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: BorderSide(color: AppColors.divider(_isDark)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(13),
            borderSide: const BorderSide(color: AppColors.gold),
          ),
        ),
      ),
    );
  }

  Widget _buildProductsBody() {
    if (loading) {
      return const AppLoading(message: 'جاري تحميل المنتجات...');
    }
    if (_errorMessage != null) return _buildErrorState();
    if (products.isEmpty) return _buildEmptyState();
    switch (_viewMode) {
      case 'grid':
        return _buildProductsGrid();
      case 'compact':
        return _buildProductsCompact();
      default:
        return _buildProductsList();
    }
  }

  Widget _buildErrorState() {
    return AppError(
      message: _errorMessage!,
      onRetry: _loadAll,
      retryLabel: 'إعادة المحاولة',
    );
  }

  Widget _buildEmptyState() {
    final bool hasFilters = _activeFilterCount > 0 || searchQuery.isNotEmpty;
    return RefreshIndicator(
      color: AppColors.gold,
      onRefresh: _refreshAll,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: AppEmpty(
                icon: Icons.inventory_2_outlined,
                message: 'لا توجد منتجات مطابقة',
                hint: hasFilters
                    ? 'جرّب تعديل البحث أو مسح الفلاتر الحالية.'
                    : 'لم يتم تسجيل منتجات حتى الآن.',
                onRefresh: hasFilters
                    ? clearAllFilters
                    : (_canAdd ? _openAddProduct : null),
                refreshLabel: hasFilters ? 'مسح الفلاتر' : 'إضافة منتج',
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildProductsList() {
    return RefreshIndicator(
      onRefresh: _refreshAll,
      color: AppColors.gold,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 7, 12, 24),
        itemCount: products.length,
        itemBuilder: (BuildContext context, int index) {
          final Map<String, dynamic> product =
              Map<String, dynamic>.from(products[index] as Map);
          return _buildProductCard(product, index);
        },
      ),
    );
  }

  Widget _buildProductsGrid() {
    return RefreshIndicator(
      onRefresh: _refreshAll,
      color: AppColors.gold,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final int columns = constraints.maxWidth >= 1000
              ? 4
              : constraints.maxWidth >= 700
                  ? 3
                  : 2;
          // ارتفاع على قدر المحتوى الطبيعي دون فجوة فارغة (حُذف
          // الـ Spacer من البطاقة): صورة 123 + اسم بسطرين + سطر
          // مجموعة وعميل + شارة حالة + سطر رصيد + صف أسعار أفقي
          final double cardHeight = constraints.maxWidth < 390 ? 314 : 316;
          return GridView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(12, 7, 12, 24),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisExtent: cardHeight,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
            ),
            itemCount: products.length,
            itemBuilder: (BuildContext context, int index) {
              final Map<String, dynamic> product =
                  Map<String, dynamic>.from(products[index] as Map);
              return _buildProductGridCard(product, index);
            },
          );
        },
      ),
    );
  }

  /// العرض المدمج بنمط الموظفين: كتلة سطحية واحدة بحدّ الهوية
  /// وصفوف بارتفاع 56 وفواصل شعرية بينها — صورة مصغرة واسم وسطر
  /// (المجموعة • الرصيد) وشارة الحالة وزر الخيارات. البناء كسول
  /// (ListView.builder) فلا تُبنى القائمة كاملة دفعة واحدة —
  /// كان البناء الكامل سبب تجميد الشاشة مع الكتالوجات الكبيرة.
  Widget _buildProductsCompact() {
    return RefreshIndicator(
      onRefresh: _refreshAll,
      color: AppColors.gold,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 7, 12, 24),
        itemCount: products.length,
        itemBuilder: (BuildContext context, int index) {
          final bool isFirst = index == 0;
          final bool isLast = index == products.length - 1;
          return Container(
            decoration: BoxDecoration(
              color: AppColors.surface(_isDark),
              borderRadius: BorderRadius.vertical(
                top: isFirst
                    ? const Radius.circular(AppRadius.lg)
                    : Radius.zero,
                bottom: isLast
                    ? const Radius.circular(AppRadius.lg)
                    : Radius.zero,
              ),
              border: Border(
                left: BorderSide(color: AppColors.cardBorder(_isDark)),
                right: BorderSide(color: AppColors.cardBorder(_isDark)),
                top: isFirst
                    ? BorderSide(color: AppColors.cardBorder(_isDark))
                    : BorderSide.none,
                bottom: isLast
                    ? BorderSide(color: AppColors.cardBorder(_isDark))
                    : BorderSide.none,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (!isFirst)
                  Divider(
                    height: 1,
                    indent: 60,
                    color: AppColors.divider(_isDark),
                  ),
                _buildCompactRow(
                  Map<String, dynamic>.from(products[index] as Map),
                  index,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildCompactRow(Map<String, dynamic> product, int index) {
    final textTheme = Theme.of(context).textTheme;
    final String productName =
        (product['ProductName'] ?? 'بدون اسم').toString();
    final String groupName = (product['GroupName'] ?? '').toString();
    final String? statusName = product['PricingStatusName']?.toString();
    final double stockQuantity =
        _asDouble(product['StockQuantity'] ?? product['QTY']);
    final Color stockColor =
        stockQuantity > 0 ? _successColor : _errorColor;

    return _StaggeredItem(
      index: index,
      child: InkWell(
        onTap: () => _openDetails(product),
        onLongPress: () => _showProductOptions(product),
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: <Widget>[
                _buildProductThumbnail(product, size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall?.copyWith(
                          color: _textColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text.rich(
                        TextSpan(
                          children: <InlineSpan>[
                            if (groupName.isNotEmpty) ...<InlineSpan>[
                              TextSpan(text: groupName),
                              const TextSpan(text: '  •  '),
                            ],
                            TextSpan(
                              text:
                                  '${_getStockHeaderText()}: ${_formatQuantity(stockQuantity)}',
                              style: TextStyle(
                                color: stockColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: _secondaryTextColor,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (statusName != null && statusName.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 6),
                  _statusBadge(statusName),
                ],
                IconButton(
                  tooltip: 'خيارات المنتج',
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: () => _showProductOptions(product),
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: _secondaryTextColor,
                    size: 19,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProductCard(Map<String, dynamic> product, int index) {
    final textTheme = Theme.of(context).textTheme;
    final String productName =
        (product['ProductName'] ?? 'بدون اسم').toString();
    final String customerName =
        (product['CustomerName'] ?? '').toString().trim();
    final String groupName = (product['GroupName'] ?? '').toString();
    final String? statusName = product['PricingStatusName']?.toString();
    final double stockQuantity =
        _asDouble(product['StockQuantity'] ?? product['QTY']);

    // ترتيب البطاقة بنمط بطاقات الموظفين (قرار المالك 2026-12-02):
    // حافة حالة عمودية 3px بطول البطاقة، ثم صورة مصغرة، فسطر الاسم
    // تنتهي به شارة الحالة، فسطر (المجموعة • العميل)، فسطر الرصيد،
    // ففاصل شعري، فصف الأسعار. سطح البطاقة من رمز الهوية نفسه.
    return _StaggeredItem(
      index: index,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 11),
        child: GestureDetector(
          onLongPress: () => _showProductOptions(product),
          child: AppCard(
            padding: const EdgeInsets.all(11),
            radius: AppRadius.lg,
            color: _cardColor,
            onTap: () => _openDetails(product),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Container(
                    width: 3,
                    decoration: BoxDecoration(
                      color: _statusColor(statusName),
                      borderRadius: BorderRadius.circular(1.5),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        _buildProductThumbnail(product, size: 76),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      productName,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style:
                                          textTheme.titleSmall?.copyWith(
                                        color: _textColor,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  if (statusName != null &&
                                      statusName.isNotEmpty)
                                    _statusBadge(statusName),
                                  IconButton(
                                    tooltip: 'خيارات المنتج',
                                    constraints: const BoxConstraints(
                                      minWidth: 44,
                                      minHeight: 44,
                                    ),
                                    padding: EdgeInsets.zero,
                                    onPressed: () =>
                                        _showProductOptions(product),
                                    icon: Icon(
                                      Icons.more_vert_rounded,
                                      color: _secondaryTextColor,
                                      size: 20,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Wrap(
                                spacing: 6,
                                runSpacing: 5,
                                children: <Widget>[
                                  _smallInfoChip(
                                    icon: Icons.tag_rounded,
                                    label:
                                        '${product['ProductID'] ?? product['ProductId'] ?? '-'}',
                                    // الرقاقة تُقرأ بالوضعين على سطح
                                    // الهوية الجديد: ذهبي ليلًا وحبر
                                    // نهارًا (كانت كحليًا فاتحًا يختفي
                                    // فوق سطح البطاقة الليلي)
                                    color: _isDark
                                        ? AppColors.gold
                                        : AppColors.navy,
                                  ),
                                  if (groupName.isNotEmpty)
                                    _smallInfoChip(
                                      icon: Icons.category_outlined,
                                      label: groupName,
                                      color: _isDark
                                          ? AppColors.gold
                                          : AppColors.goldDark,
                                    ),
                                ],
                              ),
                              if (customerName.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 6),
                                Row(
                                  children: <Widget>[
                                    Icon(
                                      Icons.person_outline_rounded,
                                      size: 15,
                                      color: _secondaryTextColor,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        customerName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            textTheme.bodySmall?.copyWith(
                                          color: _secondaryTextColor,
                                          fontSize: 10.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 7),
                              _buildStockLine(stockQuantity),
                              const SizedBox(height: 8),
                              Container(
                                height: 1,
                                color: AppColors.divider(_isDark),
                              ),
                              const SizedBox(height: 8),
                              _buildPackagePrices(product, compact: true),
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
        ),
      ),
    );
  }

  Widget _buildProductGridCard(
    Map<String, dynamic> product,
    int index,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final String productName =
        (product['ProductName'] ?? 'بدون اسم').toString();
    final String customerName =
        (product['CustomerName'] ?? '').toString().trim();
    final String groupName = (product['GroupName'] ?? '').toString();
    final String? statusName = product['PricingStatusName']?.toString();
    final double stockQuantity =
        _asDouble(product['StockQuantity'] ?? product['QTY']);

    return _StaggeredItem(
      index: index,
      child: Container(
        decoration: BoxDecoration(
          color: _cardColor,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          // حدّ البطاقة من رمز الهوية: ذهبي شعري ليلًا وبيج نهارًا
          border: Border.all(color: AppColors.cardBorder(_isDark)),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(alpha: _isDark ? 0.13 : 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _openDetails(product),
            onLongPress: () => _showProductOptions(product),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Stack(
                  children: <Widget>[
                    _buildGridImage(product),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.navy.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '#${product['ProductID'] ?? product['ProductId'] ?? '-'}',
                          style: textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 2,
                      left: 2,
                      child: IconButton.filledTonal(
                        tooltip: 'خيارات المنتج',
                        // منطقة لمس 44px كاملة رغم صغر الأيقونة بصريًا
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        onPressed: () => _showProductOptions(product),
                        icon: const Icon(Icons.more_horiz_rounded, size: 18),
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          productName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall?.copyWith(
                            color: _textColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (groupName.isNotEmpty)
                          Text(
                            groupName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: _isDark
                                  ? AppColors.gold
                                  : AppColors.goldDark,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        if (customerName.isNotEmpty)
                          Text(
                            customerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: _secondaryTextColor,
                              fontSize: 9.5,
                            ),
                          ),
                        if (statusName != null &&
                            statusName.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 4),
                          _statusBadge(statusName),
                        ],
                        // لا Spacer هنا: المحتوى يلي الشارة مباشرة
                        // بسطر الرصيد ثم الأسعار (كانت الفجوة بين
                        // «مسودة» و«إجمالي الرصيد» شكوى المالك)
                        const SizedBox(height: 7),
                        _buildStockLine(stockQuantity, compact: true),
                        const SizedBox(height: 7),
                        _buildPackagePrices(product, compact: false),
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

  Widget _buildGridImage(Map<String, dynamic> product) {
    final dynamic mainImageId = product['MainImageId'];
    return Container(
      height: 123,
      color: AppColors.inputFill(_isDark),
      child: mainImageId == null
          ? _buildThumbnailPlaceholderIcon()
          : Image.network(
              '$baseUrl/api/product-image-by-id/$mainImageId',
              width: double.infinity,
              height: 123,
              fit: BoxFit.cover,
              loadingBuilder: (
                BuildContext context,
                Widget child,
                ImageChunkEvent? progress,
              ) {
                if (progress == null) return child;
                return const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.gold,
                    ),
                  ),
                );
              },
              errorBuilder: (
                BuildContext context,
                Object error,
                StackTrace? stackTrace,
              ) =>
                  _buildThumbnailPlaceholderIcon(),
            ),
    );
  }

  Widget _buildStockLine(double quantity, {bool compact = false}) {
    // لون الرصيد من الرموز الدلالية: متاح = success، منتهٍ = error،
    // بدرجة الوضع الحالي دائمًا (قانون الشارات)
    final bool available = quantity > 0;
    final Color color = available ? _successColor : _errorColor;
    final Widget label = Text(
      '${_getStockHeaderText()}: ${_formatQuantity(quantity)}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: color,
            fontSize: compact ? 8.8 : 10,
            fontWeight: FontWeight.w800,
          ),
    );

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 4 : 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.20)),
      ),
      child: Row(
        mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.inventory_rounded, color: color, size: compact ? 13 : 15),
          const SizedBox(width: 5),
          if (compact) Expanded(child: label) else label,
        ],
      ),
    );
  }

  Widget _buildPackagePrices(
    Map<String, dynamic> product, {
    required bool compact,
  }) {
    // أسماء الفئات عربية موحدة في كل الأنماط (ستاندرد/بريميوم/إيليت)
    // بدل الحروف اللاتينية S/P/E، وألوانها من رموز الهوية:
    // ستاندرد = معلومات، بريميوم = الذهبي بدرجة الوضع، إيليت =
    // الشمبين الفاتح ليلًا والحبر نهارًا (أُسقط بنفسجي «طلب تعديل
    // معلّق» لأنه لون حالة أخرى لا لون فئة)
    final List<Map<String, dynamic>> packages = <Map<String, dynamic>>[
      <String, dynamic>{
        'label': 'ستاندرد',
        'sale': product['SuggestedSalePriceCClass'],
        'cost': product['PurchasePriceCClass'],
        'color': _infoColor,
      },
      <String, dynamic>{
        'label': 'بريميوم',
        'sale': product['SuggestedSalePrice'],
        'cost': product['PurchasePrice'],
        'color': _isDark ? AppColors.gold : AppColors.goldDark,
      },
      <String, dynamic>{
        'label': 'إيليت',
        'sale': product['SuggestedSalePriceElite'],
        'cost': product['PurchasePriceElite'],
        'color': _isDark ? AppColors.goldLight : AppColors.navy,
      },
    ];

    // خارج قائمة سماح سعر البيع وبلا عرض تكلفة: سطر قفل صريح
    // بدل صناديق بيع فارغة توهم بأن المنتج بلا سعر
    if (!_displayCostPrices && !_permissions.canViewProductSalePrice) {
      return Row(
        children: <Widget>[
          Icon(
            Icons.lock_rounded,
            size: 14,
            color: _secondaryTextColor,
          ),
          const SizedBox(width: 5),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'الأسعار مخفية لدورك',
                maxLines: 1,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: _secondaryTextColor,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ),
        ],
      );
    }

    // منتج بلا أي سعر معروض: سطر واحد صريح بدل ثلاثة صناديق فارغة
    final bool anyPriced = packages.any((Map<String, dynamic> p) =>
        _asDouble(_displayCostPrices ? p['cost'] : p['sale']) > 0);
    if (!anyPriced) {
      return Row(
        children: <Widget>[
          Icon(
            Icons.price_change_outlined,
            size: 14,
            color: _secondaryTextColor,
          ),
          const SizedBox(width: 5),
          Text(
            'لا توجد أسعار بعد',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: _secondaryTextColor,
                  fontSize: compact ? 10.5 : 9.5,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      );
    }

    return Row(
      children: packages.asMap().entries.map<Widget>((entry) {
        final Map<String, dynamic> package = entry.value;
        final dynamic value =
            _displayCostPrices ? package['cost'] : package['sale'];
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
                left: entry.key == packages.length - 1 ? 0 : 4),
            child: _priceBox(
              label: package['label'].toString(),
              value: value,
              color: package['color'] as Color,
              compact: compact,
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _priceBox({
    required String label,
    required dynamic value,
    required Color color,
    required bool compact,
  }) {
    final double price = _asDouble(value);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 4,
        vertical: compact ? 5 : 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment:
            compact ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: <Widget>[
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontSize: compact ? 8.2 : 8.5,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: AmountText(
              value: price > 0 ? _formatNumber(price) : '-',
              // الأسعار بالذهبي بقاعدة الهوية: شمبين ليلًا وغامق نهارًا
              color: AppColors.price(_isDark),
              size: compact ? 10.5 : 10,
              weight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _smallInfoChip({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, color: color, size: 12),
          const SizedBox(width: 3),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    fontSize: 8.8,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  String _statusName(String? name) {
    switch (name) {
      case 'Draft':
        return 'مسودة';
      case 'WaitingForPricing':
        return 'بانتظار التسعير';
      case 'Priced':
        return 'تم التسعير';
      case 'PriceChangeRequested':
        return 'طلب تعديل سعر';
      case 'PriceApproved':
        return 'تمت الموافقة';
      case 'PriceRejected':
        return 'مرفوض';
      case 'SalePriceChangeRequested':
        return 'طلب تعديل سعر بيع';
      case 'CostChangeRequested':
        return 'طلب تعديل تكلفة';
      default:
        return name == null || name.trim().isEmpty ? 'غير محدد' : name;
    }
  }

  Widget _statusBadge(String? statusName) {
    return StatusBadge(
      label: _statusName(statusName),
      color: _statusColor(statusName),
      small: true,
    );
  }

  Widget _buildProductThumbnail(
    Map<String, dynamic> product, {
    double size = 70,
  }) {
    final dynamic mainImageId = product['MainImageId'];

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.inputFill(_isDark),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.24)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: mainImageId == null
            ? (product['ProductImage'] != null || product['ImageProduct'] != null
                ? _buildProductImage(product, width: size, height: size)
                : _buildProductThumbnailPlaceholder(size: size))
            : Image.network(
                '$baseUrl/api/product-image-by-id/$mainImageId',
                fit: BoxFit.cover,
                loadingBuilder: (
                  BuildContext context,
                  Widget child,
                  ImageChunkEvent? progress,
                ) {
                  if (progress == null) return child;
                  return const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.gold,
                      ),
                    ),
                  );
                },
                errorBuilder: (
                  BuildContext context,
                  Object error,
                  StackTrace? stackTrace,
                ) =>
                    _buildThumbnailPlaceholderIcon(),
              ),
      ),
    );
  }

  Widget _buildThumbnailPlaceholderIcon() {
    return Container(
      color: AppColors.inputFill(_isDark),
      alignment: Alignment.center,
      child: Icon(
        Icons.inventory_2_outlined,
        size: 31,
        color: _secondaryTextColor,
      ),
    );
  }

  Widget _buildProductImage(
    Map<String, dynamic> product, {
    double width = 90,
    double height = 90,
  }) {
    final dynamic encodedImage =
        product['ProductImage'] ?? product['ImageProduct'];
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.inputFill(_isDark),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.24)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: encodedImage == null
            ? _buildPlaceholder()
            : Image.memory(
                base64Decode(encodedImage.toString()),
                fit: BoxFit.cover,
                errorBuilder: (
                  BuildContext context,
                  Object error,
                  StackTrace? stackTrace,
                ) =>
                    _buildPlaceholder(),
              ),
      ),
    );
  }

  Widget _buildProductThumbnailPlaceholder({double size = 70}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.inputFill(_isDark),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.24)),
      ),
      child: Icon(
        Icons.inventory_2_outlined,
        size: 31,
        color: _secondaryTextColor,
      ),
    );
  }

  Widget _buildPlaceholder() {
    return Container(
      color: AppColors.inputFill(_isDark),
      alignment: Alignment.center,
      child: Icon(
        Icons.image_outlined,
        size: 38,
        color: _secondaryTextColor,
      ),
    );
  }

  String _getStockHeaderText() {
    if (selectedWarehouseId != null) return 'رصيد المخزن';
    if (selectedBranchId != null) return 'رصيد الفرع';
    return 'إجمالي الرصيد';
  }

  String _getInventoryScopeDescription() {
    if (selectedWarehouseId != null) {
      final dynamic warehouse = _findById(
        allWarehouses,
        selectedWarehouseId,
        <String>['WarehouseID', 'WarehouseId'],
      );
      final String warehouseName =
          (warehouse?['WarehouseName'] ?? 'المخزن المحدد').toString();
      final String branchName =
          (warehouse?['BranchNameAr'] ?? warehouse?['BranchName'] ?? '')
              .toString();
      return branchName.isEmpty
          ? 'عرض المنتجات ذات الرصيد الفعلي داخل $warehouseName.'
          : 'عرض المنتجات ذات الرصيد الفعلي داخل $warehouseName في $branchName.';
    }

    if (selectedBranchId != null) {
      final dynamic branch = _findById(
        branches,
        selectedBranchId,
        <String>['BranchId', 'BranchID'],
      );
      final String branchName =
          (branch?['BranchNameAr'] ?? branch?['BranchName'] ?? 'الفرع المحدد')
              .toString();
      return 'عرض المنتجات ذات الرصيد الفعلي داخل مخازن $branchName.';
    }

    return 'عرض إجمالي أرصدة المنتجات عبر جميع المخازن النشطة.';
  }

  dynamic _findById(List<dynamic> list, int? id, List<String> keys) {
    if (id == null) return null;
    for (final dynamic item in list) {
      for (final String key in keys) {
        if (_asInt(item[key]) == id) return item;
      }
    }
    return null;
  }

  int _statValue(String key, int fallback) {
    return _asInt(productStats[key]) ?? fallback;
  }

  String _formatQuantity(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return NumberFormat('#,##0.##', 'en_US').format(value);
  }

  String _formatNumber(dynamic number) {
    final double value = _asDouble(number);
    return NumberFormat('#,##0.##', 'en_US').format(value);
  }

  void _openDetails(Map<String, dynamic> product) {
    final int productId =
        _asInt(product['ProductID'] ?? product['ProductId']) ?? 0;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ProductDetailsScreen(
          productId: productId,
          username: widget.username,
        ),
      ),
    ).then((_) => _invalidateAndRefresh());
  }

  void _openEdit(Map<String, dynamic> product) {
    final int productId =
        _asInt(product['ProductID'] ?? product['ProductId']) ?? 0;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (BuildContext context) => AddProductScreen(
          username: widget.username,
          productId: productId,
          existingProduct: product,
        ),
      ),
    ).then((_) => _invalidateAndRefresh());
  }

  void _openAddProduct() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (BuildContext context) => AddProductScreen(
          username: widget.username,
        ),
      ),
    ).then((_) => _invalidateAndRefresh());
  }

  void _openPriceList() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (BuildContext context) => PriceListScreen(
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    ).then((_) => _invalidateAndRefresh());
  }

  void _openStockEntry() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (BuildContext context) => StockEntryScreen(
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    ).then((_) => _invalidateAndRefresh());
  }

  Future<void> _exportToExcel() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      if (products.isEmpty) {
        _showError('لا توجد بيانات للتصدير');
        return;
      }

      final excel.Excel workbook = excel.Excel.createExcel();
      final excel.Sheet sheet = workbook['المنتجات'];
      sheet.appendRow(<excel.CellValue>[
        excel.TextCellValue('الكود'),
        excel.TextCellValue('اسم المنتج'),
        excel.TextCellValue('المجموعة'),
        excel.TextCellValue('العميل'),
        excel.TextCellValue('حالة التسعير'),
        excel.TextCellValue('رصيد المخزون'),
        excel.TextCellValue('بيع Standard'),
        excel.TextCellValue('بيع Premium'),
        excel.TextCellValue('بيع Elite'),
      ]);

      for (final dynamic rawProduct in products) {
        final Map<String, dynamic> product =
            Map<String, dynamic>.from(rawProduct as Map);
        sheet.appendRow(<excel.CellValue>[
          excel.TextCellValue(
            '${product['ProductID'] ?? product['ProductId'] ?? ''}',
          ),
          excel.TextCellValue('${product['ProductName'] ?? ''}'),
          excel.TextCellValue('${product['GroupName'] ?? ''}'),
          excel.TextCellValue('${product['CustomerName'] ?? ''}'),
          excel.TextCellValue(
            _statusName(product['PricingStatusName']?.toString()),
          ),
          excel.DoubleCellValue(
            _asDouble(product['StockQuantity'] ?? product['QTY']),
          ),
          excel.DoubleCellValue(
            _asDouble(product['SuggestedSalePriceCClass']),
          ),
          excel.DoubleCellValue(
            _asDouble(product['SuggestedSalePrice']),
          ),
          excel.DoubleCellValue(
            _asDouble(product['SuggestedSalePriceElite']),
          ),
        ]);
      }

      final List<int>? bytes = workbook.save();
      if (bytes == null) throw StateError('تعذر إنشاء ملف Excel');

      final Directory directory = await getApplicationDocumentsDirectory();
      final String timestamp =
          DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final File file = File('${directory.path}/products_$timestamp.xlsx');
      await file.writeAsBytes(bytes, flush: true);

      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[
            XFile(
              file.path,
              mimeType:
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            ),
          ],
          text: 'تقرير المنتجات',
        ),
      );

      if (mounted) _showSuccess('تم تجهيز ملف Excel بنجاح');
    } catch (error) {
      if (mounted) _showError('تعذر تصدير الملف: $error');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }
}

/// عنصر قائمة بدخول متدرج — نفس نمط شاشة الموظفين حرفيًا: تلاشٍ
/// وانزلاق خفيف (260ms، easeOut)، بتأخير = الفهرس (بحد أقصى 8) × 45ms.
class _StaggeredItem extends StatefulWidget {
  final int index;
  final Widget child;

  const _StaggeredItem({required this.index, required this.child});

  @override
  State<_StaggeredItem> createState() => _StaggeredItemState();
}

class _StaggeredItemState extends State<_StaggeredItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    final curved = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _opacity = curved;
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(curved);

    final delayMs = widget.index.clamp(0, 8) * 45;
    if (delayMs == 0) {
      _controller.forward();
    } else {
      Future.delayed(Duration(milliseconds: delayMs), () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}
