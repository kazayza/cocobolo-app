import 'dart:convert';
import 'package:http/http.dart' as http;
import '../constants.dart';
import '../core/auth/session_service.dart';

/// نموذج بديل مصنع — مرآة ProductFactoryAlternative في بلازور
class FactoryAlternative {
  final int alternativeId;
  final int productId;
  final String alternativeName;
  final String? specificationSummary;
  final String? manufacturingDescription;
  final int? period;
  final double? purchasePriceCClass;
  final double? purchasePricePremium;
  final double? purchasePriceElite;
  final double? suggestedSalePriceCClass;
  final double? suggestedSalePricePremium;
  final double? suggestedSalePriceElite;
  final String status; // Proposed | Approved | Rejected
  final bool isPrimary;
  final String? createdBy;
  final String? reviewedBy;
  final List<FactoryAlternativeImage> images;

  const FactoryAlternative({
    required this.alternativeId,
    required this.productId,
    required this.alternativeName,
    this.specificationSummary,
    this.manufacturingDescription,
    this.period,
    this.purchasePriceCClass,
    this.purchasePricePremium,
    this.purchasePriceElite,
    this.suggestedSalePriceCClass,
    this.suggestedSalePricePremium,
    this.suggestedSalePriceElite,
    required this.status,
    required this.isPrimary,
    this.createdBy,
    this.reviewedBy,
    this.images = const [],
  });

  bool get isApproved => status == 'Approved';
  bool get isRejected => status == 'Rejected';

  String get statusLabel {
    switch (status) {
      case 'Approved':
        return 'معتمد';
      case 'Rejected':
        return 'مرفوض';
      default:
        return 'مقترح';
    }
  }

