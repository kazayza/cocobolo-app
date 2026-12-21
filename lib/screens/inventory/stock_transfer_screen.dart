import 'dart:convert';
import '../../widgets/app_snackbar.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../constants.dart';
import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../widgets/design_kit.dart';
import '../../services/inventory_service.dart';
import '../../services/theme_service.dart';
import '../../services/app_haptics.dart';
import '../../features/home/widgets/staggered_reveal.dart';
import '../../core/auth/session_service.dart';

import '../../widgets/app_drawer.dart';
class StockTransferScreen extends StatefulWidget {
  final int userId;
  final String username;

  const StockTransferScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<StockTransferScreen> createState() => _StockTransferScreenState();
}

class _StockTransferScreenState extends State<StockTransferScreen> {
  final _quantityController = TextEditingController(text: '1');
  final _notesController = TextEditingController();
  final _productSearchController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<dynamic> _branches = [];
  List<dynamic> _sourceWarehouses = [];
  List<dynamic> _destinationWarehouses = [];
  Map<String, dynamic>? _selectedProduct;
  int? _sourceBranchId;
  int? _sourceWarehouseId;
  int? _destinationBranchId;
  int? _destinationWarehouseId;
  int _sourceStock = 0;
  int _destinationStock = 0;
  String? _lastTransferReference;

  bool get _isDark => ThemeService().isDarkMode;
  int get _quantity => int.tryParse(_quantityController.text) ?? 0;
  int get _sourceAfter =>
      (_sourceStock - _quantity).clamp(0, 999999999).toInt();
  int get _destinationAfter => _destinationStock + _quantity;

  @override
  void initState() {
    super.initState();
    _quantityController.addListener(_refreshPreview);
    _loadData();
  }

  @override
  void dispose() {
    _quantityController.removeListener(_refreshPreview);
    _quantityController.dispose();
    _notesController.dispose();
    _productSearchController.dispose();
    super.dispose();
  }

