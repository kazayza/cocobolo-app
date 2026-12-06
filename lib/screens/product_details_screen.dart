import 'package:flutter/material.dart';
import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../widgets/design_kit.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants.dart';
import 'add_product_screen.dart';
import '../services/permission_service.dart';
import '../services/product_extras_service.dart';
import '../services/theme_service.dart';
import '../widgets/factory_alternatives_section.dart';
import '../screens/price_history_screen.dart';
import '../screens/price_requests_screen.dart';
import '../screens/pdf_viewer_screen.dart';
import '../core/auth/session_service.dart';

class ProductDetailsScreen extends StatefulWidget {
  final int productId;
  final String username;

  const ProductDetailsScreen({
    Key? key,
    required this.productId,
    required this.username,
  }) : super(key: key);

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  // ألوان الهوية «الكلاسي الهادئ» بالوضعين — لا ألوان ثابتة داكنة
  bool get _isDark => ThemeService().isDarkMode;
  Color get _textColor => AppColors.text(_isDark);
  Color get _secondaryColor => AppColors.textSecondary(_isDark);
  Color get _hintColor => AppColors.textHint(_isDark);
  Color get _successColor =>
      _isDark ? AppColors.successLight : AppColors.success;
  Color get _infoColor => _isDark ? AppColors.infoLight : AppColors.info;

