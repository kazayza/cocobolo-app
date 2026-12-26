import 'dart:convert';

import 'package:http/http.dart' as http;

import '../constants.dart';
import '../core/auth/session_service.dart';
import '../core/network/api_client.dart';

/// خدمة الجوب أوردر وتسعير المصنع ثلاثي الباقات — /api/job-spec.
/// البطاقات بلا أي أسعار لأي دور، وشاشة التسعير تحمل التكلفة
/// وحدها (لا سعر بيع أبدًا) لأدوار رؤية التكلفة. الأخطاء برسالة
/// الخادم العربية كما هي عبر [ApiClient.decode].
class JobSpecService {
  final ApiClient _api = ApiClient.instance;

  static const String _base = '/api/job-spec';

  Map<String, dynamic> _map(dynamic data, String what) {
    if (data is Map && data['data'] is Map) {
      return Map<String, dynamic>.from(data['data'] as Map);
    }
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String && data.trim().isNotEmpty) {
      return {'message': data.trim()};
    }
    throw ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة من الخادم عند جلب $what',
    );
  }

  Future<void> _invalidate() => _api.invalidateCache(_base);

  /// بحث العملاء — GET /customers?search= (اسم أو هاتف، حد 30).
  Future<Map<String, dynamic>> searchCustomers({String? search}) async {
    final res = await _api.get(
      '$_base/customers',
      query: {'search': search},
      forceRefresh: true,
    );
    return _map(_api.decode(res), 'عملاء الجوب أوردر');
  }

  /// ملف عميل — GET /customers/:partyId: بطاقات منتجاته كاملة
  /// (مواصفات وقطع وبدائل وفواتير واستفسارات) بلا أسعار.
  Future<Map<String, dynamic>> getPartyFile(int partyId) async {
    final res = await _api.get('$_base/customers/$partyId', forceRefresh: true);
    return _map(_api.decode(res), 'ملف الجوب أوردر');
  }

  /// ملف منتج — GET /products/:productId (يفتح ملف عميله إن وجد).
  Future<Map<String, dynamic>> getProductFile(int productId) async {
    final res =
        await _api.get('$_base/products/$productId', forceRefresh: true);
    return _map(_api.decode(res), 'منتج الجوب أوردر');
  }

  /// شاشة تسعير الثلاث باقات — GET /products/:id/pricing:
  /// الشيتات والمدمج «المنتج بالكامل» والتكاليف المحفوظة.
  Future<Map<String, dynamic>> getPricing(int productId) async {
    final res = await _api.get(
      '$_base/products/$productId/pricing',
      forceRefresh: true,
    );
    return _map(_api.decode(res), 'تسعير الجوب أوردر');
  }

  /// حفظ التسعير — PUT /products/:id/pricing (شيتات + مكونات +
  /// مدة + ملاحظة تصنيع). البيع يُحسب في الخادم من نسب الربح.
  Future<Map<String, dynamic>> savePricing(
    int productId, {
    required Map<String, dynamic> sheets,
    required Map<String, dynamic> parts,
    required int period,
    String? manufacturing,
  }) async {
    final res = await _api.put(
      '$_base/products/$productId/pricing',
      body: {
        'sheets': sheets,
        'parts': parts,
        'period': period,
        if (manufacturing != null && manufacturing.trim().isNotEmpty)
          'manufacturing': manufacturing.trim(),
      },
    );
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'حفظ التسعير');
    await _invalidate();
    return data;
  }

  /// «التكلفة كما هي» — POST /products/:id/pricing/keep-cost.
  Future<Map<String, dynamic>> keepCost(int productId) async {
    final res = await _api.post('$_base/products/$productId/pricing/keep-cost');
    final data = _map(
        _api.decode(res, allowEmpty: true) ?? const {}, 'اعتماد التكلفة');
    await _invalidate();
    return data;
  }

  /// «لا يمكن التسعير» — POST /products/:id/pricing/no-price.
  Future<Map<String, dynamic>> noPrice(int productId, String reason) async {
    final res = await _api.post(
      '$_base/products/$productId/pricing/no-price',
      body: {'reason': reason},
    );
    final data = _map(
        _api.decode(res, allowEmpty: true) ?? const {}, 'الامتناع عن التسعير');
    await _invalidate();
    return data;
  }

  /// استفسار — POST /products/:id/inquiries (الجهة بالأدوار).
  Future<Map<String, dynamic>> addInquiry(
    int productId, {
    required bool fromFactory,
    required String text,
    String target = 'المنتج كله',
  }) async {
    final res = await _api.post(
      '$_base/products/$productId/inquiries',
      body: {'target': target, 'fromFactory': fromFactory, 'text': text},
    );
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'الاستفسار');
    await _invalidate();
    return data;
  }

  /// طلب تعديل من المبيعات — POST /products/:id/change-request.
  Future<Map<String, dynamic>> requestChange(
    int productId,
    String text,
  ) async {
    final res = await _api.post(
      '$_base/products/$productId/change-request',
      body: {'text': text},
    );
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'طلب التعديل');
    await _invalidate();
    return data;
  }

  /// اقتراح بديل — POST multipart /products/:id/alternatives:
  /// الاسم والمواصفات وشيت الثلاث باقات والمدة وملاحظة التصنيع
  /// ومتغيرات البديل وحتى 6 صور.
  Future<Map<String, dynamic>> proposeAlternative(
    int productId, {
    required String alternativeName,
    String? specificationSummary,
    String? manufacturingDescription,
    required int period,
    required Map<String, dynamic> sheets,
    required List<Map<String, dynamic>> specAnswers,
    List<String> imagePaths = const [],
  }) async {
    final request = http.MultipartRequest(
      'POST',
      _api.uri('$_base/products/$productId/alternatives'),
    );
    final token = SessionService.instance.accessToken;
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    request.fields['alternativeName'] = alternativeName;
    if (specificationSummary != null && specificationSummary.trim().isNotEmpty) {
      request.fields['specificationSummary'] = specificationSummary.trim();
    }
    if (manufacturingDescription != null &&
        manufacturingDescription.trim().isNotEmpty) {
      request.fields['manufacturingDescription'] =
          manufacturingDescription.trim();
    }
    request.fields['period'] = period.toString();
    request.fields['sheets'] = jsonEncode(sheets);
    request.fields['specAnswers'] = jsonEncode(specAnswers);
    for (final path in imagePaths.take(6)) {
      request.files.add(await http.MultipartFile.fromPath('images', path));
    }
    final streamed =
        await request.send().timeout(const Duration(seconds: 60));
    final res = await http.Response.fromStream(streamed);
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'اقتراح البديل');
    await _invalidate();
    return data;
  }

  /// اعتماد البديل من المبيعات —
  /// POST /products/:id/alternatives/:alternativeId/approve.
  Future<Map<String, dynamic>> approveAlternative(
    int productId,
    int alternativeId,
  ) async {
    final res = await _api.post(
      '$_base/products/$productId/alternatives/$alternativeId/approve',
    );
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'اعتماد البديل');
    await _invalidate();
    return data;
  }

  /// رابط صورة كامل: الخادم قد يرسل مسارًا نسبيًا أو رابطًا تامًا.
  static String imageUrl(dynamic url) {
    final raw = (url ?? '').toString().trim();
    if (raw.isEmpty) return '';
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    return raw.startsWith('/') ? '$baseUrl$raw' : '$baseUrl/$raw';
  }

  /// ترويسات جلب بايتات الصورة (المسار محمي بالجلسة).
  static Map<String, String> get imageHeaders {
    final token = SessionService.instance.accessToken;
    return {
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }
}
