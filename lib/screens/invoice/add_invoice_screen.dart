import 'package:flutter/material.dart';

import 'dart:ui' as ui;

import '../../widgets/app_snackbar.dart';

import 'dart:async';

import 'package:intl/intl.dart' hide TextDirection;
import 'package:http/http.dart' as http;

import 'dart:convert';

import '../../constants.dart';
import '../../services/app_colors.dart';
import '../../services/theme_service.dart';
import '../../services/permission_service.dart';
import '../../services/invoice_service.dart';
import '../../core/network/api_client.dart';
import '../../widgets/design_kit.dart';
import '../../services/design_tokens.dart';
import 'invoice_details_screen.dart';
import '../additional_charges_screen.dart';
import '../../core/auth/session_service.dart';

class AddInvoiceScreen extends StatefulWidget {
  final int userId;
  final String username;
  final int? invoiceId;
  final String initialType; // Sale | Purchase

  const AddInvoiceScreen({
    super.key,
    required this.userId,
    required this.username,
    this.invoiceId,
    this.initialType = 'Sale',
  });

  @override
  State<AddInvoiceScreen> createState() => _AddInvoiceScreenState();
}

class _AddInvoiceScreenState extends State<AddInvoiceScreen> {
  bool _loading = true;
  bool _saving = false;
  String _invoiceType = 'Sale';

  // Lookups
  List<dynamic> _warehouses = [];
  List<dynamic> _cashBoxes = [];
  String? _lookupsError;
  List<dynamic> _advances = [];
  String? _advancesError;

  // Selected
  Map<String, dynamic>? _selectedParty;
  int? _selectedWarehouseId;
  DateTime _transactionDate = DateTime.now();
  DateTime? _dueDate;
  String _paymentMethod = 'Cash';
  int? _selectedCashBoxId;

  final _refCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _discountPctCtrl = TextEditingController();
  final _discountAmtCtrl = TextEditingController();
  String _discountMode = 'percent';
  bool _deliveryManual = false;
  String? _deliveryStatus;
  int? _opportunityId;
  List<dynamic> _opportunities = [];
  final _paidCtrl = TextEditingController(text: '0');

  // Original values for edit mode
  double _originalPaid = 0;
  double _originalGrand = 0;
  bool _serverCanFullEdit = false;
  bool _serverCanLimitedEdit = false;
  String? _invoiceStatus;

  bool get _canFullEdit =>
      isEdit && PermissionService().canFullEditInvoices && _serverCanFullEdit;
  bool get _canLimitedEdit => isEdit && (_serverCanLimitedEdit || _canFullEdit);

  List<_InvoiceItem> _items = [];
  List<_ChargeItem> _charges = [];
  Set<int> _selectedAdvanceIds = {};

  bool get _isDark => ThemeService().isDarkMode;
  bool get isEdit => widget.invoiceId != null;
  bool get isPurchase => _invoiceType == 'Purchase';