  /// اسم حالة التسعير بالعربية — نفس خريطة شاشة المنتجات حرفيًا
  String _pricingStatusLabel(String? name) {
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

  /// لون حالة التسعير — نفس خريطة شاشة المنتجات حرفيًا
  Color _pricingStatusColor(String? statusName) {
    switch (statusName) {
      case 'Priced':
      case 'PriceApproved':
        return _successColor;
      case 'WaitingForPricing':
        return _isDark ? AppColors.warningLight : AppColors.warning;
      case 'PriceChangeRequested':
      case 'SalePriceChangeRequested':
      case 'CostChangeRequested':
        return _infoColor;
      case 'PriceRejected':
        return _isDark ? AppColors.errorLight : AppColors.error;
      default:
        return _isDark ? AppColors.neutralLight : AppColors.neutral;
    }
  }

  Map<String, dynamic>? product;
  List<dynamic> images = [];
  List<dynamic> components = [];
  bool loading = true;
  int currentImageIndex = 0;
  final PageController _pageController = PageController();
  bool _hasPdf = false;

  // ═══ إعادة التصميم — اتجاه (ب): تبويبات ═══
  // ٠ نظرة عامة · ١ الأسعار · ٢ المكونات · ٣ السجل
  int _tab = 0;
  final _extras = ProductExtrasService();
  List<PricingTransition> _transitions = [];
  bool _executingTransition = false;
  List<PriceChangeLogEntry>? _priceChangeLog;
  List<Map<String, dynamic>>? _auditLog;
  bool _logLoading = false;

  @override
  void initState() {
    super.initState();
    fetchProductDetails();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> fetchProductDetails() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/products/${widget.productId}'),
       headers: SessionService.instance.authHeaders,);

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        setState(() {
          product = data;
          images = data['images'] ?? [];
          components = data['components'] ?? [];
          _hasPdf = data['PDFFile'] != null;
          loading = false;
        });
        _loadTransitions();
      }
    } catch (e) {
      print('Error fetching product: $e');
      setState(() => loading = false);
      _showError('فشل في تحميل بيانات المنتج');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(_isDark),
      body: loading
          ? const AppLoading()
          : product == null
              ? _buildErrorState()
              : _buildContent(),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline,
              size: 60,
              color: _isDark ? AppColors.errorLight : AppColors.error),
          const SizedBox(height: 16),
          Text(
            'فشل في تحميل المنتج',
            style: TextStyle(color: _textColor, fontSize: 18),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: fetchProductDetails,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.gold,
            ),
            child:
                Text('إعادة المحاولة', style: TextStyle(color: AppColors.navy)),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // إعادة التصميم — اتجاه (ب) المعتمد من المالك: ترويسة مدمجة
  // بنمط الموظفين (مصغّرة 64px بشارة الحالة على زاويتها + الاسم
  // + المجموعة والرقم + سطر الرصيد الذهبي) + تبويبات أربعة.
  // كل إجراءات الشاشة السابقة باقية في أماكنها بالتبويبات.
  // ═══════════════════════════════════════════════════════════

  Widget _buildContent() {
    return Column(
      children: [
        _buildCompactHeader(),
        _buildTabsBar(),
        Expanded(
          child: IndexedStack(
            index: _tab,
            children: [
              _buildOverviewTab(),
              _buildPricesTab(),
              _buildComponentsTab(),
              _buildLogTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCompactHeader() {
    final perm = PermissionService();
    final statusName = product!['PricingStatusName']?.toString();
    final stock = product!['StockQuantity'] ?? 0;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.navyDark, AppColors.navyLight],
        ),
      ),
      padding: EdgeInsets.fromLTRB(
          16, MediaQuery.of(context).padding.top + 12, 16, 13),
      child: Column(
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                        color: AppColors.gold.withValues(alpha: 0.5)),
                  ),
                  child: const Icon(Icons.arrow_forward_rounded,
                      color: Colors.white, size: 19),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'تفاصيل المنتج',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800),
                ),
              ),
              // تاريخ الأسعار (لأدوار التسعير الكامل)
              if (perm.canSeeFullProductPricing)
                IconButton(
                  icon: const Icon(Icons.history, color: AppColors.gold),
                  tooltip: 'تاريخ الأسعار',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => PriceHistoryScreen(
                          productId: widget.productId,
                          productName: product?['ProductName'] ?? '',
                        ),
                      ),
                    );
                  },
                ),
              // التعديل (حسب الصلاحية)
              if (perm.canEdit(FormNames.productsAdd) || perm.isFactory)
                IconButton(
                  icon: const Icon(Icons.edit, color: AppColors.gold),
                  tooltip: 'تعديل المنتج',
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => AddProductScreen(
                          username: widget.username,
                          productId: widget.productId,
                          existingProduct: product,
                        ),
                      ),
                    ).then((_) => fetchProductDetails());
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: AppColors.gold.withValues(alpha: 0.45)),
                      color: AppColors.navy,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(13),
                      child: _buildHeaderThumbnail(),
                    ),
                  ),
                  if (statusName != null && statusName.isNotEmpty)
                    Positioned(
                      bottom: -9,
                      right: -6,
                      child: StatusBadge(
                        label: _pricingStatusLabel(statusName),
                        color: _pricingStatusColor(statusName),
                        small: true,
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product!['ProductName'] ?? 'بدون اسم',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          height: 1.3),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${product!['GroupName'] ?? ''} — رقم ${widget.productId}',
                      style: const TextStyle(
                          color: Color(0xFFA9BAD2),
                          fontSize: 12,
                          fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        const Icon(Icons.inventory_2_rounded,
                            size: 14, color: AppColors.gold),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            'الرصيد: ${_formatNumber(stock)} قطعة',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: AppColors.gold,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [
                AppColors.gold.withValues(alpha: 0),
                AppColors.gold.withValues(alpha: 0.6),
                AppColors.gold.withValues(alpha: 0),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderThumbnail() {
    if (images.isEmpty) {
      return Icon(Icons.chair_rounded,
          size: 30, color: Colors.white.withValues(alpha: 0.8));
    }
    final first = images.first;
    if (first is Map && first['image'] != null) {
      return Image.memory(
        base64Decode(first['image'].toString()),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Icon(Icons.chair_rounded,
            size: 30, color: Colors.white.withValues(alpha: 0.8)),
      );
    }
    if (first is Map && first['id'] != null) {
      return Image.network(
        '$baseUrl/api/product-image-by-id/${first['id']}',
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Icon(Icons.chair_rounded,
            size: 30, color: Colors.white.withValues(alpha: 0.8)),
      );
    }
    return Icon(Icons.chair_rounded,
        size: 30, color: Colors.white.withValues(alpha: 0.8));
  }

  Widget _buildTabsBar() {
    Widget tab(int index, String label, IconData icon) {
      final active = _tab == index;
      return GestureDetector(
        onTap: () {
          setState(() => _tab = index);
          if (index == 3) _loadLogIfNeeded();
        },
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: active ? AppColors.gold : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active
                  ? AppColors.gold
                  : AppColors.cardBorder(_isDark),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 14,
                  color: active ? AppColors.navy : _secondaryColor),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: active ? AppColors.navy : _secondaryColor,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      color: AppColors.surface(_isDark),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            tab(0, 'نظرة عامة', Icons.visibility_rounded),
            const SizedBox(width: 8),
            tab(1, 'الأسعار', Icons.payments_rounded),
            const SizedBox(width: 8),
            tab(2, 'المكونات', Icons.extension_rounded),
            const SizedBox(width: 8),
            tab(3, 'السجل', Icons.history_rounded),
          ],
        ),
      ),
    );
  }

  // ─────────── تبويب: نظرة عامة ───────────
  Widget _buildOverviewTab() {
    final perm = PermissionService();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      children: [
        // معرض الصور (بكل وظائفه: تكبير وحذف)
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(height: 230, child: _buildImageGallery()),
        ),
        const SizedBox(height: 12),

        // بطاقة بيانات المنتج
        _buildSection(
          'بيانات المنتج',
          Icons.info_rounded,
          _buildInfoSection(),
        ),
        const SizedBox(height: 12),

        if (product!['ProductDescription'] != null &&
            product!['ProductDescription'].toString().isNotEmpty)
          _buildDescriptionSection(),
        if (product!['ProductDescription'] != null &&
            product!['ProductDescription'].toString().isNotEmpty)
          const SizedBox(height: 12),

        if (product!['ManufacturingDescription'] != null &&
            product!['ManufacturingDescription'].toString().isNotEmpty)
          _buildManufacturingSection(),
        if (product!['ManufacturingDescription'] != null &&
            product!['ManufacturingDescription'].toString().isNotEmpty)
          const SizedBox(height: 12),

        // بطاقة الأسعار حسب الصلاحية (ملخص — الكل في تبويب الأسعار)
        _buildSection(
          'الأسعار',
          Icons.payments_rounded,
          Column(
            children: [
              _buildPackagePriceCard(
                title: 'ستاندرد',
                cost: product!['PurchasePriceCClass'] ?? 0,
                sale: product!['SuggestedSalePriceCClass'] ?? 0,
                margin: _calcMargin(product!['PurchasePriceCClass'] ?? 0,
                    product!['SuggestedSalePriceCClass'] ?? 0),
                color: _infoColor,
              ),
              const SizedBox(height: 8),
              _buildPackagePriceCard(
                title: 'بريميوم',
                cost: product!['PurchasePrice'] ?? 0,
                sale: product!['SuggestedSalePrice'] ?? 0,
                margin: _calcMargin(product!['PurchasePrice'] ?? 0,
                    product!['SuggestedSalePrice'] ?? 0),
                color: _isDark ? AppColors.gold : AppColors.goldDark,
              ),
              const SizedBox(height: 8),
              _buildPackagePriceCard(
                title: 'إيليت',
                cost: product!['PurchasePriceElite'] ?? 0,
                sale: product!['SuggestedSalePriceElite'] ?? 0,
                margin: _calcMargin(product!['PurchasePriceElite'] ?? 0,
                    product!['SuggestedSalePriceElite'] ?? 0),
                color: _isDark ? AppColors.goldLight : AppColors.navy,
              ),
              if (perm.canSeeSaleOnlyProductPricing &&
                  !perm.canSeeFullProductPricing) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.lock_rounded, size: 13, color: _hintColor),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        'التكلفة مخفية لدورك',
                        style: TextStyle(
                            color: _hintColor, fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // إجراءات العمل: انتقالات حالة التسعير المتاحة لدور المستخدم
        if (_transitions.isNotEmpty) ...[
          _buildWorkflowActionsSection(),
          const SizedBox(height: 12),
        ],

        // صف الإجراءات
        Row(
          children: [
            if (perm.canEdit(FormNames.productsAdd) || perm.isFactory)
              Expanded(
                child: _buildGhostAction(
                  label: 'تعديل',
                  icon: Icons.edit_rounded,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => AddProductScreen(
                          username: widget.username,
                          productId: widget.productId,
                          existingProduct: product,
                        ),
                      ),
                    ).then((_) => fetchProductDetails());
                  },
                ),
              ),
            if (perm.canEdit(FormNames.productsAdd) || perm.isFactory)
              const SizedBox(width: 10),
            if (perm.canRequestPriceChange)
              Expanded(
                child: _buildGhostAction(
                  label: 'طلب تعديل',
                  icon: Icons.price_change_rounded,
                  onTap: () => _showPriceChangeRequestDialog(),
                ),
              ),
            if (perm.canRequestPriceChange) const SizedBox(width: 10),
            if (perm.canEditSalePrice)
              Expanded(
                child: _buildGhostAction(
                  label: 'تعديل البيع',
                  icon: Icons.edit_note_rounded,
                  onTap: () => _showEditSalePriceDialog(),
                ),
              ),
            if (perm.canEditSalePrice) const SizedBox(width: 10),
            Expanded(
              child: _buildGhostAction(
                label: 'السجل',
                icon: Icons.history_rounded,
                onTap: () {
                  setState(() => _tab = 3);
                  _loadLogIfNeeded();
                },
              ),
            ),
          ],
        ),

        if (_hasPdf) ...[
          const SizedBox(height: 12),
          _buildPDFSection(),
        ],
      ],
    );
  }

  Widget _buildGhostAction({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surface(_isDark),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.cardBorder(_isDark)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 16,
                color: _isDark ? AppColors.gold : AppColors.goldDark),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                  color: _textColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────── تبويب: الأسعار ───────────
  Widget _buildPricesTab() {
    final perm = PermissionService();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      children: [
        _buildSection(
          'تسعير الباقات',
          Icons.payments_rounded,
          _PricingCarousel(
            costStandard: product!['PurchasePriceCClass'] ?? 0,
            saleStandard: product!['SuggestedSalePriceCClass'] ?? 0,
            marginStandard: _calcMargin(
                product!['PurchasePriceCClass'] ?? 0,
                product!['SuggestedSalePriceCClass'] ?? 0),
            costPremium: product!['PurchasePrice'] ?? 0,
            salePremium: product!['SuggestedSalePrice'] ?? 0,
            marginPremium: _calcMargin(product!['PurchasePrice'] ?? 0,
                product!['SuggestedSalePrice'] ?? 0),
            costElite: product!['PurchasePriceElite'] ?? 0,
            saleElite: product!['SuggestedSalePriceElite'] ?? 0,
            marginElite: _calcMargin(product!['PurchasePriceElite'] ?? 0,
                product!['SuggestedSalePriceElite'] ?? 0),
            hasElite: (product!['PurchasePriceElite'] ?? 0) != 0 ||
                (product!['SuggestedSalePriceElite'] ?? 0) != 0,
          ),
        ),
        const SizedBox(height: 6),
        _buildPriceActionsSection(),
        if (perm.canSeeFullProductPricing ||
            perm.canSeeCostOnlyProductPricing) ...[
          const SizedBox(height: 12),
          _buildCostSheetReadOnlySection(),
        ],
        if (perm.canSeeFactoryAlternatives) ...[
          const SizedBox(height: 12),
          FactoryAlternativesSection(
            productId: widget.productId,
            readOnly: true,
            onProductChanged: () => fetchProductDetails(),
          ),
        ],
      ],
    );
  }

  // ─────────── تبويب: المكونات ───────────
  Widget _buildComponentsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      children: [
        if (components.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'لا توجد مكونات مسجلة لهذا المنتج',
                style: TextStyle(color: _secondaryColor, fontSize: 13.5),
              ),
            ),
          )
        else
          _buildComponentsSection(),
      ],
    );
  }

  // ─────────── تبويب: السجل ───────────
  Widget _buildLogTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      children: [
        _buildSection(
          'سجل تغييرات التسعير',
          Icons.price_change_outlined,
          _buildPriceChangeLogBody(),
        ),
        const SizedBox(height: 12),
        _buildSection(
          'سجل الأحداث',
          Icons.history_rounded,
          _buildAuditLogBody(),
        ),
      ],
    );
  }

  Widget _buildPriceChangeLogBody() {
    if (_logLoading && _priceChangeLog == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final entries = _priceChangeLog ?? const [];
    if (entries.isEmpty) {
      return Text(
        'لا توجد تغييرات تسعير مسجلة',
        style: TextStyle(color: _secondaryColor, fontSize: 12.5),
      );
    }
    return Column(
      children: [
        for (int i = 0; i < entries.length; i++) ...[
          if (i > 0) Divider(height: 14, color: AppColors.divider(_isDark)),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entries[i].priceTypeLabel,
                      style: TextStyle(
                          color: _textColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700),
                    ),
                    if (entries[i].changeReason != null &&
                        entries[i].changeReason!.isNotEmpty)
                      Text(
                        entries[i].changeReason!,
                        style: TextStyle(
                            color: _secondaryColor, fontSize: 11),
                      ),
                    Text(
                      '${entries[i].changedBy ?? ''} — ${entries[i].changedAt ?? ''}',
                      style:
                          TextStyle(color: _hintColor, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _formatNumber(entries[i].oldPrice),
                    style: TextStyle(
                        color: _secondaryColor,
                        fontSize: 12,
                        decoration: TextDecoration.lineThrough),
                  ),
                  Text(
                    _formatNumber(entries[i].newPrice),
                    style: TextStyle(
                        color: AppColors.price(_isDark),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildAuditLogBody() {
    if (_logLoading && _auditLog == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final entries = _auditLog ?? const [];
    if (entries.isEmpty) {
      return Text(
        'لا توجد أحداث مسجلة',
        style: TextStyle(color: _secondaryColor, fontSize: 12.5),
      );
    }
    return Column(
      children: [
        for (int i = 0; i < entries.length; i++) ...[
          if (i > 0) Divider(height: 14, color: AppColors.divider(_isDark)),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.circle,
                  size: 7,
                  color: _isDark ? AppColors.gold : AppColors.goldDark),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entries[i]['action']?.toString() ?? '',
                      style: TextStyle(
                          color: _textColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700),
                    ),
                    if (entries[i]['details'] != null &&
                        entries[i]['details'].toString().isNotEmpty)
                      Text(
                        entries[i]['details'].toString(),
                        style: TextStyle(
                            color: _secondaryColor, fontSize: 11),
                      ),
                    Text(
                      '${entries[i]['user'] ?? ''} — ${entries[i]['date'] ?? ''}',
                      style:
                          TextStyle(color: _hintColor, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Future<void> _loadLogIfNeeded() async {
    if (_priceChangeLog != null || _logLoading) return;
    setState(() => _logLoading = true);
    final results = await Future.wait([
      _extras.fetchPriceChangeLog(widget.productId),
      _extras.fetchAuditLog(widget.productId),
    ]);
    if (!mounted) return;
    setState(() {
      _priceChangeLog = results[0] as List<PriceChangeLogEntry>;
      _auditLog = results[1] as List<Map<String, dynamic>>;
      _logLoading = false;
    });
  }

  // ═══════════════ إجراءات العمل (انتقالات التسعير) ═══════════════

  Future<void> _loadTransitions() async {
    final items = await _extras.fetchTransitions(widget.productId);
    if (!mounted) return;
    setState(() => _transitions = items);
  }

  Widget _buildWorkflowActionsSection() {
    final statusName = product!['PricingStatusName']?.toString();
    return _buildSection(
      'إجراءات العمل',
      Icons.play_circle_outline_rounded,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'الحالة الحالية: ${_pricingStatusLabel(statusName)} — الإجراءات التالية متاحة لدورك كما في بلازور.',
            style: TextStyle(color: _secondaryColor, fontSize: 11.5),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _transitions
                .map(
                  (t) => InkWell(
                    onTap: _executingTransition
                        ? null
                        : () => _confirmTransition(t),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 13, vertical: 9),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: (_isDark
                                  ? AppColors.gold
                                  : AppColors.goldDark)
                              .withValues(alpha: 0.55),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.arrow_circle_left_outlined,
                              size: 15,
                              color: _isDark
                                  ? AppColors.gold
                                  : AppColors.goldDark),
                          const SizedBox(width: 6),
                          Text(
                            t.label,
                            style: TextStyle(
                                color: _textColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmTransition(PricingTransition t) async {
    final statusName = product!['PricingStatusName']?.toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface(_isDark),
        title: Text('تنفيذ إجراء عمل',
            style: TextStyle(color: _textColor, fontSize: 16)),
        content: Text(
          'سيتحول المنتج من «${_pricingStatusLabel(statusName)}» إلى «${t.toStatusLabel}».'
          '${t.requiresApproval ? '\nهذا الانتقال يتطلب اعتمادًا لاحقًا كما هو معرف في بلازور.' : ''}',
          style: TextStyle(color: _secondaryColor, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child:
                Text('إلغاء', style: TextStyle(color: _secondaryColor)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('تنفيذ',
                style: TextStyle(
                    color: _isDark ? AppColors.gold : AppColors.goldDark,
                    fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _executingTransition = true);
    final result =
        await _extras.executeTransition(widget.productId, t.transitionId);
    if (!mounted) return;
    setState(() => _executingTransition = false);
    if (result.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: AppColors.success,
        ),
      );
      // تحديث فوري لحالة المنتج والانتقالات المتاحة
      setState(() {
        _priceChangeLog = null;
        _auditLog = null;
      });
      await fetchProductDetails();
    } else {
      _showError(result.message);
    }
  }

  // ═══════════════ ورقة تكلفة المصنع — قراءة فقط ═══════════════

  Widget _buildCostSheetReadOnlySection() {
    return _buildSection(
      'ورقة تكلفة المصنع',
      Icons.calculate_outlined,
      FutureBuilder<Map<String, dynamic>?>(
        future: _fetchCostSheet(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final sheets = snapshot.data?['sheets'];
          if (sheets is! Map || sheets.isEmpty) {
            return Text(
              'لا توجد ورقة تكلفة محفوظة — تُحرَّر من شاشة تعديل المنتج',
              style: TextStyle(color: _secondaryColor, fontSize: 12.5),
            );
          }
          const tierLabels = {
            'CClass': 'ستاندرد',
            'Premium': 'بريميوم',
            'Elite': 'إيليت',
          };
          final rows = <Widget>[];
          sheets.forEach((key, value) {
            if (value is! Map) return;
            final lines = (value['lines'] as List?) ?? const [];
            if (lines.isEmpty &&
                (value['packaging'] ?? 0) == 0 &&
                (value['internalTransport'] ?? 0) == 0 &&
                (value['delivery'] ?? 0) == 0) {
              return;
            }
            double toNum(dynamic v) =>
                v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
            final direct = lines.fold<double>(
                0, (sum, l) => sum + toNum((l as Map)['amount']));
            final base = direct +
                toNum(value['packaging']) +
                toNum(value['internalTransport']);
            final indirect = _round2(base * 0.15);
            final profit = _round2((base + indirect) * 0.05);
            final deviation = _round2(base * 0.02);
            final grandTotal = _round2(base +
                indirect +
                profit +
                deviation +
                toNum(value['delivery']));
            rows.add(
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        StatusBadge(
                          label: tierLabels[key] ?? key.toString(),
                          color:
                              _isDark ? AppColors.gold : AppColors.goldDark,
                          small: true,
                        ),
                        const Spacer(),
                        Text(
                          'الإجمالي: ${_formatNumber(grandTotal)}',
                          style: TextStyle(
                              color: AppColors.price(_isDark),
                              fontSize: 13,
                              fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final l in lines)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                (l as Map)['name']?.toString() ?? '',
                                style: TextStyle(
                                    color: _secondaryColor, fontSize: 12),
                              ),
                            ),
                            Text(
                              _formatNumber(toNum(l['amount'])),
                              style: TextStyle(
                                  color: _textColor, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    Text(
                      'الأساس ${_formatNumber(base)} + غير مباشرة ١٥٪ + ربح ٥٪ + انحراف ٢٪ + توصيل ${_formatNumber(toNum(value['delivery']))}',
                      style:
                          TextStyle(color: _hintColor, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
            );
          });
          if (rows.isEmpty) {
            return Text(
              'لا توجد ورقة تكلفة محفوظة — تُحرَّر من شاشة تعديل المنتج',
              style: TextStyle(color: _secondaryColor, fontSize: 12.5),
            );
          }
          return Column(children: rows);
        },
      ),
    );
  }

  double _round2(double value) => (value * 100).round() / 100;

  Future<Map<String, dynamic>?> _fetchCostSheet() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/products/${widget.productId}/cost-sheet'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body);
      final data = body is Map ? body['data'] : null;
      return data is Map ? Map<String, dynamic>.from(data) : null;
    } catch (_) {
      return null;
    }
  }

  Widget _buildImageGallery() {
    if (images.isEmpty) {
      return Container(
        color: AppColors.surface(_isDark),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.image_not_supported_outlined,
                size: 80,
                color: _hintColor,
              ),
              const SizedBox(height: 16),
              Text(
                'لا توجد صور',
                style: TextStyle(color: _secondaryColor, fontSize: 16),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        // الصور
        PageView.builder(
          controller: _pageController,
          itemCount: images.length,
          onPageChanged: (index) {
            setState(() => currentImageIndex = index);
          },
          itemBuilder: (context, index) {
            final image = images[index];
            return GestureDetector(
              onTap: () => _showFullImage(image),
              child: Container(
                color: AppColors.surface(_isDark),
                child: image['image'] != null
                    ? Image.memory(
                        base64Decode(image['image']),
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => _buildImagePlaceholder(),
                      )
                    : (image['id'] != null
                        ? Image.network(
                            '$baseUrl/api/product-image-by-id/${image['id']}',
                            fit: BoxFit.contain,
                            loadingBuilder: (context, child, progress) {
                              if (progress == null) return child;
                              return const Center(
                                child: SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.gold,
                                  ),
                                ),
                              );
                            },
                            errorBuilder: (_, __, ___) =>
                                _buildImagePlaceholder(),
                          )
                        : _buildImagePlaceholder()),
              ),
            );
          },
        ),

        // مؤشر الصور
        if (images.length > 1)
          Positioned(
            bottom: 20,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                images.length,
                (index) => AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: currentImageIndex == index ? 24 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: currentImageIndex == index
                        ? AppColors.gold
                        : Colors.white38,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ),

        // عداد الصور
        Positioned(
          top: 12,
          right: 16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${currentImageIndex + 1} / ${images.length}',
              style: TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ),

        // حذف الصورة الحالية (نقطة الحذف موجودة خادميًا DELETE /api/products/images/:id)
        if (images[currentImageIndex] is Map &&
            (images[currentImageIndex] as Map)['id'] != null)
          Positioned(
            top: 12,
            left: 16,
            child: IconButton(
              style: IconButton.styleFrom(backgroundColor: Colors.black54),
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
              tooltip: 'حذف الصورة',
              onPressed: () => _deleteCurrentImage(),
            ),
          ),
      ],
    );
  }

  Future<void> _deleteCurrentImage() async {
    if (images.isEmpty || currentImageIndex >= images.length) return;
    final image = images[currentImageIndex];
    if (image is! Map || image['id'] == null) return;
    final imageId = image['id'];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('حذف الصورة', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('سيتم حذف هذه الصورة من المنتج نهائيًا. متابعة؟', style: TextStyle()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('إلغاء', style: TextStyle()),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('حذف', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final res = await http.delete(
        Uri.parse('$baseUrl/api/products/images/$imageId'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        String message = 'فشل حذف الصورة (${res.statusCode})';
        try {
          final body = jsonDecode(res.body);
          if (body is Map && body['message'] != null) message = body['message'].toString();
        } catch (_) {}
        if (mounted) _showError(message);
        return;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم حذف الصورة'),
          backgroundColor: AppColors.success,
        ),
      );
      setState(() {
        currentImageIndex = 0;
        loading = true;
      });
      await fetchProductDetails();
    } catch (e) {
      if (mounted) _showError('فشل حذف الصورة: $e');
    }
  }

  Widget _buildImagePlaceholder() {
    return Container(
      color: AppColors.surface(_isDark),
      child: Icon(
        Icons.image_outlined,
        size: 80,
        color: _hintColor,
      ),
    );
  }

  void _showFullImage(Map<String, dynamic> image) {
    if (image['image'] == null && image['id'] == null) return;

    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            // الصورة
            InteractiveViewer(
              child: Center(
                child: image['image'] != null
                    ? Image.memory(
                        base64Decode(image['image']),
                        fit: BoxFit.contain,
                      )
                    : Image.network(
                        '$baseUrl/api/product-image-by-id/${image['id']}',
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.broken_image_outlined,
                          color: Colors.white38,
                          size: 60,
                        ),
                      ),
              ),
            ),
            // زر الإغلاق
            Positioned(
              top: 50,
              right: 20,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 30),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            // ملاحظة الصورة
            if (image['note'] != null && image['note'].toString().isNotEmpty)
              Positioned(
                bottom: 50,
                left: 20,
                right: 20,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    image['note'],
                    style: TextStyle(color: _textColor),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
  
    // حساب نسبة الربح = (البيع - التكلفة) / التكلفة * 100
  double _calcMargin(dynamic cost, dynamic sale) {
    double c = 0;
    double s = 0;

    if (cost != null) {
      if (cost is num) c = cost.toDouble();
      else c = double.tryParse(cost.toString()) ?? 0;
    }
    if (sale != null) {
      if (sale is num) s = sale.toDouble();
      else s = double.tryParse(sale.toString()) ?? 0;
    }

    if (c <= 0 || s <= 0) return 0;
    return ((s - c) / c) * 100;
  }
  
  Widget _buildPriceActionsSection() {
    final perm = PermissionService();
    final List<Widget> buttons = [];

    // زر طلب تعديل سعر (Sales فقط)
    if (perm.canRequestPriceChange) {
      buttons.add(
        Expanded(
          child: _buildActionButton(
            icon: Icons.price_change,
            label: 'طلب تعديل سعر',
            color: _isDark ? AppColors.warningLight : AppColors.warning,
            onTap: () => _showPriceChangeRequestDialog(),
          ),
        ),
      );
    }

    // زر تعديل سعر البيع مباشرة (Admin / AccountManager)
    if (perm.canEditSalePrice) {
      buttons.add(
        Expanded(
          child: _buildActionButton(
            icon: Icons.edit_note,
            label: 'تعديل سعر البيع',
            color: _isDark ? AppColors.gold : AppColors.goldDark,
            onTap: () => _showEditSalePriceDialog(),
          ),
        ),
      );
    }

    // زر تاريخ الأسعار (للكل ماعدا Account)
    if (perm.canSeeFullProductPricing) {
      buttons.add(
        Expanded(
          child: _buildActionButton(
            icon: Icons.history,
            label: 'تاريخ الأسعار',
            color: _infoColor,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => PriceHistoryScreen(
                    productId: widget.productId,
                    productName: product?['ProductName'] ?? '',
                  ),
                ),
              );
            },
          ),
        ),
      );
    }

    if (buttons.isEmpty) return const SizedBox.shrink();

    // إضافة SizedBox بين الأزرار
    final List<Widget> spacedButtons = [];
    for (int i = 0; i < buttons.length; i++) {
      spacedButtons.add(buttons[i]);
      if (i < buttons.length - 1) {
        spacedButtons.add(const SizedBox(width: 10));
      }
    }

    return Row(children: spacedButtons)
        .animate()
        .fadeIn(delay: 250.ms)
        .slideY(begin: 0.1, end: 0);
  }

  void _showPriceChangeRequestDialog() {
    final priceTypeController = ValueNotifier<String>('Premium');
    final requestedPriceController = TextEditingController();
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface(_isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.price_change, color: _isDark ? AppColors.warningLight : AppColors.warning, size: 24),
            const SizedBox(width: 10),
            Text(
              'طلب تعديل سعر',
              style: TextStyle(color: _textColor, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // اختيار نوع الباقة
              ValueListenableBuilder<String>(
                valueListenable: priceTypeController,
                builder: (context, priceType, _) {
                  return Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _buildTypeChip(
                              'ستاندرد',
                              priceType == 'Standard',
                              _infoColor,
                              () => priceTypeController.value = 'Standard',
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildTypeChip(
                              'بريميوم',
                              priceType == 'Premium',
                              AppColors.gold,
                              () => priceTypeController.value = 'Premium',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildTypeChip(
                              'إيليت',
                              priceType == 'Elite',
                              (_isDark ? AppColors.goldLight : AppColors.navy),
                              () => priceTypeController.value = 'Elite',
                            ),
                          ),
                          const Expanded(child: SizedBox()),
                        ],
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),

              // السعر الحالي (عرض فقط)
              ValueListenableBuilder<String>(
                valueListenable: priceTypeController,
                builder: (context, priceType, _) {
                  final currentPrice = priceType == 'Premium'
                      ? (product?['SuggestedSalePrice'] ?? 0)
                      : (priceType == 'Standard'
                          ? (product?['SuggestedSalePriceCClass'] ?? 0)
                          : (product?['SuggestedSalePriceElite'] ?? 0));
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.inputFill(_isDark),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('السعر الحالي:', style: TextStyle(color: _secondaryColor)),
                        AmountText(
                          value: '${_formatNumber(currentPrice)} ج.م',
                          color: _textColor,
                          weight: FontWeight.bold,
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),

              // السعر المطلوب
              TextFormField(
                controller: requestedPriceController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: TextStyle(color: _textColor),
                decoration: InputDecoration(
                  labelText: 'السعر المطلوب *',
                  labelStyle: TextStyle(color: _secondaryColor),
                  prefixIcon: const Icon(Icons.attach_money, color: AppColors.gold),
                  suffixText: 'ج.م',
                  suffixStyle: TextStyle(color: _secondaryColor),
                  filled: true,
                  fillColor: AppColors.inputFill(_isDark),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.gold),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // السبب
              TextFormField(
                controller: reasonController,
                maxLines: 3,
                style: TextStyle(color: _textColor),
                decoration: InputDecoration(
                  labelText: 'سبب الطلب *',
                  labelStyle: TextStyle(color: _secondaryColor),
                  prefixIcon: const Icon(Icons.note, color: AppColors.gold),
                  filled: true,
                  fillColor: AppColors.inputFill(_isDark),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.gold),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('إلغاء', style: TextStyle(color: _secondaryColor)),
          ),
          ElevatedButton(
            onPressed: () async {
              final requestedPrice = double.tryParse(requestedPriceController.text);
              if (requestedPrice == null || requestedPrice <= 0) {
                _showError('يرجى إدخال سعر صحيح');
                return;
              }
              if (reasonController.text.isEmpty) {
                _showError('يرجى كتابة سبب الطلب');
                return;
              }

              Navigator.pop(context);
              await _submitPriceChangeRequest(
                priceType: priceTypeController.value,
                currentPrice: priceTypeController.value == 'Premium'
                    ? (product?['SuggestedSalePrice'] ?? 0).toDouble()
                    : (priceTypeController.value == 'Standard'
                        ? (product?['SuggestedSalePriceCClass'] ?? 0).toDouble()
                        : (product?['SuggestedSalePriceElite'] ?? 0).toDouble()),
                requestedPrice: requestedPrice,
                reason: reasonController.text,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.gold,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('إرسال الطلب', style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeChip(String label, bool selected, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.2)
              : AppColors.inputFill(_isDark),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected ? color : AppColors.divider(_isDark)),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: selected ? color : _secondaryColor,
              fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submitPriceChangeRequest({
    required String priceType,
    required double currentPrice,
    required double requestedPrice,
    required String reason,
  }) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/api/pricing/products/${widget.productId}/price-request'),
        headers: {...SessionService.instance.authHeaders, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'priceType': priceType,
          'currentPrice': currentPrice,
          'requestedPrice': requestedPrice,
          'reason': reason,
          'requestedBy': widget.username,
          'clientTime': DateTime.now().toIso8601String(),
        }),
      );

      final result = jsonDecode(res.body);
      if (result['success'] == true) {
        _showSuccess('تم إرسال طلب التعديل بنجاح');
      } else {
        _showError(result['message'] ?? 'فشل إرسال الطلب');
      }
    } catch (e) {
      _showError('فشل إرسال الطلب');
    }
  }

   void _showEditSalePriceDialog() {
    final priceTypeController = ValueNotifier<String>('Premium');
    final newPriceController = TextEditingController();
    final reasonController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface(_isDark),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.edit_note, color: AppColors.gold, size: 24),
            const SizedBox(width: 10),
            Text(
              'تعديل سعر البيع',
              style: TextStyle(color: _textColor, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // اختيار نوع الباقة
              ValueListenableBuilder<String>(
                valueListenable: priceTypeController,
                builder: (context, priceType, _) {
                  return Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _buildTypeChip(
                              'ستاندرد',
                              priceType == 'Standard',
                              _infoColor,
                              () => priceTypeController.value = 'Standard',
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _buildTypeChip(
                              'بريميوم',
                              priceType == 'Premium',
                              AppColors.gold,
                              () => priceTypeController.value = 'Premium',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildTypeChip(
                              'إيليت',
                              priceType == 'Elite',
                              (_isDark ? AppColors.goldLight : AppColors.navy),
                              () => priceTypeController.value = 'Elite',
                            ),
                          ),
                          const Expanded(child: SizedBox()),
                        ],
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),

              // السعر الحالي
              ValueListenableBuilder<String>(
                valueListenable: priceTypeController,
                builder: (context, priceType, _) {
                  final currentPrice = priceType == 'Premium'
                      ? (product?['SuggestedSalePrice'] ?? 0)
                      : (priceType == 'Standard'
                          ? (product?['SuggestedSalePriceCClass'] ?? 0)
                          : (product?['SuggestedSalePriceElite'] ?? 0));
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.inputFill(_isDark),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('السعر الحالي:', style: TextStyle(color: _secondaryColor)),
                        AmountText(
                          value: '${_formatNumber(currentPrice)} ج.م',
                          color: _textColor,
                          weight: FontWeight.bold,
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),

              // السعر الجديد
              TextFormField(
                controller: newPriceController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: TextStyle(color: _textColor),
                decoration: InputDecoration(
                  labelText: 'السعر الجديد *',
                  labelStyle: TextStyle(color: _secondaryColor),
                  prefixIcon: const Icon(Icons.attach_money, color: AppColors.gold),
                  suffixText: 'ج.م',
                  filled: true,
                  fillColor: AppColors.inputFill(_isDark),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.gold),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // السبب
              TextFormField(
                controller: reasonController,
                maxLines: 2,
                style: TextStyle(color: _textColor),
                decoration: InputDecoration(
                  labelText: 'سبب التعديل (اختياري)',
                  labelStyle: TextStyle(color: _secondaryColor),
                  prefixIcon: const Icon(Icons.note, color: AppColors.gold),
                  filled: true,
                  fillColor: AppColors.inputFill(_isDark),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.gold),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('إلغاء', style: TextStyle(color: _secondaryColor)),
          ),
          ElevatedButton(
            onPressed: () async {
              final newPrice = double.tryParse(newPriceController.text);
              if (newPrice == null || newPrice <= 0) {
                _showError('يرجى إدخال سعر صحيح');
                return;
              }

              Navigator.pop(context);
              await _updateSalePriceDirectly(
                priceType: priceTypeController.value,
                newPrice: newPrice,
                reason: reasonController.text,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.gold,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('تحديث السعر', style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _updateSalePriceDirectly({
    required String priceType,
    required double newPrice,
    required String reason,
  }) async {
    try {
      final res = await http.put(
        Uri.parse('$baseUrl/api/pricing/products/${widget.productId}/sale-price'),
        headers: {...SessionService.instance.authHeaders, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'priceType': priceType,
          'newSalePrice': newPrice,
          'changedBy': widget.username,
          'reason': reason.isNotEmpty ? reason : 'تعديل مباشر',
          'clientTime': DateTime.now().toIso8601String(),
        }),
      );

      final result = jsonDecode(res.body);
      if (result['success'] == true) {
        _showSuccess('تم تحديث سعر البيع بنجاح');
        fetchProductDetails(); // إعادة تحميل البيانات
      } else {
        _showError(result['message'] ?? 'فشل تحديث السعر');
      }
    } catch (e) {
      _showError('فشل تحديث السعر');
    }
  }

    Widget _buildPDFSection() {
    return _buildSection(
      'ملف PDF',
      Icons.picture_as_pdf,
      InkWell(
        onTap: () {
          final pdfUrl = '$baseUrl/api/products/${widget.productId}/pdf';
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => PdfViewerScreen(
                url: pdfUrl, // ✅ الرابط
                title: 'كتالوج المنتج', // ✅ العنوان
              ),
            ),
          );
        },
        child: Row(
          children: [
            const Icon(Icons.picture_as_pdf,
                color: AppColors.error, size: 36),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ملف PDF مرفق',
                    style: TextStyle(
                      color: _textColor,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'اضغط لفتح الملف',
                    style: TextStyle(color: _secondaryColor, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.open_in_new, color: AppColors.error, size: 22),
          ],
        ),
      ),
    ).animate().fadeIn(delay: 700.ms).slideY(begin: 0.1, end: 0);
  }

    Future<void> _openPdfFile() async { // 👈 سميناها _openPdfFile عشان نضمن الاسم
    final url = '$baseUrl/api/products/${widget.productId}/pdf';
    final uri = Uri.parse(url);

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        throw 'Could not launch $url';
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('فشل فتح ملف الـ PDF')),
        );
      }
    }
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(width: 10),
            Text(message),
          ],
        ),
        backgroundColor: AppColors.success,
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════════════════════════
  // كاروسيل كروت التسعير (يمين/شمال زي كروت الهوم)
  // ═══════════════════════════════════════════════════════

  Widget _buildPackagePriceCard({
    required String title,
    required dynamic cost,
    required dynamic sale,
    required double margin,
    required Color color,
  }) {
    final permService = PermissionService();
    final showFull = permService.canSeeFullProductPricing;          // admin / accountmanager
    final costOnly = permService.canSeeCostOnlyProductPricing;      // factory
    final saleOnly = permService.canSeeSaleOnlyProductPricing;      // باقي اليوزرات

    final costText = '${_formatNumber(cost ?? 0)}';
    final saleText = '${_formatNumber(sale ?? 0)}';
    final marginText = '${margin.toStringAsFixed(1)}';

    // القيم اللي تظهر حسب الصلاحية — كلها جنب بعض في صف واحد
    final List<Widget> values = [];

    if (showFull) {
      values.add(_miniValue('التكلفة', costText, _textColor, color));
      values.add(_miniValue('نسبة الربح', marginText, color, color));
      values.add(_miniValue('سعر البيع', saleText, color, color));
    } else if (costOnly) {
      values.add(_miniValue('التكلفة', costText, _textColor, color));
    } else if (saleOnly) {
      values.add(_miniValue('سعر البيع', saleText, color, color));
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              color: color,
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(width: 12),
          Container(width: 1, height: 20, color: color.withValues(alpha: 0.2)),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: values,
            ),
          ),
        ],
      ),
    );
  }

  // قيمة مصغرة داخل كارت السعر
  Widget _miniValue(String label, String value, Color textColor, Color accent) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AmountText(
          value: value,
          color: textColor,
          size: 13,
        ),
        const SizedBox(height: 1),
        Text(
          label,
          style: TextStyle(
            color: _secondaryColor,
            fontSize: 9.5,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoSection() {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.lg,
      color: AppColors.inputFill(_isDark),
      child: Column(
        children: [
          _buildInfoRow(
            Icons.person_outline,
            'العميل',
            product!['CustomerName'] ?? 'منتج عام',
          ),
          _buildDivider(),
          // الرصيد الفعلي من المخزون (StockQuantity) لا الكمية
          // الافتراضية للمنتج QTY — الـ API يرجعه الآن في التفاصيل
          _buildInfoRow(
            Icons.inventory_2_outlined,
            'رصيد المخزون',
            '${_formatNumber(product!['StockQuantity'] ?? 0)} قطعة',
          ),
          _buildDivider(),
          _buildInfoRow(
            Icons.timer_outlined,
            'مدة التصنيع',
            '${product!['Period'] ?? 0} يوم',
          ),
          if (product!['PricingType'] != null) ...[
            _buildDivider(),
            _buildInfoRow(
              Icons.price_change_outlined,
              'نوع التسعير',
              product!['PricingType'],
            ),
          ],
          _buildDivider(),
          _buildInfoRow(
            Icons.language_rounded,
            'التواجد الإلكتروني',
            (product!['IsWebsite'] == true || product!['IsWebsite'] == 1)
                ? 'منشور على الموقع'
                : 'غير منشور',
          ),
        ],
      ),
    ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.1, end: 0);
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon,
              color: _isDark ? AppColors.gold : AppColors.goldDark,
              size: 22),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(color: _secondaryColor, fontSize: 14),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              color: _textColor,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDivider() {
    return Divider(color: AppColors.divider(_isDark), height: 1);
  }

  Widget _buildDescriptionSection() {
    return _buildSection(
      'الوصف',
      Icons.description_outlined,
      Text(
        product!['ProductDescription'],
        style: TextStyle(color: _textColor, fontSize: 14, height: 1.6),
      ),
    ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.1, end: 0);
  }

  Widget _buildManufacturingSection() {
    return _buildSection(
      'وصف التصنيع',
      Icons.precision_manufacturing_outlined,
      Text(
        product!['ManufacturingDescription'],
        style: TextStyle(color: _textColor, fontSize: 14, height: 1.6),
      ),
    ).animate().fadeIn(delay: 500.ms).slideY(begin: 0.1, end: 0);
  }

  // المكونات بنوعي بلازور: قطعة مسجلة هنا أو منتج موجود مرتبط،
  // مع الملاحظة وصور المكون بأنواعها (رسم 2D/تصميم تصنيع/نهائية)
  Widget _buildComponentsSection() {
    const kindLabels = {
      'Drawing': 'رسم 2D',
      'Manufacturing': 'تصميم تصنيع',
      'Final': 'صورة نهائية',
    };
    return _buildSection(
      'المكونات',
      Icons.widgets_outlined,
      Column(
        children: components.map((comp) {
          final map = Map<String, dynamic>.from(comp as Map);
          final isProduct = map['ComponentKind'] == 'Product' ||
              map['LinkedProductId'] != null;
          final displayName = isProduct
              ? (map['LinkedProductName'] ?? map['ComponentName'] ?? '')
              : (map['ComponentName'] ?? '');
          final compImages =
              ((map['images'] as List?) ?? const []).cast<dynamic>();
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.inputFill(_isDark),
              borderRadius: BorderRadius.circular(10),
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
                        color: AppColors.gold.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          '${map['Quantity']}',
                          style: TextStyle(
                            color: _isDark
                                ? AppColors.gold
                                : AppColors.goldDark,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            displayName.toString(),
                            style:
                                TextStyle(color: _textColor, fontSize: 14),
                          ),
                          Text(
                            isProduct ? 'منتج موجود' : 'قطعة في الغرفة',
                            style: TextStyle(
                                color: _secondaryColor, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (map['SpecNote'] != null &&
                    map['SpecNote'].toString().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    map['SpecNote'].toString(),
                    style:
                        TextStyle(color: _secondaryColor, fontSize: 12),
                  ),
                ],
                if (compImages.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: compImages.map((img) {
                      final imgMap = Map<String, dynamic>.from(img as Map);
                      final path = imgMap['imagePath']?.toString() ?? '';
                      final url = path.startsWith('http')
                          ? path
                          : '$baseUrl/${path.replaceAll('\\', '/')}';
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.network(
                              url,
                              width: 56,
                              height: 56,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                width: 56,
                                height: 56,
                                color: AppColors.surface(_isDark),
                                child: Icon(Icons.broken_image_outlined,
                                    size: 18, color: _secondaryColor),
                              ),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            kindLabels[imgMap['kind']] ?? 'صورة',
                            style: TextStyle(
                                color: _secondaryColor, fontSize: 9.5),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          );
        }).toList(),
      ),
    ).animate().fadeIn(delay: 600.ms).slideY(begin: 0.1, end: 0);
  }

  Widget _buildSection(String title, IconData icon, Widget content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon,
                color: _isDark ? AppColors.gold : AppColors.goldDark,
                size: 22),
            const SizedBox(width: 8),
            Text(
              title,
              style: TextStyle(
                color: _textColor,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        content,
      ],
    );
  }

  String _formatNumber(dynamic number) {
    if (number == null) return '0';
    return number.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (Match m) => '${m[1]},',
    );
  }
}

class _PricingCarousel extends StatefulWidget {
  final dynamic costStandard, saleStandard;
  final double marginStandard;
  final dynamic costPremium, salePremium;
  final double marginPremium;
  final dynamic costElite, saleElite;
  final double marginElite;
  final bool hasElite;

  const _PricingCarousel({
    required this.costStandard,
    required this.saleStandard,
    required this.marginStandard,
    required this.costPremium,
    required this.salePremium,
    required this.marginPremium,
    required this.costElite,
    required this.saleElite,
    required this.marginElite,
    required this.hasElite,
  });

  @override
  State<_PricingCarousel> createState() => _PricingCarouselState();
}

class _PricingCarouselState extends State<_PricingCarousel> {
  final PageController _controller = PageController(viewportFraction: 0.92);
  int _currentPage = 0;

  // ألوان الهوية بالوضع الحالي داخل هذا الودجت المستقل
  bool get _isDark => ThemeService().isDarkMode;
  Color get _infoColor => _isDark ? AppColors.infoLight : AppColors.info;
  Color get _textColor => AppColors.text(_isDark);
  Color get _secondaryColor => AppColors.textSecondary(_isDark);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int get _count => widget.hasElite ? 3 : 2;

  // تنسيق الأرقام (محلية — لأن _formatNumber في الشاشة الرئيسية)
  String _fmt(dynamic number) {
    if (number == null) return '0';
    // تحويل لأرقام نظيفة (من غير .0 زائدة)
    double d;
    if (number is num) {
      d = number.toDouble();
    } else {
      d = double.tryParse(number.toString()) ?? 0;
    }
    final rounded = d == d.roundToDouble() ? d.toInt() : d;
    final s = rounded.toString();
    return s.replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => m.group(1)! + ',',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 210,
          child: PageView.builder(
            controller: _controller,
            itemCount: _count,
            onPageChanged: (i) => setState(() => _currentPage = i),
            itemBuilder: (context, i) {
              final Widget card;
              if (i == 0) {
                card = _buildCarouselCard(
                  title: 'ستاندرد',
                  cost: widget.costStandard,
                  sale: widget.saleStandard,
                  margin: widget.marginStandard,
                  color: _infoColor,
                );
              } else if (i == 1) {
                card = _buildCarouselCard(
                  title: 'بريميوم',
                  cost: widget.costPremium,
                  sale: widget.salePremium,
                  margin: widget.marginPremium,
                  color: _isDark ? AppColors.gold : AppColors.goldDark,
                );
              } else {
                card = _buildCarouselCard(
                  title: 'إيليت',
                  cost: widget.costElite,
                  sale: widget.saleElite,
                  margin: widget.marginElite,
                  color: (_isDark ? AppColors.goldLight : AppColors.navy),
                );
              }
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: card,
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        // نقاط التنقل
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < _count; i++)
              GestureDetector(
                onTap: () => _controller.animateToPage(
                  i,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _currentPage ? 22 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: i == _currentPage
                        ? (_isDark ? AppColors.gold : AppColors.goldDark)
                        : AppColors.textHint(_isDark),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  // كارت داخل الكاروسيل — بنفس محتوى كارت السعر الرفيع
  Widget _buildCarouselCard({
    required String title,
    required dynamic cost,
    required dynamic sale,
    required double margin,
    required Color color,
  }) {
    final permService = PermissionService();
    final showFull = permService.canSeeFullProductPricing;
    final costOnly = permService.canSeeCostOnlyProductPricing;
    // «البيع فقط» هو الفرع الافتراضي الباقي: القيمة الرئيسة هي
    // البيع وبلا أي صف فرعي (لا تكلفة ولا نسبة مشتقة منها)

    final costText = _fmt(cost ?? 0);
    final saleText = _fmt(sale ?? 0);
    final marginText = '${margin.toStringAsFixed(1)}';

    // قيمة رئيسية كبيرة (حسب الصلاحية)
    String mainValue, mainLabel;
    if (showFull) {
      mainValue = saleText;
      mainLabel = 'سعر البيع';
    } else if (costOnly) {
      mainValue = costText;
      mainLabel = 'سعر التكلفة';
    } else {
      mainValue = saleText;
      mainLabel = 'سعر البيع';
    }

    // الصفوف الفرعية حسب الصلاحية — التكلفة مرة واحدة + النسبة بدون %
    // دور «البيع فقط» لا يرى التكلفة إطلاقًا (كانت تظهر هنا صفرًا
    // لأن الخادم يحذفها) ولا نسبة الربح المشتقة منها — كبطاقة
    // السعر الرفيعة وكبلازور
    final List<Widget> subRows = [];
    if (showFull) {
      subRows.add(_carouselSubRow('التكلفة', costText, _textColor));
      subRows.add(_carouselSubRow('نسبة الربح', marginText, color));
    } else if (costOnly) {
      subRows.add(_carouselSubRow('نسبة الربح', marginText, color));
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // رأس الباقة: أيقونة + الاسم
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  title == 'ستاندرد'
                      ? Icons.view_agenda_outlined
                      : (title == 'بريميوم'
                          ? Icons.star_rounded
                          : Icons.workspace_premium_rounded),
                  color: color,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),
          Container(height: 1, color: color.withValues(alpha: 0.15)),
          const SizedBox(height: 10),

          // السعر الرئيسي — كبير وواضح
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                mainLabel + ':',
                style: TextStyle(
                  color: _secondaryColor,
                  fontSize: 12,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AmountText(
                  value: '$mainValue ج.م',
                  color: color,
                  size: 24,
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // التفاصيل الفرعية
          ...subRows,
        ],
      ),
    );
  }

  // صف فرعي داخل الكارت
  Widget _carouselSubRow(String label, String value, Color textColor) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: _secondaryColor,
              fontSize: 12,
            ),
          ),
          AmountText(
            value: label.contains('نسبة') ? '$value%' : '$value ج.م',
            color: textColor,
            size: 14,
            weight: FontWeight.w800,
          ),
        ],
      ),
    );
  }

}
