import 'dart:async';

import '../widgets/app_snackbar.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';
import '../core/network/api_client.dart';
import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../services/permission_service.dart';
import '../services/quotation_service.dart';
import 'add_opportunity_screen.dart';
import 'general_tasks_screen.dart';
import 'opportunity_details_screen.dart';
import '../widgets/design_kit.dart';
import '../services/theme_service.dart';

class QuotationFormScreen extends StatefulWidget {
  final int userId;
  final String username;
  final int? quotationId;

  const QuotationFormScreen({
    super.key,
    required this.userId,
    required this.username,
    this.quotationId,
  });

  @override
  State<QuotationFormScreen> createState() => _QuotationFormScreenState();
}

class _QuotationFormScreenState extends State<QuotationFormScreen> {
  final QuotationService _service = QuotationService();
  final TextEditingController _partySearchController = TextEditingController();
  final TextEditingController _productSearchController =
      TextEditingController();
  final TextEditingController _discountController = TextEditingController(
    text: '0',
  );
  final TextEditingController _discountPercentController =
      TextEditingController(text: '0');
  final TextEditingController _notesController = TextEditingController();
  final List<_QuotationItem> _items = <_QuotationItem>[];

  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _referenceNumber;
  int? _partyId;
  String? _partyName;
  String? _partyPhone;
  int? _warehouseId;
  int? _opportunityId;
  DateTime _quotationDate = DateUtils.dateOnly(DateTime.now());
  DateTime? _validUntil = DateUtils.dateOnly(DateTime.now())
      .add(const Duration(days: 15));
  String _status = 'Draft';
  Map<String, dynamic> _capabilities = <String, dynamic>{};
  int? _empId;
  String? _empName;
  String _pricingType = 'Premium';
  double? _commercialPercent;
  int? _invoiceId;
  String? _invoiceReference;
  String? _acceptedBy;
  DateTime? _acceptedAt;
  String? _rejectedBy;
  DateTime? _rejectedAt;
  String? _rejectionReason;
  String? _designEngineerName;
  String? _executionEngineerName;
  Map<String, dynamic> _opportunitySummary = <String, dynamic>{};
  String _discountMode = 'amount';
  bool _locked = false;
  bool _busyAction = false;
  bool _programmaticPriceChange = false;
  List<Map<String, dynamic>> _warehouses = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _opportunities = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _products = <Map<String, dynamic>>[];

  bool get _isEdit => widget.quotationId != null && widget.quotationId! > 0;
  bool get _isDark => ThemeService().isDarkMode;
  bool get _largeFont => MediaQuery.textScalerOf(context).scale(10) > 12;
  Color get _cardColor => AppColors.card(_isDark);
  Color get _textColor => AppColors.text(_isDark);
  Color get _secondaryTextColor => AppColors.textSecondary(_isDark);

  double get _total => _items.fold<double>(
    0,
    (double sum, _QuotationItem item) => sum + item.total,
  );

  // الخصم المكتوب (قيمة أو نسبة) مقابل الفعلي بعد تقريب الخادم
  // لأقرب 100 (نصف إلى زوجي كما في بلازور) — يظهر الاثنان معًا.
  double get _discountWritten {
    if (_discountMode == 'percent') {
      final percent =
          double.tryParse(
            _discountPercentController.text.replaceAll(',', ''),
          ) ??
          0;
      return (_total * percent / 100).clamp(0, _total).toDouble();
    }
    final value =
        double.tryParse(_discountController.text.replaceAll(',', '')) ?? 0;
    return value.clamp(0, _total).toDouble();
  }

  static double _roundDiscount100(double amount) {
    final cents = (amount.clamp(0, double.infinity) * 100).round();
    final whole = cents ~/ 10000;
    final remainder = cents - whole * 10000;
    var units = whole;
    if (remainder * 2 > 10000 || (remainder * 2 == 10000 && whole % 2 == 1)) {
      units = whole + 1;
    }
    return (units * 100).toDouble();
  }

  double get _discount =>
      _roundDiscount100(_discountWritten).clamp(0, _total).toDouble();

  double get _grand =>
      (_total - _discount).clamp(0, double.infinity).toDouble();

  double get _baseTotal => _items.fold<double>(
    0,
    (double sum, _QuotationItem item) => sum + item.quantity * item.basePrice,
  );
  double get _totalCost => _items.fold<double>(
    0,
    (double sum, _QuotationItem item) => sum + item.quantity * item.unitCost,
  );
  double get _profit => _grand - _totalCost;

  bool _can(String key) => _capabilities[key] == true;
  bool get _converted => _invoiceId != null || _status == 'Converted';
  bool get _masked => _isEdit && _can('isCostOnlyViewer');
  bool get _readOnly => _isEdit && (_converted || !_can('canEdit'));
  bool get _editable => !_readOnly && !_locked && !_masked;
  bool get _canViewCost => _can('canViewCost');
  bool get _canEditCost => _can('canEditCost');
  bool get _canViewProfit => _can('canViewProfit');
  bool get _canCommercial => _can('canCommercialPricing');
  bool get _unlimitedDiscount =>
      _capabilities['discountAuthorityRole'] == 'unlimited';
  bool get _isSalesManager =>
      _capabilities['discountAuthorityRole'] == 'salesManager';

  double get _allowedDiscount {
    final increase = (_total - _baseTotal).clamp(0, double.infinity);
    if (_unlimitedDiscount) return _total;
    if (_isSalesManager) {
      final cap = increase + _baseTotal * 0.10;
      return cap.clamp(0, _total).toDouble();
    }
    return increase.toDouble();
  }

  String get _discountAuthorityText {
    if (_unlimitedDiscount) {
      return 'صلاحيتك: خصم بلا حد عملي حتى إجمالي العرض (أدمن/مدير حسابات).';
    }
    if (_isSalesManager) {
      return 'حد خصم مدير المبيعات: الزيادة فوق السعر الأساسي + ١٠٪ من الأساسي = ${_money(_allowedDiscount)} ج.';
    }
    return 'حد خصم البائع: الزيادة فوق السعر الأساسي فقط = ${_money(_allowedDiscount)} ج. فوقه يحتاج طلب خصم.';
  }

  static String _safeInitial(String? text, [String fallback = 'ع']) {
    final clean = (text ?? '').trim();
    if (clean.isEmpty) return fallback;
    return clean.substring(0, 1);
  }

  @override
  void initState() {
    super.initState();
    _discountController.addListener(_refreshTotals);
    _discountPercentController.addListener(_refreshTotals);
    _bootstrap();
  }

  @override
  void dispose() {
    _partySearchController.dispose();
    _productSearchController.dispose();
    _discountController
      ..removeListener(_refreshTotals)
      ..dispose();
    _discountPercentController
      ..removeListener(_refreshTotals)
      ..dispose();
    _notesController.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  void _refreshTotals() {
    if (mounted) setState(() {});
  }

  static Map<String, dynamic> _map(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  static int _int(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static double _num(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final futures = <Future<dynamic>>[
        _service.getLookups(),
        if (_isEdit) _service.getQuotation(widget.quotationId!),
      ];
      final results = await Future.wait<dynamic>(futures);
      final lookups = _map(results[0]);
      _warehouses = ((lookups['warehouses'] as List?) ?? const <dynamic>[])
          .map<Map<String, dynamic>>(_map)
          .toList();
      _capabilities = _map(lookups['capabilities']);
      if (_isEdit) _fillQuotation(_map(results[1]));
      if (_partyId != null) await _loadPartyData();
      if (!mounted) return;
      setState(() => _loading = false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  void _fillQuotation(Map<String, dynamic> data) {
    _referenceNumber = '${data['ReferenceNumber'] ?? ''}';
    _partyId = _int(data['PartyID']);
    _partyName = '${data['PartyName'] ?? ''}';
    _partyPhone = '${data['PartyPhone'] ?? ''}';
    _warehouseId = _int(data['WarehouseID']) == 0
        ? null
        : _int(data['WarehouseID']);
    _opportunityId = _int(data['OpportunityID']) == 0
        ? null
        : _int(data['OpportunityID']);
    _quotationDate = DateUtils.dateOnly(
      DateTime.tryParse('${data['QuotationDate'] ?? ''}') ?? DateTime.now(),
    );
    _validUntil = data['ValidUntil'] == null
        ? null
        : DateUtils.dateOnly(
            DateTime.tryParse('${data['ValidUntil']}') ?? DateTime.now(),
          );
    _status = '${data['Status'] ?? 'Draft'}';
    _capabilities = _map(data['capabilities']);
    _empId = _int(data['EmpId']) == 0 ? null : _int(data['EmpId']);
    _empName = '${data['EmpName'] ?? ''}'.trim().isEmpty
        ? null
        : '${data['EmpName']}';
    _pricingType = '${data['PricingType'] ?? data['pricingType'] ?? 'Premium'}';
    if (!<String>[
      'CClass',
      'Premium',
      'Elite',
      'Mixed',
    ].contains(_pricingType)) {
      _pricingType = 'Premium';
    }
    _commercialPercent = data['CommercialPricingPercent'] == null
        ? null
        : _num(data['CommercialPricingPercent']);
    _invoiceId = _int(data['InvoiceID']) == 0 ? null : _int(data['InvoiceID']);
    _invoiceReference = '${data['InvoiceReference'] ?? ''}'.trim().isEmpty
        ? null
        : '${data['InvoiceReference']}';
    _acceptedBy = '${data['AcceptedBy'] ?? ''}'.trim().isEmpty
        ? null
        : '${data['AcceptedBy']}';
    _acceptedAt = DateTime.tryParse('${data['AcceptedAt'] ?? ''}');
    _rejectedBy = '${data['RejectedBy'] ?? ''}'.trim().isEmpty
        ? null
        : '${data['RejectedBy']}';
    _rejectedAt = DateTime.tryParse('${data['RejectedAt'] ?? ''}');
    _rejectionReason = '${data['RejectionReason'] ?? ''}'.trim().isEmpty
        ? null
        : '${data['RejectionReason']}';
    _designEngineerName = '${data['DesignEngineerName'] ?? ''}'.trim().isEmpty
        ? null
        : '${data['DesignEngineerName']}';
    _executionEngineerName =
        '${data['ExecutionEngineerName'] ?? ''}'.trim().isEmpty
        ? null
        : '${data['ExecutionEngineerName']}';
    _opportunitySummary = <String, dynamic>{
      'StageNameAr': data['OpportunityStageNameAr'],
      'ExpectedValue': data['OpportunityExpectedValue'],
      'EmployeeName': data['OpportunityEmployeeName'],
      'InterestedProduct': data['OpportunityInterestedProduct'],
      'NextFollowUpDate': data['OpportunityNextFollowUpDate'],
    };
    _discountMode = 'amount';
    _discountController.text = '${_num(data['DiscountAmount'])}';
    _notesController.text = '${data['Notes'] ?? ''}';
    for (final raw in (data['details'] as List?) ?? const <dynamic>[]) {
      final detail = _map(raw);
      _items.add(
        _QuotationItem(
          quotationDetailId: _int(detail['QuotationDetailID']),
          productId: _int(detail['ProductID']),
          productName: '${detail['ProductName'] ?? ''}',
          productDescription: '${detail['ProductDescription'] ?? ''}',
          pricingTier: '${detail['PricingTier'] ?? 'Premium'}',
          selectedAlternativeId: _int(detail['SelectedAlternativeID']) == 0
              ? null
              : _int(detail['SelectedAlternativeID']),
          selectedAlternativeName: '${detail['AlternativeName'] ?? ''}',
          quantity: _num(detail['Quantity']),
          unitPrice: _num(detail['UnitPrice']),
          originalUnitPrice: _num(detail['UnitPrice']),
          originalPricingTier: '${detail['PricingTier'] ?? 'Premium'}',
          originalAlternativeId: _int(detail['SelectedAlternativeID']) == 0
              ? null
              : _int(detail['SelectedAlternativeID']),
          unitCost: _num(detail['UnitCost']),
          basePrices: _detailBasePrices(detail),
          periodDays: _int(detail['AlternativePeriod'] ?? detail['Period']),
          notes: _stripTier('${detail['Notes'] ?? ''}'),
          onChanged: _refreshTotals,
          onPriceEdited: _onManualPriceEdited,
        ),
      );
    }
  }

  static Map<String, double> _detailBasePrices(Map<String, dynamic> detail) {
    if (_int(detail['SelectedAlternativeID']) > 0) {
      return <String, double>{
        'CClass': _num(detail['AlternativeSalePriceCClass']),
        'Premium': _num(detail['AlternativeSalePricePremium']),
        'Elite': _num(detail['AlternativeSalePriceElite']),
      };
    }
    return <String, double>{
      'CClass': _num(detail['SuggestedSalePriceCClass']),
      'Premium': _num(detail['SuggestedSalePrice']),
      'Elite': _num(detail['SuggestedSalePriceElite']),
    };
  }

  // تعديل سعر يدويًا يُسقط نسبة التسعير التجاري من الملخص فورًا
  // (والخادم يمسحها عند الحفظ) حتى لا تصف أسعارًا لم تعد ناتجة عنها.
  void _onManualPriceEdited() {
    if (_programmaticPriceChange || _commercialPercent == null) return;
    if (mounted) setState(() => _commercialPercent = null);
  }

  void _setItemPrice(_QuotationItem item, double price) {
    _programmaticPriceChange = true;
    item.priceController.text = '$price';
    _programmaticPriceChange = false;
  }

  Future<void> _reloadQuotation() async {
    if (!_isEdit) return;
    final data = await _service.getQuotation(widget.quotationId!);
    if (!mounted) return;
    final stale = List<_QuotationItem>.from(_items);
    setState(() {
      _items.clear();
      _fillQuotation(data);
    });
    for (final item in stale) {
      item.dispose();
    }
    await _loadPartyData();
  }

  String _stripTier(String notes) {
    if (!notes.startsWith('[') || !notes.contains(']')) return notes;
    return notes.substring(notes.indexOf(']') + 1).trim();
  }

  Future<void> _loadPartyData() async {
    if (_partyId == null) return;
    try {
      final lookups = await _service.getLookups(partyId: _partyId);
      if (!mounted) return;
      final opportunities =
          ((lookups['opportunities'] as List?) ?? const <dynamic>[])
              .map<Map<String, dynamic>>(_map)
              .toList();
      if (!mounted) return;
      setState(() {
        _opportunities = opportunities;
      });
      await _loadProducts();
    } catch (_) {
      if (!mounted) return;
    }
  }

  Future<void> _loadProducts({
    String search = '',
    String source = 'all',
  }) async {
    if (_partyId == null) return;
    final rows = await _service.getProducts(
      partyId: _partyId!,
      warehouseId: _warehouseId,
      search: search,
      source: source,
    );
    if (!mounted) return;
    setState(() {
      _products = rows.map<Map<String, dynamic>>(_map).toList();
    });
  }

  // ===========================================================================
  // 🚀 النوافذ الذكية المنبثقة (محمية 100% ضد الشاشة الحمراء)
  // ===========================================================================

  Future<void> _selectParty() async {
    final chosen = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) => _QuotationPartySearchSheet(
        isDark: _isDark,
        onSearch: (String q) async {
          final data = await _service.getLookups(search: q.trim());
          return ((data['parties'] as List?) ?? const <dynamic>[])
              .map<Map<String, dynamic>>(_map)
              .toList();
        },
      ),
    );

    if (chosen == null || !mounted) return;

    final staleItems = List<_QuotationItem>.from(_items);
    setState(() {
      _partyId = _int(chosen['PartyID']);
      _partyName = '${chosen['PartyName'] ?? ''}';
      _partyPhone = '${chosen['Phone'] ?? ''}';
      _opportunityId = null;
      _items.clear();
      _opportunities = <Map<String, dynamic>>[];
      _products = <Map<String, dynamic>>[];
    });
    for (final item in staleItems) {
      item.dispose();
    }
    await _loadPartyData();
  }

  Future<void> _pickProduct() async {
    if (_partyId == null) {
      _message('اختر العميل أولاً لعرض المنتجات المتاحة', error: true);
      return;
    }
    await _loadProducts();
    if (!mounted) return;

    final product = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) => _QuotationProductPickerSheet(
        isDark: _isDark,
        initialProducts: _products,
        onSearch: (String q, String source) async {
          final rows = await _service.getProducts(
            partyId: _partyId!,
            warehouseId: _warehouseId,
            search: q.trim(),
            source: source,
          );
          return rows.map<Map<String, dynamic>>(_map).toList();
        },
      ),
    );

    if (product != null && mounted) {
      await _configureProduct(product);
    }
  }

  Future<void> _configureProduct(
    Map<String, dynamic> product, {
    _QuotationItem? existing,
  }) async {
    final rawAlternatives = await _service.getAlternatives(
      _int(product['ProductID']),
    );
    if (!mounted) return;

    final alternatives = rawAlternatives
        .map<Map<String, dynamic>>(_map)
        .toList();

    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) => _ConfigureProductSheet(
        isDark: _isDark,
        product: product,
        alternatives: alternatives,
        existing: existing,
        onValidationError: (String msg) => _message(msg, error: true),
      ),
    );

