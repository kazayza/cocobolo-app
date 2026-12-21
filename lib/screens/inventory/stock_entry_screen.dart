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
class StockEntryScreen extends StatefulWidget {
  final int userId;
  final String username;

  const StockEntryScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<StockEntryScreen> createState() => _StockEntryScreenState();
}

class _StockEntryScreenState extends State<StockEntryScreen> {
  final _quantityController = TextEditingController(text: '1');
  final _priceController = TextEditingController();
  final _notesController = TextEditingController();
  final _productSearchController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<dynamic> _branches = [];
  List<dynamic> _warehouses = [];
  Map<String, dynamic>? _selectedProduct;
  int? _branchId;
  int? _warehouseId;
  String _entryReason = 'OpeningBalance';
  int _currentStock = 0;

  bool get _isDark => ThemeService().isDarkMode;
  int get _quantity => int.tryParse(_quantityController.text) ?? 0;
  int get _projectedStock => _currentStock + _quantity;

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
    _priceController.dispose();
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

  Future<void> _changeBranch(int? value) async {
    setState(() {
      _branchId = value;
      _warehouseId = null;
      _warehouses = [];
      _selectedProduct = null;
      _productSearchController.clear();
      _currentStock = 0;
    });
    if (value == null) return;
    try {
      final warehouses = await InventoryService.getWarehouses(branchId: value);
      if (mounted) setState(() => _warehouses = warehouses);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _changeWarehouse(int? value) async {
    setState(() {
      _warehouseId = value;
      _currentStock = 0;
    });
    await _refreshStock();
  }

  Future<List<dynamic>> _searchProducts(String query) async {
    if (query.trim().length < 2) return const [];
    final uri = Uri.parse('$baseUrl/api/products').replace(
      queryParameters: {
        'search': query.trim(),
        if (_warehouseId != null) 'warehouseId': '$_warehouseId',
      },
    );
    final response = await http.get(uri, headers: SessionService.instance.authHeaders);
    if (response.statusCode != 200) return const [];
    final decoded = jsonDecode(response.body);
    if (decoded is List) return decoded;
    if (decoded is Map && decoded['data'] is List) {
      return decoded['data'] as List;
    }
    return const [];
  }

  Future<void> _pickProduct() async {
    if (_warehouseId == null) {
      _message('اختر الفرع والمخزن أولاً', error: true);
      return;
    }
    final products = await _searchProducts(_productSearchController.text);
    if (!mounted) return;
    if (products.isEmpty) {
      _message('لا توجد منتجات مطابقة للبحث', error: true);
      return;
    }

    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.sizeOf(context).height * 0.70,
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
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'اختر المنتج',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.classicText(_isDark)),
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
                  final id = product['ProductID'] ?? product['ProductId'];
                  return ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: AppColors.classicBorder(_isDark),
                      ),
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
                      'كود المنتج: $id',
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
      await _refreshStock();
    }
  }

  Future<void> _refreshStock() async {
    final product = _selectedProduct;
    final warehouseId = _warehouseId;
    if (product == null || warehouseId == null) return;
    try {
      final productId = product['ProductID'] ?? product['ProductId'];
      final quantity = await InventoryService.getCurrentStock(
        productId: productId is int ? productId : int.parse('$productId'),
        warehouseId: warehouseId,
      );
      if (mounted) setState(() => _currentStock = quantity);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _save() async {
    if (_branchId == null || _warehouseId == null) {
      _message('اختيار الفرع والمخزن مطلوب', error: true);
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

    setState(() => _saving = true);
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/api/inventory/transactions'),
        headers: {...SessionService.instance.authHeaders, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'productId': _selectedProduct!['ProductID'] ??
              _selectedProduct!['ProductId'],
          'warehouseId': _warehouseId,
          'transactionType': 'In',
          'quantity': _quantity,
          'unitPrice': double.tryParse(_priceController.text) ?? 0,
          'referenceType': _entryReason,
          'notes': _notesController.text.trim(),
          'createdBy': widget.username,
        }),
      );
      final decoded = jsonDecode(response.body);
      final success = response.statusCode >= 200 &&
          response.statusCode < 300 &&
          (decoded['success'] == true || decoded['success'] == null);
      if (!success) {
        throw InventoryApiException(
          decoded['message']?.toString() ?? 'فشل إضافة الرصيد',
          statusCode: response.statusCode,
        );
      }
      if (!mounted) return;
      setState(() => _currentStock = _projectedStock);
      _message('تمت إضافة الرصيد وتسجيل حركة الدخول');
      _resetEntry();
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

  void _resetEntry() {
    setState(() {
      _selectedProduct = null;
      _productSearchController.clear();
      _quantityController.text = '1';
      _priceController.clear();
      _notesController.clear();
    });
  }

  void _resetAll() {
    setState(() {
      _branchId = null;
      _warehouseId = null;
      _warehouses = [];
      _currentStock = 0;
      _entryReason = 'OpeningBalance';
    });
    _resetEntry();
  }

  // ══════════════════════════════════════════════════════════
  // الواجهة بهوية «الكلاسي الهادئ» المعتمدة: هيدر كحلي مدمج،
  // أقسام بيضاء مجمعة بخط ذهبي، حقول موحدة بأيقونات كحلية
  // وتركيز ذهبي، ومعاينة رصيد كحلية بارزة. لا خط مفروض أبدًا —
  // خط إعدادات المستخدم وحجمه يمشيان في كل نص.
  // ══════════════════════════════════════════════════════════

  bool get _largeText => MediaQuery.textScalerOf(context).scale(1) > 1.35;

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frm_StockEntry'),
        backgroundColor: AppColors.classicBg(isDark),
        // شريط مسح/حفظ ثابت فوق الكيبورد بتسميات حقيقية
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
              Icons.add_box_outlined,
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
                      'إضافة رصيد',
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
                        'سجل دخول كمية فعلية لمنتج داخل مخزن محدد مع توثيق سبب الحركة.',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, fontSize: 11, height: 1.45),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 48),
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
            if (constraints.maxWidth < 760) {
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
      children: [
        StaggeredReveal(
          index: 1,
          child: _section(
            isDark,
            title: 'الفرع والمخزن',
            subtitle: 'أكمل البيانات بالترتيب لضمان تسجيل الرصيد في الموقع الصحيح.',
            icon: Icons.location_on_rounded,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final branch = _branchPicker(isDark);
                final warehouse = _warehousePicker(isDark);
                if (constraints.maxWidth < 340 || _largeText) {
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
                    enabled: _warehouseId != null,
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
                      hint: _warehouseId == null
                          ? 'اختر المخزن أولاً'
                          : 'اكتب حرفين على الأقل ثم ابحث',
                      icon: Icons.inventory_2_rounded,
                      suffixIcon: IconButton(
                        tooltip: 'اختيار المنتج',
                        onPressed: _warehouseId == null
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
            title: 'الكمية',
            icon: Icons.numbers_rounded,
            child: Column(
              children: [
                _quantityCounter(isDark, label: 'الكمية *'),
                const SizedBox(height: 12),
                TextField(
                  controller: _priceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.classicText(isDark),
                  ),
                  decoration: _fieldDecoration(
                    isDark,
                    label: 'تكلفة مرجعية',
                    icon: Icons.payments_outlined,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        StaggeredReveal(
          index: 4,
          child: _section(
            isDark,
            title: 'سبب الحركة *',
            icon: Icons.description_outlined,
            child: _reasonChips(isDark),
          ),
        ),
        const SizedBox(height: 14),
        StaggeredReveal(
          index: 5,
          child: _section(
            isDark,
            title: 'ملاحظات الحركة',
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

  // ── معاينة الرصيد الكحلية + ضوابط التسجيل ──
  Widget _previewColumn(bool isDark) {
    return Column(
      children: [
        StaggeredReveal(index: 6, child: _previewCard(isDark)),
        const SizedBox(height: 14),
        StaggeredReveal(
          index: 7,
          child: _section(
            isDark,
            title: 'ضوابط التسجيل',
            icon: Icons.verified_user_outlined,
            child: Column(
              children: [
                _rule(
                  isDark,
                  Icons.check_circle_outline_rounded,
                  'تأكد أن الكمية موجودة فعليًا داخل الموقع المختار.',
                ),
                _rule(
                  isDark,
                  Icons.receipt_long_outlined,
                  'اكتب ملاحظة واضحة عند التسويات أو الرصيد الافتتاحي.',
                ),
                _rule(
                  isDark,
                  Icons.history_rounded,
                  'بعد الحفظ ستظهر الحركة في سجل حركة المخزون.',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _previewCard(bool isDark) {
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
                Icons.assessment_rounded,
                color: AppColors.goldLight,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'معاينة الرصيد',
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
                ? 'اختر منتجًا لعرض أثر الحركة.'
                : '${_selectedProduct!['ProductName'] ?? ''}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.45),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _navyStat('الرصيد الحالي', '$_currentStock', Colors.white),
              ),
              _navyDivider(),
              Expanded(
                child: _navyStat(
                  'الكمية المضافة',
                  '+$_quantity',
                  AppColors.goldLight,
                ),
              ),
              _navyDivider(),
              Expanded(
                child: _navyStat('الرصيد بعد الحفظ', '$_projectedStock', Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(color: Colors.white.withValues(alpha: 0.14), height: 1),
          const SizedBox(height: 12),
          _previewLine(Icons.business_rounded, 'الفرع', _selectedBranchName()),
          _previewLine(Icons.warehouse_rounded, 'المخزن', _selectedWarehouseName()),
          _previewLine(
            Icons.description_outlined,
            'سبب الحركة',
            _reasonLabel(_entryReason),
          ),
        ],
      ),
    );
  }

  Widget _navyStat(String label, String value, Color valueColor) {
    return Column(
      children: [
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white60, fontSize: 11, height: 1.35),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            maxLines: 1,
            style: TextStyle(
              color: valueColor,
              fontSize: 27,
              fontWeight: FontWeight.w900,
              height: 1.15,
            ),
          ),
        ),
      ],
    );
  }

  Widget _navyDivider() {
    return Container(
      width: 1,
      height: 46,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      color: Colors.white.withValues(alpha: 0.14),
    );
  }

  Widget _previewLine(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.goldLight),
          const SizedBox(width: 7),
          Text(
            '$label:',
            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── بطاقة المنتج المختار ببياناته الحقيقية ──
  Widget _selectedProductCard(bool isDark) {
    final product = _selectedProduct!;
    final id = product['ProductID'] ?? product['ProductId'];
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
                  'كود المنتج: $id',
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

  // ── سبب الحركة: نفس القيم الأربع الحقيقية كشرائح اختيار ──
  Widget _reasonChips(bool isDark) {
    const reasons = <(String, String)>[
      ('OpeningBalance', 'رصيد افتتاحي'),
      ('ShowroomSupply', 'إدخال للمخزن أو صالة العرض'),
      ('FactoryReceive', 'استلام من المصنع'),
      ('Adjustment', 'تسوية مخزنية'),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: reasons.map((reason) {
        final selected = _entryReason == reason.$1;
        return Material(
          color: selected
              ? AppColors.navy
              : AppColors.classicInner(isDark),
          borderRadius: BorderRadius.circular(99),
          child: InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: () {
              AppHaptics.selection();
              setState(() => _entryReason = reason.$1);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: selected
                      ? AppColors.gold
                      : AppColors.classicBorder(isDark),
                ),
              ),
              child: Text(
                reason.$2,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? Colors.white
                      : AppColors.classicText(isDark),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // ── قوائم اختيار قابلة للبحث (الفرع/المخزن) ──
  Widget _branchPicker(bool isDark) {
    return _pickerField(
      isDark,
      label: 'الفرع *',
      icon: Icons.business_rounded,
      placeholder: 'اختر الفرع',
      valueLabel: _branchId == null ? null : _selectedBranchName(),
      onTap: () => _openPicker(
        isDark,
        title: 'الفرع *',
        placeholder: 'اختر الفرع',
        selected: _branchId,
        options: _branches
            .map(
              (branch) => (
                (branch['BranchId'] ?? branch['BranchID']) as int?,
                '${branch['BranchNameAr'] ?? branch['BranchName'] ?? ''}',
              ),
            )
            .toList(),
        onChanged: _changeBranch,
      ),
    );
  }

  Widget _warehousePicker(bool isDark) {
    return _pickerField(
      isDark,
      label: 'المخزن *',
      icon: Icons.warehouse_rounded,
      placeholder: 'اختر المخزن',
      valueLabel: _warehouseId == null ? null : _selectedWarehouseName(),
      onTap: _warehouses.isEmpty
          ? null
          : () => _openPicker(
                isDark,
                title: 'المخزن *',
                placeholder: 'اختر المخزن',
                selected: _warehouseId,
                options: _warehouses
                    .map(
                      (warehouse) => (
                        (warehouse['WarehouseID'] ??
                            warehouse['WarehouseId']) as int?,
                        '${warehouse['WarehouseName'] ?? ''}',
                      ),
                    )
                    .toList(),
                onChanged: _changeWarehouse,
              ),
    );
  }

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
    String? subtitle,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.4,
                          color: AppColors.classicText2(isDark),
                        ),
                      ),
                  ],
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

  // ── شريط مسح/حفظ الثابت ──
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
              icon: const Icon(Icons.save_rounded, size: 19),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'حفظ حركة الدخول',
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
                    'جاري تسجيل الرصيد...',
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

String _selectedBranchName() {
    final id = _branchId;
    if (id == null) return 'لم يتم الاختيار';
    final value = _branches.firstWhere(
      (branch) => (branch['BranchId'] ?? branch['BranchID']) == id,
      orElse: () => null,
    );
    return value == null
        ? '—'
        : '${value['BranchNameAr'] ?? value['BranchName'] ?? '—'}';
  }

  String _selectedWarehouseName() {
    final id = _warehouseId;
    if (id == null) return 'لم يتم الاختيار';
    final value = _warehouses.firstWhere(
      (warehouse) =>
          (warehouse['WarehouseID'] ?? warehouse['WarehouseId']) == id,
      orElse: () => null,
    );
    return value == null ? '—' : '${value['WarehouseName'] ?? '—'}';
  }

  String _reasonLabel(String value) => switch (value) {
        'ShowroomSupply' => 'إدخال للمخزن أو صالة العرض',
        'FactoryReceive' => 'استلام من المصنع',
        'Adjustment' => 'تسوية مخزنية',
        _ => 'رصيد افتتاحي',
      };
}
