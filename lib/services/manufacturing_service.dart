import 'dart:io';

import 'package:http/http.dart' as http;

import '../constants.dart';
import '../core/auth/session_service.dart';
import '../core/network/api_client.dart';

/// خدمة التصنيع — /api/manufacturing.
/// العقد ثابت كما اتُّفق عليه مع الـAPI: خطط الإنتاج والصيانة
/// وتفاصيلها (مراحل واجتماع وعينة وتسليم للإنتاج، ومراحل فقط
/// للصيانة بلا فاتورة ولا أمر تنفيذ وهمي)، متابعة المراحل، خطة
/// الأقسام، بدء المرحلة وإنهاؤها وإبلاغ تعذرها واعتمادها، صور
/// المرحلة، طلبات تغيير التاريخ، وخامات المرحلة المتوقعة.
/// العدّادات الموحدة تأتي من الخادم مع القوائم (counters).
/// لا أسعار ولا تكاليف في أي استجابة هنا إطلاقًا.
/// الأخطاء: [ApiClient.decode] يرمي [ApiException] برسالة الخادم
/// العربية كما هي، ولا ابتلاع صامت هنا إطلاقًا. بعد كل كتابة
/// يُبطَل كاش نطاق التصنيع حتى لا تعرض الشاشات نسخة قديمة.
class ManufacturingService {
  final ApiClient _api = ApiClient.instance;

  static const String _base = '/api/manufacturing';