  static double? _num(dynamic v) =>
      v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));

  factory FactoryAlternative.fromJson(Map<String, dynamic> j) {
    return FactoryAlternative(
      alternativeId: (j['alternativeId'] as num).toInt(),
      productId: (j['productId'] as num).toInt(),
      alternativeName: j['alternativeName']?.toString() ?? '',
      specificationSummary: j['specificationSummary']?.toString(),
      manufacturingDescription: j['manufacturingDescription']?.toString(),
      period: (j['period'] as num?)?.toInt(),
      purchasePriceCClass: _num(j['purchasePriceCClass']),
      purchasePricePremium: _num(j['purchasePricePremium']),
      purchasePriceElite: _num(j['purchasePriceElite']),
      suggestedSalePriceCClass: _num(j['suggestedSalePriceCClass']),
      suggestedSalePricePremium: _num(j['suggestedSalePricePremium']),
      suggestedSalePriceElite: _num(j['suggestedSalePriceElite']),
      status: j['status']?.toString() ?? 'Proposed',
      isPrimary: j['isPrimary'] == true,
      createdBy: j['createdBy']?.toString(),
      reviewedBy: j['reviewedBy']?.toString(),
      images: ((j['images'] as List?) ?? const [])
          .map((e) => FactoryAlternativeImage.fromJson(
              Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}

class FactoryAlternativeImage {
  final int alternativeImageId;
  final String imagePath;
  final String? caption;
  final bool isPrimary;

  const FactoryAlternativeImage({
    required this.alternativeImageId,
    required this.imagePath,
    this.caption,
    required this.isPrimary,
  });

  String get fullUrl => imagePath.startsWith('http')
      ? imagePath
      : '$baseUrl/${imagePath.replaceAll('\\', '/')}';

  factory FactoryAlternativeImage.fromJson(Map<String, dynamic> j) {
    return FactoryAlternativeImage(
      alternativeImageId: (j['alternativeImageId'] as num).toInt(),
      imagePath: j['imagePath']?.toString() ?? '',
      caption: j['caption']?.toString(),
      isPrimary: j['isPrimary'] == true,
    );
  }
}

/// انتقال حالة تسعير متاح — مرآة ProductPricingTransitions في بلازور
class PricingTransition {
  final int transitionId;
  final int fromStatusId;
  final int toStatusId;
  final String toStatusName;
  final String toStatusLabel;
  final String? actionLabel;
  final bool requiresApproval;

  const PricingTransition({
    required this.transitionId,
    required this.fromStatusId,
    required this.toStatusId,
    required this.toStatusName,
    required this.toStatusLabel,
    this.actionLabel,
    required this.requiresApproval,
  });

  String get label => actionLabel ?? toStatusLabel;

  factory PricingTransition.fromJson(Map<String, dynamic> j) {
    return PricingTransition(
      transitionId: (j['transitionId'] as num).toInt(),
      fromStatusId: (j['fromStatusId'] as num).toInt(),
      toStatusId: (j['toStatusId'] as num).toInt(),
      toStatusName: j['toStatusName']?.toString() ?? '',
      toStatusLabel: j['toStatusLabel']?.toString() ?? '',
      actionLabel: j['actionLabel']?.toString(),
      requiresApproval: j['requiresApproval'] == true,
    );
  }
}

/// صف في سجل تغييرات التسعير (حوار بلازور)
class PriceChangeLogEntry {
  final String priceType;
  final String priceTypeLabel;
  final double oldPrice;
  final double newPrice;
  final String? changedBy;
  final String? changedAt;
  final String? changeReason;

  const PriceChangeLogEntry({
    required this.priceType,
    required this.priceTypeLabel,
    required this.oldPrice,
    required this.newPrice,
    this.changedBy,
    this.changedAt,
    this.changeReason,
  });

  factory PriceChangeLogEntry.fromJson(Map<String, dynamic> j) {
    double n(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
    return PriceChangeLogEntry(
      priceType: j['priceType']?.toString() ?? '',
      priceTypeLabel: j['priceTypeLabel']?.toString() ?? '',
      oldPrice: n(j['oldPrice']),
      newPrice: n(j['newPrice']),
      changedBy: j['changedBy']?.toString(),
      changedAt: j['changedAt']?.toString(),
      changeReason: j['changeReason']?.toString(),
    );
  }
}

/// نتيجة عملية على الخادم مع رسالتها
class ExtrasResult {
  final bool success;
  final String message;
  const ExtrasResult(this.success, this.message);
}

/// نتيجة إنشاء بديل مع معرّفه الجديد (لحفظ متغيراته فور إنشائه)
class AlternativeSaveResult extends ExtrasResult {
  final int? alternativeId;
  const AlternativeSaveResult(super.success, super.message, this.alternativeId);
}

// ═══════════════════════════════════════════════════════════════
// متغيرات المواصفات (Spec) — مرآة DTOs و SpecVariableRules في
// بلازور: أسئلة قياسية (قوائم/أرقام/نصوص)، وإجابة لكل سؤال تحمل
// اختيارًا أو رقمًا أو نصًا، وصور لكل متغير. «لا يوجد» إجابة
// مقبولة مخزّنة كنص بلا اختيار — كما يكتبها بلازور حرفيًا.
// ═══════════════════════════════════════════════════════════════

class SpecOption {
  final int optionId;
  final int listId;
  final String optionNameAr;
  final bool isActive;

  const SpecOption({
    required this.optionId,
    required this.listId,
    required this.optionNameAr,
    required this.isActive,
  });

  factory SpecOption.fromJson(Map<String, dynamic> j) {
    return SpecOption(
      optionId: (j['optionId'] as num).toInt(),
      listId: (j['listId'] as num).toInt(),
      optionNameAr: j['optionNameAr']?.toString() ?? '',
      isActive: j['isActive'] == true,
    );
  }
}

class SpecQuestion {
  final int questionId;
  final int productGroupId;
  final String questionNameAr;
  final String dataType; // Number | Choice | Text
  final int? listId;
  final String? listNameAr;
  final String? listCode;
  final String? unitName;
  final bool isRequired;
  final int sortOrder;
  final List<SpecOption> options;
  final List<String> suggestions;

  const SpecQuestion({
    required this.questionId,
    required this.productGroupId,
    required this.questionNameAr,
    required this.dataType,
    this.listId,
    this.listNameAr,
    this.listCode,
    this.unitName,
    required this.isRequired,
    required this.sortOrder,
    this.options = const [],
    this.suggestions = const [],
  });

  bool get isNumber => dataType == 'Number';
  bool get isChoice => dataType == 'Choice';

  String get displayName {
    final name = questionNameAr.trim();
    if (name.isNotEmpty) return name;
    final list = (listNameAr ?? '').trim();
    return list.isNotEmpty ? list : 'متغير';
  }

  factory SpecQuestion.fromJson(Map<String, dynamic> j) {
    return SpecQuestion(
      questionId: (j['questionId'] as num).toInt(),
      productGroupId: (j['productGroupId'] as num?)?.toInt() ?? 0,
      questionNameAr: j['questionNameAr']?.toString() ?? '',
      dataType: j['dataType']?.toString() ?? 'Text',
      listId: (j['listId'] as num?)?.toInt(),
      listNameAr: j['listNameAr']?.toString(),
      listCode: j['listCode']?.toString(),
      unitName: j['unitName']?.toString(),
      isRequired: j['isRequired'] == true,
      sortOrder: (j['sortOrder'] as num?)?.toInt() ?? 0,
      options: ((j['options'] as List?) ?? const [])
          .map((e) => SpecOption.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      suggestions: ((j['suggestions'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

/// مسودة إجابة سؤال — قابلة للتحرير في مكانها كقاموس Drafts في بلازور
class SpecAnswerDraft {
  final int questionId;
  int? optionId;
  double? numberValue;
  String? textValue;

  SpecAnswerDraft({
    required this.questionId,
    this.optionId,
    this.numberValue,
    this.textValue,
  });

  bool get hasValue =>
      optionId != null ||
      numberValue != null ||
      (textValue != null && textValue!.trim().isNotEmpty);

  factory SpecAnswerDraft.fromJson(Map<String, dynamic> j) {
    return SpecAnswerDraft(
      questionId: (j['questionId'] as num).toInt(),
      optionId: (j['optionId'] as num?)?.toInt(),
      numberValue: (j['numberValue'] as num?)?.toDouble(),
      textValue: j['textValue']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'questionId': questionId,
        'optionId': optionId,
        'numberValue': numberValue,
        'textValue': textValue,
      };
}

class SpecVariableImage {
  final int imageId;
  final int questionId;
  final String path;

  const SpecVariableImage({
    required this.imageId,
    required this.questionId,
    required this.path,
  });

  String get fullUrl {
    if (path.startsWith('http')) return path;
    final clean = path.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
    return '$baseUrl/$clean';
  }

  factory SpecVariableImage.fromJson(Map<String, dynamic> j) {
    return SpecVariableImage(
      imageId: (j['imageId'] as num).toInt(),
      questionId: (j['questionId'] as num).toInt(),
      path: j['path']?.toString() ?? '',
    );
  }
}

/// قواعد المتغيرات — مرآة SpecVariableRules في بلازور حرفيًا
class SpecRules {
  static const String noneText = 'لا يوجد';

  static String _compact(String value) => value.replaceAll(RegExp(r'\s+'), '');

  static bool isNone(String? value) {
    if (value == null || value.trim().isEmpty) return false;
    return _compact(value).toLowerCase() == 'لايوجد';
  }

  static bool _isSizeCatalogName(String? name) {
    if (name == null || name.trim().isEmpty) return false;
    return const ['مقاسات', 'المقاس', 'مقاس', 'تسميةالمقاس']
        .contains(_compact(name));
  }

  /// متغير كتالوج: له قائمة وليس رقمًا وليس كتالوج مقاس — وحده
  /// المشروط إجابته على كل قطعة وبديل قبل الحفظ
  static bool isCatalogVariable(SpecQuestion q) {
    return q.listId != null &&
        !q.isNumber &&
        (q.listCode ?? '').toLowerCase() != 'bedsize' &&
        !_isSizeCatalogName(q.questionNameAr) &&
        !_isSizeCatalogName(q.listNameAr);
  }

  static const List<String> basicDimensionNames = [
    'الطول',
    'العرض',
    'الارتفاع',
    'العمق',
    'القطر',
  ];

  /// المقاسات الأساسية الخمسة (IsBasicDimension)
  static bool isBasicDimension(SpecQuestion q) {
    return q.isNumber &&
        basicDimensionNames.contains(q.questionNameAr.trim());
  }

  /// تجميع SpecFieldsEditor.GroupOf
  static String groupOf(SpecQuestion q) {
    final name = q.questionNameAr;
    if (name.contains('داخلي')) return 'المقاس الداخلي';
    if (name.contains('خارجي')) return 'المقاس الخارجي';
    if (q.isNumber &&
        const ['السمك', 'ارتفاع الجلسة', 'ارتفاع الظهر'].contains(name)) {
      return 'مقاسات إضافية';
    }
    if (q.isNumber) return 'المقاس الأساسي';
    return 'الاختيارات';
  }

  /// أسماء المتغيرات الكتالوجية الناقصة في مسودات مالك
  static List<String> missingNames(
    List<SpecQuestion> questions,
    Map<int, SpecAnswerDraft> drafts,
  ) {
    final missing = <String>[];
    for (final q in questions) {
      if (!isCatalogVariable(q)) continue;
      final answer = drafts[q.questionId];
      if (answer == null ||
          answer.textValue == null ||
          answer.textValue!.trim().isEmpty) {
        missing.add(q.displayName);
      }
    }
    return missing;
  }

  /// رسالة بلازور الحرفية (MissingMessage)
  static String missingMessage(String subject, List<String> names) {
    final core = 'نسيت إضافة متغير من المتغيرات: ${names.join('، ')}';
    return subject.trim().isEmpty ? core : '$subject. $core';
  }
}

/// خدمة إضافات المنتج: بدائل المصنع + انتقالات التسعير + سجل تغييرات
/// التسعير — نفس نمط نداءات شاشات المنتجات (http + baseUrl + الجلسة)
class ProductExtrasService {
  Map<String, String> get _headers => {
        ...SessionService.instance.authHeaders,
        'Content-Type': 'application/json',
      };

  String _message(http.Response res, String fallback) {
    try {
      final body = jsonDecode(res.body);
      if (body is Map && body['message'] != null) {
        return body['message'].toString();
      }
    } catch (_) {}
    return fallback;
  }

  // ═══════════════ بدائل المصنع ═══════════════

  Future<List<FactoryAlternative>> fetchAlternatives(int productId) async {
    final res = await http.get(
      Uri.parse('$baseUrl/api/products/$productId/alternatives'),
      headers: _headers,
    );
    if (res.statusCode != 200) return [];
    final body = jsonDecode(res.body);
    if (body is! Map || body['success'] != true) return [];
    return ((body['alternatives'] as List?) ?? const [])
        .map((e) => FactoryAlternative.fromJson(
            Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<ExtrasResult> createAlternative(
      int productId, Map<String, dynamic> data) async {
    final res = await http.post(
      Uri.parse('$baseUrl/api/products/$productId/alternatives'),
      headers: _headers,
      body: jsonEncode(data),
    );
    return ExtrasResult(
        res.statusCode == 200, _message(res, 'فشل إضافة البديل'));
  }

  Future<ExtrasResult> updateAlternative(
      int productId, int alternativeId, Map<String, dynamic> data) async {
    final res = await http.put(
      Uri.parse('$baseUrl/api/products/$productId/alternatives/$alternativeId'),
      headers: _headers,
      body: jsonEncode(data),
    );
    return ExtrasResult(
        res.statusCode == 200, _message(res, 'فشل حفظ البديل'));
  }

  Future<ExtrasResult> deleteAlternative(
      int productId, int alternativeId) async {
    final res = await http.delete(
      Uri.parse('$baseUrl/api/products/$productId/alternatives/$alternativeId'),
      headers: _headers,
    );
    return ExtrasResult(
        res.statusCode == 200, _message(res, 'فشل حذف البديل'));
  }

  Future<ExtrasResult> approveAlternative(
      int productId, int alternativeId) async {
    final res = await http.post(
      Uri.parse(
          '$baseUrl/api/products/$productId/alternatives/$alternativeId/approve'),
      headers: _headers,
    );
    return ExtrasResult(
        res.statusCode == 200, _message(res, 'فشل اعتماد البديل'));
  }

  Future<ExtrasResult> rejectAlternative(
      int productId, int alternativeId) async {
    final res = await http.post(
      Uri.parse(
          '$baseUrl/api/products/$productId/alternatives/$alternativeId/reject'),
      headers: _headers,
    );
    return ExtrasResult(
        res.statusCode == 200, _message(res, 'فشل رفض البديل'));
  }

  Future<ExtrasResult> uploadAlternativeImage(
      int productId, int alternativeId, String filePath) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse(
          '$baseUrl/api/products/$productId/alternatives/$alternativeId/images'),
    );
    if (SessionService.instance.hasToken) {
      request.headers['Authorization'] =
          'Bearer ${SessionService.instance.accessToken}';
    }
    request.files.add(await http.MultipartFile.fromPath('image', filePath));
    final streamed = await request.send();
    final res = await http.Response.fromStream(streamed);
    return ExtrasResult(
        res.statusCode == 200, _message(res, 'فشل رفع صورة البديل'));
  }

  Future<ExtrasResult> deleteAlternativeImage(
      int productId, int alternativeId, int imageId) async {
    final res = await http.delete(
      Uri.parse(
          '$baseUrl/api/products/$productId/alternatives/$alternativeId/images/$imageId'),
      headers: _headers,
    );
    return ExtrasResult(
        res.statusCode == 200, _message(res, 'فشل حذف صورة البديل'));
  }

  // ═══════════════ انتقالات حالة التسعير ═══════════════

  Future<List<PricingTransition>> fetchTransitions(int productId) async {
    final res = await http.get(
      Uri.parse('$baseUrl/api/products/$productId/pricing-transitions'),
      headers: _headers,
    );
    if (res.statusCode != 200) return [];
    final body = jsonDecode(res.body);
    if (body is! Map || body['success'] != true) return [];
    return ((body['transitions'] as List?) ?? const [])
        .map((e) => PricingTransition.fromJson(
            Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<ExtrasResult> executeTransition(
      int productId, int transitionId) async {
    final res = await http.post(
      Uri.parse('$baseUrl/api/products/$productId/pricing-transitions'),
      headers: _headers,
      body: jsonEncode({'transitionId': transitionId}),
    );
    return ExtrasResult(
        res.statusCode == 200, _message(res, 'فشل تنفيذ الإجراء'));
  }

  // ═══════════════ سجل تغييرات التسعير ═══════════════

  Future<List<PriceChangeLogEntry>> fetchPriceChangeLog(int productId) async {
    final res = await http.get(
      Uri.parse('$baseUrl/api/products/$productId/price-change-log'),
      headers: _headers,
    );
    if (res.statusCode != 200) return [];
    final body = jsonDecode(res.body);
    if (body is! Map || body['success'] != true) return [];
    return ((body['entries'] as List?) ?? const [])
        .map((e) => PriceChangeLogEntry.fromJson(
            Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// إنشاء بديل مع إرجاع معرّفه — لحفظ متغيراته فور الإنشاء
  Future<AlternativeSaveResult> createAlternativeWithId(
      int productId, Map<String, dynamic> data) async {
    final res = await http.post(
      Uri.parse('$baseUrl/api/products/$productId/alternatives'),
      headers: _headers,
      body: jsonEncode(data),
    );
    int? id;
    try {
      final body = jsonDecode(res.body);
      if (body is Map && body['alternative'] is Map) {
        id = (body['alternative']['alternativeId'] as num?)?.toInt();
      }
    } catch (_) {}
    return AlternativeSaveResult(
      res.statusCode == 200,
      _message(res, 'فشل إضافة البديل'),
      id,
    );
  }

  // ═══════════════ متغيرات المواصفات (Spec) ═══════════════

  Future<List<SpecQuestion>> fetchSpecQuestions() async {
    final res = await http.get(
      Uri.parse('$baseUrl/api/products/spec-questions'),
      headers: _headers,
    );
    if (res.statusCode != 200) return [];
    final body = jsonDecode(res.body);
    if (body is! Map || body['success'] != true) return [];
    return ((body['questions'] as List?) ?? const [])
        .map((e) =>
            SpecQuestion.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<Map<int, SpecAnswerDraft>> fetchSpecAnswers(
      String ownerType, int ownerId) async {
    final res = await http.get(
      Uri.parse(
          '$baseUrl/api/products/spec-answers?ownerType=$ownerType&ownerId=$ownerId'),
      headers: _headers,
    );
    if (res.statusCode != 200) return {};
    final body = jsonDecode(res.body);
    if (body is! Map || body['success'] != true) return {};
    final drafts = <int, SpecAnswerDraft>{};
    for (final e in (body['answers'] as List?) ?? const []) {
      final draft =
          SpecAnswerDraft.fromJson(Map<String, dynamic>.from(e as Map));
      drafts[draft.questionId] = draft;
    }
    return drafts;
  }

  /// حفظ إجابات مالك — الخادم يفرض حارس اكتمال بلازور للقطع
  /// والبدائل ويعيد رسالته الحرفية عند النقص
  Future<ExtrasResult> saveSpecAnswers(
    String ownerType,
    int ownerId,
    List<SpecAnswerDraft> answers,
  ) async {
    final res = await http.put(
      Uri.parse('$baseUrl/api/products/spec-answers'),
      headers: _headers,
      body: jsonEncode({
        'ownerType': ownerType,
        'ownerId': ownerId,
        'answers': answers.map((a) => a.toJson()).toList(),
      }),
    );
    return ExtrasResult(
        res.statusCode == 200, _message(res, 'فشل حفظ المتغيرات'));
  }

  Future<List<SpecVariableImage>> fetchSpecVariableImages(
      String ownerType, int ownerId) async {
    final res = await http.get(
      Uri.parse(
          '$baseUrl/api/products/spec-variable-images?ownerType=$ownerType&ownerId=$ownerId'),
      headers: _headers,
    );
    if (res.statusCode != 200) return [];
    final body = jsonDecode(res.body);
    if (body is! Map || body['success'] != true) return [];
    return ((body['images'] as List?) ?? const [])
        .map((e) => SpecVariableImage.fromJson(
            Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<ExtrasResult> uploadSpecVariableImage(
    String ownerType,
    int ownerId,
    int questionId,
    String filePath,
  ) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/products/spec-variable-images'),
    );
    if (SessionService.instance.hasToken) {
      request.headers['Authorization'] =
          'Bearer ${SessionService.instance.accessToken}';
    }
    request.fields['ownerType'] = ownerType;
    request.fields['ownerId'] = ownerId.toString();
    request.fields['questionId'] = questionId.toString();
    request.files.add(await http.MultipartFile.fromPath('image', filePath));
    final streamed = await request.send();
    final res = await http.Response.fromStream(streamed);
    return ExtrasResult(
        res.statusCode == 200, _message(res, 'فشل رفع صورة المتغير'));
  }

  Future<ExtrasResult> deleteSpecVariableImage(
      String ownerType, int ownerId, int imageId) async {
    final res = await http.delete(
      Uri.parse(
          '$baseUrl/api/products/spec-variable-images/$imageId?ownerType=$ownerType&ownerId=$ownerId'),
      headers: _headers,
    );
    return ExtrasResult(
        res.statusCode == 200, _message(res, 'فشل حذف صورة المتغير'));
  }

  /// سجل أحداث المنتج (Audit) — مصدر الـ API القائم لتدقيق المنتجات
  Future<List<Map<String, dynamic>>> fetchAuditLog(int productId) async {
    final res = await http.get(
      Uri.parse('$baseUrl/api/products/$productId/audit-log'),
      headers: _headers,
    );
    if (res.statusCode != 200) return [];
    final body = jsonDecode(res.body);
    if (body is! Map || body['success'] != true) return [];
    return ((body['entries'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }
}