    if (result != null && mounted) {
      final tier = result['tier'] as String;
      final alternativeId = result['alternativeId'] as int?;
      final selectedAlternative =
          result['selectedAlternative'] as Map<String, dynamic>?;
      final quantity = result['quantity'] as double;
      final price = result['price'] as double;
      final notes = result['notes'] as String;

      final basePrices = selectedAlternative != null
          ? <String, double>{
              'CClass': _num(selectedAlternative['SuggestedSalePriceCClass']),
              'Premium': _num(selectedAlternative['SuggestedSalePricePremium']),
              'Elite': _num(selectedAlternative['SuggestedSalePriceElite']),
            }
          : <String, double>{
              'CClass': _num(product['SuggestedSalePriceCClass']),
              'Premium': _num(product['SuggestedSalePrice']),
              'Elite': _num(product['SuggestedSalePriceElite']),
            };
      final periodDays = _int(
        selectedAlternative?['Period'] ?? product['Period'],
      );
      if (existing == null) {
        final item = _QuotationItem(
          productId: _int(product['ProductID']),
          productName: '${product['ProductName'] ?? ''}',
          productDescription:
              selectedAlternative?['SpecificationSummary']?.toString() ??
              '${product['ProductDescription'] ?? ''}',
          pricingTier: tier,
          selectedAlternativeId: alternativeId,
          selectedAlternativeName:
              selectedAlternative?['AlternativeName']?.toString() ?? '',
          quantity: quantity,
          unitPrice: price,
          basePrices: basePrices,
          periodDays: periodDays,
          isCustomerSpecific:
              product['IsCustomerSpecific'] == 1 || product['Customer'] != null,
          notes: notes,
          onChanged: _refreshTotals,
          onPriceEdited: _onManualPriceEdited,
        );
        setState(() => _items.add(item));
      } else {
        setState(() {
          existing
            ..pricingTier = tier
            ..selectedAlternativeId = alternativeId
            ..selectedAlternativeName =
                selectedAlternative?['AlternativeName']?.toString() ?? ''
            ..productDescription =
                selectedAlternative?['SpecificationSummary']?.toString() ??
                '${product['ProductDescription'] ?? existing.productDescription}'
            ..basePrices = basePrices
            ..periodDays = periodDays
            ..notes = notes
            ..quantityController.text = '$quantity';
          _setItemPrice(existing, price);
        });
      }
      _onManualPriceEdited();
    }
  }

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_partyId == null) {
      _message('اختر العميل أولاً', error: true);
      return;
    }
    if (_items.isEmpty) {
      _message('أضف صنفاً واحداً على الأقل لعرض السعر', error: true);
      return;
    }
    if (_validUntil != null && _validUntil!.isBefore(_quotationDate)) {
      _message('تاريخ الصلاحية يجب أن يكون بعد تاريخ العرض', error: true);
      return;
    }
    for (final item in _items) {
      if (item.selectedAlternativeId != null && item.basePrice <= 0) {
        _message(
          'البديل «${item.selectedAlternativeName}» للمنتج «${item.productName}» ليس له سعر بيع لباقة ${_tierLabel(item.pricingTier)} — حدّد سعر بيع البديل أولًا أو اختر باقة/بديلًا آخر',
          error: true,
        );
        return;
      }
      if (!_unlimitedDiscount &&
          item.basePrice > 0 &&
          item.unitPrice < item.basePrice &&
          !item.isUnchangedExistingBelowBase) {
        _message(
          'سعر «${item.productName}» (${_money(item.unitPrice)} ج) أقل من حد السعر الأساسي لباقته (${_money(item.basePrice)} ج) — النزول تحت الأساسي للأدمن ومدير الحسابات فقط، والسطر القائم تحت الأساسي يبقى بسعره دون تخفيض',
          error: true,
        );
        return;
      }
    }
    if (_discount > _allowedDiscount + 0.001) {
      _message(
        'الخصم الفعلي (${_money(_discount)} ج) فوق حد صلاحيتك (${_money(_allowedDiscount)} ج). ${_can('canRequestDiscount') ? 'أرسل طلب خصم من ملخص العرض.' : ''}',
        error: true,
      );
      return;
    }

    setState(() => _saving = true);
    final body = <String, dynamic>{
      'quotationDate': _quotationDate.toIso8601String(),
      'validUntil': _validUntil?.toIso8601String(),
      'partyId': _partyId,
      'warehouseId': _warehouseId,
      'opportunityId': _opportunityId,
      'employeeId': _empId,
      'pricingType': _pricingType,
      'discountAmount': _discount,
      'notes': _notesController.text.trim(),
      'status': _status,
      'items': _items.map((item) => item.toJson()).toList(),
    };
    try {
      final result = _isEdit
          ? await _service.update(widget.quotationId!, body)
          : await _service.create(body);
      if (!mounted) return;
      _message('${result['message'] ?? 'تم حفظ عرض السعر بنجاح'}');
      Navigator.pop(context, true);
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.code == 'DISCOUNT_APPROVAL_REQUIRED' && _isEdit) {
        _message(
          '${error.message}\nيمكنك إرسال طلب خصم من تفاصيل العرض.',
          error: true,
        );
      } else {
        _message(error.message, error: true);
      }
    } catch (error) {
      if (mounted) _message('تعذر الحفظ: $error', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ===========================================================================
  // إجراءات شاشة التعديل: وضع التسعير، الزيادة، الخصم، التكلفة،
  // الفرصة، الإرسال، ورد العميل — بنفس مكونات الشاشة وألوانها.
  // ===========================================================================

  void _changePricingType(String mode) {
    if (!_editable || mode == _pricingType) return;
    if (mode == 'Mixed') {
      setState(() => _pricingType = 'Mixed');
      _message('الوضع المختلط: تبقى باقة كل بند كما هي');
      return;
    }
    final missing = _items
        .where((_QuotationItem item) => (item.basePrices[mode] ?? 0) <= 0)
        .toList();
    if (missing.isNotEmpty) {
      _message(
        'لا يمكن التحويل لباقة ${_tierLabel(mode)}: لا سعر لها في ${missing.map((_QuotationItem i) => '«${i.productName}»').join('، ')} — يبقى الوضع كما هو',
        error: true,
      );
      return;
    }
    setState(() {
      _pricingType = mode;
      for (final item in _items) {
        item.pricingTier = mode;
        _setItemPrice(item, item.basePrices[mode]!);
      }
    });
    _onManualPriceEdited();
    _message('تم تحويل كل البنود لباقة ${_tierLabel(mode)} بأسعارها الأساسية');
  }

  Future<double?> _percentDialog({
    required String title,
    required String hint,
    String? preview,
  }) async {
    final controller = TextEditingController();
    final result = await showDialog<double>(
      context: context,
      builder: (BuildContext dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(title, style: TextStyle(fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: _modernInputDecoration(hint, Icons.percent_rounded),
              ),
              if (preview != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  preview,
                  style: TextStyle(fontSize: 12, color: _secondaryTextColor),
                ),
              ],
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                final value = double.tryParse(
                  controller.text.replaceAll(',', ''),
                );
                if (value == null || value <= 0) {
                  _message('أدخل نسبة أكبر من صفر', error: true);
                  return;
                }
                Navigator.pop(dialogContext, value);
              },
              child: const Text('تطبيق'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _increaseAllPrices() async {
    if (!_editable || _items.isEmpty) return;
    final percent = await _percentDialog(
      title: 'زيادة كل المنتجات بنسبة',
      hint: 'نسبة الزيادة على السعر الحالي %',
      preview:
          'تُطبق على سعر كل بند الحالي داخل العرض (${_items.length} بند، إجمالي ${_money(_total)} ج).',
    );
    if (percent == null || !mounted) return;
    setState(() {
      for (final item in _items) {
        _setItemPrice(
          item,
          double.parse(
            (item.unitPrice * (1 + percent / 100)).toStringAsFixed(2),
          ),
        );
      }
    });
    _onManualPriceEdited();
    _message('تمت زيادة كل المنتجات بنسبة $percent% على أسعارها الحالية');
  }

  Future<void> _increaseItemPrice(_QuotationItem item) async {
    if (!_editable) return;
    final percent = await _percentDialog(
      title: 'زيادة سعر «${item.productName}»',
      hint: 'نسبة الزيادة على السعر الحالي %',
      preview: 'السعر الحالي داخل العرض: ${_money(item.unitPrice)} ج.',
    );
    if (percent == null || !mounted) return;
    setState(() {
      _setItemPrice(
        item,
        double.parse((item.unitPrice * (1 + percent / 100)).toStringAsFixed(2)),
      );
    });
    _onManualPriceEdited();
    _message('تمت زيادة سعر «${item.productName}» بنسبة $percent%');
  }

  Future<void> _commercialPricingDialog() async {
    if (!_canCommercial || !_isEdit || _converted || _busyAction) return;
    final controller = TextEditingController(
      text: _commercialPercent?.toString() ?? '',
    );
    final percent = await showDialog<double>(
      context: context,
      builder: (BuildContext dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Text(
                'التسعير التجاري',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'سعر كل منتج = تكلفة باقته + النسبة، مقربًا لأقرب 100، والإجمالي مقرب لأقرب 100 مع بيان فرق التقريب والخصم المتفق عليه ثابت. النسبة للأدمن ومدير الحسابات فقط ولا تظهر للمبيعات ولا في الطباعة.',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final preset in <int>[10, 15, 20, 25, 30, 35])
                        ChoiceChip(
                          label: Text('$preset%'),
                          selected: controller.text == '$preset',
                          selectedColor: AppColors.gold.withValues(alpha: 0.35),
                          onSelected: (_) =>
                              setDialogState(() => controller.text = '$preset'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: _modernInputDecoration(
                      'نسبة يدوية حتى 999.99%',
                      Icons.percent_rounded,
                    ),
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    final value = double.tryParse(
                      controller.text.replaceAll(',', '.'),
                    );
                    if (value == null || value <= 0 || value > 999.99) {
                      _message(
                        'نسبة التسعير التجاري أكبر من صفر وحتى 999.99% (الجاهزة حتى 35%)',
                        error: true,
                      );
                      return;
                    }
                    Navigator.pop(dialogContext, value);
                  },
                  child: const Text('تطبيق التسعير'),
                ),
              ],
            );
          },
        ),
      ),
    );
    controller.dispose();
    if (percent == null || !mounted) return;
    setState(() => _busyAction = true);
    try {
      final result = await _service.applyCommercialPricing(
        id: widget.quotationId!,
        percent: percent,
      );
      await _reloadQuotation();
      if (mounted) {
        _message('${result['message'] ?? 'تم تطبيق التسعير التجاري'}');
      }
    } on ApiException catch (error) {
      _message(error.message, error: true);
    } catch (error) {
      _message('تعذر التسعير التجاري: $error', error: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _requestDiscountDialog() async {
    if (!_can('canRequestDiscount') || !_isEdit || _converted) return;
    var mode = _discountMode;
    final valueController = TextEditingController(
      text: mode == 'percent'
          ? _discountPercentController.text
          : _discountController.text,
    );
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Text(
                'طلب خصم',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'حد صلاحيتك ${_money(_allowedDiscount)} ج من إجمالي ${_money(_total)} ج. الطلب يُرسل لمدير المبيعات ومدير الحسابات والأدمن.',
                      style: TextStyle(
                        fontSize: 12,
                        color: _secondaryTextColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<String>(
                      segments: const <ButtonSegment<String>>[
                        ButtonSegment<String>(
                          value: 'percent',
                          label: Text('نسبة %'),
                        ),
                        ButtonSegment<String>(
                          value: 'amount',
                          label: Text('قيمة ج.م'),
                        ),
                      ],
                      selected: <String>{mode},
                      onSelectionChanged: (Set<String> value) =>
                          setDialogState(() => mode = value.first),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: valueController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      decoration: _modernInputDecoration(
                        mode == 'percent'
                            ? 'نسبة الخصم المطلوبة %'
                            : 'قيمة الخصم المطلوبة ج.م',
                        Icons.discount_rounded,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: reasonController,
                      maxLines: 3,
                      decoration: _modernInputDecoration(
                        'سبب طلب الخصم *',
                        Icons.notes_rounded,
                      ),
                    ),
                  ],
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    final value = double.tryParse(
                      valueController.text.replaceAll(',', ''),
                    );
                    if (value == null || value <= 0) {
                      _message('حدّد الخصم المطلوب أكبر من صفر', error: true);
                      return;
                    }
                    if (reasonController.text.trim().isEmpty) {
                      _message('سبب طلب الخصم إلزامي', error: true);
                      return;
                    }
                    final amount = mode == 'percent'
                        ? _total * value / 100
                        : value;
                    if (amount <= _allowedDiscount + 0.001) {
                      _message(
                        'الخصم المطلوب داخل حد صلاحيتك (${_money(_allowedDiscount)} ج) — طبّقه مباشرة عند الحفظ دون طلب',
                        error: true,
                      );
                      return;
                    }
                    Navigator.pop(dialogContext, true);
                  },
                  child: const Text('إرسال الطلب'),
                ),
              ],
            );
          },
        ),
      ),
    );
    if (confirmed != true || !mounted) {
      valueController.dispose();
      reasonController.dispose();
      return;
    }
    final value = double.tryParse(valueController.text.replaceAll(',', ''));
    final reason = reasonController.text.trim();
    valueController.dispose();
    reasonController.dispose();
    setState(() => _busyAction = true);
    try {
      final result = await _service.requestDiscount(
        id: widget.quotationId!,
        discountAmount: mode == 'amount' ? value : null,
        discountPercent: mode == 'percent' ? value : null,
        reason: reason,
      );
      _message('${result['message'] ?? 'تم إرسال طلب الخصم'}');
    } on ApiException catch (error) {
      _message(error.message, error: true);
    } catch (error) {
      _message('تعذر إرسال طلب الخصم: $error', error: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _saveCosts() async {
    if (!_canEditCost || !_isEdit || _busyAction) return;
    final updates = <Map<String, dynamic>>[
      for (final item in _items)
        if (item.quotationDetailId > 0 && item.unitCost > 0)
          <String, dynamic>{
            'quotationDetailId': item.quotationDetailId,
            'unitCost': item.unitCost,
          },
    ];
    if (updates.isEmpty) {
      _message('أدخل تكلفة أكبر من صفر لبند واحد على الأقل', error: true);
      return;
    }
    setState(() => _busyAction = true);
    try {
      final result = await _service.saveCosts(
        id: widget.quotationId!,
        updates: updates,
      );
      await _reloadQuotation();
      if (mounted) _message('${result['message'] ?? 'تم حفظ التكلفة'}');
    } on ApiException catch (error) {
      _message(error.message, error: true);
    } catch (error) {
      _message('تعذر حفظ التكلفة: $error', error: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _createOpportunity() async {
    if (_partyId == null) {
      _message('اختر العميل أولًا لإنشاء فرصة له', error: true);
      return;
    }
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => AddOpportunityScreen(
          userId: widget.userId,
          username: widget.username,
          preSelectedPartyId: _partyId,
          lockPreSelection: true,
        ),
      ),
    );
    if (!mounted) return;
    await _loadPartyData();
    if (created == true && mounted) {
      _message(
        'تم إنشاء الفرصة — اخترها من قائمة الربط، وموظف العرض يبقى كما هو',
      );
    }
  }

  void _openOpportunity() {
    final id = _opportunityId;
    if (id == null) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => OpportunityDetailsScreen(
          opportunityId: id,
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
  }

  Future<String?> _freshShareLink() async {
    if (!_isEdit || _converted || _masked) return null;
    try {
      final link = await _service.getShareLink(widget.quotationId!);
      final url = '${link['publicUrl'] ?? ''}'.trim();
      if (url.isNotEmpty) {
        return url;
      }
    } on ApiException catch (error) {
      _message(error.message, error: true);
      return null;
    } catch (error) {
      _message('تعذر إنشاء رابط المشاركة: $error', error: true);
      return null;
    }
    _message('رابط المشاركة غير متاح من الخادم', error: true);
    return null;
  }

  Future<void> _sendWhatsApp() async {
    if (_status != 'Draft' || _converted || _masked || _busyAction) return;
    final phone = (_partyPhone ?? '').replaceAll(RegExp(r'\D'), '');
    if (phone.isEmpty) {
      _message('لا يوجد رقم هاتف للعميل لإرسال واتساب', error: true);
      return;
    }
    setState(() => _busyAction = true);
    try {
      final url = await _freshShareLink();
      if (url == null || !mounted) return;
      var digits = phone;
      if (digits.startsWith('0')) digits = '20${digits.substring(1)}';
      final text = Uri.encodeComponent(
        'عرض سعر ${_referenceNumber ?? ''} من COCOBOLO\n$url',
      );
      final uri = Uri.parse('https://wa.me/$digits?text=$text');
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) {
        _message('تعذر فتح واتساب', error: true);
        return;
      }
      await _service.changeStatus(id: widget.quotationId!, status: 'Sent');
      if (mounted) {
        setState(() => _status = 'Sent');
        _message('تم فتح واتساب بالرابط الموقّع وأصبحت الحالة «تم الإرسال»');
      }
    } on ApiException catch (error) {
      _message(error.message, error: true);
    } catch (error) {
      _message('تعذر الإرسال: $error', error: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _copyShareLink() async {
    if (_status != 'Draft' || _converted || _masked || _busyAction) return;
    setState(() => _busyAction = true);
    try {
      final url = await _freshShareLink();
      if (url == null) return;
      await Clipboard.setData(ClipboardData(text: url));
      _message('تم نسخ رابط المشاركة الموقّع');
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _previewShareLink() async {
    if (_status != 'Draft' || _converted || _masked || _busyAction) return;
    setState(() => _busyAction = true);
    try {
      final url = await _freshShareLink();
      if (url == null) return;
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) _message('تعذر فتح معاينة الرابط', error: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _customerRespond(bool accepted) async {
    if (!_isEdit ||
        _converted ||
        _masked ||
        _status == 'Accepted' ||
        _status == 'Rejected' ||
        _busyAction) {
      return;
    }
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            accepted ? 'العميل وافق' : 'العميل رفض',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                accepted
                    ? 'تسجيل موافقة العميل على عرض السعر ${_referenceNumber ?? ''}؟'
                    : 'تسجيل رفض العميل لعرض السعر ${_referenceNumber ?? ''}؟',
              ),
              if (!accepted) ...<Widget>[
                const SizedBox(height: 12),
                TextField(
                  controller: reasonController,
                  maxLines: 3,
                  decoration: _modernInputDecoration(
                    'سبب الرفض',
                    Icons.notes_rounded,
                  ),
                ),
              ],
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: accepted ? AppColors.success : AppColors.error,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(accepted ? 'تسجيل الموافقة' : 'تسجيل الرفض'),
            ),
          ],
        ),
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (confirmed != true || !mounted) return;
    setState(() => _busyAction = true);
    try {
      await _service.changeStatus(
        id: widget.quotationId!,
        status: accepted ? 'Accepted' : 'Rejected',
        reason: accepted || reason.isEmpty ? null : reason,
      );
      await _reloadQuotation();
      if (mounted) {
        _message(accepted ? 'تم تسجيل موافقة العميل' : 'تم تسجيل رفض العميل');
      }
    } on ApiException catch (error) {
      _message(error.message, error: true);
    } catch (error) {
      _message('تعذر تسجيل رد العميل: $error', error: true);
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  void _newGeneralTask() {
    if (!_isEdit || !PermissionService().canCreateGeneralTasks) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => GeneralTasksScreen(
          userId: widget.userId,
          username: widget.username,
          presetLinkedType: 'Quotation',
          presetLinkedId: widget.quotationId,
          autoOpenCreate: true,
        ),
      ),
    );
  }

  // ===========================================================================
  // 🎨 الواجهة الرسومية العصرية (Bento FinTech Quotation UI)
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    final bgColor = _isDark ? AppPalette.navyInk : AppPalette.slate100;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          title: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.2),
                  borderRadius: AppRadius.all(AppRadius.xs),
                ),
                child: const Icon(
                  Icons.request_quote_rounded,
                  color: AppColors.gold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _isEdit ? 'تعديل عرض السعر' : 'إنشاء عرض سعر جديد',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      _referenceNumber?.isNotEmpty == true
                          ? 'مرجع #$_referenceNumber'
                          : 'عروض الأسعار والمبيعات',
                      style: TextStyle(fontSize: 11, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: <Widget>[
            if (_isEdit && _can('canEdit') && !_converted && !_masked)
              IconButton(
                tooltip: _locked ? 'تعديل' : 'قفل للقراءة فقط',
                onPressed: () => setState(() => _locked = !_locked),
                icon: Icon(
                  _locked ? Icons.edit_rounded : Icons.lock_open_rounded,
                  color: AppColors.gold,
                ),
              ),
            Container(
              margin: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm + 2,
                horizontal: AppSpacing.md,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: AppColors.gold,
                borderRadius: AppRadius.all(AppRadius.pill),
              ),
              alignment: Alignment.center,
              child: Text(
                _statusLabel(_status),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: AppColors.navy,
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: (_loading || _error != null)
            ? null
            : _buildStickyBottomBar(),
        body: _loading
            ? const AppLoading()
            : _error != null
            ? _errorState()
            : _formBody(),
      ),
    );
  }

  Widget _errorState() {
    return AppError(message: _error!, onRetry: _bootstrap);
  }

  Widget _formBody() {
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: <Widget>[
        _buildStatusAlerts(),
        _buildHeroDashboard(),
        const SizedBox(height: AppSpacing.lg),
        _buildPartyAndOpportunityCard(),
        const SizedBox(height: AppSpacing.lg),
        _buildWarehouseCard(),
        const SizedBox(height: AppSpacing.lg),
        _buildItemsModernSection(),
        const SizedBox(height: AppSpacing.lg),
        _buildReceiptTotalsCard(),
        const SizedBox(height: AppSpacing.lg),
        _buildActionsCard(),
      ],
    );
  }

  Widget _alertRow(IconData icon, String text, Color color) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusAlerts() {
    if (!_isEdit) return const SizedBox.shrink();
    final alerts = <Widget>[];
    final today = DateUtils.dateOnly(DateTime.now());
    if (_converted) {
      alerts.add(
        _alertRow(
          Icons.receipt_long_rounded,
          'تم تحويل العرض إلى فاتورة${_invoiceReference != null ? ' ${_invoiceReference!}' : ''} — الشاشة للقراءة فقط.',
          AppColors.success,
        ),
      );
    } else if (_readOnly) {
      alerts.add(
        _alertRow(
          Icons.lock_rounded,
          'ليس لديك صلاحية تعديل عرض السعر — الشاشة للقراءة فقط.',
          AppColors.error,
        ),
      );
    }
    if (!_converted &&
        _validUntil != null &&
        (_status == 'Draft' || _status == 'Sent')) {
      final days = _validUntil!.difference(today).inDays;
      if (days < 0) {
        alerts.add(
          _alertRow(
            Icons.timer_off_rounded,
            'انتهت صلاحية العرض في ${_arabicDate(_validUntil!)}.',
            AppColors.error,
          ),
        );
      } else if (days <= 3) {
        alerts.add(
          _alertRow(
            Icons.timer_rounded,
            days == 0
                ? 'صلاحية العرض تنتهي اليوم (${_arabicDate(_validUntil!)}).'
                : 'قرب انتهاء صلاحية العرض: باقي $days ${days == 1 ? 'يوم' : 'أيام'} حتى ${_arabicDate(_validUntil!)}.',
            AppColors.goldDark,
          ),
        );
      }
    }
    if (_status == 'Accepted') {
      final by = _acceptedBy ?? 'غير مسجل';
      final at = _acceptedAt == null ? '' : ' في ${_arabicDate(_acceptedAt!)}';
      final engineers = <String>[
        if (_designEngineerName != null)
          'مهندس التصميم: ${_designEngineerName!}',
        if (_executionEngineerName != null)
          'مهندس التنفيذ: ${_executionEngineerName!}',
      ];
      alerts.add(
        _alertRow(
          Icons.verified_rounded,
          'وافق العميل — سجّلها $by$at.${engineers.isEmpty ? '' : ' ${engineers.join(' • ')}.'}',
          AppColors.success,
        ),
      );
    }
    if (_status == 'Rejected') {
      final by = _rejectedBy ?? 'غير مسجل';
      final at = _rejectedAt == null ? '' : ' في ${_arabicDate(_rejectedAt!)}';
      alerts.add(
        _alertRow(
          Icons.cancel_rounded,
          'رفض العميل — سجّله $by$at.${_rejectionReason == null ? '' : ' السبب: ${_rejectionReason!}.'}',
          AppColors.error,
        ),
      );
    }
    if (_masked) {
      alerts.add(
        _alertRow(
          Icons.precision_manufacturing_rounded,
          _canEditCost
              ? 'وضع المصنع: أسعار البيع والخصم والإجمالي محجوبة — عدّل التكلفة ثم «حفظ التكلفة».'
              : 'وضع المصنع: أسعار البيع والخصم والإجمالي محجوبة، والتكلفة للقراءة فقط لدورك.',
          AppColors.navy,
        ),
      );
    }
    if (alerts.isEmpty) return const SizedBox.shrink();
    return Column(
      children: <Widget>[
        for (var i = 0; i < alerts.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: AppSpacing.sm),
          alerts[i],
        ],
        const SizedBox(height: AppSpacing.lg),
      ],
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    Color? background,
    Color? foreground,
  }) {
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: background ?? AppColors.navy,
        foregroundColor: foreground ?? Colors.white,
        disabledBackgroundColor: AppColors.neutral.withValues(alpha: 0.25),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm + 4,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.all(AppRadius.sm),
        ),
      ),
      onPressed: _busyAction ? null : onPressed,
      icon: Icon(icon, size: 17, color: AppColors.gold),
      label: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
        ),
      ),
    );
  }

  Widget _buildActionsCard() {
    if (!_isEdit) return const SizedBox.shrink();
    final surface = _isDark ? AppPalette.slate800 : Colors.white;
    final canSend = _status == 'Draft' && !_converted && !_masked;
    final canRespond =
        !_converted &&
        !_masked &&
        _status != 'Accepted' &&
        _status != 'Rejected' &&
        _status != 'Converted';
    final canTask = PermissionService().canCreateGeneralTasks;
    if (!canSend && !canRespond && !canTask) {
      return const SizedBox.shrink();
    }
    return AppCard(
      color: surface,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'إرسال العرض ورد العميل',
            icon: Icons.send_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              if (canSend) ...<Widget>[
                _actionButton(
                  label: 'إرسال واتساب',
                  icon: Icons.chat_rounded,
                  onPressed: _sendWhatsApp,
                  background: AppColors.success,
                ),
                _actionButton(
                  label: 'نسخ الرابط',
                  icon: Icons.link_rounded,
                  onPressed: _copyShareLink,
                ),
                _actionButton(
                  label: 'معاينة الرابط',
                  icon: Icons.visibility_rounded,
                  onPressed: _previewShareLink,
                ),
              ],
              if (canRespond) ...<Widget>[
                _actionButton(
                  label: 'العميل وافق',
                  icon: Icons.verified_rounded,
                  onPressed: () => _customerRespond(true),
                  background: AppColors.success,
                ),
                _actionButton(
                  label: 'العميل رفض',
                  icon: Icons.cancel_rounded,
                  onPressed: () => _customerRespond(false),
                  background: AppColors.error,
                ),
              ],
              if (canTask)
                _actionButton(
                  label: 'تكليف جديد',
                  icon: Icons.assignment_add,
                  onPressed: _newGeneralTask,
                ),
            ],
          ),
          if (canSend) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'رابط مشاركة موقّع للمسودة غير المحولة، وبعد إرسال واتساب تصبح الحالة «تم الإرسال».',
              style: TextStyle(fontSize: 11.5, color: _secondaryTextColor),
            ),
          ],
        ],
      ),
    );
  }

  // 1️⃣ لوحة التحكم العلوية المدمجة لعرض السعر (Hero Quotation Dashboard)
  Widget _buildHeroDashboard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: AppGradients.identityCard,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _masked ? 'إجمالي تكلفة العرض' : 'صافي قيمة عرض السعر',
                      style: TextStyle(fontSize: 11.5, color: Colors.white70),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        AmountText(
                          value: _money(_masked ? _totalCost : _grand),
                          size: 28,
                          color: AppColors.gold,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'ج.م',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: AppRadius.all(AppRadius.lg),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: Column(
                  children: <Widget>[
                    Text(
                      '${_items.length}',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                    Text(
                      'بنود العرض',
                      style: TextStyle(fontSize: 11, color: AppColors.gold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final pillWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  SizedBox(
                    width: pillWidth,
                    child: _buildDatePill(
                      icon: Icons.calendar_today_rounded,
                      label: 'تاريخ إصدار العرض',
                      value: _arabicDate(_quotationDate),
                      onTap: () async {
                        if (!_editable) return;
                        final selected = await showDatePicker(
                          context: context,
                          initialDate: _quotationDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(
                            const Duration(days: 730),
                          ),
                        );
                        if (selected != null) {
                          setState(
                            () => _quotationDate = DateUtils.dateOnly(selected),
                          );
                        }
                      },
                    ),
                  ),
                  SizedBox(
                    width: pillWidth,
                    child: _buildDatePill(
                      icon: Icons.timer_outlined,
                      label: 'صالح حتى تاريخ',
                      value: _validUntil == null
                          ? 'مفتوح الصلاحية'
                          : _arabicDate(_validUntil!),
                      isHighlighted: _validUntil != null,
                      onClear: _validUntil != null && _editable
                          ? () => setState(() => _validUntil = null)
                          : null,
                      onTap: () async {
                        if (!_editable) return;
                        final selected = await showDatePicker(
                          context: context,
                          initialDate: _validUntil ?? DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(
                            const Duration(days: 730),
                          ),
                        );
                        if (selected != null) {
                          setState(
                            () => _validUntil = DateUtils.dateOnly(selected),
                          );
                        }
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDatePill({
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
    VoidCallback? onClear,
    bool isHighlighted = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.all(AppRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 2,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: isHighlighted
              ? AppColors.gold.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.07),
          borderRadius: AppRadius.all(AppRadius.sm),
          border: Border.all(
            color: isHighlighted
                ? AppColors.gold.withValues(alpha: 0.45)
                : Colors.white.withValues(alpha: 0.1),
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 16, color: AppColors.gold),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    label,
                    style: TextStyle(fontSize: 11, color: Colors.white60),
                  ),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            if (onClear != null)
              GestureDetector(
                onTap: onClear,
                child: const Icon(
                  Icons.close_rounded,
                  size: 15,
                  color: Colors.white60,
                ),
              )
            else
              const Icon(
                Icons.edit_calendar_rounded,
                size: 14,
                color: Colors.white38,
              ),
          ],
        ),
      ),
    );
  }

  // 2️⃣ كارت العميل والفرصة البيعية (VIP Client & Opportunity Card)
  Widget _buildPartyAndOpportunityCard() {
    final surface = _isDark ? AppPalette.slate800 : Colors.white;

    return AppCard(
      color: surface,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'العميل والفرصة البيعية',
            icon: Icons.person_search_rounded,
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_partyId == null)
            InkWell(
              onTap: _editable ? _selectParty : null,
              borderRadius: AppRadius.all(AppRadius.lg),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: <Color>[
                          AppColors.gold.withValues(alpha: 0.25),
                          AppColors.gold.withValues(alpha: 0.08),
                        ],
                      ),
                      borderRadius: AppRadius.all(AppRadius.lg),
                    ),
                    child: const Icon(
                      Icons.person_search_rounded,
                      color: AppColors.navy,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'تحديد العميل الموجه له العرض *',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                            color: _textColor,
                          ),
                        ),
                        Text(
                          'اضغط للبحث بالاسم أو الهاتف وتحميل فرص البيع',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: _secondaryTextColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.navy,
                      borderRadius: AppRadius.all(AppRadius.sm),
                    ),
                    child: Text(
                      'اختيار',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Column(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 50,
                      height: 50,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.navy,
                        borderRadius: AppRadius.all(AppRadius.lg),
                      ),
                      child: Text(
                        _safeInitial(_partyName),
                        style: TextStyle(
                          color: AppColors.gold,
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  _partyName ?? '',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                    color: _textColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.verified_rounded,
                                color: AppColors.success,
                                size: 16,
                              ),
                            ],
                          ),
                          if (_partyPhone?.isNotEmpty == true)
                            Row(
                              children: <Widget>[
                                Icon(
                                  Icons.phone_rounded,
                                  size: 14,
                                  color: _secondaryTextColor,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      _partyPhone!,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: _secondaryTextColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        backgroundColor: AppColors.gold.withValues(alpha: 0.15),
                        foregroundColor: AppColors.navy,
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.all(AppRadius.xs),
                        ),
                      ),
                      onPressed: _editable ? _selectParty : null,
                      icon: const Icon(Icons.swap_horiz_rounded, size: 16),
                      label: Text(
                        'تغيير',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<int?>(
                  initialValue:
                      _opportunities.any(
                        (o) => _int(o['OpportunityID']) == _opportunityId,
                      )
                      ? _opportunityId
                      : null,
                  isExpanded: true,
                  dropdownColor: _cardColor,
                  decoration: _modernInputDecoration(
                    'ربط بفرصة بيع (اختياري)',
                    Icons.track_changes_rounded,
                  ),
                  items: _opportunityItems(),
                  onChanged: !_editable
                      ? null
                      : (int? value) {
                          if (!mounted) return;
                          setState(() => _opportunityId = value);
                        },
                ),
                const SizedBox(height: 12),
                if (_opportunityId == null)
                  _alertRow(
                    Icons.link_off_rounded,
                    'العرض غير مرتبط بفرصة بيع — اربطه بفرصة أو أنشئ فرصة جديدة للعميل.',
                    AppColors.goldDark,
                  )
                else
                  _buildOpportunitySummary(),
                const SizedBox(height: 12),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: <Widget>[
                    if (_editable)
                      _actionButton(
                        label: 'إنشاء فرصة',
                        icon: Icons.add_circle_outline_rounded,
                        onPressed: _createOpportunity,
                      ),
                    if (_opportunityId != null)
                      _actionButton(
                        label: 'فتح تفاصيل الفرصة',
                        icon: Icons.track_changes_rounded,
                        onPressed: _openOpportunity,
                      ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildOpportunitySummary() {
    Map<String, dynamic> row = _opportunitySummary;
    for (final opp in _opportunities) {
      if (_int(opp['OpportunityID']) == _opportunityId) {
        row = opp;
        break;
      }
    }
    final followUp = DateTime.tryParse('${row['NextFollowUpDate'] ?? ''}');
    final parts = <String>[
      'فرصة #$_opportunityId',
      if ('${row['StageNameAr'] ?? ''}'.trim().isNotEmpty)
        'المرحلة: ${row['StageNameAr']}',
      if (_num(row['ExpectedValue']) > 0)
        'القيمة المتوقعة: ${_money(row['ExpectedValue'])} ج',
      if ('${row['EmployeeName'] ?? ''}'.trim().isNotEmpty)
        'موظف الفرصة: ${row['EmployeeName']}',
      if ('${row['InterestedProduct'] ?? ''}'.trim().isNotEmpty)
        'المهتم به: ${row['InterestedProduct']}',
      if (followUp != null) 'المتابعة: ${_arabicDate(followUp)}',
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.10),
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
      ),
      child: Text(
        parts.join(' • '),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: _textColor,
        ),
      ),
    );
  }

  List<DropdownMenuItem<int?>> _opportunityItems() {
    final seen = <int>{};
    final items = <DropdownMenuItem<int?>>[
      const DropdownMenuItem<int?>(value: null, child: Text('بدون ربط بفرصة')),
    ];
    for (final row in _opportunities) {
      final id = _int(row['OpportunityID']);
      if (id <= 0 || !seen.add(id)) continue;
      items.add(
        DropdownMenuItem<int?>(
          value: id,
          child: Text(
            '#$id — ${row['StageNameAr'] ?? 'بدون مرحلة'} — ${_money(row['ExpectedValue'])} ج',
            softWrap: true,
            style: TextStyle(fontSize: 12.5),
          ),
        ),
      );
    }
    final current = _opportunityId;
    if (current != null && !seen.contains(current)) {
      items.add(
        DropdownMenuItem<int?>(
          value: current,
          child: Text(
            '#$current — فرصة مرتبطة بالعرض',
            softWrap: true,
            style: TextStyle(fontSize: 12.5),
          ),
        ),
      );
    }
    return items;
  }

  // 3️⃣ شريط تحديد المخزن (Warehouse Compact Card)
  Widget _buildWarehouseCard() {
    final surface = _isDark ? AppPalette.slate800 : Colors.white;
    return AppCard(
      color: surface,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'المخزن',
            icon: Icons.warehouse_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          DropdownButtonFormField<int?>(
            initialValue: _warehouseId,
            isExpanded: true,
            dropdownColor: _cardColor,
            decoration: _modernInputDecoration(
              'المخزن المرجعي للأرصدة (اختياري)',
              Icons.warehouse_rounded,
            ),
            items: <DropdownMenuItem<int?>>[
              DropdownMenuItem<int?>(
                value: null,
                child: Text(
                  'جميع المخازن (بدون تحديد)',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
              ..._warehouses.map<DropdownMenuItem<int?>>((
                Map<String, dynamic> row,
              ) {
                return DropdownMenuItem<int?>(
                  value: _int(row['WarehouseID']),
                  child: Text(
                    '${row['WarehouseName'] ?? ''}${'${row['BranchNameAr'] ?? ''}'.isEmpty ? '' : ' — ${row['BranchNameAr']}'}',
                    softWrap: true,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                );
              }),
            ],
            onChanged: !_editable
                ? null
                : (int? value) async {
                    setState(() => _warehouseId = value);
                    if (_partyId != null) await _loadProducts();
                  },
          ),
        ],
      ),
    );
  }

  // 4️⃣ قسم الأصناف الحديث (Bento Quotation Items)
  Widget _buildItemsModernSection() {
    final surface = _isDark ? AppPalette.slate800 : Colors.white;

    return AppCard(
      color: surface,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppSectionHeader(
            title: 'بنود وأصناف عرض السعر',
            subtitle: _items.isEmpty
                ? 'لم تتم إضافة أصناف للعرض بعد'
                : _masked
                ? 'إجمالي ${_items.length} صنف بتكلفة ${_money(_totalCost)} ج'
                : 'إجمالي ${_items.length} صنف بقيمة ${_money(_total)} ج',
            icon: Icons.inventory_2_rounded,
            trailing: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm + 2,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.all(AppRadius.sm),
                ),
              ),
              onPressed: _editable ? _pickProduct : null,
              icon: const Icon(
                Icons.add_circle_outline_rounded,
                size: 17,
                color: AppColors.gold,
              ),
              label: Text(
                'إضافة صنف',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md + 2),
          _buildPricingModeRow(),
          const SizedBox(height: AppSpacing.md + 2),
          if (_items.isEmpty)
            InkWell(
              onTap: _editable ? _pickProduct : null,
              borderRadius: AppRadius.all(AppRadius.lg),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.xxl,
                  horizontal: AppSpacing.lg,
                ),
                decoration: BoxDecoration(
                  color: _isDark
                      ? Colors.white.withValues(alpha: 0.02)
                      : AppPalette.slate50,
                  borderRadius: AppRadius.all(AppRadius.lg),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  children: <Widget>[
                    const Icon(
                      Icons.add_shopping_cart_rounded,
                      size: 42,
                      color: AppColors.gold,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _partyId == null
                          ? 'اختر العميل بالأعلى أولاً ثم أضف الأصناف'
                          : 'اضغط هنا لاختيار الأصناف وتحديد الفئة والبدائل',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: _textColor,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _items.length,
              separatorBuilder: (_, __) =>
                  const SizedBox(height: AppSpacing.md),
              itemBuilder: (_, int idx) =>
                  _buildBentoQuotationItemCard(_items[idx], idx),
            ),
        ],
      ),
    );
  }

  Widget _buildPricingModeRow() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(
              'وضع التسعير:',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
                color: _textColor,
              ),
            ),
            for (final mode in <String>['CClass', 'Premium', 'Elite', 'Mixed'])
              ChoiceChip(
                label: Text(_tierLabel(mode)),
                selected: _pricingType == mode,
                selectedColor: AppColors.gold.withValues(alpha: 0.40),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: _pricingType == mode
                      ? AppColors.navy
                      : _secondaryTextColor,
                ),
                onSelected: _editable ? (_) => _changePricingType(mode) : null,
              ),
            if (_editable && _items.isNotEmpty)
              _actionButton(
                label: 'زيادة كل المنتجات %',
                icon: Icons.trending_up_rounded,
                onPressed: _increaseAllPrices,
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'موظف العرض: ${_empName ?? widget.username} • تغيير الوضع يحوّل كل البنود للباقة المختارة بأسعارها الأساسية، و«مختلط» يبقي باقة كل بند كما هي.',
          style: TextStyle(fontSize: 11.5, color: _secondaryTextColor),
        ),
      ],
    );
  }

  Widget _buildBentoQuotationItemCard(_QuotationItem item, int idx) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md + 2),
      decoration: BoxDecoration(
        color: _isDark
            ? Colors.white.withValues(alpha: 0.03)
            : AppPalette.slate50,
        borderRadius: AppRadius.all(AppRadius.lg),
        border: Border.all(color: AppColors.divider(_isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: AppRadius.all(AppRadius.xs),
                ),
                child: Text(
                  '#${idx + 1}',
                  style: TextStyle(
                    color: AppColors.gold,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.productName,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: _textColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: <Widget>[
                        _buildBadge(
                          'فئة: ${_tierLabel(item.pricingTier)}',
                          AppColors.navy,
                        ),
                        if (item.selectedAlternativeName.isNotEmpty)
                          _buildBadge(
                            'البديل: ${item.selectedAlternativeName}',
                            AppColors.info,
                          ),
                        if (item.periodDays > 0)
                          _buildBadge(
                            'تصنيع ${item.periodDays} يوم',
                            AppColors.goldDark,
                          ),
                        if (item.isCustomerSpecific != null)
                          _buildBadge(
                            item.isCustomerSpecific!
                                ? 'مخصص للعميل'
                                : 'من المخزن',
                            AppColors.navy,
                          ),
                      ],
                    ),
                    if (item.notes.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Icon(
                            Icons.notes_rounded,
                            size: 14,
                            color: _secondaryTextColor,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              item.notes,
                              style: TextStyle(
                                fontSize: 11,
                                color: _secondaryTextColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: 'تعديل الفئة أو البديل',
                visualDensity: VisualDensity.compact,
                onPressed: _editable
                    ? () => _configureProduct(
                        _productDataForItem(item),
                        existing: item,
                      )
                    : null,
                icon: const Icon(
                  Icons.tune_rounded,
                  size: 19,
                  color: AppColors.info,
                ),
              ),
              IconButton(
                tooltip: 'حذف البند',
                visualDensity: VisualDensity.compact,
                onPressed: !_editable
                    ? null
                    : () {
                        setState(() => _items.remove(item));
                        item.dispose();
                      },
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: AppColors.error,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              // كبسولة الكمية المزودة بأزرار + و -
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: _isDark ? AppPalette.slate900 : Colors.white,
                  borderRadius: AppRadius.all(AppRadius.sm),
                  border: Border.all(color: AppColors.divider(_isDark)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _buildStepBtn(
                      icon: Icons.remove_rounded,
                      onTap: () {
                        if (!_editable) return;
                        if (item.quantity > 1) {
                          final next = item.quantity - 1;
                          item.quantityController.text = next % 1 == 0
                              ? next.toInt().toString()
                              : '$next';
                        }
                      },
                    ),
                    SizedBox(
                      width: 56,
                      child: TextField(
                        controller: item.quantityController,
                        readOnly: !_editable,
                        textAlign: TextAlign.center,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: <TextInputFormatter>[
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        ],
                        style: TextStyle(
                          color: _textColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 6),
                        ),
                      ),
                    ),
                    _buildStepBtn(
                      icon: Icons.add_rounded,
                      isPlus: true,
                      onTap: () {
                        if (!_editable) return;
                        final next = item.quantity + 1;
                        item.quantityController.text = next % 1 == 0
                            ? next.toInt().toString()
                            : '$next';
                      },
                    ),
                  ],
                ),
              ),
              if (!_masked) ...<Widget>[
                const SizedBox(width: 10),
                // حقل السعر
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _isDark ? AppPalette.slate900 : Colors.white,
                      borderRadius: AppRadius.all(AppRadius.sm),
                      border: Border.all(color: AppColors.divider(_isDark)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'سعر الوحدة (ج.م)',
                          style: TextStyle(
                            fontSize: 11,
                            color: _secondaryTextColor,
                          ),
                        ),
                        TextField(
                          controller: item.priceController,
                          readOnly: !_editable,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,]'),
                            ),
                          ],
                          style: TextStyle(
                            color: _textColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // إجمالي البند
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.gold.withValues(alpha: 0.12),
                      borderRadius: AppRadius.all(AppRadius.sm),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Text(
                          'الإجمالي',
                          style: TextStyle(
                            fontSize: 11,
                            color: _secondaryTextColor,
                          ),
                        ),
                        AmountText(
                          value: '${_money(item.total)} ج',
                          size: 13.5,
                          color: AppColors.goldDark,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          _buildItemExtras(item),
        ],
      ),
    );
  }

  Widget _buildItemExtras(_QuotationItem item) {
    final belowBase =
        !_masked && item.basePrice > 0 && item.unitPrice < item.basePrice;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (!_masked && item.basePrice > 0)
                Text(
                  'حد السعر الأساسي لباقة ${_tierLabel(item.pricingTier)}: ${_money(item.basePrice)} ج${_unlimitedDiscount ? ' (تجاوزه متاح لك)' : item.isUnchangedExistingBelowBase ? ' (سعر قائم تحت الأساسي — يبقى كما هو دون تخفيض)' : ''}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: belowBase ? AppColors.error : _secondaryTextColor,
                  ),
                ),
              if (!_masked &&
                  item.selectedAlternativeId != null &&
                  item.basePrice <= 0)
                Text(
                  'البديل بلا سعر بيع لهذه الباقة — الحفظ ممنوع حتى تحديد سعره',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: AppColors.error,
                  ),
                ),
              if (_canViewCost && !_masked)
                Text(
                  'تكلفة البند: ${_money(item.unitCost)} ج × ${_money(item.quantity)} = ${_money(item.quantity * item.unitCost)} ج',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.goldDark,
                  ),
                ),
              if (_editable)
                TextButton.icon(
                  onPressed: () => _increaseItemPrice(item),
                  icon: const Icon(Icons.trending_up_rounded, size: 16),
                  label: const Text('زيادة هذا المنتج %'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.navy,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
          if (_masked && _canViewCost) ...<Widget>[
            const SizedBox(height: 8),
            TextField(
              controller: item.costController,
              readOnly: !_canEditCost,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              style: TextStyle(color: _textColor, fontWeight: FontWeight.w900),
              decoration: _modernInputDecoration(
                _canEditCost
                    ? 'تكلفة الوحدة لباقة ${_tierLabel(item.pricingTier)} (ج.م)'
                    : 'تكلفة الوحدة (قراءة فقط)',
                Icons.precision_manufacturing_rounded,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'إجمالي تكلفة البند: ${_money(item.quantity * item.unitCost)} ج',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.goldDark,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBadge(String label, Color color) {
    // في الوضع الداكن يبقى الكحلي غير مقروء كشارة، فيُعرض بالذهبي كما كان.
    final effective = _isDark && color == AppColors.navy
        ? AppColors.gold
        : color;
    return StatusBadge(label: label, color: effective, small: true);
  }

  Widget _buildStepBtn({
    required IconData icon,
    required VoidCallback onTap,
    bool isPlus = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.all(AppRadius.xs),
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: isPlus
                  ? AppColors.gold.withValues(alpha: 0.2)
                  : AppColors.neutral.withValues(alpha: 0.12),
              borderRadius: AppRadius.all(AppRadius.xs),
            ),
            child: Icon(
              icon,
              size: 16,
              color: isPlus ? AppColors.navy : _secondaryTextColor,
            ),
          ),
        ),
      ),
    );
  }

  // 5️⃣ ملخص الإيصال المالي والملاحظات (Receipt Totals Card)
  Widget _buildReceiptTotalsCard() {
    final surface = _isDark ? AppPalette.slate800 : Colors.white;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg + 2),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: AppRadius.all(AppRadius.xxl),
        border: Border.all(
          color: AppColors.gold.withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'ملخص عرض السعر والخصومات',
            icon: Icons.calculate_rounded,
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Text(
                  _masked ? 'إجمالي تكلفة الأصناف' : 'إجمالي قيمة الأصناف',
                  style: TextStyle(fontSize: 12.5, color: _secondaryTextColor),
                ),
              ),
              const SizedBox(width: 8),
              AmountText(
                value: '${_money(_masked ? _totalCost : _total)} ج.م',
                size: 14,
                weight: FontWeight.w800,
                color: _textColor,
              ),
            ],
          ),
          if (_canCommercial && _commercialPercent != null) ...<Widget>[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Expanded(
                  child: Text(
                    'نسبة التسعير التجاري',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.goldDark,
                    ),
                  ),
                ),
                AmountText(
                  value: '${_money(_commercialPercent)}%',
                  size: 14,
                  weight: FontWeight.w900,
                  color: AppColors.goldDark,
                ),
              ],
            ),
          ],
          if (_canViewProfit && !_masked) ...<Widget>[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Expanded(
                  child: Text(
                    'إجمالي التكلفة',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: _secondaryTextColor,
                    ),
                  ),
                ),
                AmountText(
                  value: '${_money(_totalCost)} ج.م',
                  size: 13,
                  weight: FontWeight.w800,
                  color: _textColor,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Expanded(
                  child: Text(
                    'الربح (الصافي − التكلفة)',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: _profit < 0 ? AppColors.error : AppColors.success,
                    ),
                  ),
                ),
                AmountText(
                  value: '${_money(_profit)} ج.م',
                  size: 13,
                  weight: FontWeight.w900,
                  color: _profit < 0 ? AppColors.error : AppColors.success,
                ),
              ],
            ),
          ],
          if (!_masked) ...<Widget>[
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const <ButtonSegment<String>>[
                ButtonSegment<String>(value: 'amount', label: Text('خصم قيمة')),
                ButtonSegment<String>(
                  value: 'percent',
                  label: Text('خصم نسبة %'),
                ),
              ],
              selected: <String>{_discountMode},
              onSelectionChanged: !_editable
                  ? null
                  : (Set<String> value) =>
                        setState(() => _discountMode = value.first),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _discountMode == 'percent'
                  ? _discountPercentController
                  : _discountController,
              readOnly: !_editable,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              style: TextStyle(color: _textColor, fontWeight: FontWeight.bold),
              decoration: _modernInputDecoration(
                _discountMode == 'percent'
                    ? 'نسبة الخصم الكامل على العرض %'
                    : 'قيمة الخصم الكامل على العرض (ج.م)',
                Icons.discount_rounded,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  'المكتوب: ${_money(_discountWritten)} ج ← الفعلي بعد التقريب لأقرب 100: ${_money(_discount)} ج',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: _discount > _allowedDiscount + 0.001
                        ? AppColors.error
                        : _secondaryTextColor,
                  ),
                ),
                if (_editable && _discountWritten > 0)
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _discountController.text = '0';
                        _discountPercentController.text = '0';
                      });
                    },
                    icon: const Icon(Icons.cancel_rounded, size: 16),
                    label: const Text('إلغاء الخصم'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.error,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _discountAuthorityText,
              style: TextStyle(fontSize: 11.5, color: _secondaryTextColor),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                if (_canCommercial && _isEdit && !_converted)
                  _actionButton(
                    label: 'تسعير تجاري',
                    icon: Icons.percent_rounded,
                    onPressed: _commercialPricingDialog,
                    background: AppColors.goldDark,
                  ),
                if (_can('canRequestDiscount') && _isEdit && !_converted)
                  _actionButton(
                    label: 'طلب خصم',
                    icon: Icons.discount_rounded,
                    onPressed: _requestDiscountDialog,
                  ),
              ],
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(),
          ),
          if (!_masked)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.navy,
                borderRadius: AppRadius.all(AppRadius.md),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'الإجمالي النهائي لعرض السعر',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AmountText(
                    value: '${_money(_grand)} ج.م',
                    size: 18,
                    color: AppColors.gold,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          TextField(
            controller: _notesController,
            readOnly: !_editable,
            maxLines: 3,
            style: TextStyle(color: _textColor, fontSize: 12.5),
            decoration: _modernInputDecoration(
              'شروط وملاحظات عرض السعر (تظهر للعميل في الطباعة)',
              Icons.notes_rounded,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStickyBottomBar() {
    final Widget netInfo = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          _masked
              ? 'إجمالي التكلفة (${_items.length} أصناف)'
              : 'صافي العرض (${_items.length} أصناف)',
          style: TextStyle(fontSize: 11, color: _secondaryTextColor),
        ),
        AmountText(
          value: '${_money(_masked ? _totalCost : _grand)} ج.م',
          size: 18,
          color: _isDark ? AppColors.gold : AppColors.navy,
        ),
      ],
    );
    final Widget saveButton = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 50),
      child: _saving
          ? FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navy,
                disabledBackgroundColor: AppColors.gold,
                disabledForegroundColor: AppColors.navy,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                shape: RoundedRectangleBorder(
                  borderRadius: AppRadius.all(AppRadius.lg),
                ),
              ),
              onPressed: null,
              icon: const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.navy,
                ),
              ),
              label: Text(
                'جاري الحفظ...',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
              ),
            )
          : _masked
          ? GoldButton(
              label: _canEditCost ? 'حفظ التكلفة' : 'التكلفة للقراءة فقط',
              icon: Icons.precision_manufacturing_rounded,
              onPressed: _canEditCost && !_busyAction ? _saveCosts : null,
            )
          : _readOnly
          ? GoldButton(
              label: 'قراءة فقط',
              icon: Icons.lock_rounded,
              onPressed: null,
            )
          : _locked
          ? GoldButton(
              label: 'تعديل',
              icon: Icons.edit_rounded,
              onPressed: () => setState(() => _locked = false),
            )
          : GoldButton(
              label: _isEdit ? 'حفظ التعديلات' : 'اعتماد وحفظ العرض',
              icon: Icons.check_circle_rounded,
              onPressed: _save,
            ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm + 2,
        AppSpacing.lg,
        AppSpacing.md + 2,
      ),
      decoration: BoxDecoration(
        color: _isDark ? AppPalette.slate800 : Colors.white,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: _largeFont
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  netInfo,
                  const SizedBox(height: 8),
                  saveButton,
                ],
              )
            : Row(
                children: <Widget>[
                  Expanded(child: netInfo),
                  const SizedBox(width: 10),
                  saveButton,
                ],
              ),
      ),
    );
  }

  InputDecoration _modernInputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(color: _secondaryTextColor, fontSize: 11.5),
      prefixIcon: Icon(icon, color: AppColors.goldDark, size: 19),
      filled: true,
      fillColor: _isDark
          ? Colors.white.withValues(alpha: 0.03)
          : AppPalette.slate50,
      border: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: AppColors.divider(_isDark)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: AppColors.divider(_isDark)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.gold, width: 1.4),
      ),
    );
  }

  Map<String, dynamic> _productDataForItem(_QuotationItem item) {
    for (final product in _products) {
      if (_int(product['ProductID']) == item.productId) return product;
    }
    return <String, dynamic>{
      'ProductID': item.productId,
      'ProductName': item.productName,
      'ProductDescription': item.productDescription,
      'SuggestedSalePrice': item.basePrices['Premium'] ?? item.unitPrice,
      'SuggestedSalePriceCClass': item.basePrices['CClass'] ?? item.unitPrice,
      'SuggestedSalePriceElite': item.basePrices['Elite'] ?? item.unitPrice,
      'Period': item.periodDays,
      'Customer': item.isCustomerSpecific == true ? _partyId : null,
      'IsCustomerSpecific': item.isCustomerSpecific == true ? 1 : 0,
    };
  }

  String _statusLabel(String status) {
    return switch (status) {
      'Sent' => 'تم الإرسال',
      'Accepted' => 'مقبول',
      'Rejected' => 'مرفوض',
      'Converted' => 'تحوّل لفاتورة',
      'Expired' => 'منتهي',
      _ => 'مسودة عرض',
    };
  }

  String _tierLabel(String tier) => _tierLabelStatic(tier);

  static String _tierLabelStatic(String tier) {
    return switch (tier) {
      'CClass' => 'ستاندرد',
      'Elite' => 'إيليت',
      'Mixed' => 'مختلط',
      _ => 'بريميوم',
    };
  }

  static String _arabicDate(DateTime date) {
    const months = <String>[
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
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  static String _money(dynamic value) {
    return NumberFormat('#,##0.##', 'en_US').format(_num(value));
  }

  void _message(String text, {bool error = false}) {
    if (!mounted) return;
    AppSnackbar.show(
      context,
      text,
      type: AppSnackbar.typeFor(error ? AppColors.error : AppColors.success),
      backgroundColor: error ? AppColors.error : AppColors.success,
    );
  }
}

// =============================================================================
// 🛡️ 1. نافذة البحث عن العميل المستقلة (آمنة ضد الشاشة الحمراء)
// =============================================================================
class _QuotationPartySearchSheet extends StatefulWidget {
  final bool isDark;
  final Future<List<Map<String, dynamic>>> Function(String) onSearch;

  const _QuotationPartySearchSheet({
    required this.isDark,
    required this.onSearch,
  });

  @override
  State<_QuotationPartySearchSheet> createState() =>
      _QuotationPartySearchSheetState();
}

class _QuotationPartySearchSheetState
    extends State<_QuotationPartySearchSheet> {
  final TextEditingController _ctrl = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = <Map<String, dynamic>>[];
  bool _searching = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _triggerSearch(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _results = <Map<String, dynamic>>[];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final list = await widget.onSearch(value);
        if (mounted) {
          setState(() {
            _results = list;
            _searching = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final cardColor = AppColors.card(widget.isDark);
    final textColor = AppColors.text(widget.isDark);
    final subColor = AppColors.textSecondary(widget.isDark);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        height: MediaQuery.sizeOf(context).height * 0.80,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          children: <Widget>[
            Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.divider(widget.isDark),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                const Icon(
                  Icons.person_search_rounded,
                  color: AppColors.gold,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'اختيار العميل لعرض السعر',
                    style: TextStyle(
                      color: textColor,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _ctrl,
              autofocus: true,
              onChanged: _triggerSearch,
              style: TextStyle(color: textColor),
              decoration: InputDecoration(
                hintText: 'ابحث باسم العميل أو رقم الهاتف...',
                hintStyle: TextStyle(color: subColor, fontSize: 12),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppColors.gold,
                ),
                filled: true,
                fillColor: AppColors.inputFill(widget.isDark),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (_searching)
              const LinearProgressIndicator(color: AppColors.gold),
            Expanded(
              child: _results.isEmpty
                  ? Center(
                      child: Text(
                        _ctrl.text.trim().isEmpty
                            ? 'اكتب اسم العميل للبحث'
                            : 'لا توجد نتائج مطابقة',
                        style: TextStyle(color: subColor),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(top: 6),
                      itemCount: _results.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, int i) {
                        final party = _results[i];
                        final name = '${party['PartyName'] ?? 'عميل'}';
                        final phone = '${party['Phone'] ?? ''}';
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: AppColors.divider(widget.isDark),
                            ),
                          ),
                          leading: CircleAvatar(
                            backgroundColor: AppColors.navy,
                            child: Text(
                              _QuotationFormScreenState._safeInitial(name),
                              style: TextStyle(
                                color: AppColors.gold,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          title: Text(
                            name,
                            style: TextStyle(
                              color: textColor,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: phone.isEmpty
                              ? Text(
                                  'بدون رقم هاتف',
                                  style: TextStyle(
                                    color: subColor,
                                    fontSize: 12,
                                  ),
                                )
                              : Row(
                                  children: <Widget>[
                                    Icon(
                                      Icons.phone_rounded,
                                      size: 14,
                                      color: subColor,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Text(
                                          phone,
                                          style: TextStyle(
                                            color: subColor,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                          trailing: const Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 14,
                          ),
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            Navigator.pop(context, party);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// 🛡️ 2. نافذة اختيار المنتج مع الصور (آمنة ضد الشاشة الحمراء)
// =============================================================================
class _QuotationProductPickerSheet extends StatefulWidget {
  final bool isDark;
  final List<Map<String, dynamic>> initialProducts;
  final Future<List<Map<String, dynamic>>> Function(String, String) onSearch;

  const _QuotationProductPickerSheet({
    required this.isDark,
    required this.initialProducts,
    required this.onSearch,
  });

  @override
  State<_QuotationProductPickerSheet> createState() =>
      _QuotationProductPickerSheetState();
}

class _QuotationProductPickerSheetState
    extends State<_QuotationProductPickerSheet> {
  final TextEditingController _ctrl = TextEditingController();
  Timer? _debounce;
  late List<Map<String, dynamic>> _displayProducts;
  bool _searching = false;
  String _source = 'all';

  @override
  void initState() {
    super.initState();
    _displayProducts = List<Map<String, dynamic>>.from(widget.initialProducts);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _triggerSearch(String value) {
    _debounce?.cancel();
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final list = await widget.onSearch(value, _source);
        if (mounted) {
          setState(() {
            _displayProducts = list;
            _searching = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final cardColor = AppColors.card(widget.isDark);
    final textColor = AppColors.text(widget.isDark);
    final subColor = AppColors.textSecondary(widget.isDark);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        height: MediaQuery.sizeOf(context).height * 0.84,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          children: <Widget>[
            Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.divider(widget.isDark),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                const Icon(
                  Icons.inventory_2_rounded,
                  color: AppColors.gold,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'كتالوج المنتجات لعرض السعر',
                    style: TextStyle(
                      color: textColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _ctrl,
              onChanged: _triggerSearch,
              style: TextStyle(color: textColor),
              decoration: InputDecoration(
                hintText: 'ابحث بالاسم أو الوصف أو رقم المنتج...',
                hintStyle: TextStyle(color: subColor, fontSize: 12),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: AppColors.gold,
                ),
                filled: true,
                fillColor: AppColors.inputFill(widget.isDark),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final entry in <(String, String)>[
                  ('all', 'الكل'),
                  ('custom', 'مخصص للعميل'),
                  ('stock', 'من المخزن'),
                ])
                  ChoiceChip(
                    label: Text(entry.$2),
                    selected: _source == entry.$1,
                    selectedColor: AppColors.gold.withValues(alpha: 0.40),
                    onSelected: (_) {
                      setState(() => _source = entry.$1);
                      _triggerSearch(_ctrl.text);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (_searching)
              const LinearProgressIndicator(color: AppColors.gold),
            Expanded(
              child: _displayProducts.isEmpty
                  ? Center(
                      child: Text(
                        'لا توجد منتجات متاحة',
                        style: TextStyle(color: subColor),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.only(top: 6),
                      itemCount: _displayProducts.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, int index) {
                        final row = _displayProducts[index];
                        final stock = _QuotationFormScreenState._num(
                          row['AvailableStock'],
                        );
                        final customerSpecific =
                            row['IsCustomerSpecific'] == 1 ||
                            row['Customer'] != null;
                        final period = _QuotationFormScreenState._int(
                          row['Period'],
                        );
                        String tierState(String label, String key) =>
                            row[key] == 1 ? '$label ✓' : '$label ✗';
                        final imgId = _QuotationFormScreenState._int(
                          row['MainImageId'],
                        );
                        final price = _QuotationFormScreenState._num(
                          row['SuggestedSalePrice'],
                        );

                        return ListTile(
                          tileColor: AppColors.inputFill(widget.isDark),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: AppColors.divider(widget.isDark),
                            ),
                          ),
                          leading: Container(
                            width: 52,
                            height: 52,
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: cardColor,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: imgId > 0
                                ? Image.network(
                                    '$baseUrl/api/product-image-by-id/$imgId',
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(
                                      Icons.inventory_2_outlined,
                                      color: AppColors.gold,
                                    ),
                                  )
                                : const Icon(
                                    Icons.inventory_2_outlined,
                                    color: AppColors.gold,
                                  ),
                          ),
                          title: Text(
                            '${row['ProductName'] ?? ''}',
                            style: TextStyle(
                              color: textColor,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          subtitle: Text(
                            '${customerSpecific ? 'مخصص للعميل' : 'من المخزن (رصيد ${stock.toStringAsFixed(stock % 1 == 0 ? 0 : 2)})'}'
                            ' • بريميوم ${_QuotationFormScreenState._money(price)} ج'
                            '${period > 0 ? ' • تصنيع $period يوم' : ''}'
                            '\nتوفر الباقات: ${tierState('ستاندرد', 'HasCClassPrice')} • ${tierState('بريميوم', 'HasPremiumPrice')} • ${tierState('إيليت', 'HasElitePrice')}',
                            style: TextStyle(
                              color: customerSpecific
                                  ? (widget.isDark
                                        ? AppColors.gold
                                        : AppColors.goldDark)
                                  : subColor,
                              fontSize: 11,
                              height: 1.5,
                            ),
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.navy,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'تخصيص +',
                              style: TextStyle(
                                color: AppColors.gold,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            Navigator.pop(context, row);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// 🛡️ 3. نافذة تخصيص الصنف والبدائل المصنعية (آمنة 100% ضد الشاشة الحمراء)
// =============================================================================
class _ConfigureProductSheet extends StatefulWidget {
  final bool isDark;
  final Map<String, dynamic> product;
  final List<Map<String, dynamic>> alternatives;
  final _QuotationItem? existing;
  final void Function(String) onValidationError;

  const _ConfigureProductSheet({
    required this.isDark,
    required this.product,
    required this.alternatives,
    required this.existing,
    required this.onValidationError,
  });

  @override
  State<_ConfigureProductSheet> createState() => _ConfigureProductSheetState();
}

class _ConfigureProductSheetState extends State<_ConfigureProductSheet> {
  late String _tier;
  int? _alternativeId;
  Map<String, dynamic>? _selectedAlternative;
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _notesCtrl;

  @override
  void initState() {
    super.initState();
    _tier = widget.existing?.pricingTier ?? 'Premium';
    _alternativeId = widget.existing?.selectedAlternativeId;
    if (_alternativeId != null) {
      for (final alt in widget.alternatives) {
        if (_QuotationFormScreenState._int(alt['AlternativeID']) ==
            _alternativeId) {
          _selectedAlternative = alt;
          break;
        }
      }
    }
    _qtyCtrl = TextEditingController(text: '${widget.existing?.quantity ?? 1}');
    _priceCtrl = TextEditingController(
      text: '${widget.existing?.unitPrice ?? _defaultPrice()}',
    );
    _notesCtrl = TextEditingController(text: widget.existing?.notes ?? '');
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  double _defaultPrice() {
    final source = _selectedAlternative ?? widget.product;
    if (_selectedAlternative != null) {
      return switch (_tier) {
        'CClass' => _QuotationFormScreenState._num(
          source['SuggestedSalePriceCClass'],
        ),
        'Elite' => _QuotationFormScreenState._num(
          source['SuggestedSalePriceElite'],
        ),
        _ => _QuotationFormScreenState._num(
          source['SuggestedSalePricePremium'],
        ),
      };
    }
    return switch (_tier) {
      'CClass' => _QuotationFormScreenState._num(
        source['SuggestedSalePriceCClass'],
      ),
      'Elite' => _QuotationFormScreenState._num(
        source['SuggestedSalePriceElite'],
      ),
      _ => _QuotationFormScreenState._num(source['SuggestedSalePrice']),
    };
  }

  double _tierPrice(String tier) {
    final source = _selectedAlternative ?? widget.product;
    if (_selectedAlternative != null) {
      return switch (tier) {
        'CClass' => _QuotationFormScreenState._num(
          source['SuggestedSalePriceCClass'],
        ),
        'Elite' => _QuotationFormScreenState._num(
          source['SuggestedSalePriceElite'],
        ),
        _ => _QuotationFormScreenState._num(
          source['SuggestedSalePricePremium'],
        ),
      };
    }
    return switch (tier) {
      'CClass' => _QuotationFormScreenState._num(
        source['SuggestedSalePriceCClass'],
      ),
      'Elite' => _QuotationFormScreenState._num(
        source['SuggestedSalePriceElite'],
      ),
      _ => _QuotationFormScreenState._num(source['SuggestedSalePrice']),
    };
  }

  @override
  Widget build(BuildContext context) {
    final cardColor = AppColors.card(widget.isDark);
    final textColor = AppColors.text(widget.isDark);
    final subColor = AppColors.textSecondary(widget.isDark);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppColors.divider(widget.isDark),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${widget.product['ProductName'] ?? widget.existing?.productName ?? ''}',
                    style: TextStyle(
                      color: textColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Builder(
                    builder: (BuildContext context) {
                      String state(String label, double value) => value > 0
                          ? '$label: ${_QuotationFormScreenState._money(value)} ج'
                          : '$label: غير متوفر';
                      final period = _QuotationFormScreenState._int(
                        _selectedAlternative?['Period'] ??
                            widget.product['Period'],
                      );
                      return Text(
                        'توفر الباقات — ${state('ستاندرد', _tierPrice('CClass'))} • ${state('بريميوم', _tierPrice('Premium'))} • ${state('إيليت', _tierPrice('Elite'))}'
                        '${period > 0 ? '\nمدة التصنيع: $period يوم' : ''}',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.5,
                          color: subColor,
                          fontWeight: FontWeight.w700,
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<String>(
                    segments: const <ButtonSegment<String>>[
                      ButtonSegment<String>(
                        value: 'CClass',
                        label: Text('ستاندرد'),
                      ),
                      ButtonSegment<String>(
                        value: 'Premium',
                        label: Text('بريميوم'),
                      ),
                      ButtonSegment<String>(
                        value: 'Elite',
                        label: Text('إيليت'),
                      ),
                    ],
                    selected: <String>{_tier},
                    onSelectionChanged: (Set<String> value) {
                      setState(() {
                        _tier = value.first;
                        _priceCtrl.text = '${_defaultPrice()}';
                      });
                    },
                  ),
                  if (widget.alternatives.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 14),
                    DropdownButtonFormField<int?>(
                      initialValue: _alternativeId,
                      isExpanded: true,
                      dropdownColor: cardColor,
                      decoration: InputDecoration(
                        labelText: 'البديل المصنعي',
                        labelStyle: TextStyle(color: subColor),
                        prefixIcon: const Icon(
                          Icons.factory_rounded,
                          color: AppColors.goldDark,
                        ),
                        filled: true,
                        fillColor: AppColors.inputFill(widget.isDark),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      items: <DropdownMenuItem<int?>>[
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('المنتج الأساسي'),
                        ),
                        ...widget.alternatives.map((Map<String, dynamic> alt) {
                          return DropdownMenuItem<int?>(
                            value: _QuotationFormScreenState._int(
                              alt['AlternativeID'],
                            ),
                            child: Text(
                              '${alt['AlternativeName'] ?? ''}'
                              '${_QuotationFormScreenState._int(alt['Period']) > 0 ? ' • تصنيع ${_QuotationFormScreenState._int(alt['Period'])} يوم' : ''}',
                              softWrap: true,
                            ),
                          );
                        }),
                      ],
                      onChanged: (int? value) {
                        setState(() {
                          _alternativeId = value;
                          _selectedAlternative = value == null
                              ? null
                              : widget.alternatives.firstWhere(
                                  (Map<String, dynamic> alt) =>
                                      _QuotationFormScreenState._int(
                                        alt['AlternativeID'],
                                      ) ==
                                      value,
                                );
                          _priceCtrl.text = '${_defaultPrice()}';
                        });
                      },
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: _qtyCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,]'),
                            ),
                          ],
                          style: TextStyle(
                            color: textColor,
                            fontWeight: FontWeight.bold,
                          ),
                          decoration: InputDecoration(
                            labelText: 'الكمية *',
                            prefixIcon: const Icon(
                              Icons.production_quantity_limits_rounded,
                              color: AppColors.goldDark,
                            ),
                            filled: true,
                            fillColor: AppColors.inputFill(widget.isDark),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _priceCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,]'),
                            ),
                          ],
                          style: TextStyle(
                            color: textColor,
                            fontWeight: FontWeight.bold,
                          ),
                          decoration: InputDecoration(
                            labelText: 'سعر الوحدة *',
                            prefixIcon: const Icon(
                              Icons.local_offer_rounded,
                              color: AppColors.goldDark,
                            ),
                            filled: true,
                            fillColor: AppColors.inputFill(widget.isDark),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _notesCtrl,
                    maxLines: 2,
                    style: TextStyle(color: textColor),
                    decoration: InputDecoration(
                      labelText: 'ملاحظات خاصة بهذا البند',
                      prefixIcon: const Icon(
                        Icons.notes_rounded,
                        color: AppColors.goldDark,
                      ),
                      filled: true,
                      fillColor: AppColors.inputFill(widget.isDark),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: double.infinity,
                      minHeight: 50,
                    ),
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () {
                        final quantity = double.tryParse(
                          _qtyCtrl.text.replaceAll(',', ''),
                        );
                        final price = double.tryParse(
                          _priceCtrl.text.replaceAll(',', ''),
                        );
                        if (quantity == null ||
                            quantity <= 0 ||
                            price == null ||
                            price < 0) {
                          widget.onValidationError('راجع الكمية والسعر');
                          return;
                        }
                        if (_alternativeId != null && _defaultPrice() <= 0) {
                          widget.onValidationError(
                            'البديل «${_selectedAlternative?['AlternativeName'] ?? ''}» ليس له سعر بيع لباقة ${_QuotationFormScreenState._tierLabelStatic(_tier)} — حدّد سعر بيع البديل أولًا أو اختر باقة/بديلًا آخر',
                          );
                          return;
                        }
                        FocusScope.of(context).unfocus();
                        Navigator.pop(context, <String, dynamic>{
                          'tier': _tier,
                          'alternativeId': _alternativeId,
                          'selectedAlternative': _selectedAlternative,
                          'quantity': quantity,
                          'price': price,
                          'notes': _notesCtrl.text.trim(),
                        });
                      },
                      icon: const Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.gold,
                      ),
                      label: Text(
                        widget.existing == null
                            ? 'إضافة البند للعرض'
                            : 'حفظ تعديلات البند',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                      ),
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
}

class _QuotationItem {
  final int quotationDetailId;
  final int productId;
  // لقطة السطر القائم عند التحميل: سعره وباقته وبديله كما في
  // الخادم، حتى لا يمنع حد الأساسي حفظه بسعره دون تخفيض
  // (الفرض الفعلي خادمي من بنود العرض القائمة نفسها).
  final double? originalUnitPrice;
  final String? originalPricingTier;
  final int? originalAlternativeId;
  final String productName;
  String productDescription;
  String pricingTier;
  int? selectedAlternativeId;
  String selectedAlternativeName;
  String notes;
  Map<String, double> basePrices;
  int periodDays;
  bool? isCustomerSpecific;
  final TextEditingController quantityController;
  final TextEditingController priceController;
  final TextEditingController costController;
  final VoidCallback onChanged;
  final VoidCallback? onPriceEdited;

  _QuotationItem({
    this.quotationDetailId = 0,
    this.originalUnitPrice,
    this.originalPricingTier,
    this.originalAlternativeId,
    required this.productId,
    required this.productName,
    this.productDescription = '',
    this.pricingTier = 'Premium',
    this.selectedAlternativeId,
    this.selectedAlternativeName = '',
    double quantity = 1,
    double unitPrice = 0,
    double unitCost = 0,
    this.basePrices = const <String, double>{},
    this.periodDays = 0,
    this.isCustomerSpecific,
    this.notes = '',
    required this.onChanged,
    this.onPriceEdited,
  }) : quantityController = TextEditingController(text: '$quantity'),
       priceController = TextEditingController(text: '$unitPrice'),
       costController = TextEditingController(text: '$unitCost') {
    quantityController.addListener(onChanged);
    priceController.addListener(onChanged);
    priceController.addListener(_notifyPriceEdited);
    costController.addListener(onChanged);
  }

  void _notifyPriceEdited() => onPriceEdited?.call();

  double get basePrice => basePrices[pricingTier] ?? 0;

  bool get isUnchangedExistingBelowBase =>
      quotationDetailId > 0 &&
      originalUnitPrice != null &&
      originalPricingTier == pricingTier &&
      originalAlternativeId == selectedAlternativeId &&
      basePrice > 0 &&
      originalUnitPrice! < basePrice &&
      unitPrice >= originalUnitPrice!;
  double get unitCost =>
      double.tryParse(costController.text.replaceAll(',', '')) ?? 0;

  double get quantity =>
      double.tryParse(quantityController.text.replaceAll(',', '')) ?? 0;
  double get unitPrice =>
      double.tryParse(priceController.text.replaceAll(',', '')) ?? 0;
  double get total => quantity * unitPrice;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'quotationDetailId': quotationDetailId,
      'productId': productId,
      'quantity': quantity,
      'unitPrice': unitPrice,
      'pricingTier': pricingTier,
      'selectedAlternativeId': selectedAlternativeId,
      'notes': notes,
    };
  }

  void dispose() {
    quantityController
      ..removeListener(onChanged)
      ..dispose();
    priceController
      ..removeListener(onChanged)
      ..removeListener(_notifyPriceEdited)
      ..dispose();
    costController
      ..removeListener(onChanged)
      ..dispose();
  }
}