  Map<String, dynamic> _map(dynamic data, String what) {
    if (data is Map && data['data'] is Map) {
      return Map<String, dynamic>.from(data['data'] as Map);
    }
    if (data is Map) return Map<String, dynamic>.from(data);
    // ردود الإجراءات قد تكون رسالة نصية وحدها
    if (data is String && data.trim().isNotEmpty) {
      return {'message': data.trim()};
    }
    if (data is List) return <String, dynamic>{};
    throw ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة من الخادم عند جلب $what',
    );
  }

  List<Map<String, dynamic>> _rows(dynamic data, String key, String what) {
    final list = data is Map ? data[key] : (data is List ? data : null);
    if (list is! List) {
      throw ApiException(
        statusCode: 200,
        message: 'استجابة غير متوقعة من الخادم عند جلب $what',
      );
    }
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _invalidate() => _api.invalidateCache(_base);

  // ═══ خطط الإنتاج ═══

  /// قائمة الخطط — GET /plans بنطاق mine|all وبحث وحالة، مع
  /// عدّاداتها الموحدة. الصف: planId وplanKind وisMaintenance
  /// وmaintenanceId وmaintenanceNumber وexecutionOrderId
  /// وorderCode وnumber وclientName وinvoiceNumber وstatus
  /// وdeliveryDate وعدّادات المراحل (stagesCompleted للمنجزة
  /// المعتمدة بالكامل وstagesTotal وprogressPercent) والمرحلة
  /// الجارية وحالة دعوة الاجتماع إن وجدت.
  Future<Map<String, dynamic>> getPlansPage({
    String scope = 'mine',
    String? search,
    String? status,
  }) async {
    final res = await _api.get(
      '$_base/plans',
      query: {'scope': scope, 'search': search, 'status': status},
      forceRefresh: true,
    );
    return _map(_api.decode(res), 'خطط الإنتاج');
  }

  Future<List<Map<String, dynamic>>> getPlans({
    String scope = 'mine',
    String? search,
    String? status,
  }) async {
    final page = await getPlansPage(scope: scope, search: search, status: status);
    return _rows(page, 'plans', 'خطط الإنتاج');
  }


  /// حلّ رابط تحذير تأخر اعتماد مهندس التنفيذ الذي أنشأه الويب:
  /// الخادم يتحقق من بقاء اعتماد المهندس المسند وحده بعد النهاية
  /// المخططة ويعيد planId وstageId، بلا إنشاء إشعار ثانٍ.
  Future<Map<String, dynamic>> resolveExecutionApprovalWarning({
    required String relatedTable,
    required int relatedId,
  }) async {
    final res = await _api.get(
      '$_base/execution-approval-warning/resolve',
      query: {'relatedTable': relatedTable, 'relatedId': relatedId},
      forceRefresh: true,
    );
    return _map(_api.decode(res), 'خطة تحذير الاعتماد');
  }

  /// تفاصيل خطة — GET /plans/:planId: الخطة ومراحلها واجتماعها
  /// وعينتها وتسليمها وصلاحيات المستخدم الحالي عليها.
  Future<Map<String, dynamic>> getPlanDetail(int planId) async {
    final res = await _api.get('$_base/plans/$planId', forceRefresh: true);
    return _map(_api.decode(res), 'خطة الإنتاج');
  }

  /// الرد على دعوة اجتماع الخطة — POST /meetings/:meetingId/respond.
  Future<Map<String, dynamic>> respondMeeting(
    int meetingId, {
    required bool approve,
    String? note,
  }) async {
    final res = await _api.post(
      '$_base/meetings/$meetingId/respond',
      body: {
        'approve': approve,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    final data = _map(_api.decode(res, allowEmpty: true) ?? const {}, 'الرد');
    await _invalidate();
    return data;
  }

  // ═══ متابعة المراحل وخطة الأقسام ═══

  /// متابعة المراحل عبر كل الخطط — GET /stage-follow بمرشحات
  /// المرحلة والحالة والبحث والفترة و«مراحلي فقط» (mine=1).
  /// صفوف المتابعة مع عدّاداتها الموحدة (counters): متأخرة
  /// وبانتظار الجودة وبانتظار المديرين وجارية وصيانة.
  Future<Map<String, dynamic>> getStageFollowPage({
    String? stageName,
    String? status,
    String? search,
    String? from,
    String? to,
    bool mineOnly = false,
  }) async {
    final res = await _api.get(
      '$_base/stage-follow',
      query: {
        'stageName': stageName,
        'status': status,
        'search': search,
        'from': from,
        'to': to,
        'mine': mineOnly ? 1 : null,
      },
      forceRefresh: true,
    );
    return _map(_api.decode(res), 'متابعة المراحل');
  }

  Future<List<Map<String, dynamic>>> getStageFollow({
    String? stageName,
    String? status,
    String? search,
    String? from,
    String? to,
    bool mineOnly = false,
  }) async {
    final page = await getStageFollowPage(
      stageName: stageName,
      status: status,
      search: search,
      from: from,
      to: to,
      mineOnly: mineOnly,
    );
    return _rows(page, 'stages', 'متابعة المراحل');
  }

  /// خطة الأقسام — GET /department-plan: كل قسم (مرحلة) بصفوفه
  /// عبر العملاء داخل الفترة، ومسؤول المرحلة مُسمّى على القسم.
  Future<List<Map<String, dynamic>>> getDepartmentPlan({
    String? stageName,
    String? from,
    String? to,
  }) async {
    final res = await _api.get(
      '$_base/department-plan',
      query: {'stageName': stageName, 'from': from, 'to': to},
      forceRefresh: true,
    );
    return _rows(_api.decode(res), 'departments', 'خطة الأقسام');
  }

  // ═══ إجراءات المرحلة ═══

  /// بدء المرحلة — POST /stages/:stageId/start. لمسؤولها نفسه أو
  /// الأدمن ومديري المصنع والإنتاج، وبوابة السابقات على الخادم:
  /// لا بدء قبل انتهاء السابقات واكتمال اعتماداتها.
  Future<Map<String, dynamic>> startStage(int stageId) async {
    final res = await _api.post('$_base/stages/$stageId/start');
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'بدء المرحلة');
    await _invalidate();
    return data;
  }

  /// إبلاغ بتعذر مرحلة — POST /stages/:stageId/unable بسبب مكتوب.
  /// يصل مدير الإنتاج وعمليات الموارد البشرية، ولا يغيّر تاريخ التنفيذ.
  Future<Map<String, dynamic>> reportUnable(
    int stageId, {
    required String note,
  }) async {
    final res = await _api.post(
      '$_base/stages/$stageId/unable',
      body: {'note': note},
    );
    final data = _map(
        _api.decode(res, allowEmpty: true) ?? const {}, 'إبلاغ التعذر');
    await _invalidate();
    return data;
  }

  /// إنهاء المرحلة الجارية من مسؤولها — POST /stages/:stageId/complete.
  Future<Map<String, dynamic>> completeStage(int stageId) async {
    final res = await _api.post('$_base/stages/$stageId/complete');
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'إنهاء المرحلة');
    await _invalidate();
    return data;
  }

  /// اعتماد مرحلة — POST /stages/:stageId/approve بنوع الاعتماد:
  /// factory (مدير المصنع) أو production (مدير الإنتاج) أو
  /// execution (مهندس التنفيذ، للإنتاج وحده) أو quality (الجودة).
  /// اعتمادات الصيانة ثلاثة بلا تنفيذ.
  Future<Map<String, dynamic>> approveStage(
    int stageId, {
    required String kind,
  }) async {
    final res = await _api.post(
      '$_base/stages/$stageId/approve',
      body: {'kind': kind},
    );
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'اعتماد المرحلة');
    await _invalidate();
    return data;
  }

  /// طلب تغيير تاريخ مرحلة — POST /stages/:stageId/date-change.
  /// التاريخ الحالي لا يتغير حتى يُعتمد الطلب.
  Future<Map<String, dynamic>> requestDateChange(
    int stageId, {
    required String newStart,
    required String newEnd,
    required String reason,
  }) async {
    final res = await _api.post(
      '$_base/stages/$stageId/date-change',
      body: {'newStart': newStart, 'newEnd': newEnd, 'reason': reason},
    );
    final data = _map(
        _api.decode(res, allowEmpty: true) ?? const {}, 'طلب تغيير التاريخ');
    await _invalidate();
    return data;
  }

  /// طلبات تغيير التاريخ — GET /date-change-requests?status=Pending.
  /// من لا يملك قرارها يردّ عليه الخادم بـ403 فتُخفى الشاشة.
  Future<List<Map<String, dynamic>>> getDateChangeRequests({
    String status = 'Pending',
  }) async {
    final res = await _api.get(
      '$_base/date-change-requests',
      query: {'status': status},
      forceRefresh: true,
    );
    return _rows(_api.decode(res), 'requests', 'طلبات تغيير التاريخ');
  }

  /// قرار طلب تغيير التاريخ — POST /date-change-requests/:id/decide.
  /// الاعتماد يحتاج اختيار ترحيل صريحًا: all كل اللاحقة غير
  /// البادئة، selected مراحل محددة منها، none بلا ترحيل.
  Future<Map<String, dynamic>> decideDateChange(
    int requestId, {
    required bool approve,
    String? shiftMode,
    List<int> selectedStageIds = const [],
  }) async {
    final res = await _api.post(
      '$_base/date-change-requests/$requestId/decide',
      body: {
        'approve': approve,
        if (approve) 'shiftMode': shiftMode,
        if (approve) 'selectedStageIds': selectedStageIds,
      },
    );
    final data = _map(
        _api.decode(res, allowEmpty: true) ?? const {}, 'قرار تغيير التاريخ');
    await _invalidate();
    return data;
  }

  // ═══ صور المرحلة ═══

  /// صور مرحلة بخاناتها — GET /stages/:stageId/images:
  /// canManage وخانات (slotKey/slotName) وصور كل خانة.
  Future<Map<String, dynamic>> getStageImages(int stageId) async {
    final res =
        await _api.get('$_base/stages/$stageId/images', forceRefresh: true);
    return _map(_api.decode(res), 'صور المرحلة');
  }

  /// رفع صورة مرحلة — POST multipart بحقل الملف «file» وخانته.
  /// الرفع لمسؤول المرحلة نفسه والأدمن (يفرضه الخادم).
  Future<Map<String, dynamic>> uploadStageImage(
    int stageId, {
    required String filePath,
    required String slotKey,
    required String slotName,
  }) async {
    // حد الصورة 5 ميغابايت بعد الضغط (أطول ضلع 2560 عند
    // الاختيار): ما زاد يُرفض عربيًا قبل أي إرسال.
    if (await File(filePath).length() > 5 * 1024 * 1024) {
      throw ApiException(statusCode: 400, message: 'الصورة أكبر من 5 ميغابايت بعد الضغط. اختر صورة أصغر أو قلّل جودتها ثم حاول مرة أخرى.');
    }
    final request = http.MultipartRequest(
      'POST',
      _api.uri('$_base/stages/$stageId/images'),
    );
    final token = SessionService.instance.accessToken;
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    request.fields['slotKey'] = slotKey;
    request.fields['slotName'] = slotName;
    request.files.add(await http.MultipartFile.fromPath('file', filePath));
    final streamed = await request.send().timeout(
          const Duration(seconds: 60),
        );
    final res = await http.Response.fromStream(streamed);
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'رفع الصورة');
    await _invalidate();
    return data;
  }

  /// حذف صورة مرحلة — DELETE /stages/:stageId/images/:imageId.
  Future<Map<String, dynamic>> deleteStageImage(
    int stageId,
    int imageId,
  ) async {
    final res = await _api.delete('$_base/stages/$stageId/images/$imageId');
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'حذف الصورة');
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

  // ═══ خامات المرحلة المتوقعة ═══

  /// خامات مرحلة — GET /stages/:stageId/materials مع canEdit.
  Future<Map<String, dynamic>> getStageMaterials(int stageId) async {
    final res =
        await _api.get('$_base/stages/$stageId/materials', forceRefresh: true);
    return _map(_api.decode(res), 'خامات المرحلة');
  }

  /// إضافة خامة متوقعة — POST /stages/:stageId/materials.
  Future<Map<String, dynamic>> addStageMaterial(
    int stageId, {
    required String materialName,
    required double quantity,
    required String unit,
    String? note,
  }) async {
    final res = await _api.post(
      '$_base/stages/$stageId/materials',
      body: {
        'materialName': materialName,
        'quantity': quantity,
        'unit': unit,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'إضافة الخامة');
    await _invalidate();
    return data;
  }

  /// تعديل خامة متوقعة — PUT /materials/:requestId.
  Future<Map<String, dynamic>> updateStageMaterial(
    int requestId, {
    required String materialName,
    required double quantity,
    required String unit,
    String? note,
  }) async {
    final res = await _api.put(
      '$_base/materials/$requestId',
      body: {
        'materialName': materialName,
        'quantity': quantity,
        'unit': unit,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'تعديل الخامة');
    await _invalidate();
    return data;
  }

  /// حذف خامة متوقعة — DELETE /materials/:requestId.
  Future<Map<String, dynamic>> deleteStageMaterial(int requestId) async {
    final res = await _api.delete('$_base/materials/$requestId');
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'حذف الخامة');
    await _invalidate();
    return data;
  }
}