  // دوال مساعدة آمنة لمنع الشاشة الحمراء بسبب اختلاف أنواع البيانات من الـ API
  static double _safeDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0.0;
  }

  static int _safeInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString()) ?? 0;
  }

  static String _safeInitial(String? text, [String fallback = 'ع']) {
    final clean = (text ?? '').trim();
    if (clean.isEmpty) return fallback;
    return clean.substring(0, 1);
  }

  double get _totalAmount => _items.fold(0.0, (sum, it) => sum + it.total);
  double get _discountWritten => _discountMode == 'percent'
      ? (double.tryParse(_discountPctCtrl.text) ?? 0)
      : (double.tryParse(_discountAmtCtrl.text) ?? 0);
  // الخصم على الأصناف فقط، بلا تقريب لأقرب 100 وبلا تجاوز إجمالي الأصناف
  double get _discountAmount {
    final raw = _discountMode == 'percent'
        ? _totalAmount * (_discountWritten / 100)
        : _discountWritten;
    if (raw <= 0) return 0;
    return raw > _totalAmount ? _totalAmount : raw;
  }

  double get _discountPercentEffective =>
      _totalAmount > 0 ? (_discountAmount / _totalAmount) * 100 : 0;

  String _fmtDateAr(DateTime d) => DateFormat('d MMMM yyyy', 'ar').format(d);
  String _statusAr(String? st) => switch (st) {
    'Paid' => 'مسددة بالكامل',
    'PartiallyPaid' => 'مسددة جزئيًا',
    'Cancelled' => 'ملغاة',
    'Open' => 'مفتوحة',
    'Unpaid' => 'غير مسددة',
    _ => (st == null || st.isEmpty) ? 'مفتوحة' : st,
  };
  String _tierAr(String t) => switch (t) {
    'CClass' => 'ستاندرد',
    'Elite' => 'إيليت',
    _ => 'بريميوم',
  };
  String _chargeTypeAr(String t) => switch (t) {
    'Shipping' => 'شحن',
    'Installation' => 'تركيب',
    'Inspection' => 'معاينة',
    'Advance' => 'دفعة مقدمة',
    'Modification' => 'تعديل',
    _ => 'أخرى',
  };
  int get _maxPeriodDays =>
      _items.fold(0, (m, it) => it.periodDays > m ? it.periodDays : m);
  void _recalcDelivery({bool force = false}) {
    if (_deliveryManual && !force) return;
    if (force) _deliveryManual = false;
    if (_maxPeriodDays > 0) {
      _dueDate = _transactionDate.add(Duration(days: _maxPeriodDays));
    }
  }

  double get _netTotal => _totalAmount - _discountAmount;
  double get _chargesTotal => _charges.fold(0.0, (sum, ch) => sum + ch.amount);
  double get _grandTotal => _netTotal + _chargesTotal;
  double get _advanceTotal => _advances
      .where(
        (a) => _selectedAdvanceIds.contains(
          _safeInt(a['ChargeId'] ?? a['ChargeID']),
        ),
      )
      .fold(0.0, (sum, a) => sum + _safeDouble(a['ChargeAmount']));
  double get _paidAmount => double.tryParse(_paidCtrl.text) ?? 0;
  double get _remaining {
    if (isEdit) {
      return _grandTotal - _originalPaid;
    }
    return _grandTotal - _advanceTotal - _paidAmount;
  }

  @override
  void initState() {
    super.initState();
    _invoiceType = widget.initialType;
    _discountPctCtrl.addListener(_onTotalsChanged);
    _discountAmtCtrl.addListener(_onTotalsChanged);
    _paidCtrl.addListener(_onTotalsChanged);
    _loadLookups();
  }

  void _onTotalsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    _notesCtrl.dispose();
    _discountPctCtrl.removeListener(_onTotalsChanged);
    _discountPctCtrl.dispose();
    _discountAmtCtrl.removeListener(_onTotalsChanged);
    _discountAmtCtrl.dispose();
    _paidCtrl.removeListener(_onTotalsChanged);
    _paidCtrl.dispose();
    for (final it in _items) {
      it.dispose();
    }
    for (final ch in _charges) {
      ch.dispose();
    }
    super.dispose();
  }

  Future<void> _loadLookups() async {
    setState(() {
      _loading = true;
      _lookupsError = null;
    });
    final errors = <String>[];
    List<dynamic> warehouses = [];
    List<dynamic> cashBoxes = [];
    try {
      // مخازن المستخدم النشطة فقط — بلا اختيار أول مخزن تلقائيًا
      warehouses = await InvoiceService.instance.getFormWarehouses();
    } catch (_) {
      errors.add('تعذر تحميل قائمة المخازن');
    }
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/cashbox/active'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode == 200) {
        cashBoxes = jsonDecode(res.body) as List;
      } else {
        errors.add('تعذر تحميل قائمة الخزائن');
      }
    } catch (_) {
      errors.add('تعذر تحميل قائمة الخزائن');
    }
    if (!isEdit && _refCtrl.text.trim().isEmpty) {
      try {
        final ref = await InvoiceService.instance.getNextReference(
          _invoiceType,
        );
        if (ref.isNotEmpty) _refCtrl.text = ref;
      } on ApiException catch (e) {
        errors.add(e.message);
      } catch (_) {
        errors.add('تعذر توليد رقم الفاتورة من الخادم');
      }
    }
    if (!mounted) return;
    setState(() {
      _warehouses = warehouses;
      _cashBoxes = cashBoxes;
      _lookupsError = errors.isEmpty ? null : errors.join(' — ');
      _loading = false;
    });
    if (isEdit) await _loadForEdit();
  }

  Future<void> _loadForEdit() async {
    try {
      final data = await InvoiceService.instance.getEditModel(
        widget.invoiceId!,
      );
      final header = Map<String, dynamic>.from(data['header'] as Map? ?? {});
      final details = (data['details'] as List?) ?? const [];
      final charges = (data['charges'] as List?) ?? const [];
      final capabilities = Map<String, dynamic>.from(
        data['capabilities'] as Map? ?? {},
      );
      if (!mounted) return;

      for (final it in _items) {
        it.dispose();
      }
      for (final ch in _charges) {
        ch.dispose();
      }

      setState(() {
        _serverCanFullEdit = capabilities['canFullEdit'] == true;
        _serverCanLimitedEdit = capabilities['canLimitedEdit'] == true;
        _invoiceStatus = capabilities['isCancelled'] == true
            ? 'Cancelled'
            : capabilities['isFullyPaid'] == true
            ? 'Paid'
            : header['InvoiceStatus']?.toString();
        _invoiceType = header['TransactionType']?.toString() ?? _invoiceType;
        _refCtrl.text = header['ReferenceNumber']?.toString() ?? '';
        _notesCtrl.text = header['Notes']?.toString() ?? '';
        final whId = header['WarehouseID'] ?? header['WarehouseId'];
        if (whId != null) _selectedWarehouseId = _safeInt(whId);
        _transactionDate = header['TransactionDate'] != null
            ? DateTime.tryParse(header['TransactionDate'].toString()) ??
                  DateTime.now()
            : DateTime.now();
        _dueDate = header['DueDate'] != null
            ? DateTime.tryParse(header['DueDate'].toString())
            : null;
        _paymentMethod = header['PaymentMethod']?.toString() ?? 'Cash';
        _deliveryStatus = header['DeliveryStatus']?.toString();
        _opportunityId = _safeInt(
          header['OpportunityID'] ?? header['OpportunityId'],
        );
        if (_opportunityId == 0) _opportunityId = null;
        _opportunities = (data['opportunities'] as List?) ?? const [];
        _deliveryManual = true;
        final mode =
            (header['DiscountEntryMode'] ?? header['DiscountMode'] ?? '')
                .toString()
                .toLowerCase();
        _discountMode = (mode == 'amount' || mode == 'value')
            ? 'amount'
            : (mode == 'percent' ||
                  _safeDouble(header['DiscountPercentage']) > 0)
            ? 'percent'
            : (_safeDouble(header['DiscountAmount']) > 0
                  ? 'amount'
                  : 'percent');
        _discountPctCtrl.text = _safeDouble(header['DiscountPercentage'])
            .toString();
        _discountAmtCtrl.text = _safeDouble(header['DiscountAmount'])
            .toString();
        _originalPaid = _safeDouble(header['PaidAmount']);
        _originalGrand = _safeDouble(header['GrandTotal']);

        final partyId = header['PartyID'] ?? header['PartyId'];
        final partyName = header['PartyName'] ?? header['SupplierName'] ?? '';
        if (partyId != null) {
          _selectedParty = {
            'PartyID': _safeInt(partyId),
            'PartyName': partyName.toString(),
            'Phone': (header['Phone'] ?? '').toString(),
            'City': (header['City'] ?? header['CityName'] ?? '').toString(),
            'AdvanceBalance': _safeDouble(header['AdvanceBalance']),
          };
        }

        _items = details.map((raw) {
          final d = Map<String, dynamic>.from(raw as Map);
          return _InvoiceItem(
            detailId: _safeInt(d['DetailID'] ?? d['DetailId']),
            productId: _safeInt(d['ProductID'] ?? d['ProductId']),
            productName: (d['ProductName'] ?? '').toString(),
            productDescription:
                (d['SpecificationSummary'] ?? d['ProductDescription'] ?? '')
                    .toString(),
            quantity: _safeDouble(d['Quantity'] ?? 1),
            unitPrice: _safeDouble(d['UnitPrice']),
            pricingTier: (d['PricingTier'] ?? 'Premium').toString(),
            selectedAlternativeId:
                d['SelectedAlternativeID'] ?? d['SelectedAlternativeId'],
            alternativeName: (d['AlternativeName'] ?? '').toString(),
            productCode: (d['ProductCode'] ?? d['Code'] ?? '').toString(),
            imageId: _safeInt(d['MainImageId'] ?? d['ImageID']),
            periodDays: _safeInt(d['AlternativePeriod'] ?? d['Period']),
            deliveredQty: _safeDouble(
              d['DeliveredQuantity'] ??
                  d['DeliveredQty'] ??
                  d['QuantityDelivered'],
            ),
            notes: (d['ItemNotes'] ?? d['Notes'] ?? d['DetailNotes'] ?? '')
                .toString(),
            basePrices: {
              'CClass': _safeDouble(d['SuggestedSalePriceCClass']),
              'Premium': _safeDouble(d['SuggestedSalePrice']),
              'Elite': _safeDouble(d['SuggestedSalePriceElite']),
            },
            availableStock: _safeInt(d['AvailableStock']),
            deliveryDate: d['DeliveryDate'] == null
                ? null
                : DateTime.tryParse(d['DeliveryDate'].toString()),
            deliveryDateIsCustom:
                d['DeliveryDateIsCustom'] == true ||
                d['DeliveryDateIsCustom'] == 1,
            isShowroom: d['Customer'] == null,
            onChanged: _onTotalsChanged,
            isEditMode: !_canFullEdit,
          );
        }).toList();

        _charges = charges.map((raw) {
          final c = Map<String, dynamic>.from(raw as Map);
          return _ChargeItem(
            chargeId: _safeInt(c['ChargeID'] ?? c['ChargeId']),
            chargeType: (c['ChargeType'] ?? 'Other').toString(),
            description: (c['ChargeDescription'] ?? '').toString(),
            amount: _safeDouble(c['ChargeAmount']),
            onChanged: _onTotalsChanged,
            isEditMode: true,
            isNew: false,
          );
        }).toList();
      });

      if ((_invoiceStatus == 'Cancelled' || _invoiceStatus == 'Paid') &&
          mounted) {
        AppSnackbar.show(
          context,
          'لا يمكن تعديل فاتورة ملغية أو مسددة بالكامل',
          type: AppSnackType.warning,
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        AppSnackbar.show(context, e.message, type: AppSnackType.error);
      }
    }
  }

  Future<List<dynamic>> _searchParties(String query) async {
    if (query.trim().isEmpty) return [];
    final api = ApiClient.instance;
    final res = await api.get(
      '/api/clients/search',
      query: {'q': query.trim()},
    );
    final body = api.decode(res);
    if (body is List) return body;
    if (body is Map && body['data'] is List) return body['data'] as List;
    throw const ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة عند البحث عن عميل',
    );
  }

  Future<List<dynamic>> _searchProducts(
    String query, {
    String source = 'all',
    int? warehouseId,
  }) async {
    final partyId = _safeInt(
      _selectedParty?['PartyID'] ??
          _selectedParty?['PartyId'] ??
          _selectedParty?['id'],
    );
    return InvoiceService.instance.getFormProducts(
      partyId: isPurchase ? null : partyId,
      warehouseId: warehouseId ?? _selectedWarehouseId,
      search: query.trim(),
      source: source,
    );
  }

  // الدفعات المقدمة غير المطبقة للعميل — GET /api/clients/:id/advances
  // يعيد قائمة عارية (ChargeID/ChargeAmount/ChargeDescription).
  // الفشل ظاهر الآن (رسالة خادم/اتصال في قسم العميل) بدل قائمة فارغة
  // صامتة كانت تُخفي غياب المسار أو رفضه.
  Future<void> _loadAdvances(int partyId) async {
    if (partyId <= 0) return;
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/clients/$partyId/advances?unappliedOnly=true'),
        headers: SessionService.instance.authHeaders,
      );
      if (!mounted) return;
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is List) {
          setState(() {
            _advances = decoded;
            _advancesError = null;
          });
        } else {
          setState(
            () =>
                _advancesError = 'استجابة غير متوقعة عند تحميل الدفعات المقدمة',
          );
        }
      } else {
        var message = 'فشل تحميل الدفعات المقدمة (${res.statusCode})';
        try {
          final decoded = jsonDecode(res.body);
          if (decoded is Map && decoded['message'] != null) {
            message = decoded['message'].toString();
          }
        } catch (_) {
          // جسم الخطأ ليس JSON — تبقى الرسالة الافتراضية بالحالة
        }
        setState(() => _advancesError = message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _advancesError = 'فشل الاتصال عند تحميل الدفعات المقدمة',
        );
      }
    }
  }

  _InvoiceItem _itemFromProduct(Map<String, dynamic> prod) {
    final pid = _safeInt(prod['ProductID'] ?? prod['ProductId']);
    String tier = 'Premium';
    final pType = '${prod['PricingType'] ?? prod['PricingTier'] ?? ''}'
        .toLowerCase();
    if (pType.contains('cclass') || pType.contains('standard')) {
      tier = 'CClass';
    } else if (pType.contains('elite')) {
      tier = 'Elite';
    }
    final basePrices = <String, double>{
      'CClass': isPurchase
          ? _safeDouble(prod['PurchasePriceCClass'] ?? prod['PurchasePrice'])
          : _safeDouble(prod['SuggestedSalePriceCClass']),
      'Premium': isPurchase
          ? _safeDouble(prod['PurchasePrice'])
          : _safeDouble(prod['SuggestedSalePrice']),
      'Elite': isPurchase
          ? _safeDouble(prod['PurchasePriceElite'] ?? prod['PurchasePrice'])
          : _safeDouble(prod['SuggestedSalePriceElite']),
    };
    var price = basePrices[tier] ?? 0;
    // آخر سعر فعلي للعميل إن أرسله الخادم يقدَّم على المقترح
    final last = _safeDouble(
      prod['LastActualUnitPrice'] ??
          prod['LastSalePrice'] ??
          prod['LastUnitPrice'] ??
          prod['LastPrice'],
    );
    if (!isPurchase && last > 0) price = last;
    return _InvoiceItem(
      productId: pid,
      productName: (prod['ProductName'] ?? 'صنف بدون اسم').toString(),
      productDescription:
          (prod['ProductDescription'] ?? prod['SpecificationSummary'] ?? '')
              .toString(),
      productCode: (prod['ProductCode'] ?? prod['Code'] ?? '').toString(),
      imageId: _safeInt(prod['MainImageId'] ?? prod['ImageID']),
      quantity: 1,
      unitPrice: price,
      pricingTier: tier,
      alternativeName: (prod['AlternativeName'] ?? '').toString(),
      imageUrl: (prod['ImageUrl'] ?? prod['ImageURL'] ?? '').toString(),
      alternatives: (prod['Alternatives'] as List?) ?? const [],
      selectedAlternativeId:
          prod['SelectedAlternativeID'] ?? prod['SelectedAlternativeId'],
      basePrices: basePrices,
      periodDays: _safeInt(prod['Period']),
      availableStock: _safeInt(
        prod['StockQuantity'] ?? prod['AvailableStock'] ?? prod['QTY'],
      ),
      isShowroom:
          '${prod['Source'] ?? ''}'.toLowerCase() == 'showroom' ||
          !('${prod['Source'] ?? ''}'.toLowerCase() == 'customer' ||
              prod['IsCustomerSpecific'] == 1 ||
              prod['IsCustomerSpecific'] == true ||
              prod['Customer'] != null),
      onChanged: _onTotalsChanged,
      isEditMode: false,
    );
  }

  void _addProduct(Map<String, dynamic> prod) {
    final pid = _safeInt(prod['ProductID'] ?? prod['ProductId']);
    if (pid != 0 && _items.any((it) => it.productId == pid)) {
      AppSnackbar.show(
        context,
        'هذا المنتج مضاف بالفعل في الفاتورة',
        type: AppSnackType.warning,
      );
      return;
    }
    setState(() {
      _items.add(_itemFromProduct(prod));
      _recalcDelivery();
    });
  }

  Future<void> _replaceItem(int idx, Map<String, dynamic> prod) async {
    final old = _items[idx];
    final pid = _safeInt(prod['ProductID'] ?? prod['ProductId']);
    if (_items.any((it) => it != old && it.productId == pid)) {
      AppSnackbar.show(
        context,
        'هذا المنتج مضاف بالفعل في بند آخر',
        type: AppSnackType.warning,
      );
      return;
    }
    if (old.deliveredQty > 0) {
      AppSnackbar.show(
        context,
        'لا يمكن استبدال بند سُلّم جزئيًا — ألغِ التسليمة من التسليمات أولًا',
        type: AppSnackType.error,
      );
      return;
    }
    if (old.detailId > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('استبدال بند قائم'),
          content: Text(
            'سيُحذف البند الحالي «${old.productName}» من الفاتورة ويحل محله «${prod['ProductName'] ?? ''}» عند الحفظ. متابعة؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('تراجع'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('استبدال'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final fresh = _itemFromProduct(prod);
    fresh.qtyCtrl.text = old.quantity.toStringAsFixed(0);
    fresh.notesCtrl.text = old.notesCtrl.text;
    fresh.deliveryDate = old.deliveryDate;
    fresh.deliveryDateIsCustom = old.deliveryDateIsCustom;
    // الاستبدال يلغي بديل المنتج القديم نهائيًا
    fresh.selectedAlternativeId = null;
    fresh.alternativeName = '';
    setState(() {
      old.dispose();
      _items[idx] = fresh;
      _recalcDelivery();
    });
  }

  Future<void> _deleteItem(int idx) async {
    final it = _items[idx];
    if (it.deliveredQty > 0) {
      AppSnackbar.show(
        context,
        'لا يمكن حذف بند سُلّم جزئيًا — ألغِ التسليمة من التسليمات أولًا',
        type: AppSnackType.error,
      );
      return;
    }
    if (it.detailId > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('حذف بند قائم'),
          content: Text(
            'سيُحذف «${it.productName}» من الفاتورة عند حفظ التعديل الكامل. متابعة؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('تراجع'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف البند'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() {
      it.dispose();
      _items.removeAt(idx);
      _recalcDelivery();
    });
  }

  // ===========================================================================
  // نوافذ البحث المنبثقة (محمية 100% ضد الشاشة الحمراء)
  // ===========================================================================

  Future<void> _openPartySearchSheet() async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) =>
          _PartySearchSheetWidget(isDark: _isDark, onSearch: _searchParties),
    );

    if (picked != null && mounted) {
      final partyId = _safeInt(
        picked['PartyID'] ?? picked['PartyId'] ?? picked['id'],
      );
      final oldId = _safeInt(
        _selectedParty?['PartyID'] ??
            _selectedParty?['PartyId'] ??
            _selectedParty?['id'],
      );
      if (_items.isNotEmpty && oldId != 0 && oldId != partyId) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('تغيير العميل'),
            content: const Text(
              'الأصناف الحالية اختيرت للعميل السابق وستُحذف من الفاتورة. متابعة؟',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('تراجع'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('تغيير وحذف الأصناف'),
              ),
            ],
          ),
        );
        if (ok != true || !mounted) return;
        for (final it in _items) {
          it.dispose();
        }
        _items = [];
      }
      setState(() {
        _selectedParty = picked;
        _selectedAdvanceIds.clear();
        _advances = [];
        _advancesError = null;
      });
      await _loadAdvances(partyId);
    }
  }

  Future<void> _openProductSearchSheet({int? replaceIdx}) async {
    if (!isPurchase && _selectedParty == null) {
      AppSnackbar.show(
        context,
        'اختر العميل أولًا قبل إضافة الأصناف',
        type: AppSnackType.warning,
      );
      return;
    }
    if (_selectedWarehouseId == null) {
      AppSnackbar.show(
        context,
        'اختر المخزن أولًا قبل إضافة الأصناف',
        type: AppSnackType.warning,
      );
      return;
    }
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ProductSearchSheetWidget(
        isDark: _isDark,
        isPurchase: isPurchase,
        warehouses: _warehouses,
        invoiceWarehouseId: _selectedWarehouseId,
        isProductAdded: (pid) => _items.any(
          (it) =>
              it.productId == pid &&
              (replaceIdx == null || _items.indexOf(it) != replaceIdx),
        ),
        onSearch: (q, source, whId) =>
            _searchProducts(q, source: source, warehouseId: whId),
        onAddProduct: (prod) {
          if (replaceIdx != null) {
            Navigator.pop(ctx);
            _replaceItem(replaceIdx, prod);
          } else {
            _addProduct(prod);
          }
        },
        addedCountGetter: () => _items.length,
      ),
    );
  }

  Future<String?> _askFullEditReason() async {
    String reasonText = '';
    final newItems = _items.where((e) => e.detailId == 0).length;
    final newCharges = _charges.where((e) => e.isNew).length;
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Directionality(
        textDirection: ui.TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(Icons.edit_note_rounded, color: AppColors.gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'تأكيد التعديل الكامل',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: Colors.orange.withOpacity(0.25)),
                  ),
                  child: Text(
                    'سيتم تحديث الأصناف والإجماليات والمخزون وتسجيل نسخة كاملة في سجل التدقيق.\n'
                    'الأصناف الحالية: ${_items.length} • الجديدة: $newItems • الرسوم الجديدة: $newCharges\n'
                    'الإجمالي: ${NumberFormat('#,##0.00').format(_originalGrand)} ← ${NumberFormat('#,##0.00').format(_grandTotal)} ج',
                    style: TextStyle(fontSize: 12, height: 1.6),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  maxLines: 3,
                  autofocus: true,
                  onChanged: (v) => reasonText = v,
                  style: TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'سبب التعديل *',
                    labelStyle: TextStyle(),
                    hintText: 'اكتب سببًا واضحًا ليظهر في سجل التعديلات',
                    hintStyle: TextStyle(fontSize: 11),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('إلغاء', style: TextStyle()),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                if (reasonText.trim().isEmpty) return;
                Navigator.pop(ctx, reasonText.trim());
              },
              icon: const Icon(Icons.save_rounded),
              label: Text('تأكيد وحفظ', style: TextStyle()),
            ),
          ],
        ),
      ),
    );
    return result;
  }

  Future<String?> _askMirrorSync(Map<String, dynamic> mirror) async {
    final ref =
        mirror['ReferenceNumber'] ?? '#${mirror['TransactionID'] ?? ''}';
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Directionality(
        textDirection: ui.TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'فاتورة الشراء المرآة',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Text(
            'تغيّرت أصناف العميل. ماذا تريد لفاتورة الشراء المرآة $ref؟',
            style: const TextStyle(height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'independent'),
              child: const Text('تركها مستقلة'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'manual'),
              child: const Text('فتحها للتعديل اليدوي'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, 'sync'),
              icon: const Icon(Icons.sync_rounded),
              label: const Text('مزامنة'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (isEdit && (_invoiceStatus == 'Cancelled' || _invoiceStatus == 'Paid')) {
      AppSnackbar.show(context, 'لا يمكن تعديل فاتورة ملغية أو مسددة بالكامل');
      return;
    }
    if (isEdit && !_canLimitedEdit) {
      AppSnackbar.show(context, 'ليس لديك صلاحية تعديل هذه الفاتورة');
      return;
    }
    if (_selectedParty == null && !isPurchase) {
      AppSnackbar.show(
        context,
        'اختر العميل أولاً',
        type: AppSnackType.warning,
      );
      return;
    }
    if (_selectedWarehouseId == null) {
      AppSnackbar.show(context, 'اختر المخزن', type: AppSnackType.warning);
      return;
    }
    if (_items.isEmpty) {
      AppSnackbar.show(
        context,
        'يجب وجود صنف واحد على الأقل',
        type: AppSnackType.warning,
      );
      return;
    }
    if (_items.any((e) => e.quantity <= 0 || e.unitPrice < 0)) {
      AppSnackbar.show(context, 'راجع الكميات والأسعار قبل الحفظ');
      return;
    }
    final deliveredShort = _items
        .where((e) => e.quantity < e.deliveredQty)
        .toList();
    if (deliveredShort.isNotEmpty) {
      AppSnackbar.show(
        context,
        'كمية «${deliveredShort.first.productName}» أقل من المسلم (${deliveredShort.first.deliveredQty}) — ألغِ التسليمة من التسليمات أولًا',
        type: AppSnackType.error,
      );
      return;
    }
    if (_discountMode == 'percent' &&
        (_discountWritten < 0 || _discountWritten > 100)) {
      AppSnackbar.show(
        context,
        'نسبة الخصم يجب أن تكون بين 0 و100',
        type: AppSnackType.error,
      );
      return;
    }
    if (_discountWritten < 0 || _discountAmount > _totalAmount + 0.001) {
      AppSnackbar.show(
        context,
        'الخصم لا يمكن أن يتجاوز إجمالي الأصناف',
        type: AppSnackType.error,
      );
      return;
    }
    if (_discountMode == 'amount' && _discountWritten > _totalAmount) {
      AppSnackbar.show(
        context,
        'قيمة الخصم أكبر من إجمالي الأصناف',
        type: AppSnackType.error,
      );
      return;
    }
    if (_charges.any(
      (c) => c.isNew && (c.description.trim().isEmpty || c.amount <= 0),
    )) {
      AppSnackbar.show(
        context,
        'كل رسم جديد يحتاج وصفًا ومبلغًا أكبر من صفر',
        type: AppSnackType.error,
      );
      return;
    }
    if (!isEdit && _refCtrl.text.trim().isEmpty) {
      AppSnackbar.show(
        context,
        'رقم الفاتورة فارغ — أعد تحميل القوائم أو اكتب الرقم قبل الحفظ',
        type: AppSnackType.error,
      );
      return;
    }
    if (isEdit && _grandTotal < _originalPaid) {
      AppSnackbar.show(
        context,
        'الإجمالي الجديد لا يمكن أن يقل عن المدفوع (${NumberFormat('#,##0.00').format(_originalPaid)} ج)',
        type: AppSnackType.error,
      );
      return;
    }

    final advanceTotal = _advanceTotal;
    if (!isEdit && _paidAmount + advanceTotal > _grandTotal) {
      AppSnackbar.show(
        context,
        'إجمالي المدفوع أكبر من الإجمالي',
        type: AppSnackType.error,
      );
      return;
    }
    if (!isEdit && _paidAmount > 0 && _selectedCashBoxId == null) {
      AppSnackbar.show(
        context,
        'يرجى اختيار الخزينة عند تسجيل دفعة.',
        type: AppSnackType.error,
      );
      return;
    }

    String? fullEditReason;
    if (_canFullEdit) {
      fullEditReason = await _askFullEditReason();
      if (fullEditReason == null) return;
    }

    setState(() => _saving = true);
    try {
      Map<String, dynamic> result;
      int? targetId = widget.invoiceId;
      Map<String, dynamic>? mirrorSync;

      if (isEdit && _canFullEdit) {
        result = await InvoiceService.instance.fullEdit(widget.invoiceId!, {
          'transactionDate': _transactionDate.toIso8601String(),
          'warehouseId': _selectedWarehouseId,
          'dueDate': _dueDate?.toIso8601String(),
          'paymentMethod': _paymentMethod,
          'notes': _notesCtrl.text.trim(),
          'discountEntryMode': _discountMode,
          'discountValue': _discountWritten,
          'discountPercentage': _discountPercentEffective,
          'discountAmount': _discountAmount,
          'items': _items
              .map(
                (it) => {
                  'detailId': it.detailId,
                  'productId': it.productId,
                  'quantity': it.quantity,
                  'unitPrice': it.unitPrice,
                  'pricingTier': it.pricingTier,
                  'selectedAlternativeId': it.selectedAlternativeId,
                  'notes': it.notesCtrl.text.trim(),
                  'deliveryDate': it.deliveryDateIsCustom
                      ? it.deliveryDate?.toIso8601String()
                      : null,
                  'deliveryDateIsCustom': it.deliveryDateIsCustom,
                },
              )
              .toList(),
          'newCharges': _charges
              .where((ch) => ch.isNew)
              .map(
                (ch) => {
                  'chargeType': ch.chargeType,
                  'chargeDescription': ch.description,
                  'chargeAmount': ch.amount,
                },
              )
              .toList(),
          'fullEditReason': fullEditReason,
        });
        final payload = result['data'];
        if (payload is Map && payload['mirrorSyncNeeded'] is Map) {
          mirrorSync = Map<String, dynamic>.from(
            payload['mirrorSyncNeeded'] as Map,
          );
        }
      } else if (isEdit) {
        await InvoiceService.instance.limitedEdit(widget.invoiceId!, {
          'notes': _notesCtrl.text.trim(),
          'dueDate': _dueDate?.toIso8601String(),
          'paymentMethod': _paymentMethod,
          if (_deliveryStatus != null) 'deliveryStatus': _deliveryStatus,
          'opportunityId': _opportunityId,
        });
        result = {'success': true, 'message': 'تم حفظ التعديلات'};
      } else {
        result = await InvoiceService.instance.create({
          'referenceNumber': _refCtrl.text.trim(),
          'transactionDate': _transactionDate.toIso8601String(),
          'dueDate': _dueDate?.toIso8601String(),
          'partyId': isPurchase
              ? 11
              : _safeInt(
                  _selectedParty!['PartyID'] ??
                      _selectedParty!['PartyId'] ??
                      _selectedParty!['id'],
                ),
          'transactionType': _invoiceType,
          'warehouseId': _selectedWarehouseId,
          'totalAmount': _totalAmount,
          'discountEntryMode': _discountMode,
          'discountValue': _discountWritten,
          'discountPercentage': _discountPercentEffective,
          'discountAmount': _discountAmount,
          'netTotalAmount': _netTotal,
          'totalChargesAmount': _chargesTotal,
          'grandTotal': _grandTotal,
          'paidAmount': _paidAmount,
          'cashBoxId': _selectedCashBoxId,
          'paymentMethod': _paymentMethod,
          'notes': _notesCtrl.text.trim(),
          'details': _items
              .map(
                (it) => {
                  'productId': it.productId,
                  'quantity': it.quantity,
                  'unitPrice': it.unitPrice,
                  'pricingTier': it.pricingTier,
                  'selectedAlternativeId': it.selectedAlternativeId,
                  'notes': it.notesCtrl.text.trim(),
                  'deliveryDate': it.deliveryDateIsCustom
                      ? it.deliveryDate?.toIso8601String()
                      : null,
                  'deliveryDateIsCustom': it.deliveryDateIsCustom,
                },
              )
              .toList(),
          'charges': _charges
              .map(
                (ch) => {
                  'description': ch.description,
                  'amount': ch.amount,
                  'chargeType': ch.chargeType,
                },
              )
              .toList(),
          'selectedAdvanceChargeIds': _selectedAdvanceIds.toList(),
        });
        targetId = _safeInt(result['transactionId'] ?? result['TransactionID']);
        if (targetId == 0) targetId = null;
      }

      if (!mounted) return;
      AppSnackbar.show(
        context,
        result['message']?.toString() ?? 'تم الحفظ بنجاح',
        type: AppSnackType.success,
      );

      if (mirrorSync != null) {
        final choice = await _askMirrorSync(mirrorSync);
        if (choice == 'manual' && mounted) {
          final mirrorId = _safeInt(
            mirrorSync['TransactionID'] ?? mirrorSync['TransactionId'],
          );
          if (mirrorId > 0) {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AddInvoiceScreen(
                  userId: widget.userId,
                  username: widget.username,
                  invoiceId: mirrorId,
                  initialType: 'Purchase',
                ),
              ),
            );
          }
        } else if (choice == 'sync' && mounted) {
          try {
            await InvoiceService.instance.syncMirror(
              _safeInt(
                mirrorSync['TransactionID'] ?? mirrorSync['TransactionId'],
              ),
            );
            if (mounted) {
              AppSnackbar.show(
                context,
                'تمت مزامنة فاتورة الشراء المرآة بنجاح',
                type: AppSnackType.success,
              );
            }
          } on ApiException catch (e) {
            if (mounted) {
              AppSnackbar.show(context, e.message, type: AppSnackType.error);
            }
          }
        }
      }

      if (!mounted) return;
      if (isEdit) {
        Navigator.pop(context, true);
        return;
      }
      targetId ??= widget.invoiceId;
      if (targetId != null && targetId > 0) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => InvoiceDetailsScreen(
              transactionId: targetId!,
              username: widget.username,
              invoiceType: _invoiceType,
            ),
          ),
        );
      } else {
        Navigator.pop(context, true);
      }
    } on ApiException catch (e) {
      if (mounted) {
        AppSnackbar.show(context, e.message, type: AppSnackType.error);
      }
    } catch (_) {
      if (mounted) {
        AppSnackbar.show(
          context,
          'حدث خطأ غير متوقع، حاول مرة أخرى',
          type: AppSnackType.error,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ===========================================================================
  // الواجهة الرسومية الفخمة (Ultra-Modern POS / FinTech UI)
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    final bgColor = _isDark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.gold.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isPurchase
                      ? Icons.local_mall_rounded
                      : Icons.point_of_sale_rounded,
                  color: AppColors.gold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isEdit
                          ? (isPurchase
                                ? 'تعديل فاتورة شراء'
                                : 'تعديل فاتورة مبيعات')
                          : (isPurchase
                                ? 'فاتورة مشتريات جديدة'
                                : 'فاتورة مبيعات جديدة'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      isEdit
                          ? 'رقم المرجع #${widget.invoiceId}'
                          : 'إصدار سريع ومباشر',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.gold,
                borderRadius: BorderRadius.circular(20),
              ),
              alignment: Alignment.center,
              child: Text(
                isPurchase ? 'مشتريات' : 'مبيعات',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: AppColors.navy,
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: _loading
            ? null
            : (isEdit && !_canLimitedEdit)
            ? null
            : _buildStickyBottomBar(),
        body: Stack(
          children: [
            _loading
                ? const AppLoading()
                : ListView(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
                    children: [
                      if (_lookupsError != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.error.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.error.withOpacity(0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                color: AppColors.error,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _lookupsError!,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: _loadLookups,
                                child: const Text('إعادة المحاولة'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      _buildHeroDashboard(),
                      const SizedBox(height: 16),
                      _buildPartyModernCard(),
                      const SizedBox(height: 16),
                      _buildWarehouseAndRefBar(),
                      const SizedBox(height: 16),
                      _buildItemsModernSection(),
                      const SizedBox(height: 16),
                      _buildChargesModernSection(),
                      const SizedBox(height: 16),
                      _buildReceiptSummaryCard(),
                    ],
                  ),
            if (_saving) AppBusyOverlay(text: 'جاري حفظ واعتماد الفاتورة...'),
          ],
        ),
      ),
    );
  }

  // لوحة التحكم العلوية المدمجة (Hero Financial Dashboard)
  Widget _buildHeroDashboard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navy, AppColors.navyLight],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withOpacity(0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'صافي قيمة الفاتورة الحالية',
                    style: TextStyle(fontSize: 11.5, color: Colors.white70),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        NumberFormat('#,##0').format(_grandTotal),
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: AppColors.gold,
                          height: 1.1,
                        ),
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
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: Colors.white.withOpacity(0.12)),
                ),
                child: Column(
                  children: [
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
                      'أصناف مضافة',
                      style: TextStyle(fontSize: 11, color: AppColors.gold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // كبسولات التواريخ التفاعلية
          Row(
            children: [
              Expanded(
                child: _buildDatePill(
                  icon: Icons.calendar_today_rounded,
                  label: 'تاريخ الفاتورة',
                  value: _fmtDateAr(_transactionDate),
                  onTap: (isEdit && !_canFullEdit)
                      ? null
                      : () async {
                          final d = await showDatePicker(
                            context: context,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                            initialDate: _transactionDate,
                          );
                          if (d != null) {
                            setState(() {
                              _transactionDate = d;
                              _recalcDelivery();
                            });
                          }
                        },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildDatePill(
                  icon: Icons.local_shipping_outlined,
                  label: 'موعد التسليم',
                  value: _dueDate == null
                      ? 'حدد الموعد'
                      : _fmtDateAr(_dueDate!),
                  isHighlighted: _dueDate != null,
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                      initialDate: _dueDate ?? DateTime.now(),
                    );
                    if (d != null) {
                      setState(() {
                        _dueDate = d;
                        _deliveryManual = true;
                      });
                    }
                  },
                ),
              ),
            ],
          ),
          if (!isPurchase) ...[
            const SizedBox(height: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _deliveryManual
                      ? 'موعد التسليم العام محدد يدويًا'
                      : (_maxPeriodDays > 0
                            ? 'محسوب من أطول مدة تصنيع: $_maxPeriodDays يوم'
                            : 'سيُحسب موعد التسليم من مدد تصنيع الأصناف'),
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                ),
                TextButton.icon(
                  onPressed: (isEdit && !_canLimitedEdit)
                      ? null
                      : () => setState(() => _recalcDelivery(force: true)),
                  icon: const Icon(
                    Icons.refresh_rounded,
                    size: 16,
                    color: AppColors.gold,
                  ),
                  label: const Text(
                    'إعادة الحساب من مدد الأصناف',
                    style: TextStyle(fontSize: 11, color: AppColors.gold),
                  ),
                ),
              ],
            ),
          ],
          if (isEdit) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 15,
                    color: Colors.orangeAccent,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${_statusAr(_invoiceStatus)} — ' +
                          (_canFullEdit
                              ? 'تعديل كامل: الأصناف والأسعار والمخزن والخصم والرسوم الجديدة'
                              : _canLimitedEdit
                              ? 'تعديل محدود: الملاحظات والاستحقاق وحالة التسليم وطريقة الدفع والفرصة المرتبطة فقط'
                              : 'لا تملك صلاحية تعديل هذه الفاتورة'),
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.orange.shade100,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDatePill({
    required IconData icon,
    required String label,
    required String value,
    VoidCallback? onTap,
    bool isHighlighted = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isHighlighted
              ? AppColors.gold.withOpacity(0.18)
              : Colors.white.withOpacity(0.07),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: isHighlighted
                ? AppColors.gold.withOpacity(0.5)
                : Colors.white.withOpacity(0.1),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppColors.gold),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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

  // كارت العميل الذكي (VIP Client Ticket)
  Widget _buildPartyModernCard() {
    final surface = _isDark ? AppColors.darkCard : Colors.white;

    if (isPurchase) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.blue.withOpacity(0.25)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.withOpacity(0.1),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(
                Icons.factory_rounded,
                color: Colors.blue.shade600,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'المورد المعتمد: المصنع الرئيسي (كود 11)',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 13.5,
                    ),
                  ),
                  Text(
                    'فاتورة توريد مباشر لمعرض الشركة — تضاف للمخزون عند الاستلام',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          if (_selectedParty == null)
            InkWell(
              onTap: isEdit ? null : _openPartySearchSheet,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.gold.withOpacity(0.25),
                            AppColors.gold.withOpacity(0.08),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                      child: Icon(
                        Icons.person_add_alt_1_rounded,
                        color: AppColors.navy,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تحديد العميل صاحب الفاتورة *',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                            ),
                          ),
                          Text(
                            'اضغط للبحث السريع بالاسم أو رقم الموبايل',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.grey,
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
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.search_rounded,
                            size: 15,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'اختيار',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: 50,
                        height: 50,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.navy,
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                        ),
                        child: Text(
                          _safeInitial(
                            _selectedParty!['PartyName']?.toString(),
                          ),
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
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    (_selectedParty!['PartyName'] ?? '')
                                        .toString(),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.verified_rounded,
                                  color: Colors.green,
                                  size: 16,
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Directionality(
                              textDirection: ui.TextDirection.ltr,
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: Text(
                                  '${(_selectedParty!['Phone'] ?? 'بدون رقم هاتف').toString()}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            if ('${_selectedParty!['City'] ?? _selectedParty!['CityName'] ?? ''}'
                                .isNotEmpty)
                              Text(
                                'المدينة: ${_selectedParty!['City'] ?? _selectedParty!['CityName']}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            if (_safeDouble(_selectedParty!['AdvanceBalance']) >
                                0)
                              Text(
                                'رصيد دفعات مقدمة: ${NumberFormat('#,###').format(_safeDouble(_selectedParty!['AdvanceBalance']))} ج',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.teal.shade700,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (!isEdit)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            backgroundColor: AppColors.gold.withOpacity(0.15),
                            foregroundColor: AppColors.navy,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: _openPartySearchSheet,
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
                  if (_advancesError != null && !isEdit) ...[
                    const Divider(height: 22),
                    Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 16,
                          color: AppColors.error,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _advancesError!,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.error,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            final pid = _safeInt(
                              _selectedParty?['PartyID'] ??
                                  _selectedParty?['PartyId'] ??
                                  _selectedParty?['id'],
                            );
                            if (pid > 0) _loadAdvances(pid);
                          },
                          child: const Text('إعادة المحاولة'),
                        ),
                      ],
                    ),
                  ],
                  if (_advances.isNotEmpty && !isEdit) ...[
                    const Divider(height: 22),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'سلف غير مطبقة للعميل — اختر ما يُخصم من هذه الفاتورة:',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.teal.shade700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ..._advances.map((adv) {
                      final id = _safeInt(adv['ChargeId'] ?? adv['ChargeID']);
                      final amount = _safeDouble(adv['ChargeAmount']);
                      final desc = (adv['ChargeDescription'] ?? 'دفعة مقدمة')
                          .toString();
                      final rawDate =
                          adv['ChargeDate'] ?? adv['CreatedAt'] ?? adv['Date'];
                      final dt = rawDate == null
                          ? null
                          : DateTime.tryParse(rawDate.toString());
                      final selected = _selectedAdvanceIds.contains(id);
                      return CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: selected,
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            _selectedAdvanceIds.add(id);
                          } else {
                            _selectedAdvanceIds.remove(id);
                          }
                        }),
                        title: Text(
                          desc,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          dt == null ? '' : _fmtDateAr(dt),
                          style: const TextStyle(fontSize: 11),
                        ),
                        secondary: Text(
                          '${NumberFormat('#,###').format(amount)} ج',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  // شريط المخزن ورقم الفاتورة (Warehouse & Reference Compact Bar)
  Widget _buildWarehouseAndRefBar() {
    final surface = _isDark ? AppColors.darkCard : Colors.white;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<int?>(
            value: _selectedWarehouseId,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'المخزن المعني بالصرف/الاستلام *',
              labelStyle: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
              ),
              prefixIcon: Icon(
                Icons.warehouse_rounded,
                size: 18,
                color: AppColors.gold,
              ),
              filled: true,
              fillColor: _isDark
                  ? Colors.white.withOpacity(0.03)
                  : AppColors.lightInputFill,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
            ),
            items: [
              DropdownMenuItem<int?>(
                value: null,
                child: Text('اختر المخزن...', style: TextStyle(fontSize: 12)),
              ),
              ..._warehouses.map(
                (w) => DropdownMenuItem<int?>(
                  value: _safeInt(w['WarehouseID'] ?? w['WarehouseId']),
                  child: Text(
                    '${w['WarehouseName'] ?? ''}${'${w['BranchNameAr'] ?? w['BranchName'] ?? ''}'.isEmpty ? '' : ' — فرع ${w['BranchNameAr'] ?? w['BranchName']}${w['IsUserBranch'] == true || w['IsUserBranch'] == 1 ? ' (فرعك)' : ''}'}',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
            onChanged: (isEdit && !_canFullEdit)
                ? null
                : (v) async {
                    if (_items.isNotEmpty &&
                        _selectedWarehouseId != null &&
                        v != _selectedWarehouseId) {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('تغيير المخزن'),
                          content: const Text(
                            'أرصدة الأصناف الحالية من المخزن السابق وستُحذف من الفاتورة. متابعة؟',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('تراجع'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('تغيير وحذف الأصناف'),
                            ),
                          ],
                        ),
                      );
                      if (ok != true || !mounted) return;
                      for (final it in _items) {
                        it.dispose();
                      }
                      _items = [];
                    }
                    setState(() => _selectedWarehouseId = v);
                  },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _refCtrl,
            readOnly: isEdit,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            decoration: InputDecoration(
              labelText: 'رقم الفاتورة',
              labelStyle: TextStyle(fontSize: 11),
              hintText: 'مولّد من الخادم — قابل للتغيير',
              hintStyle: TextStyle(fontSize: 11),
              prefixIcon: const Icon(
                Icons.tag_rounded,
                size: 17,
                color: Colors.grey,
              ),
              filled: true,
              fillColor: _isDark
                  ? Colors.white.withOpacity(0.03)
                  : AppColors.lightInputFill,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // قسم الأصناف الحديث (Bento Line-Item Cards)
  Widget _buildItemsModernSection() {
    final surface = _isDark ? AppColors.darkCard : Colors.white;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.gold.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.shopping_bag_rounded,
                  color: AppColors.navy,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'بنود وأصناف الفاتورة',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 14.5,
                      ),
                    ),
                    Text(
                      _items.isEmpty
                          ? 'لم يتم إدراج أصناف بعد'
                          : 'إجمالي ${_items.length} صنف بقيمة ${NumberFormat('#,###').format(_totalAmount)} ج',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              if (!isEdit || _canFullEdit)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                  ),
                  onPressed: _openProductSearchSheet,
                  icon: Icon(
                    Icons.add_circle_outline_rounded,
                    size: 17,
                    color: AppColors.gold,
                  ),
                  label: Text(
                    'إضافة أصناف',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (_items.isEmpty)
            InkWell(
              onTap: (!isEdit || _canFullEdit) ? _openProductSearchSheet : null,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  vertical: 32,
                  horizontal: 16,
                ),
                decoration: BoxDecoration(
                  color: _isDark
                      ? Colors.white.withOpacity(0.02)
                      : AppColors.lightInputFill,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(
                    color: AppColors.gold.withOpacity(0.35),
                    style: BorderStyle.solid,
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.add_shopping_cart_rounded,
                      size: 42,
                      color: AppColors.gold,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'اضغط هنا لفتح كتالوج المنتجات وإضافة الأصناف',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      'يمكنك البحث بالاسم واختيار أكثر من صنف دفعة واحدة',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            if (!isPurchase) ...[
              Builder(
                builder: (_) {
                  final groups = <String, int>{};
                  for (final it in _items) {
                    final d = it.deliveryDateIsCustom && it.deliveryDate != null
                        ? it.deliveryDate!
                        : (_dueDate ?? _transactionDate);
                    final key = _fmtDateAr(d);
                    groups[key] = (groups[key] ?? 0) + 1;
                  }
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in groups.entries)
                        Chip(
                          avatar: const Icon(Icons.event_rounded, size: 16),
                          label: Text(
                            '${e.key} — ${e.value} بند',
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
            ],
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, idx) => _buildBentoItemCard(_items[idx], idx),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBentoItemCard(_InvoiceItem it, int idx) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _isDark
            ? Colors.white.withOpacity(0.03)
            : AppColors.lightInputFill,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: Colors.grey.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // الهيدر: رقم البند + اسم الصنف + زر الحذف
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.navy,
                  borderRadius: BorderRadius.circular(AppRadius.xs),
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
                  children: [
                    Text(
                      it.productName,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: it.isShowroom
                                ? Colors.teal.withOpacity(0.12)
                                : Colors.indigo.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            it.isShowroom
                                ? 'معرض • متاح بالمخزن: ${it.availableStock}'
                                : 'طلبية مخصصة للعميل',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: it.isShowroom
                                  ? Colors.teal.shade700
                                  : Colors.indigo.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!isEdit || _canFullEdit) ...[
                IconButton(
                  tooltip: 'استبدال المنتج',
                  icon: const Icon(Icons.swap_horiz_rounded, size: 19),
                  onPressed: () => _openProductSearchSheet(replaceIdx: idx),
                ),
                InkWell(
                  onTap: () => _deleteItem(idx),
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                    ),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: Colors.red,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (it.productDescription.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              it.productDescription.trim(),
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.grey.shade700,
                height: 1.5,
              ),
            ),
          ],
          if (it.alternatives.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'البدائل: ${it.alternatives.map((a) => a is Map ? '${a['AlternativeName'] ?? a['Name'] ?? ''}' : '$a').where((e) => e.isNotEmpty).join('، ')}',
              style: const TextStyle(fontSize: 11.5, height: 1.5),
            ),
          ],
          if (it.alternativeName.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'البديل: ${it.alternativeName.trim()}',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
          if (it.deliveredQty > 0) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'مسلم جزئيًا: ${it.deliveredQty} من ${it.quantity} — لا حذف ولا استبدال ولا نقص عن المسلم؛ ألغِ التسليمة من التسليمات أولًا',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  height: 1.5,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          // الباقة للعرض فقط — لا تُختار من الفاتورة
          Row(
            children: [
              Chip(
                avatar: const Icon(Icons.layers_rounded, size: 16),
                label: Text(
                  'الباقة: ${_tierAr(it.pricingTier)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (it.periodDays > 0) ...[
                const SizedBox(width: 8),
                Chip(
                  avatar: const Icon(
                    Icons.precision_manufacturing_rounded,
                    size: 16,
                  ),
                  label: Text(
                    'تصنيع ${it.periodDays} يوم',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          // الكمية + السعر + الإجمالي
          Row(
            children: [
              // كبسولة الكمية
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: _isDark ? AppColors.darkBackground : Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: Colors.grey.withOpacity(0.25)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildStepBtn(
                      icon: Icons.remove_rounded,
                      onTap: it.isEditMode
                          ? null
                          : () {
                              if (it.quantity - 1 < it.deliveredQty) {
                                AppSnackbar.show(
                                  context,
                                  'لا يمكن النقص عن المسلم (${it.deliveredQty}) — ألغِ التسليمة من التسليمات أولًا',
                                  type: AppSnackType.error,
                                );
                              } else if (it.quantity > 1) {
                                it.qtyCtrl.text = (it.quantity - 1)
                                    .toStringAsFixed(0);
                              }
                            },
                    ),
                    SizedBox(
                      width: 40,
                      child: TextField(
                        controller: it.qtyCtrl,
                        readOnly: it.isEditMode,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        style: TextStyle(
                          fontSize: 13.5,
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
                      onTap: it.isEditMode
                          ? null
                          : () {
                              it.qtyCtrl.text = (it.quantity + 1)
                                  .toStringAsFixed(0);
                            },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // سعر الوحدة
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _isDark ? AppColors.darkBackground : Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: Colors.grey.withOpacity(0.25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'سعر الوحدة (ج.م)',
                        style: TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                      TextField(
                        controller: it.priceCtrl,
                        readOnly: it.isEditMode,
                        keyboardType: TextInputType.number,
                        style: TextStyle(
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
              // إجمالي الصنف
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.navy.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'الإجمالي',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    Text(
                      '${NumberFormat('#,###').format(it.total)} ج',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                        color: _isDark ? AppColors.gold : AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Item 9 (Pkg1): per-line delivery date (sales only). Default
          // inherits the header date; picking a date detaches the line.
          if (!isPurchase) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.event_rounded, size: 16, color: AppColors.goldDark),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'موعد تسليم البند: ${_fmtDateAr(it.deliveryDateIsCustom && it.deliveryDate != null ? it.deliveryDate! : (_dueDate ?? _transactionDate))}${it.deliveryDateIsCustom ? ' (موعد خاص)' : ' (وارث موعد الفاتورة)'}',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
                if (it.deliveryDateIsCustom)
                  IconButton(
                    icon: const Icon(Icons.undo_rounded, size: 18),
                    tooltip: 'إرجاع البند لتاريخ الفاتورة',
                    onPressed: it.isEditMode
                        ? null
                        : () => setState(() {
                            it.deliveryDate = null;
                            it.deliveryDateIsCustom = false;
                          }),
                  ),
                IconButton(
                  icon: const Icon(Icons.calendar_month_rounded, size: 18),
                  tooltip: 'تعديل موعد البند',
                  onPressed: it.isEditMode
                      ? null
                      : () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate:
                                it.deliveryDateIsCustom &&
                                    it.deliveryDate != null
                                ? it.deliveryDate!
                                : (_dueDate ?? _transactionDate),
                            firstDate: DateTime(2020),
                            lastDate: DateTime.now().add(
                              const Duration(days: 730),
                            ),
                          );
                          if (picked != null) {
                            setState(() {
                              it.deliveryDate = picked;
                              it.deliveryDateIsCustom = true;
                            });
                          }
                        },
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: it.notesCtrl,
            readOnly: it.isEditMode,
            maxLines: 2,
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(
              labelText: 'ملاحظة البند',
              hintText: 'تُحفظ مع البند كما هي',
              hintStyle: const TextStyle(fontSize: 11),
              prefixIcon: const Icon(Icons.sticky_note_2_outlined, size: 18),
              filled: true,
              fillColor: _isDark
                  ? Colors.white.withOpacity(0.03)
                  : Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.sm),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepBtn({
    required IconData icon,
    VoidCallback? onTap,
    bool isPlus = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.xs),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: isPlus
              ? AppColors.gold.withOpacity(0.2)
              : Colors.grey.withOpacity(0.12),
          borderRadius: BorderRadius.circular(AppRadius.xs),
        ),
        child: Icon(
          icon,
          size: 16,
          color: isPlus ? AppColors.navy : Colors.grey.shade700,
        ),
      ),
    );
  }

  // قسم الرسوم الإضافية والملاحظات
  Widget _buildChargesModernSection() {
    final surface = _isDark ? AppColors.darkCard : Colors.white;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.local_shipping_rounded,
                color: Colors.deepPurple.shade400,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'مصاريف الشحن والتركيب والملاحظات',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5),
                ),
              ),
              if (!isEdit || _canFullEdit)
                TextButton.icon(
                  onPressed: () => setState(
                    () => _charges.add(
                      _ChargeItem(
                        chargeType: 'Shipping',
                        description: '',
                        amount: 0,
                        onChanged: _onTotalsChanged,
                        isEditMode: false,
                        isNew: true,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: Text(
                    'إضافة رسم',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          if (_charges.isNotEmpty) ...[
            const SizedBox(height: 8),
            ..._charges.asMap().entries.map((entry) {
              final idx = entry.key;
              final ch = entry.value;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _isDark
                      ? Colors.white.withOpacity(0.03)
                      : AppColors.lightInputFill,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Row(
                  children: [
                    if (ch.isNew)
                      SizedBox(
                        width: 104,
                        child: DropdownButtonFormField<String>(
                          value: ch.chargeType,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'النوع',
                            isDense: true,
                            border: OutlineInputBorder(),
                            contentPadding: EdgeInsets.all(10),
                          ),
                          items: const [
                            DropdownMenuItem(
                              value: 'Shipping',
                              child: Text('شحن'),
                            ),
                            DropdownMenuItem(
                              value: 'Installation',
                              child: Text('تركيب'),
                            ),
                            DropdownMenuItem(
                              value: 'Other',
                              child: Text('أخرى'),
                            ),
                          ],
                          onChanged: (v) =>
                              setState(() => ch.chargeType = v ?? 'Other'),
                        ),
                      )
                    else
                      Chip(
                        label: Text(
                          _chargeTypeAr(ch.chargeType),
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: ch.descCtrl,
                        readOnly: ch.isEditMode,
                        style: TextStyle(fontSize: 12),
                        decoration: InputDecoration(
                          hintText: 'بيان الرسم (شحن/تركيب)...',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          contentPadding: const EdgeInsets.all(10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: ch.amountCtrl,
                        readOnly: ch.isEditMode,
                        keyboardType: TextInputType.number,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                        decoration: InputDecoration(
                          labelText: 'القيمة',
                          suffixText: 'ج',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          contentPadding: const EdgeInsets.all(10),
                        ),
                      ),
                    ),
                    if (!isEdit || ch.isNew)
                      IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: Colors.red,
                        ),
                        onPressed: () => setState(() {
                          ch.dispose();
                          _charges.removeAt(idx);
                        }),
                      ),
                  ],
                ),
              );
            }),
          ],
          if (_charges.any((c) => !c.isNew))
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'الرسوم القائمة للقراءة فقط ولا تُعدل من هنا',
                style: TextStyle(fontSize: 11),
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AdditionalChargesScreen(
                    userId: widget.userId,
                    username: widget.username,
                    initialPartyId: _safeInt(
                      _selectedParty?['PartyID'] ??
                          _selectedParty?['PartyId'] ??
                          _selectedParty?['id'],
                    ),
                  ),
                ),
              ),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('رسوم المعاينة والدفعة المقدمة من شاشة الرسوم'),
            ),
          ),
          const SizedBox(height: 10),
          if (isEdit && !_canFullEdit) ...[
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _deliveryStatus,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'حالة التسليم',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'Pending',
                        child: Text('قيد الانتظار'),
                      ),
                      DropdownMenuItem(
                        value: 'InProgress',
                        child: Text('جارٍ التجهيز'),
                      ),
                      DropdownMenuItem(
                        value: 'Delivered',
                        child: Text('تم التسليم'),
                      ),
                      DropdownMenuItem(
                        value: 'PartiallyDelivered',
                        child: Text('تسليم جزئي'),
                      ),
                    ],
                    onChanged: _canLimitedEdit
                        ? (v) => setState(() => _deliveryStatus = v)
                        : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    value: _opportunityId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'الفرصة المرتبطة',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('بدون فرصة'),
                      ),
                      ..._opportunities.map(
                        (o) => DropdownMenuItem<int?>(
                          value: _safeInt(
                            o['OpportunityID'] ?? o['OpportunityId'],
                          ),
                          child: Text(
                            '${o['OpportunityName'] ?? o['Title'] ?? o['Name'] ?? ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: _canLimitedEdit
                        ? (v) => setState(() => _opportunityId = v)
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: _notesCtrl,
            readOnly: isEdit && !_canLimitedEdit,
            maxLines: 2,
            style: TextStyle(fontSize: 12),
            decoration: InputDecoration(
              hintText:
                  'اكتب أي ملاحظات إضافية أو شروط تسليم خاصة بالفاتورة...',
              hintStyle: TextStyle(fontSize: 11, color: Colors.grey),
              prefixIcon: const Icon(Icons.notes_rounded, size: 18),
              filled: true,
              fillColor: _isDark
                  ? Colors.white.withOpacity(0.03)
                  : AppColors.lightInputFill,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // كارت ملخص الفاتورة والدفع (Modern Financial Receipt)
  Widget _buildReceiptSummaryCard() {
    final surface = _isDark ? AppColors.darkCard : Colors.white;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        border: Border.all(color: AppColors.gold.withOpacity(0.35), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.receipt_long_rounded, color: AppColors.gold, size: 22),
              const SizedBox(width: 8),
              Text(
                'الحساب الختامي وطريقة السداد',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _receiptRow(
            'إجمالي قيمة الأصناف',
            '${NumberFormat('#,###').format(_totalAmount)} ج',
          ),
          const SizedBox(height: 10),
          // الخصم: نسبة أو قيمة، على الأصناف فقط وبلا تقريب
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'الخصم على الأصناف',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              ChoiceChip(
                label: const Text('نسبة %'),
                selected: _discountMode == 'percent',
                onSelected: (isEdit && !_canFullEdit)
                    ? null
                    : (_) => setState(() => _discountMode = 'percent'),
              ),
              ChoiceChip(
                label: const Text('قيمة جنيه'),
                selected: _discountMode == 'amount',
                onSelected: (isEdit && !_canFullEdit)
                    ? null
                    : (_) => setState(() => _discountMode = 'amount'),
              ),
              SizedBox(
                width: 120,
                child: TextField(
                  controller: _discountMode == 'percent'
                      ? _discountPctCtrl
                      : _discountAmtCtrl,
                  readOnly: isEdit && !_canFullEdit,
                  textAlign: TextAlign.center,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                  decoration: InputDecoration(
                    hintText: '0',
                    suffixText: _discountMode == 'percent' ? '%' : 'ج',
                    isDense: true,
                    filled: true,
                    fillColor: _isDark
                        ? Colors.white.withOpacity(0.05)
                        : AppColors.lightInputFill,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _receiptRow(
            'قيمة الخصم',
            '- ${NumberFormat('#,###.##').format(_discountAmount)} ج',
            valueColor: Colors.red.shade600,
          ),
          const SizedBox(height: 6),
          _receiptRow(
            'إجمالي الرسوم الإضافية',
            '+ ${NumberFormat('#,###.##').format(_chargesTotal)} ج',
            valueColor: AppColors.navy,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(),
          ),
          // الصافي النهائي البارز
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.navy,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'الإجمالي النهائي المطلوب',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
                AmountText(
                  value: '${NumberFormat('#,###').format(_grandTotal)} ج.م',
                  size: 18,
                  color: AppColors.gold,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // اختيار وسيلة الدفع بشكل مرئي عصري
          Text(
            'وسيلة الدفع المعتمدة:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _buildPaymentMethodCard(
                'Cash',
                'نقدي (كاش)',
                Icons.payments_rounded,
              ),
              const SizedBox(width: 8),
              _buildPaymentMethodCard(
                'Bank',
                'تحويل بنكي',
                Icons.account_balance_rounded,
              ),
              const SizedBox(width: 8),
              _buildPaymentMethodCard(
                'Visa',
                'بطاقة فيزا',
                Icons.credit_card_rounded,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (!isEdit) ...[
            TextField(
              controller: _paidCtrl,
              keyboardType: TextInputType.number,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900),
              decoration: InputDecoration(
                labelText: 'المبلغ المدفوع الآن عند الإصدار',
                labelStyle: TextStyle(fontSize: 12),
                prefixIcon: Icon(
                  Icons.attach_money_rounded,
                  color: Colors.green.shade700,
                ),
                suffixIcon: TextButton(
                  onPressed: () {
                    final full = (_grandTotal - _advanceTotal).clamp(
                      0,
                      double.infinity,
                    );
                    _paidCtrl.text = full.toStringAsFixed(0);
                  },
                  child: Text(
                    'سداد بالكامل',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppColors.navy,
                    ),
                  ),
                ),
                filled: true,
                fillColor: Colors.green.withOpacity(0.06),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide(color: Colors.green.withOpacity(0.3)),
                ),
              ),
            ),
            if (_paidAmount > 0) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<int?>(
                value: _selectedCashBoxId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'الخزينة',
                  labelStyle: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                  prefixIcon: Icon(
                    Icons.account_balance_wallet_rounded,
                    size: 18,
                    color: AppColors.gold,
                  ),
                  filled: true,
                  fillColor: _isDark
                      ? Colors.white.withOpacity(0.03)
                      : AppColors.lightInputFill,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                ),
                items: [
                  DropdownMenuItem<int?>(
                    value: null,
                    child: Text(
                      'اختر الخزينة...',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  ..._cashBoxes
                      .where(
                        (c) =>
                            c['IsActive'] == true ||
                            c['IsActive'] == 1 ||
                            c['IsActive'] == null,
                      )
                      .map(
                        (c) => DropdownMenuItem<int?>(
                          value: _safeInt(c['CashBoxID'] ?? c['CashBoxId']),
                          child: Text(
                            (c['CashBoxName'] ?? '').toString(),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                ],
                onChanged: (v) => setState(() => _selectedCashBoxId = v),
              ),
            ],
          ] else ...[
            _receiptRow(
              'المدفوع',
              '${NumberFormat('#,###').format(_originalPaid)} ج',
              valueColor: Colors.green.shade700,
            ),
            const SizedBox(height: 6),
            _receiptRow(
              'المتبقي',
              '${NumberFormat('#,###').format(_remaining)} ج',
              valueColor: Colors.red.shade700,
            ),
          ],
          if (_advanceTotal > 0) ...[
            const SizedBox(height: 8),
            _receiptRow(
              'دفعات مقدمة مخصومة',
              '${NumberFormat('#,###').format(_advanceTotal)} ج',
              valueColor: Colors.teal,
            ),
          ],
          const SizedBox(height: 14),
          // شريط المتبقي
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _remaining > 0
                  ? Colors.red.withOpacity(0.08)
                  : Colors.green.withOpacity(0.08),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(
                color: _remaining > 0
                    ? Colors.red.withOpacity(0.25)
                    : Colors.green.withOpacity(0.25),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _remaining > 0 ? 'المتبقي:' : 'حالة الفاتورة:',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: _remaining > 0
                        ? Colors.red.shade800
                        : Colors.green.shade800,
                  ),
                ),
                Text(
                  _remaining > 0
                      ? '${NumberFormat('#,###').format(_remaining)} ج.م'
                      : 'مسددة بالكامل',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: _remaining > 0
                        ? Colors.red.shade700
                        : Colors.green.shade700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentMethodCard(String key, String title, IconData icon) {
    final selected = _paymentMethod == key;
    return SizedBox(
      width: 104,
      child: InkWell(
        onTap: (isEdit && !_canLimitedEdit)
            ? null
            : () => setState(() => _paymentMethod = key),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.navy
                : (_isDark
                      ? Colors.white.withOpacity(0.04)
                      : AppColors.lightInputFill),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: selected ? AppColors.gold : Colors.grey.withOpacity(0.25),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                size: 20,
                color: selected ? AppColors.gold : Colors.grey,
              ),
              const SizedBox(height: 4),
              Text(
                title,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: selected
                      ? Colors.white
                      : (_isDark ? Colors.white70 : Colors.black87),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _receiptRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            color: AppColors.textSecondary(_isDark),
          ),
        ),
        AmountText(
          value: value,
          size: 13.5,
          weight: FontWeight.w800,
          color: valueColor ?? AppColors.text(_isDark),
        ),
      ],
    );
  }

  Widget _buildStickyBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: _isDark ? AppColors.darkCard : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 170,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'الإجمالي (${_items.length} أصناف)',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  AmountText(
                    value: '${NumberFormat('#,###').format(_grandTotal)} ج.م',
                    size: 18,
                    color: _isDark ? AppColors.gold : AppColors.navy,
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 50,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 26),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                ),
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(Icons.check_circle_rounded, color: AppColors.gold),
                label: Text(
                  _saving
                      ? 'جاري الحفظ...'
                      : (isEdit ? 'حفظ التعديلات' : 'اعتماد وحفظ الفاتورة'),
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// StatefulWidget مستقل للبحث عن العميل (يمنع الشاشة الحمراء نهائياً)
// =============================================================================
class _PartySearchSheetWidget extends StatefulWidget {
  final bool isDark;
  final Future<List<dynamic>> Function(String) onSearch;

  const _PartySearchSheetWidget({required this.isDark, required this.onSearch});

  @override
  State<_PartySearchSheetWidget> createState() =>
      _PartySearchSheetWidgetState();
}

class _PartySearchSheetWidgetState extends State<_PartySearchSheetWidget> {
  final TextEditingController _ctrl = TextEditingController();
  Timer? _debounce;
  List<dynamic> _results = [];
  bool _searching = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String q) async {
    try {
      final list = await widget.onSearch(q);
      if (mounted) {
        setState(() {
          _results = list;
          _searching = false;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _searching = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _searching = false;
          _error = 'تعذر تحميل قائمة العملاء';
        });
      }
    }
  }

  void _onQueryChanged(String q) {
    _debounce?.cancel();
    if (q.trim().length < 2) {
      setState(() {
        _results = [];
        _searching = false;
        _error = null;
      });
      return;
    }
    setState(() => _searching = true);
    _debounce = Timer(const Duration(milliseconds: 350), () => _runSearch(q));
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Container(
        height: MediaQuery.of(context).size.height * 0.82,
        decoration: BoxDecoration(
          color: widget.isDark ? AppColors.darkCard : Colors.white,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.xxxl),
          ),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.grey.withOpacity(0.35),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(
                children: [
                  Icon(
                    Icons.person_search_rounded,
                    color: AppColors.gold,
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'البحث السريع عن عميل',
                      style: TextStyle(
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
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _ctrl,
                autofocus: true,
                style: TextStyle(fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'اكتب اسم العميل أو رقم الهاتف...',
                  hintStyle: TextStyle(fontSize: 12, color: Colors.grey),
                  prefixIcon: Icon(Icons.search_rounded, color: AppColors.gold),
                  filled: true,
                  fillColor: widget.isDark
                      ? Colors.white.withOpacity(0.05)
                      : AppColors.lightInputFill,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: _onQueryChanged,
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _searching
                  ? Center(
                      child: CircularProgressIndicator(color: AppColors.gold),
                    )
                  : _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.error,
                            ),
                          ),
                          const SizedBox(height: 8),
                          FilledButton(
                            onPressed: () => _runSearch(_ctrl.text),
                            child: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    )
                  : _results.isEmpty
                  ? Center(
                      child: Text(
                        _ctrl.text.trim().length < 2
                            ? 'اكتب حرفين على الأقل للبحث عن العميل'
                            : 'لا يوجد عميل مطابق لبحثك',
                        style: TextStyle(fontSize: 13, color: Colors.grey),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: _results.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final raw = _results[i];
                        if (raw is! Map) return const SizedBox.shrink();
                        final p = Map<String, dynamic>.from(raw);
                        final name = (p['PartyName'] ?? 'عميل').toString();
                        final phone = (p['Phone'] ?? '').toString();
                        final advBal = _AddInvoiceScreenState._safeDouble(
                          p['AdvanceBalance'],
                        );

                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            side: BorderSide(
                              color: Colors.grey.withOpacity(0.2),
                            ),
                          ),
                          leading: CircleAvatar(
                            backgroundColor: AppColors.navy,
                            child: Text(
                              _AddInvoiceScreenState._safeInitial(name),
                              style: TextStyle(
                                color: AppColors.gold,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          title: Text(
                            name,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                          subtitle: Text(
                            [
                              phone.isEmpty ? 'بدون هاتف' : phone,
                              if ('${p['City'] ?? p['CityName'] ?? ''}'
                                  .isNotEmpty)
                                '${p['City'] ?? p['CityName']}',
                            ].join(' — '),
                            style: TextStyle(fontSize: 11.5),
                          ),
                          trailing: advBal > 0
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.teal.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.xs,
                                    ),
                                  ),
                                  child: Text(
                                    'مقدم: ${NumberFormat('#,###').format(advBal)} ج',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.teal,
                                    ),
                                  ),
                                )
                              : const Icon(
                                  Icons.arrow_forward_ios_rounded,
                                  size: 14,
                                ),
                          onTap: () {
                            FocusScope.of(context).unfocus();
                            Navigator.pop(context, p);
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
// StatefulWidget مستقل لكتالوج المنتجات (يمنع الشاشة الحمراء نهائياً)
// =============================================================================
class _ProductSearchSheetWidget extends StatefulWidget {
  final bool isDark;
  final bool isPurchase;
  final List<dynamic> warehouses;
  final int? invoiceWarehouseId;
  final bool Function(int) isProductAdded;
  final Future<List<dynamic>> Function(String, String, int?) onSearch;
  final void Function(Map<String, dynamic>) onAddProduct;
  final int Function() addedCountGetter;

  const _ProductSearchSheetWidget({
    required this.isDark,
    required this.isPurchase,
    required this.warehouses,
    required this.invoiceWarehouseId,
    required this.isProductAdded,
    required this.onSearch,
    required this.onAddProduct,
    required this.addedCountGetter,
  });

  @override
  State<_ProductSearchSheetWidget> createState() =>
      _ProductSearchSheetWidgetState();
}

class _ProductSearchSheetWidgetState extends State<_ProductSearchSheetWidget> {
  final TextEditingController _ctrl = TextEditingController();
  Timer? _debounce;
  List<dynamic> _results = [];
  bool _searching = false;
  String? _error;
  String _source = 'all';
  int? _warehouseFilterId;

  @override
  void initState() {
    super.initState();
    _warehouseFilterId = widget.invoiceWarehouseId;
    _runSearch('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String q) async {
    setState(() => _searching = true);
    try {
      final list = await widget.onSearch(q, _source, _warehouseFilterId);
      if (mounted) {
        setState(() {
          _results = list;
          _searching = false;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _searching = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _searching = false;
          _error = 'تعذر تحميل قائمة المنتجات';
        });
      }
    }
  }

  void _onQueryChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _runSearch(q));
  }

  String _tierAr(String t) => switch (t.toLowerCase()) {
    'cclass' || 'standard' => 'ستاندرد',
    'elite' => 'إيليت',
    _ => 'بريميوم',
  };

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Container(
        height: MediaQuery.of(context).size.height * 0.88,
        decoration: BoxDecoration(
          color: widget.isDark ? AppColors.darkCard : Colors.white,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.xxxl),
          ),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.grey.withOpacity(0.35),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Row(
                children: [
                  Icon(
                    Icons.inventory_2_rounded,
                    color: AppColors.gold,
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'اختيار الأصناف',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Text(
                      'تم (${widget.addedCountGetter()})',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _ctrl,
                style: TextStyle(fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'ابحث باسم الصنف أو الكود...',
                  hintStyle: TextStyle(fontSize: 12, color: Colors.grey),
                  prefixIcon: Icon(Icons.search_rounded, color: AppColors.gold),
                  filled: true,
                  fillColor: widget.isDark
                      ? Colors.white.withOpacity(0.05)
                      : AppColors.lightInputFill,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: _onQueryChanged,
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final e in const [
                    ('all', 'الكل'),
                    ('customer', 'مخصصة للعميل'),
                    ('showroom', 'معرض من المخزون'),
                  ])
                    ChoiceChip(
                      label: Text(e.$2),
                      selected: _source == e.$1,
                      onSelected: (_) {
                        setState(() => _source = e.$1);
                        _runSearch(_ctrl.text);
                      },
                    ),
                  SizedBox(
                    width: 190,
                    child: DropdownButtonFormField<int?>(
                      value: _warehouseFilterId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'رصيد مخزن',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: widget.warehouses
                          .map(
                            (w) => DropdownMenuItem<int?>(
                              value: _AddInvoiceScreenState._safeInt(
                                w['WarehouseID'] ?? w['WarehouseId'],
                              ),
                              child: Text(
                                '${w['WarehouseName'] ?? ''}${'${w['BranchNameAr'] ?? w['BranchName'] ?? ''}'.isEmpty ? '' : ' — ${w['BranchNameAr'] ?? w['BranchName']}'}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        setState(() => _warehouseFilterId = v);
                        _runSearch(_ctrl.text);
                      },
                    ),
                  ),
                ],
              ),
            ),
            if (_warehouseFilterId != widget.invoiceWarehouseId)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'الرصيد المعروض لمخزن الفلتر، والإضافة تبقى على مخزن الفاتورة',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: _searching
                  ? Center(
                      child: CircularProgressIndicator(color: AppColors.gold),
                    )
                  : _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.error,
                            ),
                          ),
                          const SizedBox(height: 8),
                          FilledButton(
                            onPressed: () => _runSearch(_ctrl.text),
                            child: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    )
                  : _results.isEmpty
                  ? Center(
                      child: Text(
                        'لا توجد أصناف مطابقة',
                        style: TextStyle(fontSize: 13, color: Colors.grey),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: _results.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final raw = _results[i];
                        if (raw is! Map) {
                          return const SizedBox.shrink();
                        }
                        final prod = Map<String, dynamic>.from(raw);
                        final pid = _AddInvoiceScreenState._safeInt(
                          prod['ProductID'] ?? prod['ProductId'],
                        );
                        final added = widget.isProductAdded(pid);
                        final stock = _AddInvoiceScreenState._safeDouble(
                          prod['StockQuantity'] ??
                              prod['StockQuantity'] ??
                              prod['QTY'],
                        );
                        final custom =
                            '${prod['Source'] ?? ''}'.toLowerCase() ==
                                'customer' ||
                            prod['IsCustomerSpecific'] == 1 ||
                            prod['IsCustomerSpecific'] == true ||
                            prod['Customer'] != null;
                        final desc =
                            (prod['ProductDescription'] ??
                                    prod['SpecificationSummary'] ??
                                    '')
                                .toString()
                                .trim();
                        final code =
                            (prod['ProductCode'] ?? prod['Code'] ?? '$pid')
                                .toString();
                        final imgId = _AddInvoiceScreenState._safeInt(
                          prod['MainImageId'] ?? prod['ImageID'],
                        );
                        final tier = _tierAr(
                          '${prod['PricingType'] ?? prod['PricingTier'] ?? 'Premium'}',
                        );
                        final suggested = _AddInvoiceScreenState._safeDouble(
                          widget.isPurchase
                              ? prod['PurchasePrice']
                              : prod['SuggestedSalePrice'],
                        );
                        final last = _AddInvoiceScreenState._safeDouble(
                          prod['LastActualUnitPrice'] ??
                              prod['LastSalePrice'] ??
                              prod['LastUnitPrice'] ??
                              prod['LastPrice'],
                        );
                        final period = _AddInvoiceScreenState._safeInt(
                          prod['Period'],
                        );
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: added
                                ? Colors.green.withOpacity(0.07)
                                : (widget.isDark
                                      ? Colors.white.withOpacity(0.03)
                                      : AppColors.lightInputFill),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                            border: Border.all(
                              color: added
                                  ? Colors.green
                                  : Colors.grey.withOpacity(0.2),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 54,
                                height: 54,
                                clipBehavior: Clip.antiAlias,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: '${prod['ImageUrl'] ?? ''}'.isNotEmpty
                                    ? Image.network(
                                        '${prod['ImageUrl']}'.startsWith('http')
                                            ? '${prod['ImageUrl']}'
                                            : '$baseUrl${prod['ImageUrl']}',
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(
                                              Icons.inventory_2_outlined,
                                              color: AppColors.gold,
                                            ),
                                      )
                                    : imgId > 0
                                    ? Image.network(
                                        '$baseUrl/api/product-image-by-id/$imgId',
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(
                                              Icons.inventory_2_outlined,
                                              color: AppColors.gold,
                                            ),
                                      )
                                    : Image.network(
                                        '$baseUrl/api/product-images/$pid',
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(
                                              Icons.inventory_2_outlined,
                                              color: AppColors.gold,
                                            ),
                                      ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (prod['ProductName'] ?? '').toString(),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    if (desc.isNotEmpty)
                                      Text(
                                        desc,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          height: 1.5,
                                          color: Colors.grey.shade700,
                                        ),
                                      ),
                                    Text(
                                      '${custom ? 'مخصص للعميل' : 'معرض من المخزون'}'
                                      '${code.isEmpty ? '' : ' — كود $code'}'
                                      ' — الرصيد: ${stock.toStringAsFixed(stock % 1 == 0 ? 0 : 2)}'
                                      ' — الباقة: $tier'
                                      '${period > 0 ? ' — تصنيع $period يوم' : ''}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        height: 1.6,
                                      ),
                                    ),
                                    Text(
                                      '${(prod['Alternatives'] as List?)?.isNotEmpty == true ? 'بدائل متاحة: ${(prod['Alternatives'] as List).length} — ' : ''}السعر المقترح: ${NumberFormat('#,###.##').format(suggested)} ج'
                                      '${last > 0 ? ' — آخر سعر فعلي: ${NumberFormat('#,###.##').format(last)} ج' : ''}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: added
                                      ? Colors.green
                                      : AppColors.navy,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: added
                                    ? null
                                    : () {
                                        widget.onAddProduct(prod);
                                        setState(() {});
                                      },
                                icon: Icon(
                                  added
                                      ? Icons.check_rounded
                                      : Icons.add_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  added ? 'مضاف' : 'إضافة',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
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

class _InvoiceItem {
  final int detailId;
  int productId;
  String productName;
  String productDescription;
  String productCode;
  int imageId;
  String imageUrl;
  List<dynamic> alternatives;
  double quantity;
  double unitPrice;
  String pricingTier;
  dynamic selectedAlternativeId;
  String alternativeName;
  Map<String, double> basePrices;
  int periodDays;
  double deliveredQty;
  final int availableStock;
  final bool isShowroom;
  final VoidCallback onChanged;
  final bool isEditMode;
  DateTime? deliveryDate;
  bool deliveryDateIsCustom = false;
  bool priceManuallyEdited = false;

  late final TextEditingController qtyCtrl;
  late final TextEditingController priceCtrl;
  late final TextEditingController notesCtrl;

  _InvoiceItem({
    this.detailId = 0,
    required this.productId,
    required this.productName,
    required this.productDescription,
    this.productCode = '',
    this.imageId = 0,
    this.imageUrl = '',
    this.alternatives = const [],
    required this.quantity,
    required this.unitPrice,
    required this.pricingTier,
    this.selectedAlternativeId,
    this.alternativeName = '',
    this.basePrices = const {},
    this.periodDays = 0,
    this.deliveredQty = 0,
    String notes = '',
    this.availableStock = 0,
    this.isShowroom = true,
    required this.onChanged,
    this.isEditMode = false,
    DateTime? deliveryDate,
    bool deliveryDateIsCustom = false,
  }) {
    this.deliveryDate = deliveryDate;
    this.deliveryDateIsCustom = deliveryDateIsCustom;
    qtyCtrl = TextEditingController(text: quantity.toStringAsFixed(0));
    priceCtrl = TextEditingController(text: unitPrice.toStringAsFixed(2));
    notesCtrl = TextEditingController(text: notes);
    qtyCtrl.addListener(_onQtyChanged);
    priceCtrl.addListener(_onPriceChanged);
  }

  void _onQtyChanged() {
    final v = double.tryParse(qtyCtrl.text) ?? quantity;
    if (v != quantity) {
      quantity = v;
      // السعر يتبع باقة/بديل الخادم ما لم يُعدل يدويًا
      if (!priceManuallyEdited) {
        final suggested = basePrices[pricingTier] ?? 0;
        if (suggested > 0 && (suggested - unitPrice).abs() > 0.001) {
          unitPrice = suggested;
          priceCtrl.removeListener(_onPriceChanged);
          priceCtrl.text = unitPrice.toStringAsFixed(2);
          priceCtrl.addListener(_onPriceChanged);
        }
      }
      onChanged();
    }
  }

  void _onPriceChanged() {
    final v = double.tryParse(priceCtrl.text) ?? unitPrice;
    if (v != unitPrice) {
      unitPrice = v;
      priceManuallyEdited = true;
      onChanged();
    }
  }

  double get total => quantity * unitPrice;

  void dispose() {
    qtyCtrl.removeListener(_onQtyChanged);
    priceCtrl.removeListener(_onPriceChanged);
    qtyCtrl.dispose();
    priceCtrl.dispose();
    notesCtrl.dispose();
  }
}

class _ChargeItem {
  final int chargeId;
  String chargeType;
  String description;
  double amount;
  final VoidCallback onChanged;
  final bool isEditMode;
  final bool isNew;

  late final TextEditingController descCtrl;
  late final TextEditingController amountCtrl;

  _ChargeItem({
    this.chargeId = 0,
    this.chargeType = 'Other',
    required this.description,
    required this.amount,
    required this.onChanged,
    this.isEditMode = false,
    this.isNew = true,
  }) {
    descCtrl = TextEditingController(text: description);
    amountCtrl = TextEditingController(text: amount.toStringAsFixed(2));
    descCtrl.addListener(_onDescChanged);
    amountCtrl.addListener(_onAmountChanged);
  }

  void _onDescChanged() {
    description = descCtrl.text;
  }

  void _onAmountChanged() {
    final v = double.tryParse(amountCtrl.text) ?? amount;
    if (v != amount) {
      amount = v;
      onChanged();
    }
  }

  void dispose() {
    descCtrl.removeListener(_onDescChanged);
    amountCtrl.removeListener(_onAmountChanged);
    descCtrl.dispose();
    amountCtrl.dispose();
  }
}
