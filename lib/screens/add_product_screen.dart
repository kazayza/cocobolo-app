import 'package:flutter/material.dart';
import '../services/app_colors.dart';
import '../widgets/design_kit.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import '../constants.dart';
import '../services/permission_service.dart';
import '../services/product_extras_service.dart';
import '../services/theme_service.dart';
import '../widgets/factory_alternatives_section.dart';
import '../widgets/spec_variables_editor.dart';
import 'package:file_picker/file_picker.dart';
import '../core/auth/session_service.dart';

class AddProductScreen extends StatefulWidget {
  final String username;
  final int? productId;
  final Map<String, dynamic>? existingProduct;

  const AddProductScreen({
    Key? key,
    required this.username,
    this.productId,
    this.existingProduct,
  }) : super(key: key);

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;
  bool _isEditing = false;

  // ألوان الهوية «الكلاسي الهادئ» بالوضعين — الشاشة كانت داكنة فقط
  bool get _isDark => ThemeService().isDarkMode;
  Color get _textColor => AppColors.text(_isDark);
  Color get _secondaryColor => AppColors.textSecondary(_isDark);
  Color get _hintColor => AppColors.textHint(_isDark);
  Color get _goldAccent => _isDark ? AppColors.gold : AppColors.goldDark;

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
        return _isDark ? AppColors.successLight : AppColors.success;
      case 'WaitingForPricing':
        return _isDark ? AppColors.warningLight : AppColors.warning;
      case 'PriceChangeRequested':
      case 'SalePriceChangeRequested':
      case 'CostChangeRequested':
        return _isDark ? AppColors.infoLight : AppColors.info;
      case 'PriceRejected':
        return _isDark ? AppColors.errorLight : AppColors.error;
      default:
        return _isDark ? AppColors.neutralLight : AppColors.neutral;
    }
  }

  // Controllers
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _manufacturingDescController = TextEditingController();
  final _purchasePriceController = TextEditingController();
  final _salePriceController = TextEditingController();
  // Standard (CClass)
  final _purchasePriceCClassController = TextEditingController();
  final _salePriceCClassController = TextEditingController();
  final _qtyController = TextEditingController(text: '1');
  final _periodController = TextEditingController(text: '0');
    // أسعار Elite
  final _purchasePriceEliteController = TextEditingController();
  final _salePriceEliteController = TextEditingController();

  // نسب الربح المعتمدة من الخادم (عرض وحساب فقط — لا حقل إدخال):
  // كان لكل باقة حقل «نسبة الربح %» قابل للتحرير محليًا، وهو منطق
  // مكرر مع محرك نسب الخادم ولا يعرفه بلازور في نموذج المنتج،
  // فحُذف الحقل وبقي حساب البيع من التكلفة بنسبة الخادم كما يفعل
  // عند الحفظ في نقطة التسعير (sale = cost × (1 + margin/100)).
  double _serverPremiumMargin = 60.0;
  double _serverEliteMargin = 65.0;
  double _serverCClassMargin = 40.0;

  // التواجد الإلكتروني (منتج موقع) — حقل بلازور IsWebsite
  bool _isWebsite = false;

  // ═══ ورقة تكلفة المصنع (قرار المالك: تدخل الموبايل) ═══
  // تُخزن خادميًا بنفس تخزين بلازور (صفوف PriceHistory بنوع
  // CostSheet) وتُحسب بنفس صيغته: الأساس = المباشر + التغليف +
  // النقل الداخلي، ثم +15% غير مباشرة +5% ربح +2% انحراف،
  // والتوصيل يُضاف أخيرًا خارج الأساس.
  static const List<String> _sheetTierKeys = <String>[
    'CClass',
    'Premium',
    'Elite',
  ];
  static const Map<String, String> _sheetTierLabels = <String, String>{
    'CClass': 'ستاندرد',
    'Premium': 'بريميوم',
    'Elite': 'إيليت',
  };
  final Map<String, _CostSheetTierState> _sheets =
      <String, _CostSheetTierState>{
    'CClass': _CostSheetTierState(),
    'Premium': _CostSheetTierState(),
    'Elite': _CostSheetTierState(),
  };
  final Set<String> _touchedSheetTiers = <String>{};
  List<String> _sheetItemNames = const <String>[
    'قماش',
    'دهان',
    'نجارة',
    'إسفنج',
    'خشب',
    'إكسسوار',
  ];
  String _sheetTier = 'Premium';
  bool _sheetLoaded = false;

  /// قسم الورقة يظهر لأدوار ShowCost في بلازور فقط
  bool get _canSeeCostSheet {
    final perm = PermissionService();
    return perm.canSeeFullProductPricing ||
        perm.canSeeCostOnlyProductPricing;
  }

  // Dropdowns
  List<dynamic> productGroups = [];
  List<dynamic> customers = [];
  int? selectedGroupId;
  int? selectedCustomerId;
  String? selectedPricingType;

  // المكونات — بنوعي بلازور: قطعة تُسجَّل هنا (Piece) أو قطعة مسجلة
  // كمنتج (Product + linkedProductId)، مع ملاحظة وصور بأنواعها.
  // كل عنصر: {id, name, qty, kind, linkedProductId, linkedName, note,
  // savedImages: [{imageId, imagePath, kind}], stagedImages: [{path, kind}]}
  List<Map<String, dynamic>> components = [];

  // متغيرات المواصفات (Spec) — الأسئلة القياسية تُجلب مرة واحدة،
  // ومسودات كل قطعة وصور متغيراتها داخل خريطة المكون نفسه
  // (specDrafts / specSavedImages / specStagedImages / specOpen)
  final ProductExtrasService _extrasService = ProductExtrasService();
  List<SpecQuestion> _specQuestions = [];
  final _componentNameController = TextEditingController();
  final _componentQtyController = TextEditingController(text: '1');
  final _componentNoteController = TextEditingController();
  String _newComponentKind = 'Piece';
  int? _newComponentLinkedId;
  String? _newComponentLinkedName;

  // الصور
  List<Map<String, dynamic>> newImages = [];
  // صور المنتج المحفوظة (وضع التعديل) — من بيانات المنتج الممررة أو
  // من جلب التفاصيل: {id, image(base64?), imagePath, isPrimary}
  List<Map<String, dynamic>> _existingImages = [];

  // ═══ إعادة التصميم — اتجاه (أ): أقسام قابلة للطي ═══
  // ٠ البيانات الأساسية · ١ التسعير والمالية · ٢ المكونات · ٣ الصور والملفات
  int _openSection = 0;
  String? _pricingStatusName;
  final ImagePicker _picker = ImagePicker();
   // PDF
  String? _pdfBase64;
  String? _pdfFileName;
  bool _hasPdf = false;

  final List<String> pricingTypes = ['Premium', 'Elite '];

  @override
  void initState() {
    super.initState();
    _isEditing = widget.productId != null;
    // تحديث شريط «اكتمال البيانات» مع الكتابة في الاسم والأسعار
    for (final controller in [
      _nameController,
      _purchasePriceController,
      _salePriceController,
      _purchasePriceCClassController,
      _salePriceCClassController,
      _purchasePriceEliteController,
      _salePriceEliteController,
    ]) {
      controller.addListener(() {
        if (mounted) setState(() {});
      });
    }
    fetchDropdownData();

    if (_isEditing && widget.existingProduct != null) {
      _populateFields();
    }
    _loadCostSheet();
    _loadFullDetailsIfNeeded();
    _loadSpecQuestions();
  }

  /// جلب الأسئلة القياسية ثم إجابات قطع المنتج وصور متغيراتها
  /// في وضع التعديل (مرآة LoadSpecFieldsAsync في بلازور)
  Future<void> _loadSpecQuestions() async {
    final questions = await _extrasService.fetchSpecQuestions();
    if (!mounted) return;
    setState(() => _specQuestions = questions);
    await _loadAllComponentSpecs();
  }

  Future<void> _loadAllComponentSpecs() async {
    if (!_isEditing) return;
    for (final comp in components) {
      final id = comp['id'];
      if (comp['kind'] != 'Piece' || id == null) continue;
      final componentId = (id as num).toInt();
      final answers =
          await _extrasService.fetchSpecAnswers('Component', componentId);
      final images = await _extrasService
          .fetchSpecVariableImages('Component', componentId);
      if (!mounted) return;
      setState(() {
        comp['specDrafts'] = answers;
        comp['specSavedImages'] = images;
      });
    }
  }

    void _populateFields() {
    final p = widget.existingProduct!;
    _nameController.text = p['ProductName'] ?? '';
    _descriptionController.text = p['ProductDescription'] ?? '';
    _manufacturingDescController.text = p['ManufacturingDescription'] ?? '';
    _purchasePriceController.text = (p['PurchasePrice'] ?? 0).toString();
    _salePriceController.text = (p['SuggestedSalePrice'] ?? 0).toString();
    _qtyController.text = (p['QTY'] ?? 1).toString();
    _periodController.text = (p['Period'] ?? 0).toString();
    selectedGroupId = p['ProductGroupID'];
    selectedCustomerId = p['Customer'];
    selectedPricingType = p['PricingType'];

    // أسعار Standard (CClass)
    _purchasePriceCClassController.text =
        (p['PurchasePriceCClass'] ?? 0).toString();
    _salePriceCClassController.text =
        (p['SuggestedSalePriceCClass'] ?? 0).toString();

    // أسعار Elite
    _purchasePriceEliteController.text =
        (p['PurchasePriceElite'] ?? 0).toString();
    _salePriceEliteController.text =
        (p['SuggestedSalePriceElite'] ?? 0).toString();

    // التواجد الإلكتروني (قد يصل bool أو رقمًا من الخادم)
    final dynamic websiteValue = p['IsWebsite'];
    _isWebsite = websiteValue == true || websiteValue == 1;

     // PDF
    if (p['PDFFile'] != null) {
      _hasPdf = true;
    }
    // حالة التسعير (تُحدَّث عند إعادة التحميل بعد اعتماد بديل)
    _pricingStatusName = p['PricingStatusName']?.toString();

    // الصور المحفوظة (إن مرّرتها شاشة التفاصيل)
    if (p['images'] is List) {
      _existingImages = (p['images'] as List)
          .map((img) => Map<String, dynamic>.from(img as Map))
          .toList();
    }

    // المكونات — بالشكل الكامل: النوع والربط والملحوظة والصور المحفوظة
    if (p['components'] != null) {
      components = List<Map<String, dynamic>>.from(
        (p['components'] as List).map((c) {
          final comp = Map<String, dynamic>.from(c as Map);
          return <String, dynamic>{
            'id': comp['ComponentID'],
            'name': comp['ComponentName'] ?? comp['LinkedProductName'] ?? '',
            'qty': comp['Quantity'] ?? 1,
            'kind': comp['ComponentKind'] ??
                (comp['LinkedProductId'] != null ? 'Product' : 'Piece'),
            'linkedProductId': comp['LinkedProductId'],
            'linkedName': comp['LinkedProductName'],
            'note': comp['SpecNote'],
            'savedImages': ((comp['images'] as List?) ?? const [])
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList(),
            'stagedImages': <Map<String, dynamic>>[],
            'specDrafts': <int, SpecAnswerDraft>{},
            'specSavedImages': <SpecVariableImage>[],
            'specStagedImages': <int, List<String>>{},
            'specOpen': false,
          };
        }),
      );
    }
  }

  /// في وضع التعديل: إن لم تصل المكونات بصورها أو صور المنتج (الدخول
  /// من القائمة يمرر صفًا خفيفًا)، اجلب التفاصيل الكاملة وادمج الوسائط
  /// والمكونات فقط دون مساس بحقول النموذج.
  Future<void> _loadFullDetailsIfNeeded() async {
    if (!_isEditing || widget.productId == null) return;
    final hasCompImages = components.any(
        (c) => ((c['savedImages'] as List?) ?? const []).isNotEmpty);
    if (_existingImages.isNotEmpty && (components.isEmpty || hasCompImages)) {
      return;
    }
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/products/${widget.productId}'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode != 200) return;
      final data = jsonDecode(res.body);
      if (!mounted || data is! Map) return;
      setState(() {
        if (data['images'] is List) {
          _existingImages = (data['images'] as List)
              .map((img) => Map<String, dynamic>.from(img as Map))
              .toList();
        }
        if (data['components'] is List) {
          components = (data['components'] as List).map((c) {
            final comp = Map<String, dynamic>.from(c as Map);
            return <String, dynamic>{
              'id': comp['ComponentID'],
              'name': comp['ComponentName'] ?? comp['LinkedProductName'] ?? '',
              'qty': comp['Quantity'] ?? 1,
              'kind': comp['ComponentKind'] ??
                  (comp['LinkedProductId'] != null ? 'Product' : 'Piece'),
              'linkedProductId': comp['LinkedProductId'],
              'linkedName': comp['LinkedProductName'],
              'note': comp['SpecNote'],
              'savedImages': ((comp['images'] as List?) ?? const [])
                  .map((e) => Map<String, dynamic>.from(e as Map))
                  .toList(),
              'stagedImages': <Map<String, dynamic>>[],
              'specDrafts': <int, SpecAnswerDraft>{},
              'specSavedImages': <SpecVariableImage>[],
              'specStagedImages': <int, List<String>>{},
              'specOpen': false,
            };
          }).toList();
        }
      });
    } catch (_) {
      // دمج أفضل جهد — النموذج يعمل بما لديه
    }
    // المكونات قد تكون استُبدلت للتو — اجلب متغيراتها المحفوظة
    await _loadAllComponentSpecs();
  }

  Future<void> fetchDropdownData() async {
    try {
      // جلب المجموعات
      final groupsRes = await http.get(Uri.parse('$baseUrl/api/products/groups'), headers: SessionService.instance.authHeaders);
      if (groupsRes.statusCode == 200) {
        setState(() => productGroups = jsonDecode(groupsRes.body));
      }

      // جلب العملاء
      final customersRes = await http.get(Uri.parse('$baseUrl/api/customers-list'), headers: SessionService.instance.authHeaders);
      if (customersRes.statusCode == 200) {
        setState(() => customers = jsonDecode(customersRes.body));
      }

            // جلب نسب الربح
      final marginsRes = await http.get(Uri.parse('$baseUrl/api/pricing/margins'), headers: SessionService.instance.authHeaders);
      if (marginsRes.statusCode == 200) {
        final margins = jsonDecode(marginsRes.body);
        if (margins != null) {
          setState(() {
            _serverPremiumMargin = (margins['PremiumMargin'] ?? 60).toDouble();
            _serverEliteMargin = (margins['EliteMargin'] ?? 65).toDouble();
            _serverCClassMargin = (margins['CClassMargin'] ?? 40).toDouble();
          });
        }
      }
    } catch (e) {
      print('Error fetching dropdown data: $e');
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _manufacturingDescController.dispose();
    _purchasePriceController.dispose();
    _salePriceController.dispose();
    _qtyController.dispose();
    _periodController.dispose();
    _componentNameController.dispose();
    _componentQtyController.dispose();
    _componentNoteController.dispose();
    _purchasePriceEliteController.dispose();
    _salePriceEliteController.dispose();
    _purchasePriceCClassController.dispose();
    _salePriceCClassController.dispose();
    for (final tier in _sheets.values) {
      tier.dispose();
    }
    _pricingPageController.dispose();
    super.dispose();
  }
    // =========================
  // 🔢 دوال مساعدة للحسابات
  // =========================

  // تحويل أي قيمة إلى double بأمان
  double _parseDouble(dynamic v) {
    if (v == null) return 0.0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().replaceAll(',', '')) ?? 0.0;
  }

  // ═══════════ إعادة حساب البيع من التكلفة بنسبة الخادم ═══════════
  // اتجاه واحد فقط (تكلفة ← بيع) وبنسبة الخادم المعتمدة للباقة،
  // مطابقة لصيغة نقطة التسعير في الـ API عند الحفظ؛ لا يوجد حساب
  // عكسي من البيع إلى نسبة محلية (حُذف مع حقل النسبة).
  void _recalcSaleFromCost(
    TextEditingController costController,
    TextEditingController saleController,
    double serverMargin,
  ) {
    final cost = _parseDouble(costController.text);
    if (cost > 0) {
      final sale = cost * (1 + serverMargin / 100);
      saleController.text = sale.toStringAsFixed(2);
    }
  }

  void _recalcPremiumFromCost() => _recalcSaleFromCost(
        _purchasePriceController,
        _salePriceController,
        _serverPremiumMargin,
      );

  void _recalcEliteFromCost() => _recalcSaleFromCost(
        _purchasePriceEliteController,
        _salePriceEliteController,
        _serverEliteMargin,
      );

  void _recalcCClassFromCost() => _recalcSaleFromCost(
        _purchasePriceCClassController,
        _salePriceCClassController,
        _serverCClassMargin,
      );

  final PageController _pricingPageController = PageController(viewportFraction: 0.92);
  int _pricingPage = 0;

  // ═══════════ ورقة تكلفة المصنع: حساب وحفظ ═══════════

  /// تقريب منزلتين بعيدًا عن الصفر — مرآة Math.Round في بلازور
  double _round2(double value) => (value * 100).round() / 100;

  /// مجاميع ورقة باقة واحدة بصيغة FactoryCostMath في بلازور حرفيًا
  Map<String, double> _sheetTotals(_CostSheetTierState tier) {
    double direct = 0;
    for (final line in tier.lines) {
      final amount = _parseDouble(line.amountController.text);
      if (amount > 0) direct += amount;
    }
    direct = _round2(direct);
    final packaging = _parseDouble(tier.packagingController.text);
    final internal = _parseDouble(tier.internalController.text);
    final delivery = _parseDouble(tier.deliveryController.text);
    final base = _round2(direct +
        (packaging > 0 ? packaging : 0) +
        (internal > 0 ? internal : 0));
    final indirect = _round2(base * 0.15);
    final profit = _round2((base + indirect) * 0.05);
    final deviation = _round2(base * 0.02);
    final total =
        _round2(base + indirect + profit + deviation + (delivery > 0 ? delivery : 0));
    return <String, double>{
      'direct': direct,
      'base': base,
      'indirect': indirect,
      'profit': profit,
      'deviation': deviation,
      'delivery': delivery > 0 ? delivery : 0,
      'total': total,
    };
  }

  TextEditingController _costControllerFor(String tierKey) {
    switch (tierKey) {
      case 'CClass':
        return _purchasePriceCClassController;
      case 'Elite':
        return _purchasePriceEliteController;
      default:
        return _purchasePriceController;
    }
  }

  void _recalcSaleForTier(String tierKey) {
    switch (tierKey) {
      case 'CClass':
        _recalcCClassFromCost();
        break;
      case 'Elite':
        _recalcEliteFromCost();
        break;
      default:
        _recalcPremiumFromCost();
    }
  }

  /// أي تعديل في الورقة: تُعلَّم الباقة كمعدَّلة، ويُكتب إجماليها في
  /// حقل تكلفة الباقة (كما يفعل بلازور عند تطبيق الورقة على النموذج)
  /// ثم يُعاد حساب بيعها بنسبة الخادم.
  void _onSheetChanged(String tierKey) {
    _touchedSheetTiers.add(tierKey);
    final totals = _sheetTotals(_sheets[tierKey]!);
    _costControllerFor(tierKey).text = totals['total']!.toStringAsFixed(2);
    _recalcSaleForTier(tierKey);
    if (mounted) setState(() {});
  }

  /// تحميل الورقة الحالية من الـ API (وضع التعديل فقط)
  Future<void> _loadCostSheet() async {
    if (!_isEditing || widget.productId == null || !_canSeeCostSheet) {
      return;
    }
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/products/${widget.productId}/cost-sheet'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode != 200) return;
      final body = jsonDecode(res.body);
      final data = body is Map ? body['data'] : null;
      if (data is! Map) return;
      final names = data['itemNames'];
      if (names is List && names.isNotEmpty) {
        _sheetItemNames = names.map((e) => e.toString()).toList();
      }
      final sheets = data['sheets'];
      if (sheets is Map) {
        for (final tierKey in _sheetTierKeys) {
          final raw = sheets[tierKey];
          if (raw is! Map) continue;
          final tier = _sheets[tierKey]!;
          tier.packagingController.text =
              _parseDouble(raw['packaging']).toString();
          tier.internalController.text =
              _parseDouble(raw['internalTransport']).toString();
          tier.deliveryController.text =
              _parseDouble(raw['delivery']).toString();
          final lines = raw['lines'];
          if (lines is List) {
            for (final rawLine in lines) {
              if (rawLine is! Map) continue;
              final line = _CostSheetLineState();
              line.nameController.text = (rawLine['name'] ?? '').toString();
              line.statementController.text =
                  (rawLine['statement'] ?? '').toString();
              line.notesController.text =
                  (rawLine['notes'] ?? '').toString();
              line.amountController.text =
                  _parseDouble(rawLine['amount']).toString();
              tier.lines.add(line);
            }
          }
        }
      }
      _sheetLoaded = true;
      if (mounted) setState(() {});
    } catch (e) {
      print('Error loading cost sheet: $e');
    }
  }

  Map<String, dynamic> _serializeSheet(_CostSheetTierState tier) {
    return <String, dynamic>{
      'packaging': _parseDouble(tier.packagingController.text),
      'internalTransport': _parseDouble(tier.internalController.text),
      'delivery': _parseDouble(tier.deliveryController.text),
      'lines': tier.lines
          .map((line) => <String, dynamic>{
                'name': line.nameController.text,
                'statement': line.statementController.text,
                'notes': line.notesController.text,
                'amount': _parseDouble(line.amountController.text),
              })
          .toList(),
    };
  }

  /// حفظ الورقة بعد نجاح حفظ المنتج — تُرسل الباقات الثلاث بحالتها
  /// الحالية كاملة (الخادم يستبدل صفوف الورقة كلها كما يفعل بلازور).
  /// تُرجع false عند الفشل ليُعرض خطأ صريح دون إلغاء حفظ المنتج.
  Future<bool> _saveCostSheetIfNeeded(int productId) async {
    if (!_canSeeCostSheet) return true;
    if (_touchedSheetTiers.isEmpty) return true;
    // في التعديل لا نحفظ ورقة لم تُحمَّل بنجاح حتى لا نمحو بيانات
    // بلازور التي لم تصلنا
    if (_isEditing && !_sheetLoaded) return true;
    try {
      final res = await http.put(
        Uri.parse('$baseUrl/api/products/$productId/cost-sheet'),
        headers: {
          ...SessionService.instance.authHeaders,
          'Content-Type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'sheets': <String, dynamic>{
            for (final tierKey in _sheetTierKeys)
              tierKey: _serializeSheet(_sheets[tierKey]!),
          },
        }),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) return false;
      final body = jsonDecode(res.body);
      return !(body is Map && body['success'] == false);
    } catch (e) {
      print('Error saving cost sheet: $e');
      return false;
    }
  }

  // ═══════════════════════════════════════════════════════════
  // إعادة التصميم — اتجاه (أ) المعتمد من المالك: ترويسة هوية +
  // شريط تقدم «اكتمال البيانات» + ٤ بطاقات أقسام قابلة للطي
  // بشارات حالة وسطر ملخص + شريط حفظ ثابت سفلي.
  // محتوى الأقسام هو بنّاؤو الشاشة أنفسهم (كل الوظائف كما هي).
  // ═══════════════════════════════════════════════════════════

  bool get _basicComplete =>
      _nameController.text.trim().isNotEmpty && selectedGroupId != null;

  bool get _pricingComplete =>
      [
        _purchasePriceController,
        _salePriceController,
        _purchasePriceCClassController,
        _salePriceCClassController,
        _purchasePriceEliteController,
        _salePriceEliteController,
      ].any((c) => (double.tryParse(c.text) ?? 0) > 0);

  bool get _componentsComplete => components.isNotEmpty;

  bool get _imagesComplete =>
      _existingImages.isNotEmpty || newImages.isNotEmpty;

  int get _completedCount => [
        _basicComplete,
        _pricingComplete,
        _componentsComplete,
        _imagesComplete,
      ].where((b) => b).length;

  String get _basicSummary {
    if (!_basicComplete) return 'الاسم والمجموعة مطلوبان';
    final group = productGroups.firstWhere(
      (g) => g['ProductGroupID'] == selectedGroupId,
      orElse: () => const {},
    );
    final groupName = (group as Map)['GroupName']?.toString() ?? '';
    return groupName.isEmpty
        ? _nameController.text.trim()
        : '${_nameController.text.trim()} — $groupName';
  }

  String get _pricingSummary {
    var priced = 0;
    if ((double.tryParse(_purchasePriceCClassController.text) ?? 0) > 0 ||
        (double.tryParse(_salePriceCClassController.text) ?? 0) > 0) {
      priced++;
    }
    if ((double.tryParse(_purchasePriceController.text) ?? 0) > 0 ||
        (double.tryParse(_salePriceController.text) ?? 0) > 0) {
      priced++;
    }
    if ((double.tryParse(_purchasePriceEliteController.text) ?? 0) > 0 ||
        (double.tryParse(_salePriceEliteController.text) ?? 0) > 0) {
      priced++;
    }
    if (priced == 0) return 'لا أسعار مُدخلة بعد';
    return '$priced من ٣ باقات مُسعّرة';
  }

  String get _componentsSummary => components.isEmpty
      ? 'لا مكونات مسجلة بعد'
      : '${components.length} مكونات مسجلة';

  String get _imagesSummary {
    final total = _existingImages.length + newImages.length;
    if (total == 0) return 'لا صور بعد';
    final hasPrimary =
        _existingImages.any((img) => img['isPrimary'] == true);
    if (_isEditing && _existingImages.isNotEmpty && !hasPrimary) {
      return '$total صورة — الرئيسية غير محددة';
    }
    return '$total صورة';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background(_isDark),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            _buildIdentityHeader(),
            _buildProgressBar(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                children: [
                  _buildStepCard(
                    index: 0,
                    title: 'البيانات الأساسية',
                    complete: _basicComplete,
                    summary: _basicSummary,
                    content: Column(
                      children: [
                        _buildBasicInfoSection(),
                        const SizedBox(height: 16),
                        _buildTextField(
                          controller: _descriptionController,
                          label: 'وصف المنتج',
                          icon: Icons.short_text,
                          maxLines: 2,
                        ),
                      ],
                    ),
                  ),
                  _buildStepCard(
                    index: 1,
                    title: 'التسعير والمالية',
                    complete: _pricingComplete,
                    summary: _pricingSummary,
                    content: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildPricesSection(),
                        const SizedBox(height: 16),
                        _buildTextField(
                          controller: _manufacturingDescController,
                          label: 'وصف التصنيع',
                          icon: Icons.precision_manufacturing,
                          maxLines: 4,
                        ),
                        if (_canSeeCostSheet) ...[
                          const SizedBox(height: 20),
                          _buildSubLabel(
                              'ورقة تكلفة المصنع', Icons.calculate_outlined),
                          const SizedBox(height: 10),
                          _buildCostSheetSection(),
                        ],
                        if (_isEditing &&
                            PermissionService()
                                .canSeeFactoryAlternatives) ...[
                          const SizedBox(height: 20),
                          FactoryAlternativesSection(
                            productId: widget.productId!,
                            onProductChanged: _onAlternativeApproved,
                          ),
                        ],
                      ],
                    ),
                  ),
                  _buildStepCard(
                    index: 2,
                    title: 'المكونات',
                    complete: _componentsComplete,
                    summary: _componentsSummary,
                    content: _buildComponentsSection(),
                  ),
                  _buildStepCard(
                    index: 3,
                    title: 'الصور والملفات',
                    complete: _imagesComplete,
                    summary: _imagesSummary,
                    content: Column(
                      children: [
                        _buildImagesSection(),
                        if (PermissionService().canSeePDF) ...[
                          const SizedBox(height: 20),
                          _buildSubLabel('ملف PDF', Icons.picture_as_pdf),
                          const SizedBox(height: 10),
                          _buildPDFSection(),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildSubLabel(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 17, color: _goldAccent),
        const SizedBox(width: 7),
        Text(
          title,
          style: TextStyle(
              color: _textColor, fontSize: 13.5, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }

  // ترويسة الهوية: تدرج كحلي + زر رجوع مؤطر ذهبيًا + شارات الحالة
  // والتواجد في وضع التعديل + خط ذهبي شعري سفلي
  Widget _buildIdentityHeader() {
    return Container(
      decoration: BoxDecoration(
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
              Expanded(
                child: Text(
                  _isEditing ? 'تعديل منتج' : 'إضافة منتج جديد',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          if (_isEditing) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                if (_pricingStatusName != null &&
                    _pricingStatusName!.isNotEmpty)
                  StatusBadge(
                    label: _pricingStatusLabel(_pricingStatusName),
                    color: _pricingStatusColor(_pricingStatusName),
                  ),
                const SizedBox(width: 8),
                StatusBadge(
                  label: _isWebsite ? 'منشور إلكترونيًا' : 'غير منشور',
                  color: _isWebsite
                      ? (_isDark
                          ? AppColors.successLight
                          : AppColors.success)
                      : (_isDark
                          ? AppColors.neutralLight
                          : AppColors.neutral),
                  icon: Icons.language_rounded,
                ),
              ],
            ),
          ],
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

  // شريط «اكتمال البيانات»: عدد الأقسام المكتملة + نسبة + مؤشر ذهبي
  Widget _buildProgressBar() {
    final done = _completedCount;
    return Container(
      color: AppColors.surface(_isDark),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'اكتمال البيانات',
                style: TextStyle(
                    color: _textColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700),
              ),
              Text(
                '$done من ٤ — ${(done * 25)}٪',
                style: TextStyle(
                    color: AppColors.price(_isDark),
                    fontSize: 12,
                    fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: done / 4,
              minHeight: 6,
              backgroundColor: AppColors.inputFill(_isDark),
              valueColor:
                  const AlwaysStoppedAnimation(AppColors.gold),
            ),
          ),
        ],
      ),
    );
  }

  // بطاقة قسم قابلة للطي: دائرة مرقمة (ذهبية عند الفتح، علامة خضراء
  // عند الاكتمال) + شارة حالة + سطر ملخص عند الطي
  Widget _buildStepCard({
    required int index,
    required String title,
    required bool complete,
    required String summary,
    required Widget content,
  }) {
    final open = _openSection == index;
    final Color stateColor;
    final String stateLabel;
    if (open) {
      stateLabel = 'قيد التحرير';
      stateColor = _isDark ? AppColors.infoLight : AppColors.info;
    } else if (complete) {
      stateLabel = 'مكتمل';
      stateColor = _isDark ? AppColors.successLight : AppColors.success;
    } else {
      stateLabel = 'ناقص';
      stateColor = _isDark ? AppColors.warningLight : AppColors.warning;
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface(_isDark),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder(_isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () =>
                setState(() => _openSection = open ? -1 : index),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: open
                              ? AppColors.gold
                              : AppColors.inputFill(_isDark),
                          border: Border.all(
                            color: open
                                ? AppColors.gold
                                : AppColors.cardBorder(_isDark),
                          ),
                        ),
                        child: Center(
                          child: open || !complete
                              ? Text(
                                  '${index + 1}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: open
                                        ? AppColors.navy
                                        : _secondaryColor,
                                  ),
                                )
                              : Icon(Icons.check_rounded,
                                  size: 16,
                                  color: _isDark
                                      ? AppColors.successLight
                                      : AppColors.success),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                              color: _textColor,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800),
                        ),
                      ),
                      Icon(
                        open
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: _hintColor,
                      ),
                    ],
                  ),
                  if (!open) ...[
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        StatusBadge(
                            label: stateLabel, color: stateColor, small: true),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            summary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: _secondaryColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (open) ...[
            Divider(
                height: 1,
                color: AppColors.divider(_isDark),
                indent: 14,
                endIndent: 14),
            Padding(
              padding: const EdgeInsets.all(14),
              child: content,
            ),
          ],
        ],
      ),
    );
  }

  // شريط الحفظ الثابت: حفظ ذهبي (الإجراء الوحيد المملوء) + إلغاء مفرّغ
  Widget _buildBottomBar() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.navyDark, AppColors.navyLight],
        ),
      ),
      padding: EdgeInsets.fromLTRB(
          14, 10, 14, MediaQuery.of(context).padding.bottom + 10),
      child: Row(
        children: [
          Expanded(flex: 2, child: _buildSaveButton()),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 56,
              child: OutlinedButton.icon(
                onPressed:
                    _isLoading ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded,
                    color: Colors.white, size: 18),
                label: const Text('إلغاء',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.45)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// بعد اعتماد بديل من قسم البدائل: أسعار المنتج ومدته ووصف تصنيعه
  /// وحالته تغيرت خادميًا — أعد تحميلها في حقول النموذج
  Future<void> _onAlternativeApproved() async {
    if (widget.productId == null) return;
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/products/${widget.productId}'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode != 200) return;
      final data = jsonDecode(res.body);
      if (!mounted || data is! Map) return;
      setState(() {
        _purchasePriceController.text = (data['PurchasePrice'] ?? 0).toString();
        _salePriceController.text =
            (data['SuggestedSalePrice'] ?? 0).toString();
        _purchasePriceCClassController.text =
            (data['PurchasePriceCClass'] ?? 0).toString();
        _salePriceCClassController.text =
            (data['SuggestedSalePriceCClass'] ?? 0).toString();
        _purchasePriceEliteController.text =
            (data['PurchasePriceElite'] ?? 0).toString();
        _salePriceEliteController.text =
            (data['SuggestedSalePriceElite'] ?? 0).toString();
        _periodController.text = (data['Period'] ?? 0).toString();
        _manufacturingDescController.text =
            data['ManufacturingDescription']?.toString() ?? '';
        _pricingStatusName = data['PricingStatusName']?.toString();
      });
      _showSuccess('تم اعتماد البديل وتحديث أسعار المنتج ومدته');
    } catch (_) {
      // التحديث أفضل جهد — الاعتماد نفسه تم بنجاح
    }
  }

  Widget _buildBasicInfoSection() {
    // نحسب قيمة آمنة للمجموعة (لو الـ ID مش موجود في القائمة نخليه null)
    final safeGroupValue = (selectedGroupId != null &&
            productGroups.any((g) => g['ProductGroupID'] == selectedGroupId))
        ? selectedGroupId
        : null;
        
    // قيمة آمنة للعميل
    final safeCustomerValue = (selectedCustomerId != null &&
        customers.any((c) => c['PartyID'] == selectedCustomerId))
    ? selectedCustomerId
    : null;
    
     // قيمة آمنة لنوع التسعير
    final safePricingType = (selectedPricingType != null &&
        pricingTypes.contains(selectedPricingType))
    ? selectedPricingType
    : null;    

    return Column(
        children: [
          // حالة التسعير الحالية في وضع التعديل (عرض فقط — الانتقالات
          // بين الحالات تحكمها أدوار بلازور من شاشة المنتج نفسها)
          if (_isEditing &&
              _pricingStatusName != null &&
              _pricingStatusName!.isNotEmpty) ...[
            Row(
              children: [
                Text(
                  'حالة التسعير',
                  style: TextStyle(color: _secondaryColor, fontSize: 13),
                ),
                const Spacer(),
                StatusBadge(
                  label: _pricingStatusLabel(_pricingStatusName),
                  color: _pricingStatusColor(_pricingStatusName),
                  icon: Icons.price_change_outlined,
                ),
              ],
            ),
            const SizedBox(height: 16),
          ],

          // اسم المنتج
          _buildTextField(
            controller: _nameController,
            label: 'اسم المنتج *',
            icon: Icons.inventory_2,
            validator: (value) {
              if (value == null || value.isEmpty) {
                return 'اسم المنتج مطلوب';
              }
              return null;
            },
          ),

          const SizedBox(height: 16),

          // المجموعة
          _buildDropdown<int>(
            label: 'المجموعة *',
            icon: Icons.category,
            value: safeGroupValue,
            items: productGroups.map((g) {
              return DropdownMenuItem<int>(
                value: g['ProductGroupID'],
                child: Text(g['GroupName'], style: TextStyle(color: _textColor)),
              );
            }).toList(),
            onChanged: (value) => setState(() => selectedGroupId = value),
            validator: (value) => value == null ? 'المجموعة مطلوبة' : null,
          ),

          const SizedBox(height: 16),

          // العميل (اختياري)
          // العميل (اختياري) - مع بحث
          _buildCustomerDropdown(),

          const SizedBox(height: 16),

          // نوع التسعير
          _buildDropdown<String>(
            label: 'نوع التسعير',
            icon: Icons.price_change,
            value: safePricingType,
            items: pricingTypes.map((type) {
              return DropdownMenuItem<String>(
                value: type,
                child: Text(type, style: TextStyle(color: _textColor)),
              );
            }).toList(),
            onChanged: (value) => setState(() => selectedPricingType = value),
          ),

          const SizedBox(height: 16),

          

          // الكمية ومدة التصنيع
          Row(
            children: [
              Expanded(
                child: _buildTextField(
                  controller: _qtyController,
                  label: 'الكمية',
                  icon: Icons.numbers,
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _buildTextField(
                  controller: _periodController,
                  label: 'مدة التصنيع (يوم)',
                  icon: Icons.timer,
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // التواجد الإلكتروني — حقل بلازور في تبويب البيانات
          // الأساسية (منشور على الموقع / غير منشور)
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.inputFill(_isDark),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.language_rounded, color: _goldAccent, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'التواجد الإلكتروني',
                        style: TextStyle(
                          color: _textColor,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _isWebsite
                            ? 'منشور على الموقع'
                            : 'غير منشور على الموقع',
                        style:
                            TextStyle(color: _secondaryColor, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _isWebsite,
                  onChanged: (value) => setState(() => _isWebsite = value),
                  activeThumbColor: AppColors.gold,
                ),
              ],
            ),
          ),
        ],
    );
  }

    Widget _buildCustomerDropdown() {
    String displayText = 'منتج عام';
    String displayPhone = '';

    if (selectedCustomerId != null) {
      final found = customers.where((c) => c['PartyID'] == selectedCustomerId);
      if (found.isNotEmpty) {
        displayText = found.first['PartyName'] ?? '';
        displayPhone = found.first['Phone'] ?? '';
      }
    }

    return InkWell(
      onTap: () => _showCustomerSearchDialog(),
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'العميل (اختياري)',
          labelStyle: TextStyle(color: _secondaryColor),
          prefixIcon: const Icon(Icons.person, color: AppColors.gold),
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selectedCustomerId != null)
                IconButton(
                  icon: const Icon(Icons.clear, color: AppColors.neutral, size: 20),
                  onPressed: () => setState(() => selectedCustomerId = null),
                ),
              const Icon(Icons.arrow_drop_down, color: AppColors.neutral),
            ],
          ),
          filled: true,
          fillColor: AppColors.inputFill(_isDark),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                displayText,
                style: TextStyle(
                  color: selectedCustomerId != null ? _textColor : _secondaryColor,
                  fontSize: 14,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (displayPhone.isNotEmpty) ...[
              const SizedBox(width: 8),
              Text(
                displayPhone,
                style: TextStyle(color: _hintColor, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showCustomerSearchDialog() {
    final searchController = TextEditingController();
    List<dynamic> filteredCustomers = List.from(customers);

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: AppColors.surface(_isDark),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(
              'اختر العميل',
              style: TextStyle(color: _textColor, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            content: SizedBox(
              width: double.maxFinite,
              height: MediaQuery.of(context).size.height * 0.6,
              child: Column(
                children: [
                  TextField(
                    controller: searchController,
                    style: TextStyle(color: _textColor),
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: 'ابحث باسم العميل أو رقم التليفون...',
                      hintStyle: TextStyle(color: _secondaryColor, fontSize: 13),
                      prefixIcon: const Icon(Icons.search, color: AppColors.gold),
                      suffixIcon: searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, color: AppColors.neutral, size: 20),
                              onPressed: () {
                                searchController.clear();
                                setDialogState(() {
                                  filteredCustomers = List.from(customers);
                                });
                              },
                            )
                          : null,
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
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                    onChanged: (value) {
                      setDialogState(() {
                        if (value.isEmpty) {
                          filteredCustomers = List.from(customers);
                        } else {
                          final search = value.toLowerCase();
                          filteredCustomers = customers.where((c) {
                            final name = (c['PartyName'] ?? '').toString().toLowerCase();
                            final phone = (c['Phone'] ?? '').toString().toLowerCase();
                            return name.contains(search) || phone.contains(search);
                          }).toList();
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  InkWell(
                    onTap: () {
                      setState(() => selectedCustomerId = null);
                      Navigator.pop(context);
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: selectedCustomerId == null
                            ? AppColors.gold.withValues(alpha: 0.15)
                            : AppColors.inputFill(_isDark),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selectedCustomerId == null
                              ? AppColors.gold.withValues(alpha: 0.3)
                              : Colors.transparent,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.neutral.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.public, color: AppColors.neutral, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'منتج عام',
                            style: TextStyle(color: _secondaryColor, fontSize: 14),
                          ),
                          const Spacer(),
                          if (selectedCustomerId == null)
                            const Icon(Icons.check_circle, color: AppColors.gold, size: 20),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Divider(color: AppColors.divider(_isDark)),
                  const SizedBox(height: 4),
                  Expanded(
                    child: filteredCustomers.isEmpty
                        ? Center(
                            child: Text(
                              'لا توجد نتائج',
                              style: TextStyle(color: _secondaryColor),
                            ),
                          )
                        : ListView.builder(
                            itemCount: filteredCustomers.length,
                            itemBuilder: (context, index) {
                              final customer = filteredCustomers[index];
                              final isSelected = customer['PartyID'] == selectedCustomerId;
                              final name = customer['PartyName'] ?? '';
                              final phone = customer['Phone'] ?? '';

                              return InkWell(
                                onTap: () {
                                  setState(() => selectedCustomerId = customer['PartyID']);
                                  Navigator.pop(context);
                                },
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 4),
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AppColors.gold.withValues(alpha: 0.15)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: isSelected
                                          ? AppColors.gold.withValues(alpha: 0.3)
                                          : Colors.transparent,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: AppColors.gold.withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Icon(
                                          Icons.person,
                                          color: AppColors.gold,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              style: TextStyle(
                                                color: _textColor,
                                                fontSize: 14,
                                                fontWeight: FontWeight.bold,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            if (phone.isNotEmpty)
                                              Text(
                                                phone,
                                                style: TextStyle(
                                                  color: _hintColor,
                                                  fontSize: 12,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      if (isSelected)
                                        const Icon(Icons.check_circle, color: AppColors.gold, size: 20),
                                    ],
                                  ),
                                ),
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
  }

  Widget _buildPricesSection() {
    final perm = PermissionService();
    final showFull = perm.canSeeFullProductPricing;     // Admin + AccountManager
    final costOnly = perm.canSeeCostOnlyProductPricing;  // Factory
    final saleOnly = perm.canSeeSaleOnlyProductPricing;  // Sales + SalesManager
    final isFactory = perm.isFactory;                     // للتحكم في سلوك الحفظ

    return Column(
        children: [
          // ── كاروسيل الباقات الثلاث (يمين/شمال) ──
          SizedBox(
            height: 238,
            child: PageView.builder(
              controller: _pricingPageController,
              itemCount: 3,
              onPageChanged: (i) => setState(() => _pricingPage = i),
              itemBuilder: (context, i) {
                final Widget card;
                if (i == 0) {
                  card = _buildPackagePriceEditor(
                    title: 'ستاندرد',
                    costController: _purchasePriceCClassController,
                    saleController: _salePriceCClassController,
                    serverMargin: _serverCClassMargin,
                    color: _isDark ? AppColors.infoLight : AppColors.info,
                    showFull: showFull,
                    costOnly: costOnly,
                    saleOnly: saleOnly,
                    onCostChanged: _recalcCClassFromCost,
                  );
                } else if (i == 1) {
                  card = _buildPackagePriceEditor(
                    title: 'بريميوم',
                    costController: _purchasePriceController,
                    saleController: _salePriceController,
                    serverMargin: _serverPremiumMargin,
                    color: _goldAccent,
                    showFull: showFull,
                    costOnly: costOnly,
                    saleOnly: saleOnly,
                    onCostChanged: _recalcPremiumFromCost,
                  );
                } else {
                  card = _buildPackagePriceEditor(
                    title: 'إيليت',
                    costController: _purchasePriceEliteController,
                    saleController: _salePriceEliteController,
                    serverMargin: _serverEliteMargin,
                    color: _isDark ? AppColors.goldLight : AppColors.navy,
                    showFull: showFull,
                    costOnly: costOnly,
                    saleOnly: saleOnly,
                    onCostChanged: _recalcEliteFromCost,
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
              for (var i = 0; i < 3; i++)
                GestureDetector(
                  onTap: () => _pricingPageController.animateToPage(
                    i,
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOut,
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _pricingPage ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: i == _pricingPage
                          ? AppColors.gold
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

    Widget _buildPackagePriceEditor({
    required String title,
    required TextEditingController costController,
    required TextEditingController saleController,
    required double serverMargin,
    required Color color,
    required bool showFull,
    required bool costOnly,
    required bool saleOnly,
    void Function()? onCostChanged,
  }) {
    // بناء الحقول المتاحة حسب الصلاحية
    final List<Widget> fields = [];

    // 1) التكلفة — للثلاثة الكبار + المصنع
    if (showFull || costOnly) {
      fields.add(
        TextFormField(
          controller: costController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: TextStyle(color: _textColor),
          decoration: InputDecoration(
            labelText: 'سعر التكلفة',
            labelStyle: TextStyle(color: _secondaryColor, fontSize: 12),
            prefixIcon: const Icon(Icons.money_off, color: AppColors.gold, size: 18),
            suffixText: 'ج.م',
            suffixStyle: TextStyle(color: _secondaryColor, fontSize: 11),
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
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          ),
          onChanged: (_) {
            if (showFull && onCostChanged != null) onCostChanged();
          },
        ),
      );
    }

    // 2) سعر البيع — قابل للتعديل للثلاثة الكبار / عرض فقط للباقي
    // (حقل «نسبة الربح %» حُذف: النسبة معتمدة من الخادم وتظهر
    // كسطر معلومة أسفل الحقول، والبيع يُحسب منها عند تعديل التكلفة)
    if (showFull) {
      fields.add(
        TextFormField(
          controller: saleController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: TextStyle(color: _textColor),
          decoration: InputDecoration(
            labelText: 'سعر البيع',
            labelStyle: TextStyle(color: _secondaryColor, fontSize: 12),
            prefixIcon: Icon(Icons.attach_money, color: color, size: 18),
            suffixText: 'ج.م',
            suffixStyle: TextStyle(color: _secondaryColor, fontSize: 11),
            filled: true,
            fillColor: AppColors.inputFill(_isDark),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: color),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          ),
        ),
      );
    } else if (saleOnly) {
      fields.add(
        TextFormField(
          controller: saleController,
          readOnly: true,
          enableInteractiveSelection: false,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: TextStyle(color: _textColor),
          decoration: InputDecoration(
            labelText: 'سعر البيع (عرض فقط)',
            labelStyle: TextStyle(color: _secondaryColor, fontSize: 12),
            prefixIcon: Icon(Icons.visibility, color: color, size: 18),
            suffixText: 'ج.م',
            suffixStyle: TextStyle(color: _secondaryColor, fontSize: 11),
            filled: true,
            fillColor: AppColors.inputFill(_isDark),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // رأس الكارت: اسم الباقة
          Row(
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
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // الحقول عمودية — كل حقل سطر كامل (أكبر وأريح)
          for (int i = 0; i < fields.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            fields[i],
          ],
          // نسبة الربح المعتمدة من الخادم — معلومة للعرض فقط
          if (showFull) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.percent_rounded,
                    size: 13, color: _secondaryColor),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    'نسبة الربح المعتمدة من الخادم: ${serverMargin.toStringAsFixed(0)}% — يُحسب البيع منها تلقائيًا عند تعديل التكلفة',
                    style: TextStyle(color: _secondaryColor, fontSize: 10.5),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ═══════════ قسم ورقة تكلفة المصنع ═══════════
  // مرآة ورقة بلازور: بنود مباشرة + تغليف + نقل داخلي + توصيل،
  // والحساب فوري بنفس الصيغة، والإجمالي يُكتب في تكلفة الباقة.
  Widget _buildCostSheetSection() {
    final _CostSheetTierState tier = _sheets[_sheetTier]!;
    final Map<String, double> totals = _sheetTotals(tier);

    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // مفتاح الباقات الثلاث
          Row(
            children: [
              for (final String key in _sheetTierKeys) ...[
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _sheetTier = key),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: _sheetTier == key
                            ? _goldAccent.withValues(alpha: 0.16)
                            : AppColors.inputFill(_isDark),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _sheetTier == key
                              ? _goldAccent
                              : AppColors.divider(_isDark),
                        ),
                      ),
                      child: Text(
                        _sheetTierLabels[key]!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: _sheetTier == key
                              ? _goldAccent
                              : _secondaryColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
                if (key != _sheetTierKeys.last) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 16),

          // بنود التكلفة المباشرة
          Row(
            children: [
              Text(
                'بنود التكلفة المباشرة',
                style: TextStyle(
                  color: _textColor,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  setState(() => tier.lines.add(_CostSheetLineState()));
                  _touchedSheetTiers.add(_sheetTier);
                },
                icon: Icon(Icons.add_rounded, size: 18, color: _goldAccent),
                label: Text(
                  'إضافة بند',
                  style: TextStyle(color: _goldAccent, fontSize: 12.5),
                ),
              ),
            ],
          ),
          if (tier.lines.isEmpty)
            Text(
              'لا بنود بعد — أضف بنودًا مثل قماش ودهان ونجارة',
              style: TextStyle(color: _secondaryColor, fontSize: 12),
            ),
          for (int i = 0; i < tier.lines.length; i++)
            _buildSheetLineEditor(tier, tier.lines[i], i),
          const SizedBox(height: 6),

          // التغليف والنقل الداخلي والتوصيل
          _buildSheetAmountField(
            label: 'التغليف',
            controller: tier.packagingController,
            icon: Icons.inventory_2_outlined,
          ),
          const SizedBox(height: 10),
          _buildSheetAmountField(
            label: 'النقل الداخلي',
            controller: tier.internalController,
            icon: Icons.local_shipping_outlined,
          ),
          const SizedBox(height: 10),
          _buildSheetAmountField(
            label: 'التوصيل (يُضاف أخيرًا خارج الأساس)',
            controller: tier.deliveryController,
            icon: Icons.delivery_dining_outlined,
          ),
          const SizedBox(height: 16),

          // لوحة المجاميع الحية بصيغة بلازور
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.inputFill(_isDark),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                _buildSheetTotalRow('إجمالي المباشر', totals['direct']!),
                _buildSheetTotalRow(
                    'الأساس (مباشر + تغليف + نقل داخلي)', totals['base']!),
                _buildSheetTotalRow(
                    'غير مباشرة (15% من الأساس)', totals['indirect']!),
                _buildSheetTotalRow(
                    'ربح (5%)', totals['profit']!),
                _buildSheetTotalRow(
                    'انحراف (2% من الأساس)', totals['deviation']!),
                _buildSheetTotalRow('التوصيل', totals['delivery']!),
                Divider(color: AppColors.divider(_isDark), height: 14),
                _buildSheetTotalRow(
                  'إجمالي تكلفة ${_sheetTierLabels[_sheetTier]}',
                  totals['total']!,
                  emphasized: true,
                ),
                const SizedBox(height: 6),
                Text(
                  'يُكتب الإجمالي تلقائيًا في تكلفة الباقة بقسم الأسعار',
                  style: TextStyle(color: _secondaryColor, fontSize: 10.5),
                ),
              ],
            ),
          ),
        ],
    );
  }

  Widget _buildSheetLineEditor(
    _CostSheetTierState tier,
    _CostSheetLineState line,
    int index,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.inputFill(_isDark),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: line.nameController,
                  style: TextStyle(color: _textColor, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'اسم البند',
                    hintStyle: TextStyle(color: _hintColor, fontSize: 12),
                    isDense: true,
                    border: InputBorder.none,
                    suffixIcon: PopupMenuButton<String>(
                      icon: Icon(Icons.arrow_drop_down,
                          color: _secondaryColor, size: 20),
                      tooltip: 'بنود جاهزة',
                      onSelected: (value) {
                        line.nameController.text = value;
                        _onSheetChanged(_sheetTier);
                      },
                      itemBuilder: (context) => _sheetItemNames
                          .map((name) => PopupMenuItem<String>(
                                value: name,
                                child: Text(name),
                              ))
                          .toList(),
                    ),
                  ),
                  onChanged: (_) => _onSheetChanged(_sheetTier),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: line.amountController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: TextStyle(color: _textColor, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'المبلغ',
                    hintStyle: TextStyle(color: _hintColor, fontSize: 12),
                    suffixText: 'ج.م',
                    suffixStyle:
                        TextStyle(color: _secondaryColor, fontSize: 10),
                    isDense: true,
                    border: InputBorder.none,
                  ),
                  onChanged: (_) => _onSheetChanged(_sheetTier),
                ),
              ),
              IconButton(
                tooltip: 'حذف البند',
                onPressed: () {
                  setState(() {
                    line.dispose();
                    tier.lines.removeAt(index);
                  });
                  _onSheetChanged(_sheetTier);
                },
                icon: Icon(Icons.delete_outline,
                    color: _isDark ? AppColors.errorLight : AppColors.error,
                    size: 20),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: line.statementController,
                  style: TextStyle(color: _textColor, fontSize: 12),
                  decoration: InputDecoration(
                    hintText: 'البيان',
                    hintStyle: TextStyle(color: _hintColor, fontSize: 11),
                    isDense: true,
                    border: InputBorder.none,
                  ),
                  onChanged: (_) => _onSheetChanged(_sheetTier),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: line.notesController,
                  style: TextStyle(color: _textColor, fontSize: 12),
                  decoration: InputDecoration(
                    hintText: 'ملاحظات',
                    hintStyle: TextStyle(color: _hintColor, fontSize: 11),
                    isDense: true,
                    border: InputBorder.none,
                  ),
                  onChanged: (_) => _onSheetChanged(_sheetTier),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSheetAmountField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
  }) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: TextStyle(color: _textColor, fontSize: 13.5),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: _secondaryColor, fontSize: 12),
        prefixIcon: Icon(icon, color: _goldAccent, size: 19),
        suffixText: 'ج.م',
        suffixStyle: TextStyle(color: _secondaryColor, fontSize: 11),
        filled: true,
        fillColor: AppColors.inputFill(_isDark),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: _goldAccent),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      ),
      onChanged: (_) => _onSheetChanged(_sheetTier),
    );
  }

  Widget _buildSheetTotalRow(String label, double value,
      {bool emphasized = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: emphasized ? _textColor : _secondaryColor,
                fontSize: emphasized ? 13 : 12,
                fontWeight:
                    emphasized ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          AmountText(
            value: value.toStringAsFixed(2),
            color: emphasized
                ? AppColors.price(_isDark)
                : _textColor,
            size: emphasized ? 14 : 12.5,
            weight: emphasized ? FontWeight.w800 : FontWeight.w600,
          ),
        ],
      ),
    );
  }

  // (وصف المنتج ووصف التصنيع حقلان داخل قسمي البيانات الأساسية
  // والتسعير في التخطيط الجديد — كما في تبويبي بلازور ١ و٢)

  // ═══════════════════════════════════════════════════════════
  // المكونات بنوعي بلازور: «قطعة في الغرفة» تُسجَّل هنا بمتغيراتها
  // وملاحظتها، أو «منتج موجود» مرتبط بمنتج مسجل وبياناته من شاشته.
  // صور المكون بأنواع بلازور الثلاثة: رسم 2D / تصميم تصنيع / صورة
  // نهائية — للمكون المحفوظ تُرفع فورًا، وللجديد تُرحَّل حتى الحفظ.
  // ═══════════════════════════════════════════════════════════

  static const Map<String, String> _componentImageKinds = {
    'Drawing': 'رسم 2D',
    'Manufacturing': 'تصميم تصنيع',
    'Final': 'صورة نهائية',
  };

  String _fullUploadUrl(String path) =>
      path.startsWith('http') ? path : '$baseUrl/${path.replaceAll('\\', '/')}';

  InputDecoration _compFieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: _secondaryColor, fontSize: 13),
      filled: true,
      fillColor: AppColors.inputFill(_isDark),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
    );
  }

  Widget _buildComponentsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // مفتاح نوع المكون
        Row(
          children: [
            Expanded(
              child: _kindToggleButton(
                kind: 'Piece',
                title: 'قطعة في الغرفة',
                subtitle: 'تُسجل هنا بمتغيراتها',
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _kindToggleButton(
                kind: 'Product',
                title: 'منتج موجود',
                subtitle: 'مسجلة كمنتج',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // الاسم أو اختيار المنتج المرتبط
        if (_newComponentKind == 'Product')
          InkWell(
            onTap: _showLinkedProductPicker,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.inputFill(_isDark),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 18, color: _goldAccent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _newComponentLinkedName ?? 'ابحث عن منتج مسجل…',
                      style: TextStyle(
                        color: _newComponentLinkedName == null
                            ? _secondaryColor
                            : _textColor,
                        fontSize: 13.5,
                      ),
                    ),
                  ),
                  if (_newComponentLinkedId != null)
                    GestureDetector(
                      onTap: () => setState(() {
                        _newComponentLinkedId = null;
                        _newComponentLinkedName = null;
                      }),
                      child: Icon(Icons.close_rounded,
                          size: 17, color: _secondaryColor),
                    ),
                ],
              ),
            ),
          )
        else
          TextField(
            controller: _componentNameController,
            style: TextStyle(color: _textColor, fontSize: 13.5),
            decoration: _compFieldDecoration('اسم المكون'),
          ),
        const SizedBox(height: 8),

        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 84,
              child: TextField(
                controller: _componentQtyController,
                keyboardType: TextInputType.number,
                style: TextStyle(color: _textColor, fontSize: 13.5),
                decoration: _compFieldDecoration('العدد'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _componentNoteController,
                style: TextStyle(color: _textColor, fontSize: 13.5),
                decoration: _compFieldDecoration('ملاحظة على القطعة (اختياري)'),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              onPressed: _addComponent,
              icon: const Icon(Icons.add_circle,
                  color: AppColors.gold, size: 32),
              tooltip: 'إضافة المكون',
            ),
          ],
        ),

        if (components.isNotEmpty) ...[
          const SizedBox(height: 14),
          Divider(color: AppColors.divider(_isDark)),
          const SizedBox(height: 6),
          ...components.asMap().entries.map((entry) {
            return _buildComponentRow(entry.key, entry.value);
          }),
        ] else ...[
          const SizedBox(height: 10),
          Text(
            'أضف قطع الغرفة أو الطقم، مثل السرير والدولاب',
            style: TextStyle(color: _secondaryColor, fontSize: 12),
          ),
        ],
      ],
    );
  }

  Widget _kindToggleButton({
    required String kind,
    required String title,
    required String subtitle,
  }) {
    final active = _newComponentKind == kind;
    return InkWell(
      onTap: () => setState(() => _newComponentKind = kind),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: active
              ? _goldAccent.withValues(alpha: 0.14)
              : AppColors.inputFill(_isDark),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? _goldAccent.withValues(alpha: 0.55)
                : Colors.transparent,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: TextStyle(
                    color: active ? _goldAccent : _textColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800)),
            Text(subtitle,
                style: TextStyle(color: _secondaryColor, fontSize: 10.5)),
          ],
        ),
      ),
    );
  }

  Widget _buildComponentRow(int index, Map<String, dynamic> comp) {
    final isProduct = comp['kind'] == 'Product';
    final savedImages =
        (comp['savedImages'] as List?)?.cast<Map<String, dynamic>>() ??
            const [];
    final stagedImages =
        (comp['stagedImages'] as List?)?.cast<Map<String, dynamic>>() ??
            const [];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(11),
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
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Center(
                  child: Text(
                    '${comp['qty']}',
                    style: const TextStyle(
                      color: AppColors.gold,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isProduct
                          ? (comp['linkedName'] ??
                                  comp['name'] ??
                                  '')
                              .toString()
                          : (comp['name'] ?? '').toString(),
                      style: TextStyle(
                          color: _textColor,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700),
                    ),
                    Text(
                      isProduct ? 'منتج موجود' : 'قطعة في الغرفة',
                      style:
                          TextStyle(color: _secondaryColor, fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => _removeComponent(index),
                icon: const Icon(Icons.delete_outline,
                    color: AppColors.error, size: 21),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          if ((comp['note']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              comp['note'].toString(),
              style: TextStyle(color: _secondaryColor, fontSize: 12),
            ),
          ],
          if (!isProduct && _specQuestions.isNotEmpty) ...[
            const SizedBox(height: 9),
            _buildComponentSpecs(comp),
          ],
          const SizedBox(height: 8),
          // صور المكون: المحفوظة (شبكية) والمرحّلة (ملفات محلية)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final img in savedImages)
                _componentImageThumb(
                  image: Image.network(
                    _fullUploadUrl(img['imagePath'].toString()),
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
                  kindLabel: _componentImageKinds[img['kind']] ?? 'صورة',
                  onRemove: () => _deleteSavedComponentImage(comp, img),
                ),
              for (final img in stagedImages)
                _componentImageThumb(
                  image: Image.file(
                    File(img['path'].toString()),
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                  ),
                  kindLabel: _componentImageKinds[img['kind']] ?? 'صورة',
                  onRemove: () => setState(() {
                    (comp['stagedImages'] as List).remove(img);
                  }),
                ),
              // أزرار إضافة صورة بكل نوع
              for (final kind in _componentImageKinds.keys)
                InkWell(
                  onTap: () => _pickComponentImage(index, kind),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 9, vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: _goldAccent.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_photo_alternate_outlined,
                            size: 14, color: _goldAccent),
                        const SizedBox(width: 4),
                        Text(_componentImageKinds[kind]!,
                            style: TextStyle(
                                color: _goldAccent,
                                fontSize: 11,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // متغيرات القطعة (Spec) — مرآة «تفاصيل القطعة» في بلازور:
  // شريط اكتمال + محرر مطوي داخل صف المكون نفسه
  // ═══════════════════════════════════════════════════════════

  Map<int, SpecAnswerDraft> _specDraftsOf(Map<String, dynamic> comp) =>
      (comp['specDrafts'] as Map<int, SpecAnswerDraft>?) ??
      <int, SpecAnswerDraft>{};

  Widget _buildComponentSpecs(Map<String, dynamic> comp) {
    final drafts = _specDraftsOf(comp);
    final missing = SpecRules.missingNames(_specQuestions, drafts);
    final catalogCount =
        _specQuestions.where(SpecRules.isCatalogVariable).length;
    final answered = catalogCount - missing.length;
    final open = comp['specOpen'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              missing.isEmpty
                  ? Icons.check_circle_rounded
                  : Icons.warning_amber_rounded,
              size: 16,
              color: missing.isEmpty
                  ? AppColors.success
                  : AppColors.warning,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                missing.isEmpty
                    ? 'متغيرات القطعة مكتملة'
                    : 'المتغيرات: $answered من $catalogCount',
                style: TextStyle(
                  color: _textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () =>
                  setState(() => comp['specOpen'] = !open),
              child: Text(
                open ? 'إخفاء المتغيرات' : 'متغيرات القطعة',
                style: TextStyle(
                  color: _goldAccent,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        if (open)
          SpecVariablesEditor(
            title: 'متغيرات القطعة',
            questions: _specQuestions,
            drafts: drafts,
            savedImages:
                (comp['specSavedImages'] as List<SpecVariableImage>?) ??
                    const [],
            stagedImages:
                (comp['specStagedImages'] as Map<int, List<String>>?) ??
                    const {},
            onChanged: () => setState(() {}),
            // «حفظ المتغيرات» في خطوة المقاسات: طيّ قسم المتغيرات
            // (المسودات مشتركة وتُحفظ مع حفظ المنتج)
            onFinish: () => setState(() => comp['specOpen'] = false),
            onPickImages: (qid) => _pickSpecVariableImages(comp, qid),
            onRemoveSavedImage: (img) =>
                _deleteSavedSpecVariableImage(comp, img),
            onRemoveStagedImage: (qid, path) => setState(() {
              (comp['specStagedImages'] as Map<int, List<String>>?)
                  ?[qid]
                  ?.remove(path);
            }),
          ),
      ],
    );
  }

  /// صور متغير: لمكون محفوظ تُرفع فورًا (كما في بلازور)، وللجديد
  /// تُرحَّل محليًا حتى يأخذ المكون معرّفه عند حفظ المنتج
  Future<void> _pickSpecVariableImages(
      Map<String, dynamic> comp, int questionId) async {
    final picked = await _picker.pickMultiImage(imageQuality: 85);
    if (picked.isEmpty) return;
    final componentId = comp['id'];
    if (_isEditing && widget.productId != null && componentId != null) {
      final id = (componentId as num).toInt();
      for (final file in picked) {
        final result = await _extrasService.uploadSpecVariableImage(
            'Component', id, questionId, file.path);
        if (!result.success) {
          _showError(result.message);
          return;
        }
      }
      final images =
          await _extrasService.fetchSpecVariableImages('Component', id);
      if (!mounted) return;
      setState(() => comp['specSavedImages'] = images);
    } else {
      setState(() {
        final staged = comp['specStagedImages'] as Map<int, List<String>>;
        staged
            .putIfAbsent(questionId, () => <String>[])
            .addAll(picked.map((f) => f.path));
      });
    }
  }

  Future<void> _deleteSavedSpecVariableImage(
      Map<String, dynamic> comp, SpecVariableImage image) async {
    final componentId = comp['id'];
    if (componentId == null) return;
    final result = await _extrasService.deleteSpecVariableImage(
        'Component', (componentId as num).toInt(), image.imageId);
    if (!result.success) {
      _showError(result.message);
      return;
    }
    if (!mounted) return;
    setState(() {
      (comp['specSavedImages'] as List<SpecVariableImage>?)
          ?.removeWhere((i) => i.imageId == image.imageId);
    });
  }

  Widget _componentImageThumb({
    required Widget image,
    required String kindLabel,
    required VoidCallback onRemove,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(width: 56, height: 56, child: image),
            ),
            Positioned(
              top: 2,
              left: 2,
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(
                    color: AppColors.error,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close,
                      color: Colors.white, size: 11),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(kindLabel,
            style: TextStyle(color: _secondaryColor, fontSize: 9.5)),
      ],
    );
  }

  Future<void> _pickComponentImage(int index, String kind) async {
    final picked = await _picker.pickImage(
        source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return;
    final comp = components[index];
    final componentId = comp['id'];
    // مكون محفوظ في وضع التعديل: رفع فوري كما تفعل بطاقة بلازور
    if (_isEditing && widget.productId != null && componentId != null) {
      try {
        final request = http.MultipartRequest(
          'POST',
          Uri.parse(
              '$baseUrl/api/products/${widget.productId}/components/$componentId/images'),
        );
        if (SessionService.instance.hasToken) {
          request.headers['Authorization'] =
              'Bearer ${SessionService.instance.accessToken}';
        }
        request.fields['kind'] = kind;
        request.files
            .add(await http.MultipartFile.fromPath('image', picked.path));
        final streamed = await request.send();
        final response = await http.Response.fromStream(streamed);
        if (response.statusCode == 200) {
          final body = jsonDecode(response.body);
          setState(() {
            (comp['savedImages'] as List).add({
              'imageId': body['imageId'],
              'imagePath': body['imagePath'],
              'kind': kind,
            });
          });
          return;
        }
        final body = jsonDecode(response.body);
        _showError(body['message']?.toString() ?? 'فشل رفع صورة المكون');
        return;
      } catch (_) {
        _showError('فشل رفع صورة المكون');
        return;
      }
    }
    // مكون جديد: ترحيل حتى حفظ المنتج (مسودات بلازور نفسها)
    setState(() {
      (comp['stagedImages'] as List)
          .add({'path': picked.path, 'kind': kind});
    });
  }

  Future<void> _deleteSavedComponentImage(
      Map<String, dynamic> comp, Map<String, dynamic> img) async {
    final componentId = comp['id'];
    final imageId = img['imageId'];
    if (widget.productId == null || componentId == null || imageId == null) {
      return;
    }
    try {
      final res = await http.delete(
        Uri.parse(
            '$baseUrl/api/products/${widget.productId}/components/$componentId/images/$imageId'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode == 200) {
        setState(() => (comp['savedImages'] as List).remove(img));
      } else {
        _showError('فشل حذف صورة المكون');
      }
    } catch (_) {
      _showError('فشل حذف صورة المكون');
    }
  }

  Future<void> _showLinkedProductPicker() async {
    final searchController = TextEditingController();
    List<dynamic> results = [];
    bool searching = false;
    final picked = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            Future<void> runSearch() async {
              setDialogState(() => searching = true);
              try {
                final res = await http.get(
                  Uri.parse(
                      '$baseUrl/api/products?search=${Uri.encodeQueryComponent(searchController.text.trim())}'),
                  headers: SessionService.instance.authHeaders,
                );
                if (res.statusCode == 200) {
                  final body = jsonDecode(res.body);
                  final list = body is Map ? body['products'] : body;
                  setDialogState(() {
                    results = list is List ? list : [];
                    searching = false;
                  });
                } else {
                  setDialogState(() => searching = false);
                }
              } catch (_) {
                setDialogState(() => searching = false);
              }
            }

            return AlertDialog(
              backgroundColor: AppColors.surface(_isDark),
              title: Text('اختيار منتج مسجل',
                  style: TextStyle(color: _textColor, fontSize: 16)),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: searchController,
                      style: TextStyle(color: _textColor),
                      decoration: InputDecoration(
                        hintText: 'ابحث باسم المنتج…',
                        hintStyle: TextStyle(color: _secondaryColor),
                        filled: true,
                        fillColor: AppColors.inputFill(_isDark),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(Icons.search_rounded,
                              color: _goldAccent),
                          onPressed: runSearch,
                        ),
                      ),
                      onSubmitted: (_) => runSearch(),
                    ),
                    const SizedBox(height: 10),
                    if (searching)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: CircularProgressIndicator(),
                      )
                    else
                      ConstrainedBox(
                        constraints:
                            const BoxConstraints(maxHeight: 320),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: results.length,
                          itemBuilder: (ctx, i) {
                            final p = Map<String, dynamic>.from(
                                results[i] as Map);
                            return ListTile(
                              title: Text(
                                p['ProductName']?.toString() ?? '',
                                style: TextStyle(
                                    color: _textColor, fontSize: 13.5),
                              ),
                              subtitle: Text(
                                p['GroupName']?.toString() ?? '',
                                style: TextStyle(
                                    color: _secondaryColor,
                                    fontSize: 11.5),
                              ),
                              onTap: () => Navigator.pop(ctx, p),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text('إلغاء',
                      style: TextStyle(color: _secondaryColor)),
                ),
              ],
            );
          },
        );
      },
    );
    if (picked != null) {
      setState(() {
        _newComponentLinkedId = picked['ProductID'] as int?;
        _newComponentLinkedName = picked['ProductName']?.toString();
      });
    }
  }

  void _addComponent() {
    final isProduct = _newComponentKind == 'Product';
    final name = isProduct
        ? (_newComponentLinkedName ?? '')
        : _componentNameController.text.trim();
    if (isProduct && _newComponentLinkedId == null) {
      _showError('اختر المنتج المسجل أولًا');
      return;
    }
    if (!isProduct && name.isEmpty) return;

    setState(() {
      components.add({
        'id': null,
        'name': name,
        'qty': int.tryParse(_componentQtyController.text) ?? 1,
        'kind': _newComponentKind,
        'linkedProductId': isProduct ? _newComponentLinkedId : null,
        'linkedName': isProduct ? _newComponentLinkedName : null,
        'note': _componentNoteController.text.trim().isEmpty
            ? null
            : _componentNoteController.text.trim(),
        'savedImages': <Map<String, dynamic>>[],
        'stagedImages': <Map<String, dynamic>>[],
        'specDrafts': <int, SpecAnswerDraft>{},
        'specSavedImages': <SpecVariableImage>[],
        'specStagedImages': <int, List<String>>{},
        'specOpen': false,
      });
      _componentNameController.clear();
      _componentQtyController.text = '1';
      _componentNoteController.clear();
      _newComponentLinkedId = null;
      _newComponentLinkedName = null;
    });
  }

  void _removeComponent(int index) {
    setState(() => components.removeAt(index));
  }

  // تعليم صورة محفوظة «رئيسية» — مرآة SetAsPrimary في بلازور
  Future<void> _setExistingImagePrimary(Map<String, dynamic> img) async {
    final imageId = img['id'];
    if (widget.productId == null || imageId == null) return;
    try {
      final res = await http.put(
        Uri.parse(
            '$baseUrl/api/products/${widget.productId}/images/$imageId/primary'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode == 200) {
        setState(() {
          for (final other in _existingImages) {
            other['isPrimary'] = other['id'] == imageId;
          }
        });
        _showSuccess('تم تعيين الصورة الرئيسية');
      } else {
        final body = jsonDecode(res.body);
        _showError(body['message']?.toString() ?? 'فشل تعيين الصورة الرئيسية');
      }
    } catch (_) {
      _showError('فشل تعيين الصورة الرئيسية');
    }
  }

  Future<void> _deleteExistingImage(Map<String, dynamic> img) async {
    final imageId = img['id'];
    if (imageId == null) return;
    try {
      final res = await http.delete(
        Uri.parse('$baseUrl/api/products/images/$imageId'),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode == 200) {
        setState(() => _existingImages.remove(img));
      } else {
        _showError('فشل حذف الصورة');
      }
    } catch (_) {
      _showError('فشل حذف الصورة');
    }
  }

  Widget _buildExistingImagesGrid() {
    if (_existingImages.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'صور المنتج المحفوظة',
              style: TextStyle(
                  color: _textColor,
                  fontSize: 13,
                  fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 8),
            Text(
              'النجمة تعيّن الرئيسية كما في بلازور',
              style: TextStyle(color: _secondaryColor, fontSize: 11),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: _existingImages.map((img) {
            final isPrimary = img['isPrimary'] == true;
            Widget imageWidget;
            if (img['image'] != null &&
                img['image'].toString().isNotEmpty) {
              imageWidget = Image.memory(
                base64Decode(img['image'].toString()),
                width: 96,
                height: 96,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  width: 96,
                  height: 96,
                  color: AppColors.inputFill(_isDark),
                  child: Icon(Icons.broken_image_outlined,
                      color: _secondaryColor),
                ),
              );
            } else if (img['imagePath'] != null) {
              imageWidget = Image.network(
                _fullUploadUrl(img['imagePath'].toString()),
                width: 96,
                height: 96,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  width: 96,
                  height: 96,
                  color: AppColors.inputFill(_isDark),
                  child: Icon(Icons.broken_image_outlined,
                      color: _secondaryColor),
                ),
              );
            } else {
              imageWidget = Container(
                width: 96,
                height: 96,
                color: AppColors.inputFill(_isDark),
                child: Icon(Icons.image_outlined, color: _secondaryColor),
              );
            }
            return Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isPrimary
                          ? AppColors.gold
                          : Colors.transparent,
                      width: isPrimary ? 2 : 0,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: imageWidget,
                  ),
                ),
                if (isPrimary)
                  Positioned(
                    bottom: 4,
                    right: 4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.gold,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.star_rounded,
                              size: 11, color: AppColors.navy),
                          SizedBox(width: 2),
                          Text('رئيسية',
                              style: TextStyle(
                                  color: AppColors.navy,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  top: 4,
                  right: 4,
                  child: GestureDetector(
                    onTap: () => _deleteExistingImage(img),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: AppColors.error,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close,
                          color: Colors.white, size: 13),
                    ),
                  ),
                ),
                if (!isPrimary)
                  Positioned(
                    top: 4,
                    left: 4,
                    child: GestureDetector(
                      onTap: () => _setExistingImagePrimary(img),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.star_border_rounded,
                            color: AppColors.gold, size: 14),
                      ),
                    ),
                  ),
              ],
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildImagesSection() {
    return Column(
        children: [
          _buildExistingImagesGrid(),
          // زر إضافة صورة
          InkWell(
            onTap: _pickImage,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 100,
              decoration: BoxDecoration(
                color: AppColors.inputFill(_isDark),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.gold.withValues(alpha: 0.3),
                  style: BorderStyle.solid,
                ),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.add_photo_alternate, color: AppColors.gold, size: 36),
                    const SizedBox(height: 8),
                    Text(
                      'إضافة صورة',
                      style: TextStyle(color: _secondaryColor),
                    ),
                  ],
                ),
              ),
            ),
          ),

          if (newImages.isNotEmpty) ...[
            const SizedBox(height: 16),

            // عرض الصور المضافة
            SizedBox(
              height: 100,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: newImages.length,
                itemBuilder: (context, index) {
                  final image = newImages[index];
                  return Container(
                    width: 100,
                    margin: const EdgeInsets.only(right: 10),
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(image['path']),
                            width: 100,
                            height: 100,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: GestureDetector(
                            onTap: () => _removeImage(index),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: AppColors.error,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close, color: Colors.white, size: 16),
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
        ],
    );
  }

  Widget _buildPDFSection() {
    return Column(
        children: [
          // لو فيه PDF قديم
          if (_hasPdf && _pdfBase64 == null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.picture_as_pdf, color: AppColors.error, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'يوجد ملف PDF مرفق',
                      style: TextStyle(color: _textColor, fontSize: 14),
                    ),
                  ),
                  const Icon(Icons.check_circle, color: AppColors.success, size: 20),
                ],
              ),
            ),

          // لو تم اختيار PDF جديد
          if (_pdfFileName != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.picture_as_pdf, color: AppColors.error, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _pdfFileName!,
                      style: TextStyle(color: _textColor, fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppColors.error, size: 20),
                    onPressed: () {
                      setState(() {
                        _pdfBase64 = null;
                        _pdfFileName = null;
                      });
                    },
                  ),
                ],
              ),
            ),

          // زر اختيار PDF
          if (PermissionService().canAddPDF)
            InkWell(
              onTap: _pickPDF,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                height: 60,
                decoration: BoxDecoration(
                  color: AppColors.inputFill(_isDark),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.3),
                    style: BorderStyle.solid,
                  ),
                ),
                child: Center(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.upload_file, color: AppColors.error, size: 24),
                      const SizedBox(width: 10),
                      Text(
                        _pdfBase64 != null ? 'تغيير ملف PDF' : 'إرفاق ملف PDF',
                        style: TextStyle(color: _secondaryColor),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
    );
  }

  Future<void> _pickImage() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );

      if (image != null) {
        final bytes = await image.readAsBytes();
        setState(() {
          newImages.add({
            'path': image.path,
            'base64': base64Encode(bytes),
            'note': '',
          });
        });
      }
    } catch (e) {
      print('Error picking image: $e');
    }
  }

  void _removeImage(int index) {
    setState(() => newImages.removeAt(index));
  }

  Future<void> _pickPDF() async {
    try {
      // محتاج package: file_picker
      // pubspec.yaml → file_picker: ^6.0.0
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (result != null && result.files.single.bytes != null) {
        setState(() {
          _pdfBase64 = base64Encode(result.files.single.bytes!);
          _pdfFileName = result.files.single.name;
        });
      } else if (result != null && result.files.single.path != null) {
        final bytes = await File(result.files.single.path!).readAsBytes();
        setState(() {
          _pdfBase64 = base64Encode(bytes);
          _pdfFileName = result.files.single.name;
        });
      }
    } catch (e) {
      print('Error picking PDF: $e');
      _showError('فشل اختيار الملف');
    }
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
    String? suffixText,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: TextStyle(
                color: _secondaryColor,
                fontSize: 13,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: TextStyle(color: _textColor),
      validator: validator,
      decoration: InputDecoration(
        prefixIcon: Icon(icon, color: AppColors.gold),
        suffixText: suffixText,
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
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.error),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
        ),
      ],
    );
  }

  Widget _buildDropdown<T>({
    required String label,
    required IconData icon,
    required T? value,
    required List<DropdownMenuItem<T>> items,
    required void Function(T?) onChanged,
    String? Function(T?)? validator,
  }) {
    return DropdownButtonFormField<T>(
      value: value,
      items: items,
      onChanged: onChanged,
      validator: validator,
      dropdownColor: AppColors.surface(_isDark),
      style: TextStyle(color: _textColor),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: _secondaryColor),
        prefixIcon: Icon(icon, color: AppColors.gold),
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
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
    );
  }

  Widget _buildSaveButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _saveProduct,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.gold,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: _isLoading
            ? const CircularProgressIndicator(color: AppColors.navy)
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.save, color: AppColors.navy),
                  const SizedBox(width: 10),
                  Text(
                    _isEditing ? 'حفظ التعديلات' : 'إضافة المنتج',
                    style: TextStyle(
                      color: AppColors.navy,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

Future<void> _saveProduct() async {
    if (!_formKey.currentState!.validate()) {
      // فتح تلقائي لقسم خطأ التحقق: حقول التحقق (الاسم والمجموعة)
      // في قسم البيانات الأساسية — افتحه ليرى المستخدم الخطأ
      if (_openSection != 0) {
        setState(() => _openSection = 0);
      }
      return;
    }

    setState(() => _isLoading = true);

    try {
      final perm = PermissionService();
      final clientTime = DateTime.now().toIso8601String();

      // ============================================
      // الحالة 1: Factory - تسعير فقط (تكلفة)
      // ============================================
      if (perm.isFactory && _isEditing) {
        final res = await http.put(
          Uri.parse('$baseUrl/api/pricing/products/${widget.productId}/cost'),
          headers: {...SessionService.instance.authHeaders, 'Content-Type': 'application/json'},
          body: jsonEncode({
            'purchasePrice': double.tryParse(_purchasePriceController.text) ?? 0,
            'purchasePriceElite': double.tryParse(_purchasePriceEliteController.text) ?? 0,
            'changedBy': widget.username,
            'clientTime': clientTime,
          }),
        );

        final result = jsonDecode(res.body);
        if (result['success'] == true) {
          // ورقة التكلفة إن عُدّلت تُحفظ أيضًا في مسار المصنع
          final sheetOk = await _saveCostSheetIfNeeded(widget.productId!);
          if (!sheetOk) {
            _showError('تم حفظ التكلفة لكن فشل حفظ ورقة التكلفة');
            setState(() => _isLoading = false);
            return;
          }
          _showSuccess('تم التسعير بنجاح');
          Navigator.pop(context, true);
        } else {
          _showError(result['message'] ?? 'فشل التسعير');
        }
        setState(() => _isLoading = false);
        return;
      }

      // ============================================
      // الحالة 2: Admin/AccountManager - تعديل سعر بيع
      // ============================================
      // (لو عدّل سعر البيع بس، نستخدم API تعديل السعر)
      // (لكن لو بيعدل بيانات المنتج كلها، نستخدم API التعديل العادي)

      // ============================================
      // الحالة 3: العادية - إضافة أو تعديل منتج
      // ============================================

      // حارس اكتمال متغيرات القطع — مرآة تحقق بلازور قبل الحفظ
      // (ProductForm :6009 وقاعدة تبويب المكونات): لا حفظ قبل
      // إكمال كل متغير كتالوج على كل قطعة، و«لا يوجد» إجابة
      // مقبولة، والمقاسات اختيارية. بلا قطع وبلا منتج مرتبط
      // يُرفض الحفظ أصلًا ما دامت متغيرات الكتالوج موجودة.
      if (_specQuestions.any(SpecRules.isCatalogVariable)) {
        final pieces =
            components.where((c) => c['kind'] == 'Piece').toList();
        final hasLinked = components.any((c) =>
            c['kind'] == 'Product' && c['linkedProductId'] != null);
        String? specError;
        if (pieces.isEmpty && !hasLinked) {
          specError =
              'أضف القطعة وأكمل كل متغيراتها قبل الحفظ. لو المنتج قطعة واحدة، سجّلها كمكون. «لا يوجد» إجابة مقبولة.';
        } else {
          for (final piece in pieces) {
            final missing =
                SpecRules.missingNames(_specQuestions, _specDraftsOf(piece));
            if (missing.isNotEmpty) {
              final rawName = (piece['name']?.toString() ?? '').trim();
              final name = rawName.isEmpty ? 'بدون اسم' : rawName;
              specError =
                  SpecRules.missingMessage('القطعة $name', missing);
              piece['specOpen'] = true;
              break;
            }
          }
        }
        if (specError != null) {
          setState(() {
            _openSection = 2;
            _isLoading = false;
          });
          _showError(specError);
          return;
        }
      }

      final productData = {
        'productName': _nameController.text,
        'productDescription': _descriptionController.text,
        'manufacturingDescription': _manufacturingDescController.text,
        'productGroupId': selectedGroupId,
        'customerId': selectedCustomerId,
        'purchasePrice': double.tryParse(_purchasePriceController.text) ?? 0,
        'suggestedSalePrice': double.tryParse(_salePriceController.text) ?? 0,
        'purchasePriceCClass': double.tryParse(_purchasePriceCClassController.text) ?? 0,
        'suggestedSalePriceCClass': double.tryParse(_salePriceCClassController.text) ?? 0,
        'purchasePriceElite': double.tryParse(_purchasePriceEliteController.text) ?? 0,
        'suggestedSalePriceElite': double.tryParse(_salePriceEliteController.text) ?? 0,
        'pricingType': selectedPricingType,
        'qty': int.tryParse(_qtyController.text) ?? 1,
        'period': int.tryParse(_periodController.text) ?? 0,
        'isWebsite': _isWebsite,
        'createdBy': widget.username,
        'clientTime': clientTime,
      };

      http.Response res;

      if (_isEditing) {
        res = await http.put(
          Uri.parse('$baseUrl/api/products/${widget.productId}'),
          headers: {...SessionService.instance.authHeaders, 'Content-Type': 'application/json'},
          body: jsonEncode(productData),
        );
      } else {
        res = await http.post(
          Uri.parse('$baseUrl/api/products'),
          headers: {...SessionService.instance.authHeaders, 'Content-Type': 'application/json'},
          body: jsonEncode(productData),
        );
      }

      final result = jsonDecode(res.body);

      if (result['success'] == true) {
        final productId = _isEditing ? widget.productId : result['productId'];

        // حفظ ورقة تكلفة المصنع إن عُدّلت — فشلها خطأ صريح دون
        // إلغاء حفظ المنتج نفسه (نمط معالجة فشل رفع PDF نفسه)
        final sheetOk = await _saveCostSheetIfNeeded(productId as int);
        if (!sheetOk) {
          _showError('تم حفظ المنتج لكن فشل حفظ ورقة التكلفة');
          return;
        }

        // حفظ المكونات — بالشكل الكامل (النوع والربط والملحوظة)،
        // ويُحفَظ دائمًا في وضع التعديل حتى تُمسح القائمة الفارغة.
        // الحفظ يحافظ على معرّفات المكونات، ثم تُرفع صور المكونات
        // المرحّلة بمعرّفاتها النهائية؛ فشل أي صورة خطأ صريح.
        if (components.isNotEmpty || _isEditing) {
          final compRes = await http.post(
            Uri.parse('$baseUrl/api/products/$productId/components'),
            headers: {...SessionService.instance.authHeaders, 'Content-Type': 'application/json'},
            body: jsonEncode({
              'components': components.map((c) => <String, dynamic>{
                'componentId': c['id'],
                'componentName': c['name'],
                'quantity': c['qty'],
                'componentKind': c['kind'],
                'linkedProductId': c['linkedProductId'],
                'specNote': c['note'],
              }).toList(),
              'createdBy': widget.username,
            }),
          );
          if (compRes.statusCode != 200) {
            _showError('تم حفظ المنتج لكن فشل حفظ المكونات');
            return;
          }
          final compBody = jsonDecode(compRes.body);
          final savedList = (compBody is Map && compBody['components'] is List)
              ? (compBody['components'] as List)
              : const [];
          // ربط المعرّفات النهائية بترتيب الإرسال نفسه ورفع الصور المرحّلة
          for (var i = 0; i < components.length && i < savedList.length; i++) {
            final savedComp = Map<String, dynamic>.from(savedList[i] as Map);
            final savedId = savedComp['componentId'];
            components[i]['id'] = savedId;
            final staged =
                (components[i]['stagedImages'] as List?) ?? const [];
            for (final stagedImg in staged) {
              final imgMap = Map<String, dynamic>.from(stagedImg as Map);
              final filePath = imgMap['path'] as String?;
              if (savedId == null ||
                  filePath == null ||
                  !File(filePath).existsSync()) {
                continue;
              }
              final request = http.MultipartRequest(
                'POST',
                Uri.parse(
                    '$baseUrl/api/products/$productId/components/$savedId/images'),
              );
              if (SessionService.instance.hasToken) {
                request.headers['Authorization'] =
                    'Bearer ${SessionService.instance.accessToken}';
              }
              request.fields['kind'] = imgMap['kind']?.toString() ?? 'Final';
              request.files.add(
                  await http.MultipartFile.fromPath('image', filePath));
              final streamed = await request.send();
              final imgResponse = await http.Response.fromStream(streamed);
              if (imgResponse.statusCode != 200) {
                _showError('تم حفظ المنتج لكن فشل رفع إحدى صور المكونات');
                return;
              }
            }
            // متغيرات القطعة (Spec) بعد أخذ معرّفها النهائي:
            // الإجابات أولًا (بحارس اكتمال الخادم نفسه)، ثم صور
            // المتغيرات المرحّلة — فشل أيهما خطأ صريح برسالة الخادم
            if (components[i]['kind'] == 'Piece' && savedId != null) {
              final savedComponentId = (savedId as num).toInt();
              final drafts = _specDraftsOf(components[i]);
              final answersToSave =
                  drafts.values.where((d) => d.hasValue).toList();
              if (_specQuestions.isNotEmpty || answersToSave.isNotEmpty) {
                final specResult = await _extrasService.saveSpecAnswers(
                    'Component', savedComponentId, answersToSave);
                if (!specResult.success) {
                  _showError(specResult.message.isNotEmpty
                      ? specResult.message
                      : 'تم حفظ المنتج لكن فشل حفظ متغيرات القطع');
                  return;
                }
              }
              final stagedSpec = (components[i]['specStagedImages']
                      as Map<int, List<String>>?) ??
                  const <int, List<String>>{};
              for (final entry in stagedSpec.entries) {
                for (final path in entry.value) {
                  if (!File(path).existsSync()) continue;
                  final up =
                      await _extrasService.uploadSpecVariableImage(
                          'Component', savedComponentId, entry.key, path);
                  if (!up.success) {
                    _showError('تم حفظ المنتج لكن فشل رفع إحدى صور المتغيرات');
                    return;
                  }
                }
              }
              components[i]['specStagedImages'] = <int, List<String>>{};
            }
          }
        }

        // رفع الصور الجديدة (multipart — زي بلازور: ملف على القرص)
        for (final img in newImages) {
          final filePath = img['path'] as String?;
          if (filePath != null && File(filePath).existsSync()) {
            // رفع كملف (multipart)
            final request = http.MultipartRequest(
              'POST',
              Uri.parse('$baseUrl/api/products/$productId/images'),
            );
            if (SessionService.instance.hasToken) {
              request.headers['Authorization'] =
                  'Bearer ${SessionService.instance.accessToken}';
            }
            request.files.add(await http.MultipartFile.fromPath(
              'image',
              filePath,
            ));
            request.fields['imageNote'] = img['note'] ?? '';
            final streamed = await request.send();
            final response = await http.Response.fromStream(streamed);
            if (response.statusCode != 200) {
              print('فشل رفع الصورة: ${response.body}');
            }
          } else {
            // fallback للـ base64 (لو المسار مش متاح)
            await http.post(
              Uri.parse('$baseUrl/api/products/$productId/images'),
              headers: {...SessionService.instance.authHeaders, 'Content-Type': 'application/json'},
              body: jsonEncode({
                'imageBase64': img['base64'],
                'imageNote': img['note'],
              }),
            );
          }
        }

        // رفع PDF لو موجود — تُفحص الاستجابة فعليًا: فشل الرفع خطأ صريح
        // ولا يُعلن نجاح الحفظ وكأن الملف حُفظ (POST /api/products/:id/pdf)
        if (_pdfBase64 != null) {
          final pdfResponse = await http.post(
            Uri.parse('$baseUrl/api/products/$productId/pdf'),
            headers: {...SessionService.instance.authHeaders, 'Content-Type': 'application/json'},
            body: jsonEncode({
              'pdfBase64': _pdfBase64,
            }),
          );
          bool pdfOk = pdfResponse.statusCode >= 200 && pdfResponse.statusCode < 300;
          String pdfMessage = 'فشل رفع ملف PDF (${pdfResponse.statusCode})';
          try {
            final pdfBody = jsonDecode(pdfResponse.body);
            if (pdfBody is Map) {
              if (pdfBody['success'] == false) pdfOk = false;
              if (pdfBody['message'] != null) pdfMessage = pdfBody['message'].toString();
            }
          } catch (_) {}
          if (!pdfOk) {
            _showError('تم حفظ المنتج لكن $pdfMessage');
            return;
          }
        }

        _showSuccess(_isEditing ? 'تم تعديل المنتج بنجاح' : 'تم إضافة المنتج بنجاح');
        Navigator.pop(context, true);
      } else {
        _showError(result['message'] ?? 'حدث خطأ');
      }
    } catch (e) {
      print('Error saving product: $e');
      _showError('فشل في حفظ المنتج');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(width: 10),
            Text(message, style: TextStyle()),
          ],
        ),
        backgroundColor: AppColors.success,
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error, color: Colors.white),
            const SizedBox(width: 10),
            Text(message, style: TextStyle()),
          ],
        ),
        backgroundColor: AppColors.error,
      ),
    );
  }
}

/// حالة ورقة تكلفة باقة واحدة: بنود مباشرة + تغليف + نقل داخلي
/// + توصيل — بنفس مكونات ورقة بلازور لكل باقة.
class _CostSheetTierState {
  final List<_CostSheetLineState> lines = <_CostSheetLineState>[];
  final TextEditingController packagingController = TextEditingController();
  final TextEditingController internalController = TextEditingController();
  final TextEditingController deliveryController = TextEditingController();

  void dispose() {
    for (final line in lines) {
      line.dispose();
    }
    packagingController.dispose();
    internalController.dispose();
    deliveryController.dispose();
  }
}

/// سطر واحد في ورقة التكلفة: اسم وبيان وملاحظات ومبلغ.
class _CostSheetLineState {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController statementController = TextEditingController();
  final TextEditingController notesController = TextEditingController();
  final TextEditingController amountController = TextEditingController();

  void dispose() {
    nameController.dispose();
    statementController.dispose();
    notesController.dispose();
    amountController.dispose();
  }
}