  void _refreshPreview() {
    if (mounted) setState(() {});
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final branches = await InventoryService.getBranches();
      if (!mounted) return;
      setState(() {
        _branches = branches;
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

  Future<void> _changeSourceBranch(int? value) async {
    setState(() {
      _sourceBranchId = value;
      _sourceWarehouseId = null;
      _sourceWarehouses = [];
      _selectedProduct = null;
      _productSearchController.clear();
      _sourceStock = 0;
      _destinationStock = 0;
    });
    if (value == null) return;
    try {
      final warehouses = await InventoryService.getWarehouses(branchId: value);
      if (mounted) setState(() => _sourceWarehouses = warehouses);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _changeDestinationBranch(int? value) async {
    setState(() {
      _destinationBranchId = value;
      _destinationWarehouseId = null;
      _destinationWarehouses = [];
      _destinationStock = 0;
    });
    if (value == null) return;
    try {
      final warehouses = await InventoryService.getWarehouses(branchId: value);
      if (mounted) setState(() => _destinationWarehouses = warehouses);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _changeSourceWarehouse(int? value) async {
    setState(() {
      _sourceWarehouseId = value;
      _selectedProduct = null;
      _productSearchController.clear();
      _sourceStock = 0;
      _destinationStock = 0;
    });
  }

  Future<void> _changeDestinationWarehouse(int? value) async {
    setState(() => _destinationWarehouseId = value);
    await _refreshStocks();
  }

  Future<List<dynamic>> _searchProducts(String query) async {
    if (_sourceWarehouseId == null || query.trim().length < 2) {
      return const [];
    }
    final uri = Uri.parse('$baseUrl/api/products').replace(
      queryParameters: {
        'search': query.trim(),
        'warehouseId': '$_sourceWarehouseId',
      },
    );
    final response = await http.get(uri, headers: SessionService.instance.authHeaders);
    if (response.statusCode != 200) return const [];
    final decoded = jsonDecode(response.body);
    final rows = decoded is List
        ? decoded
        : decoded is Map && decoded['data'] is List
            ? decoded['data'] as List
            : const [];
    return rows
        .where((item) =>
            (item['StockQuantity'] ?? item['QTY'] ?? 0) is num
                ? (item['StockQuantity'] ?? item['QTY'] ?? 0) > 0
                : (int.tryParse('${item['StockQuantity'] ?? item['QTY']}') ?? 0) >
                    0)
        .toList();
  }

  Future<void> _pickProduct() async {
    if (_sourceWarehouseId == null) {
      _message('اختر مخزن المصدر أولاً', error: true);
      return;
    }
    final products = await _searchProducts(_productSearchController.text);
    if (!mounted) return;
    if (products.isEmpty) {
      _message('لا توجد منتجات برصيد مطابق للبحث', error: true);
      return;
    }

    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.sizeOf(context).height * 0.68,
        decoration: BoxDecoration(
          color: AppColors.classicCard(_isDark),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.classicHint(_isDark).withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.inventory_2_rounded, color: AppColors.classicGold(_isDark)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'منتجات متاحة في مخزن المصدر',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.classicText(_isDark)),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 18),
                itemCount: products.length,
                separatorBuilder: (_, __) => const SizedBox(height: 7),
                itemBuilder: (_, index) {
                  final product = Map<String, dynamic>.from(
                    products[index] as Map,
                  );
                  final stock = product['StockQuantity'] ?? product['QTY'] ?? 0;
                  return ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: AppColors.classicBorder(_isDark)),
                    ),
                    tileColor: AppColors.classicInner(_isDark),
                    leading: CircleAvatar(
                      backgroundColor: AppColors.navy.withValues(alpha: 0.08),
                      child: Icon(Icons.chair_alt_rounded, color: _isDark ? AppColors.goldLight : AppColors.navy),
                    ),
                    title: Text(
                      product['ProductName'] ?? 'منتج بدون اسم',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.classicText(_isDark)),
                    ),
                    subtitle: Text(
                      'الرصيد المتاح: $stock',
                      style: TextStyle(fontSize: 11, color: AppColors.classicText2(_isDark)),
                    ),
                    trailing: Icon(Icons.chevron_left_rounded, color: AppColors.classicText2(_isDark)),
                    onTap: () {
                      AppHaptics.selection();
                      Navigator.pop(context, product);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (picked != null) {
      setState(() {
        _selectedProduct = picked;
        _productSearchController.text = picked['ProductName'] ?? '';
      });
      await _refreshStocks();
    }
  }

  Future<void> _refreshStocks() async {
    final product = _selectedProduct;
    if (product == null) return;
    final rawId = product['ProductID'] ?? product['ProductId'];
    final productId = rawId is int ? rawId : int.tryParse('$rawId');
    if (productId == null) return;

    try {
      final results = await Future.wait<int>([
        if (_sourceWarehouseId != null)
          InventoryService.getCurrentStock(
            productId: productId,
            warehouseId: _sourceWarehouseId!,
          )
        else
          Future.value(0),
        if (_destinationWarehouseId != null)
          InventoryService.getCurrentStock(
            productId: productId,
            warehouseId: _destinationWarehouseId!,
          )
        else
          Future.value(0),
      ]);
      if (mounted) {
        setState(() {
          _sourceStock = results[0];
          _destinationStock = results[1];
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _save() async {
    if (_sourceWarehouseId == null || _destinationWarehouseId == null) {
      _message('حدد مخزن المصدر والوجهة', error: true);
      return;
    }
    if (_sourceWarehouseId == _destinationWarehouseId) {
      _message('مخزن المصدر والوجهة يجب أن يكونا مختلفين', error: true);
      return;
    }
    if (_selectedProduct == null) {
      _message('اختيار المنتج مطلوب', error: true);
      return;
    }
    if (_quantity <= 0) {
      _message('الكمية يجب أن تكون أكبر من صفر', error: true);
      return;
    }
    if (_sourceStock < _quantity) {
      _message(
        'الرصيد غير كافٍ. المتاح $_sourceStock والمطلوب $_quantity',
        error: true,
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/api/inventory/transfer'),
        headers: {...SessionService.instance.authHeaders, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'fromWarehouseId': _sourceWarehouseId,
          'toWarehouseId': _destinationWarehouseId,
          'productId': _selectedProduct!['ProductID'] ??
              _selectedProduct!['ProductId'],
          'quantity': _quantity,
          'notes': _notesController.text.trim(),
          'createdBy': widget.username,
        }),
      );
      final decoded = jsonDecode(response.body);
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded['success'] != true) {
        throw InventoryApiException(
          decoded['message']?.toString() ?? 'فشل تنفيذ التحويل',
          statusCode: response.statusCode,
        );
      }
      if (!mounted) return;
      setState(() {
        _lastTransferReference = decoded['transferReference']?.toString();
        _sourceStock = int.tryParse('${decoded['sourceNewQuantity']}') ??
            _sourceAfter;
        _destinationStock =
            int.tryParse('${decoded['destinationNewQuantity']}') ??
                _destinationAfter;
      });
      _message('تم التحويل وتسجيل حركتي الخروج والدخول');
      _resetProductOnly();
    } catch (error) {
      if (mounted) _message(error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _message(String value, {bool error = false}) {
    AppSnackbar.show(context, value, type: AppSnackbar.typeFor(error ? AppColors.error : AppStatus.profit), backgroundColor: error ? AppColors.error : AppStatus.profit);
  }

  void _changeQuantity(int delta) {
    final next = (_quantity + delta).clamp(1, 999999);
    _quantityController.text = '$next';
  }

  void _resetProductOnly() {
    setState(() {
      _selectedProduct = null;
      _productSearchController.clear();
      _quantityController.text = '1';
      _notesController.clear();
      _sourceStock = 0;
      _destinationStock = 0;
    });
  }

  void _resetAll() {
    setState(() {
      _sourceBranchId = null;
      _sourceWarehouseId = null;
      _destinationBranchId = null;
      _destinationWarehouseId = null;
      _sourceWarehouses = [];
      _destinationWarehouses = [];
      _lastTransferReference = null;
    });
    _resetProductOnly();
  }

  // ══════════════════════════════════════════════════════════
  // الواجهة بهوية «الكلاسي الهادئ» المعتمدة: هيدر كحلي مدمج،
  // بطاقتا مصدر/وجهة متقابلتان بسهم ذهبي، أقسام بيضاء مجمعة
  // بخط ذهبي، وأثر تحويل كحلي بارز. لا خط مفروض أبدًا —
  // خط إعدادات المستخدم وحجمه يمشيان في كل نص.
  // ══════════════════════════════════════════════════════════

  bool get _largeText => MediaQuery.textScalerOf(context).scale(1) > 1.35;

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_StockTransfer'),
        backgroundColor: AppColors.classicBg(isDark),
        // شريط مسح/تنفيذ ثابت فوق الكيبورد بتسميات حقيقية
        bottomNavigationBar: _loading ? null : _actionBar(isDark),
        body: Stack(
          children: [
            Column(
              children: [
                StaggeredReveal(index: 0, child: _header(isDark)),
                Expanded(
                  child: _loading
                      ? const AppLoading()
                      : _body(isDark),
                ),
              ],
            ),
            if (_saving) _savingOverlay(isDark),
          ],
        ),
      ),
    );
  }

  // ── الهيدر الكحلي المتدرج المدمج ──
  Widget _header(bool isDark) {
    final topPad = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: AppGradients.identityHeader,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Stack(
        children: [
          Positioned(
            left: -14,
            bottom: -26,
            child: Icon(
              Icons.swap_horiz_rounded,
              size: 112,
              color: Colors.white.withValues(alpha: 0.05),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AppDrawerMenuButton(color: Colors.white),
              Expanded(
                child: Column(
                  children: [
                    const Text(
                      'تحويل مخزني',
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
                      margin: const EdgeInsets.only(top: 5),
                      decoration: BoxDecoration(
                        color: AppColors.gold,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: 5),
                      child: Text(
                        'انقل كمية من منتج بين موقعين مع تسجيل حركة خروج وحركة دخول مترابطتين.',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 11, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
              // تحديث الأرصدة — نفس إجراء شريط العنوان الأصلي
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.10),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.24),
                  ),
                ),
                child: IconButton(
                  tooltip: 'تحديث الأرصدة',
                  onPressed: _saving
                      ? null
                      : () {
                          AppHaptics.tap();
                          _refreshStocks();
                        },
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _body(bool isDark) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (_error != null) ...[
          _errorBanner(isDark),
          const SizedBox(height: 14),
        ],
        LayoutBuilder(
          builder: (context, constraints) {
            final form = _formSections(isDark);
            final preview = _previewColumn(isDark);
            if (constraints.maxWidth < 780) {
              return Column(
                children: [
                  form,
                  const SizedBox(height: 14),
                  preview,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: form),
                const SizedBox(width: 14),
                Expanded(flex: 2, child: preview),
              ],
            );
          },
        ),
      ],
    );
  }

  // ── أقسام النموذج مجمعة كما في الصورة المعتمدة ──
  Widget _formSections(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StaggeredReveal(
          index: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'اختر المصدر والوجهة ثم المنتج والكمية.',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.45,
                  color: AppColors.classicText2(isDark),
                ),
              ),
              const SizedBox(height: 10),
              _locationCards(isDark),
            ],
          ),
        ),
        const SizedBox(height: 14),
        StaggeredReveal(
          index: 2,
          child: _section(
            isDark,
            title: 'المنتج',
            icon: Icons.inventory_2_rounded,
            child: Column(
              children: [
                Theme(
                  // تباين صريح لنص الحقل المعطّل في الوضعين
                  data: Theme.of(context).copyWith(
                    disabledColor: AppColors.classicHint(isDark),
                  ),
                  child: TextField(
                    controller: _productSearchController,
                    enabled: _sourceWarehouseId != null,
                    onSubmitted: (_) => _pickProduct(),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.classicText(isDark),
                    ),
                    decoration: _fieldDecoration(
                      isDark,
                      label: _selectedProduct == null
                          ? 'المنتج *'
                          : _selectedProduct!['ProductName'] ?? 'المنتج',
                      hint: _sourceWarehouseId == null
                          ? 'اختر مخزن المصدر أولاً'
                          : 'ابحث في رصيد مخزن المصدر',
                      icon: Icons.inventory_2_rounded,
                      suffixIcon: IconButton(
                        onPressed: _sourceWarehouseId == null
                            ? null
                            : () {
                                AppHaptics.tap();
                                _pickProduct();
                              },
                        icon: Icon(
                          Icons.manage_search_rounded,
                          color: isDark
                              ? AppColors.goldLight
                              : AppColors.navy,
                        ),
                      ),
                    ),
                  ),
                ),
                if (_selectedProduct != null) ...[
                  const SizedBox(height: 10),
                  _selectedProductCard(isDark),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        StaggeredReveal(
          index: 3,
          child: _section(
            isDark,
            title: 'كمية التحويل',
            icon: Icons.numbers_rounded,
            child: _quantityCounter(isDark, label: 'كمية التحويل *'),
          ),
        ),
        const SizedBox(height: 14),
        StaggeredReveal(
          index: 4,
          child: _section(
            isDark,
            title: 'سبب أو ملاحظات التحويل',
            icon: Icons.notes_rounded,
            child: TextField(
              controller: _notesController,
              minLines: 2,
              maxLines: 4,
              style: TextStyle(
                fontSize: 14,
                color: AppColors.classicText(isDark),
              ),
              decoration: _fieldDecoration(
                isDark,
                icon: Icons.notes_rounded,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── بطاقتا المصدر والوجهة متقابلتين وسهم ذهبي بينهما ──
  Widget _locationCards(bool isDark) {
    final source = _locationCard(
      isDark,
      title: 'موقع المصدر',
      icon: Icons.outbox_rounded,
      accent: isDark ? AppColors.goldLight : AppColors.navy,
      branchValue: _sourceBranchId,
      warehouseValue: _sourceWarehouseId,
      warehouses: _sourceWarehouses,
      onBranchChanged: _changeSourceBranch,
      onWarehouseChanged: _changeSourceWarehouse,
    );
    final destination = _locationCard(
      isDark,
      title: 'موقع الوجهة',
      icon: Icons.inbox_rounded,
      accent: AppColors.classicGold(isDark),
      branchValue: _destinationBranchId,
      warehouseValue: _destinationWarehouseId,
      warehouses: _destinationWarehouses,
      onBranchChanged: _changeDestinationBranch,
      onWarehouseChanged: _changeDestinationWarehouse,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // تنفصلان عموديًا عند عرض ضيق أو خط كبير
        if (constraints.maxWidth < 340 || _largeText) {
          return Column(
            children: [
              source,
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: _swapBadge(isDark, vertical: true),
              ),
              destination,
            ],
          );
        }
        return Stack(
          alignment: Alignment.center,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: source),
                const SizedBox(width: 14),
                Expanded(child: destination),
              ],
            ),
            _swapBadge(isDark, vertical: false),
          ],
        );
      },
    );
  }

  Widget _swapBadge(bool isDark, {required bool vertical}) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: AppColors.classicGoldGradient(isDark),
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.classicBg(isDark),
          width: 3,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.gold.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(
        vertical ? Icons.swap_vert_rounded : Icons.swap_horiz_rounded,
        color: AppColors.navy,
        size: 23,
      ),
    );
  }

  Widget _locationCard(
    bool isDark, {
    required String title,
    required IconData icon,
    required Color accent,
    required int? branchValue,
    required int? warehouseValue,
    required List<dynamic> warehouses,
    required ValueChanged<int?> onBranchChanged,
    required ValueChanged<int?> onWarehouseChanged,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.classicBorder(isDark)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.045),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Icon(icon, color: accent, size: 19),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.classicText(isDark),
                  ),
                ),
              ),
            ],
          ),
          Container(
            width: 36,
            height: 2.5,
            margin: const EdgeInsets.only(top: 8, bottom: 12),
            decoration: BoxDecoration(
              color: AppColors.gold,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          _pickerField(
            isDark,
            label: 'الفرع *',
            icon: Icons.business_rounded,
            placeholder: 'اختر الفرع',
            valueLabel: branchValue == null
                ? null
                : _branchName(branchValue),
            onTap: () => _openPicker(
              isDark,
              title: 'الفرع *',
              placeholder: 'اختر الفرع',
              selected: branchValue,
              options: _branches
                  .map(
                    (branch) => (
                      (branch['BranchId'] ?? branch['BranchID']) as int?,
                      '${branch['BranchNameAr'] ?? branch['BranchName'] ?? ''}',
                    ),
                  )
                  .toList(),
              onChanged: onBranchChanged,
            ),
          ),
          const SizedBox(height: 10),
          _pickerField(
            isDark,
            label: 'المخزن *',
            icon: Icons.warehouse_rounded,
            placeholder: 'اختر المخزن',
            valueLabel: warehouseValue == null
                ? null
                : _warehouseName(warehouses, warehouseValue),
            onTap: warehouses.isEmpty
                ? null
                : () => _openPicker(
                      isDark,
                      title: 'المخزن *',
                      placeholder: 'اختر المخزن',
                      selected: warehouseValue,
                      options: warehouses
                          .map(
                            (warehouse) => (
                              (warehouse['WarehouseID'] ??
                                  warehouse['WarehouseId']) as int?,
                              '${warehouse['WarehouseName'] ?? ''}',
                            ),
                          )
                          .toList(),
                      onChanged: onWarehouseChanged,
                    ),
          ),
        ],
      ),
    );
  }

  String _branchName(int id) {
    final value = _branches.firstWhere(
      (branch) => (branch['BranchId'] ?? branch['BranchID']) == id,
      orElse: () => null,
    );
    return value == null
        ? '—'
        : '${value['BranchNameAr'] ?? value['BranchName'] ?? '—'}';
  }

  String _warehouseName(List<dynamic> warehouses, int id) {
    final value = warehouses.firstWhere(
      (warehouse) =>
          (warehouse['WarehouseID'] ?? warehouse['WarehouseId']) == id,
      orElse: () => null,
    );
    return value == null ? '—' : '${value['WarehouseName'] ?? '—'}';
  }

  // ── أثر التحويل الكحلي + مرجع آخر تحويل + الضوابط ──
  Widget _previewColumn(bool isDark) {
    return Column(
      children: [
        StaggeredReveal(index: 5, child: _impactCard(isDark)),
        if (_lastTransferReference != null) ...[
          const SizedBox(height: 14),
          StaggeredReveal(
            index: 6,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.classicSuccess(isDark)
                    .withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.classicSuccess(isDark)
                      .withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.verified_rounded,
                    color: AppColors.classicSuccess(isDark),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'مرجع آخر تحويل: $_lastTransferReference',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        StaggeredReveal(
          index: 7,
          child: _section(
            isDark,
            title: 'ضوابط التحويل',
            icon: Icons.rule_rounded,
            child: Column(
              children: [
                _rule(
                  isDark,
                  Icons.inventory_2_outlined,
                  'لا يمكن تحويل كمية أكبر من الرصيد المتاح بالمصدر.',
                ),
                _rule(
                  isDark,
                  Icons.location_on_outlined,
                  'يجب أن يختلف مخزن المصدر عن مخزن الوجهة.',
                ),
                _rule(
                  isDark,
                  Icons.history_rounded,
                  'يُسجل النظام حركتي خروج ودخول بنفس مرجع التحويل.',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _impactCard(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppGradients.identityHeader,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: isDark ? 0.40 : 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.compare_arrows_rounded,
                color: AppColors.goldLight,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'أثر التحويل',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          Container(
            width: 40,
            height: 2.5,
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
              color: AppColors.gold,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _selectedProduct == null
                ? 'اختر منتجًا لمعاينة الأرصدة.'
                : '${_selectedProduct!['ProductName'] ?? ''}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.45),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final source = _impactHalf(
                icon: Icons.outbox_rounded,
                label: 'المصدر بعد التحويل',
                before: _sourceStock,
                after: _sourceAfter,
                delta: '-$_quantity',
                deltaColor: AppColors.errorLight,
              );
              final destination = _impactHalf(
                icon: Icons.inbox_rounded,
                label: 'الوجهة بعد التحويل',
                before: _destinationStock,
                after: _destinationAfter,
                delta: '+$_quantity',
                deltaColor: AppColors.successLight,
              );
              if (constraints.maxWidth < 320 || _largeText) {
                return Column(
                  children: [
                    source,
                    const SizedBox(height: 12),
                    Divider(
                      color: Colors.white.withValues(alpha: 0.14),
                      height: 1,
                    ),
                    const SizedBox(height: 12),
                    destination,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: source),
                  Container(
                    width: 1,
                    height: 74,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                  Expanded(child: destination),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _impactHalf({
    required IconData icon,
    required String label,
    required int before,
    required int after,
    required String delta,
    required Color deltaColor,
  }) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: AppColors.goldLight),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 11.5,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$before',
                maxLines: 1,
                style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Icon(
                  Icons.arrow_back_rounded,
                  size: 18,
                  color: AppColors.gold,
                ),
              ),
              Text(
                '$after',
                maxLines: 1,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 27,
                  fontWeight: FontWeight.w900,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          delta,
          maxLines: 1,
          style: TextStyle(
            color: deltaColor,
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  // ── بطاقة المنتج المختار برصيده المتاح الحقيقي ──
  Widget _selectedProductCard(bool isDark) {
    final product = _selectedProduct!;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.navy.withValues(alpha: isDark ? 0.35 : 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.chair_alt_rounded,
              color: isDark ? AppColors.goldLight : AppColors.navy,
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product['ProductName'] ?? 'منتج بدون اسم',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.classicText(isDark),
                  ),
                ),
                Text(
                  'الرصيد المتاح: $_sourceStock',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.classicText2(isDark),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            Icons.check_circle_rounded,
            color: AppColors.classicSuccess(isDark),
            size: 22,
          ),
        ],
      ),
    );
  }

  // ── عدّاد كمية واضح +/− حول حقل قابل للتحرير ──
  Widget _quantityCounter(bool isDark, {required String label}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.classicText2(isDark),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _stepButton(isDark, Icons.remove_rounded, -1),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.classicInner(isDark),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.classicBorder(isDark)),
                ),
                child: TextField(
                  controller: _quantityController,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: AppColors.classicText(isDark),
                  ),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 9),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            _stepButton(isDark, Icons.add_rounded, 1),
          ],
        ),
      ],
    );
  }

  Widget _stepButton(bool isDark, IconData icon, int delta) {
    return PressScale(
      child: Material(
        color: isDark ? AppColors.classicInner(isDark) : AppColors.navy,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            AppHaptics.selection();
            _changeQuantity(delta);
          },
          child: SizedBox(
            width: 52,
            height: 54,
            child: Icon(
              icon,
              color: isDark ? AppColors.goldLight : Colors.white,
              size: 24,
            ),
          ),
        ),
      ),
    );
  }

  // ── حقل اختيار يفتح قائمة قابلة للبحث ──
  Widget _pickerField(
    bool isDark, {
    required String label,
    required IconData icon,
    required String placeholder,
    required String? valueLabel,
    required VoidCallback? onTap,
  }) {
    final enabled = onTap != null;
    return Material(
      color: AppColors.classicInner(isDark),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: enabled
            ? () {
                AppHaptics.tap();
                onTap();
              }
            : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.classicBorder(isDark)),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: enabled
                    ? (isDark ? AppColors.goldLight : AppColors.navy)
                    : AppColors.classicHint(isDark),
              ),
              const SizedBox(width: 10),
              Expanded(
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
                    Text(
                      valueLabel ?? placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: valueLabel == null || !enabled
                            ? AppColors.classicHint(isDark)
                            : AppColors.classicText(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.expand_more_rounded,
                color: AppColors.classicText2(isDark),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openPicker(
    bool isDark, {
    required String title,
    required String placeholder,
    required int? selected,
    required List<(int?, String)> options,
    required ValueChanged<int?> onChanged,
  }) async {
    var query = '';
    final picked = await showModalBottomSheet<(int?,)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final filtered = query.trim().isEmpty
              ? options
              : options
                  .where((o) => o.$2.contains(query.trim()))
                  .toList();
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
            ),
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72,
              ),
              decoration: BoxDecoration(
                color: AppColors.classicCard(isDark),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.classicHint(isDark)
                          .withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                    child: Row(
                      children: [
                        Icon(
                          Icons.list_alt_rounded,
                          color: AppColors.classicGold(isDark),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.classicText(isDark),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: TextField(
                      onChanged: (value) =>
                          setSheetState(() => query = value),
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.classicText(isDark),
                      ),
                      decoration: _fieldDecoration(
                        isDark,
                        hint: 'ابحث...',
                        icon: Icons.search_rounded,
                      ),
                    ),
                  ),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 18),
                      itemCount: filtered.length + 1,
                      separatorBuilder: (_, __) => const SizedBox(height: 7),
                      itemBuilder: (_, index) {
                        final option =
                            index == 0 ? (null, placeholder) : filtered[index - 1];
                        final isSelected = option.$1 == selected;
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: isSelected
                                  ? AppColors.gold
                                  : AppColors.classicBorder(isDark),
                            ),
                          ),
                          tileColor: AppColors.classicInner(isDark),
                          title: Text(
                            option.$2,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.classicText(isDark),
                            ),
                          ),
                          trailing: isSelected
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  color: AppColors.classicGold(isDark),
                                )
                              : Icon(
                                  Icons.chevron_left_rounded,
                                  color: AppColors.classicText2(isDark),
                                ),
                          onTap: () {
                            AppHaptics.selection();
                            Navigator.pop(sheetContext, (option.$1,));
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (picked != null) onChanged(picked.$1);
  }

  // ── قسم أبيض مجمع بعنوان وخط ذهبي ──
  Widget _section(
    bool isDark, {
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.classicBorder(isDark)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.045),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.classicInner(isDark)
                      : AppColors.navy.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: isDark ? AppColors.goldLight : AppColors.navy,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.classicText(isDark),
                  ),
                ),
              ),
            ],
          ),
          Container(
            width: 40,
            height: 2.5,
            margin: const EdgeInsets.only(top: 10, bottom: 14),
            decoration: BoxDecoration(
              color: AppColors.gold,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          child,
        ],
      ),
    );
  }

  // ── زخرفة الحقول الموحدة: أيقونة كحلية وتركيز ذهبي ──
  InputDecoration _fieldDecoration(
    bool isDark, {
    String? label,
    String? hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: AppColors.classicBorder(isDark)),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(
        fontSize: 12,
        color: AppColors.classicText2(isDark),
      ),
      floatingLabelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: AppColors.classicGold(isDark),
      ),
      hintStyle: TextStyle(
        fontSize: 12,
        color: AppColors.classicHint(isDark),
      ),
      prefixIcon: Icon(
        icon,
        size: 20,
        color: isDark ? AppColors.goldLight : AppColors.navy,
      ),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AppColors.classicInner(isDark),
      border: border,
      enabledBorder: border,
      disabledBorder: border,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.gold, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
    );
  }

  Widget _rule(bool isDark, IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: AppColors.classicGold(isDark)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: AppColors.classicText2(isDark),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorBanner(bool isDark) {
    final errorColor = AppColors.classicError(isDark);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: errorColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: errorColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: errorColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _error ?? 'حدث خطأ',
              style: TextStyle(color: AppColors.classicText(isDark)),
            ),
          ),
          IconButton(
            onPressed: () {
              AppHaptics.tap();
              setState(() => _error = null);
            },
            icon: Icon(
              Icons.close_rounded,
              size: 18,
              color: AppColors.classicText2(isDark),
            ),
          ),
        ],
      ),
    );
  }

  // ── شريط مسح/تنفيذ الثابت ──
  Widget _actionBar(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        border: Border(
          top: BorderSide(color: AppColors.classicBorder(isDark)),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        10 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.classicText(isDark),
                side: BorderSide(color: AppColors.classicBorder(isDark)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _saving
                  ? null
                  : () {
                      AppHaptics.tap();
                      _resetAll();
                    },
              icon: const Icon(Icons.restart_alt_rounded, size: 19),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('مسح', maxLines: 1),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _saving
                  ? null
                  : () {
                      AppHaptics.tap();
                      _save();
                    },
              icon: const Icon(Icons.swap_horiz_rounded, size: 19),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'تنفيذ التحويل',
                  maxLines: 1,
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _savingOverlay(bool isDark) {
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black38,
        child: Center(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 32),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: AppColors.gold),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    'جاري تنفيذ التحويل...',
                    style: TextStyle(color: AppColors.classicText(isDark)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
