import 'dart:io';

import 'package:http/http.dart' as http;

import '../constants.dart';
import '../core/auth/session_service.dart';
import '../core/network/api_client.dart';

/// خدمة Module C — /api/job-order: مراجعة الجوب أوردر لكل
/// فاتورة وورقته وأمر التنفيذ والعينة الواحدة. مرآة بلازور
/// عند 301b3e9. لا أسعار ولا تكاليف في أي استجابة هنا إطلاقًا.
/// أخطاء المعرض تُعرض عربيًا واضحة فقط: أي رسالة قاعدة
/// بيانات خام من الخادم تُترجم هنا ولا تصل للمستخدم.
class JobOrderModuleService {
  final ApiClient _api = ApiClient.instance;

  static const String _base = '/api/job-order';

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

  /// الأنواع الكاملة لخانات صور الجوب أوردر كما يعرفها
  /// الخادم (WholeKinds): لا تُرسل أسماء قديمة أو مختصرة.
  static const List<String> galleryKinds = [
    'Model3D',
    'Gallery',
    'Drawing',
    'Manufacturing',
    'Final',
  ];

  /// تطبيع نوع خانة للنوع الكامل المعتمد قبل أي كتابة:
  /// Main وThreeD القديمتان تصبحان Model3D، وReference
  /// تصبح Gallery، واختلاف حالة الأحرف لا يغيّر الخانة.
  /// غير المعروف يرجع null فيُرفض عربيًا قبل الإرسال.
  static String? canonicalGalleryKind(dynamic value) {
    final raw = (value ?? '').toString().trim();
    if (raw.isEmpty) return null;
    for (final kind in galleryKinds) {
      if (kind.toLowerCase() == raw.toLowerCase()) return kind;
    }
    return switch (raw.toLowerCase()) {
      'main' || 'threed' || '3d' => 'Model3D',
      'reference' => 'Gallery',
      'drawing2d' || '2d' => 'Drawing',
      _ => null,
    };
  }

  static bool _isRawTechnical(String text) {
    final lower = text.toLowerCase();
    const markers = [
      'sql', 'dbo.', 'joborderimages', 'joborderimageevents',
      'constraint', 'violation', 'duplicate key', 'cannot insert',
      'string or binary', 'truncat', 'foreign key', 'check constraint',
      'invalid column', 'invalid object', 'deadlock', 'exception',
      'stack trace', 'socket', 'handshake', 'formatexception',
      'type cast', 'null check operator', 'errno', 'econn',
      'timed out', 'timeoutexception', 'clientexception',
      'xmlhttprequest', 'failed host lookup', 'connection refused',
      'connection reset', 'network is unreachable',
    ];
    return markers.any(lower.contains);
  }

  static bool _hasArabic(String text) =>
      RegExp(r'[\u0600-\u06FF]').hasMatch(text);

  /// رسالة آمنة للعرض: العربية الواضحة من الخادم تبقى،
  /// وأي نص تقني خام يُستبدل ببديل عربي واضح.
  static String safeGalleryMessage(
    dynamic value, {
    String fallback = 'تم تنفيذ العملية.',
  }) {
    final text = (value ?? '').toString().trim();
    if (text.isEmpty || text == 'null') return fallback;
    if (_isRawTechnical(text) || !_hasArabic(text) || text.length > 320) {
      return fallback;
    }
    return text;
  }

  /// ترجمة أي خطأ معرض لرسالة عربية واضحة بلا رسائل قاعدة
  /// بيانات خام، مع الحفاظ على رسالة الخادم العربية السليمة
  /// وعدم ابتلاع الخطأ نفسه.
  static String friendlyGalleryError(
    Object error, {
    String fallback = 'تعذر تنفيذ عملية صور الجوب أوردر. حاول مرة أخرى.',
  }) {
    final raw = error is ApiException ? error.message : error.toString();
    final lower = raw.toLowerCase();
    if (lower.contains('timed out') ||
        lower.contains('timeoutexception') ||
        lower.contains('socket') ||
        lower.contains('connection') ||
        lower.contains('failed host lookup') ||
        lower.contains('network is unreachable') ||
        lower.contains('handshake') ||
        lower.contains('clientexception')) {
      return 'تعذر الاتصال بالخادم. تحقق من الإنترنت ثم حاول مرة أخرى.';
    }
    if (lower.contains('duplicate key') ||
        lower.contains('constraint') ||
        lower.contains('violation') ||
        lower.contains('deadlock')) {
      return 'تعارضت صورة هذه الخانة مع صورة موجودة أو تغيّرت للتو. '
          'حدّث المعرض ثم حاول مرة أخرى.';
    }
    if (_isRawTechnical(raw)) return fallback;
    if (error is ApiException) {
      final safe = safeGalleryMessage(raw, fallback: '');
      if (safe.isNotEmpty) return safe;
      return switch (error.statusCode) {
        401 => 'انتهت جلسة الدخول. سجّل الدخول مرة أخرى ثم حاول.',
        403 => 'ليس لديك صلاحية تنفيذ عملية الصور هذه.',
        404 => 'الصورة أو خانة الصورة المطلوبة غير موجودة. حدّث المعرض.',
        409 => 'تغيّرت صورة هذه الخانة للتو. حدّث المعرض وحاول مرة أخرى.',
        400 || 422 => 'بيانات صورة الجوب أوردر غير مكتملة أو غير صحيحة.',
        >= 500 => 'حدث خطأ في الخادم أثناء عملية الصور. حاول مرة أخرى.',
        _ => fallback,
      };
    }
    final safe = safeGalleryMessage(raw, fallback: '');
    return safe.isNotEmpty ? safe : fallback;
  }

  Future<Map<String, dynamic>> _galleryGuard(
    Future<Map<String, dynamic>> Function() action, {
    required String fallback,
  }) async {
    try {
      final data = await action();
      if (data.containsKey('message')) {
        data['message'] = safeGalleryMessage(
          data['message'],
          fallback: 'تم تنفيذ العملية.',
        );
      }
      return data;
    } catch (e) {
      throw ApiException(
        statusCode: e is ApiException ? e.statusCode : 0,
        message: friendlyGalleryError(e, fallback: fallback),
        code: e is ApiException ? e.code : null,
      );
    }
  }

  String _requireGalleryKind(dynamic value) {
    final kind = canonicalGalleryKind(value);
    if (kind == null) {
      throw const ApiException(
        statusCode: 400,
        message: 'نوع خانة الصورة غير معروف. حدّث المعرض واختر الخانة مرة أخرى.',
      );
    }
    return kind;
  }


  // ═══ أوامر التنفيذ ═══

  /// قائمة أوامر التنفيذ بشرائحها وعدّاداتها الحقيقية من الخادم.
  Future<Map<String, dynamic>> getExecutionOrders({
    String slice = 'all',
    String? search,
    int? partyId,
  }) async {
    final res = await _api.get(
      '$_base/execution-orders',
      query: {'slice': slice, 'search': search, 'partyId': partyId},
      forceRefresh: true,
      // قائمة أوامر التنفيذ تجمّع فواتير البيع وعدّاداتها؛ المهلة
      // العامة 15 ثانية كانت تسقط الطلب فيرجع الكاش القديم (فارغًا
      // غالبًا) بصمت فتبدو الشاشة بلا بيانات. مهلة أطول كالتقويم.
      timeout: const Duration(seconds: 45),
    );
    return _map(_api.decode(res), 'أوامر التنفيذ');
  }

  /// تفاصيل أمر تنفيذ فاتورة: الناس والعينة والبنود والصلاحيات.
  Future<Map<String, dynamic>> getExecutionOrder(int invoiceId) async {
    final res = await _api.get(
      '$_base/execution-orders/invoice/$invoiceId',
      forceRefresh: true,
      // التفاصيل تجمّع الناس والبنود والصور والعينة؛ المهلة
      // العامة 15 ثانية كانت تسقطها فتظهر خطأً بلا بيانات،
      // كقائمة أوامر التنفيذ نفسها.
      timeout: const Duration(seconds: 45),
    );
    return _map(_api.decode(res), 'أمر التنفيذ');
  }

  /// اعتماد أمر التنفيذ (أو إعادة اعتماده بعد طلب تعديل الأدمن)
  /// مع اختيار العينة وصورتها وإسناد مهندس التنفيذ عند لزومه.
  Future<Map<String, dynamic>> approveExecution(
    int invoiceId, {
    required bool sampleRequired,
    String? sampleNote,
    String? sampleImagePath,
    int? executionEmployeeId,
    String? executionAssignReason,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      _api.uri('$_base/execution-orders/invoice/$invoiceId/approve'),
    );
    final token = SessionService.instance.accessToken;
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    request.fields['sampleRequired'] = sampleRequired ? 'true' : 'false';
    if (sampleNote != null && sampleNote.trim().isNotEmpty) {
      request.fields['sampleNote'] = sampleNote.trim();
    }
    if (executionEmployeeId != null) {
      request.fields['executionEmployeeId'] = '$executionEmployeeId';
    }
    if (executionAssignReason != null &&
        executionAssignReason.trim().isNotEmpty) {
      request.fields['executionAssignReason'] = executionAssignReason.trim();
    }
    if (sampleImagePath != null && sampleImagePath.isNotEmpty) {
      request.files.add(
        await http.MultipartFile.fromPath('sampleImage', sampleImagePath),
      );
    }
    final streamed = await request.send().timeout(const Duration(seconds: 60));
    final res = await http.Response.fromStream(streamed);
    final data = _map(
      _api.decode(res, allowEmpty: true) ?? const {},
      'اعتماد أمر التنفيذ',
    );
    await _invalidate();
    return data;
  }

  /// طلب تعديل الأدمن على أمر معتمد.
  Future<Map<String, dynamic>> requestChange(int invoiceId, String note) async {
    final res = await _api.post(
      '$_base/execution-orders/invoice/$invoiceId/request-change',
      body: {'note': note},
    );
    final data = _map(_api.decode(res), 'طلب التعديل');
    await _invalidate();
    return data;
  }

  /// تعيين/تغيير مهندس التنفيذ بسبب إلزامي. قبل اعتماد العميل
  /// لمهندس التصميم صاحب المقعد، وبعده التغيير لمدير المصنع أو
  /// الأدمن فقط (التعيين الأول يبقى ممكنًا) — الخادم يفرض ذلك.
  Future<Map<String, dynamic>> assignExecution(
    int invoiceId,
    int employeeId, {
    required String reason,
  }) async {
    final res = await _api.post(
      '$_base/execution-orders/invoice/$invoiceId/assign-execution',
      body: {'employeeId': employeeId, 'reason': reason.trim()},
    );
    final data = _map(_api.decode(res), 'إسناد مهندس التنفيذ');
    await _invalidate();
    return data;
  }

  // ═══ مراجعة الجوب أوردر ═══

  /// مراجعة فاتورة واحدة: مرحلتها وجولتها وإغلاقا المديرين
  /// وسجلها وأفعال المستخدم الحالي عليها.
  Future<Map<String, dynamic>> getReview(int invoiceId) async {
    final res = await _api.get(
      '$_base/review/invoice/$invoiceId',
      forceRefresh: true,
    );
    return _map(_api.decode(res), 'مراجعة الجوب أوردر');
  }

  /// تسجيل حركة مراجعة (استفسار/ملاحظة/تعليق/إنهاء/إغلاق مدير/
  /// موافقة العميل/طلب تعديله) — الخادم يفرض الدور والمرحلة.
  Future<Map<String, dynamic>> addReviewEntry(
    int invoiceId, {
    required String kind,
    String? body,
    String? target,
    String? seat,
    bool affectsCost = false,
  }) async {
    final res = await _api.post(
      '$_base/review/invoice/$invoiceId/entries',
      body: {
        'kind': kind,
        'body': body,
        'target': target,
        'seat': seat,
        'affectsCost': affectsCost,
      },
    );
    final data = _map(_api.decode(res), 'تسجيل المراجعة');
    await _invalidate();
    return data;
  }

  /// مركز مراجعة أوامر التشغيل (بند بيومى 6): تجميع واحد
  /// بالتبويبات الأربع (مراحل المراجعة الحقيقية وإغلاقها) وكل
  /// أمر بمنتجاته ومكوناته وعدّ صوره الناقصة وأفعال المستخدم
  /// الحالي عليه من الخادم. الإجراءات على مسارات المراجعة
  /// الحالية نفسها.
  Future<Map<String, dynamic>> getReviewCenter() async {
    final res = await _api.get(
      '$_base/review-center',
      forceRefresh: true,
      // تجميع أوامر ومنتجات وصور؛ مهلة أطول كقائمة أوامر التنفيذ.
      timeout: const Duration(seconds: 45),
    );
    return _map(_api.decode(res), 'مركز مراجعة أوامر التشغيل');
  }

  /// إعادة المراجعة لمهندس التنفيذ من مرحلة المتابعة، أو بعد
  /// الإغلاق لمن يسمح الخادم (مديرا المصنع والإنتاج والأدمن).
  Future<Map<String, dynamic>> reopenReview(
    int invoiceId, {
    String? reason,
  }) async {
    final res = await _api.post(
      '$_base/review/invoice/$invoiceId/reopen',
      body: {'reason': reason?.trim()},
    );
    final data = _map(_api.decode(res), 'إعادة فتح المراجعة');
    await _invalidate();
    return data;
  }

  // ═══ ملف الجوب أوردر للعميل ═══

  /// سياق الملف: المقاعد وموظف المبيعات وفواتير العميل بعينتها
  /// وأعلام الشريط العلوي وخيارات التعيين والتحويل وطلب الرأي.
  Future<Map<String, dynamic>> getFileContext(int partyId) async {
    final res = await _api.get(
      '$_base/file/$partyId/context',
      forceRefresh: true,
      timeout: const Duration(seconds: 45),
    );
    return _map(_api.decode(res), 'سياق ملف الجوب أوردر');
  }

  /// «طلب رأي» لمختارين من مهندسي التنفيذ ومديري المصنع
  /// والإنتاج فقط — الخادم يرفض أي اسم خارجهم.
  Future<Map<String, dynamic>> requestOpinion(
    int partyId, {
    required String text,
    required List<String> usernames,
    int? invoiceId,
  }) async {
    final res = await _api.post(
      '$_base/file/$partyId/opinion',
      body: {
        'text': text.trim(),
        'usernames': usernames,
        'invoiceId': invoiceId,
      },
    );
    final data = _map(_api.decode(res), 'طلب الرأي');
    await _invalidate();
    return data;
  }

  /// «تحويل» مهندس التصميم بسبب إلزامي — الخادم يفرض الصلاحية.
  Future<Map<String, dynamic>> transferDesign(
    int partyId,
    int employeeId, {
    required String reason,
  }) async {
    final res = await _api.post(
      '$_base/file/$partyId/transfer-design',
      body: {'employeeId': employeeId, 'reason': reason.trim()},
    );
    final data = _map(_api.decode(res), 'تحويل مهندس التصميم');
    await _invalidate();
    return data;
  }

  // ═══ ورقة أمر التشغيل ═══

  /// ورقة الجوب أوردر كاملة: غلاف ومنتجات وصفحاتها واعتماد.
  /// بلا أسعار ولا تكاليف إطلاقًا.
  Future<Map<String, dynamic>> getSheet(int invoiceId) async {
    final res = await _api.get(
      '$_base/sheet/invoice/$invoiceId',
      forceRefresh: true,
    );
    return _map(_api.decode(res), 'ورقة الجوب أوردر');
  }

  /// بحث منتجات الورقة لمدير الحسابات والأدمن: بالعميل أو
  /// الهاتف أو اسم المنتج أو كوده (رقم المنتج نفسه) أو رقم
  /// الفاتورة. الفلترة على الخادم قبل حد النتائج، وكل نتيجة
  /// بكودها وعميلها وهاتفها وفاتورتها إن وُجدت.
  Future<Map<String, dynamic>> searchSheetProducts({
    String search = '',
    int limit = 50,
  }) async {
    final res = await _api.get(
      '$_base/sheet/products/search',
      query: {'search': search.trim(), 'limit': limit},
      forceRefresh: true,
      timeout: const Duration(seconds: 45),
    );
    return _map(_api.decode(res), 'منتجات ورقة الجوب أوردر');
  }

  /// ورقة منتجات مختارة بلا ربط إلزامي بفاتورة: كل اختيار
  /// منتج ومعه بند فاتورته إن جاء منها. الخادم يعيد قراءة
  /// البنود والسياق بنفسه ولا يثق ببيانات الشاشة.
  Future<Map<String, dynamic>> getSheetSelection(
    List<Map<String, dynamic>> selections,
  ) async {
    final res = await _api.post(
      '$_base/sheet/selection',
      body: {'selections': selections},
    );
    return _map(_api.decode(res), 'ورقة المنتجات المختارة');
  }

  // ═══ العينة الواحدة ═══

  /// العينة الموحدة لأمر تنفيذ: لقطة الأمر ودفعة القشرة والدهان.
  Future<Map<String, dynamic>> getSample(int orderId) async {
    final res = await _api.get(
      '$_base/samples/order/$orderId',
      forceRefresh: true,
    );
    return _map(_api.decode(res), 'العينة');
  }

  /// تسجيل تسليم العينة من مسئولها أو مديري الإنتاج والمصنع.
  Future<Map<String, dynamic>> deliverSample(int orderId) async {
    final res = await _api.post('$_base/samples/order/$orderId/deliver');
    final data = _map(_api.decode(res), 'تسليم العينة');
    await _invalidate();
    return data;
  }

  /// إرسال عينتي القشرة والدهان معًا بصورة لكل نوع.
  Future<Map<String, dynamic>> sendSample(
    int orderId, {
    required String veneerPath,
    required String paintPath,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      _api.uri('$_base/samples/order/$orderId/send'),
    );
    final token = SessionService.instance.accessToken;
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    request.files.add(await http.MultipartFile.fromPath('veneer', veneerPath));
    request.files.add(await http.MultipartFile.fromPath('paint', paintPath));
    final streamed = await request.send().timeout(const Duration(seconds: 60));
    final res = await http.Response.fromStream(streamed);
    final data = _map(
      _api.decode(res, allowEmpty: true) ?? const {},
      'إرسال العينتين',
    );
    await _invalidate();
    return data;
  }

  /// قرار العميل على العينتين: Approved أو Rejected أو Released.
  Future<Map<String, dynamic>> decideSample(int orderId, String status) async {
    final res = await _api.post(
      '$_base/samples/order/$orderId/decide',
      body: {'status': status},
    );
    final data = _map(_api.decode(res), 'قرار العينتين');
    await _invalidate();
    return data;
  }

  // ═══ معرض صور الجوب أوردر (بند بيومى 5) ═══
  // مصدر الصور الواحد جداول الويب: الخانة بند فاتورة بعينه
  // (detailId) + مكوّن + نوع، وproducts[] لكل بند على حدة
  // ولا تُدمج بنود المنتج الواحد. الأنواع للكتابة Model3D و
  // Gallery وDrawing وManufacturing وFinal فقط، ولا عينة
  // هنا. Ready «جاهزة» تكفي لاكتمال المطلوب وApproved
  // «معتمدة» اعتماد مدير أعلى لا شرط، وNotApplicable
  // «لا ينطبق» وExceptionApproved «إعفاء المدير» تكملان
  // المطلوب بالسبب. بعد موافقة العميل الصور مجمدة (frozen).
  // كل كتابة ترسل detailId من البند المعروض دائمًا.

  /// معرض فاتورة: بنودها ومكوناتها بخاناتها وصورها المعنونة
  /// واقتراحات الكتالوج وعدّ الناقص وأعلام الصلاحيات
  /// والتجميد وحالة التفعيل من الخادم كما هي.
  Future<Map<String, dynamic>> getGallery(int invoiceId) {
    return _galleryGuard(
      () async {
        final res = await _api.get(
          '$_base/gallery/invoice/$invoiceId',
          forceRefresh: true,
          timeout: const Duration(seconds: 45),
        );
        final data = _map(_api.decode(res), 'معرض صور الجوب أوردر');
        final gallery = data['gallery'] is Map
            ? Map<String, dynamic>.from(data['gallery'] as Map)
            : data;
        if (gallery.containsKey('message')) {
          gallery['message'] = safeGalleryMessage(
            gallery['message'],
            fallback: 'معرض صور الجوب أوردر غير مفعّل بعد. '
                'تواصل مع الإدارة لتفعيله.',
          );
        }
        return gallery;
      },
      fallback: 'تعذر تحميل معرض صور الجوب أوردر. حاول مرة أخرى.',
    );
  }

  /// رفع صورة معنونة لبند بعينه (منتج أو مكوّنه) بمقاساتها
  /// وملاحظاتها منفصلين. استبدال صورة معرض إضافي بعينها
  /// بـ[replaceGalleryImageId]، وإضافة جديدة بدونه. الخادم
  /// يفرض نوع الصورة لهدفها وصلاحية الخانة والتجميد.
  /// النوع يُرسل دائمًا بصيغته الكاملة المعتمدة.
  Future<Map<String, dynamic>> addGalleryImage(
    int invoiceId, {
    required int detailId,
    required int productId,
    int? componentId,
    required String kind,
    required String filePath,
    String? note,
    String? dimensions,
    int? replaceGalleryImageId,
  }) {
    return _galleryGuard(
      () async {
    // حد الصورة 5 ميغابايت بعد الضغط (أطول ضلع 2560 عند
    // الاختيار): ما زاد يُرفض عربيًا قبل أي إرسال.
    if (await File(filePath).length() > 5 * 1024 * 1024) {
      throw ApiException(statusCode: 400, message: 'الصورة أكبر من 5 ميغابايت بعد الضغط. اختر صورة أصغر أو قلّل جودتها ثم حاول مرة أخرى.');
    }
        final canonicalKind = _requireGalleryKind(kind);
        final request = http.MultipartRequest(
          'POST',
          _api.uri('$_base/gallery/invoice/$invoiceId/images'),
        );
        final token = SessionService.instance.accessToken;
        if (token != null && token.isNotEmpty) {
          request.headers['Authorization'] = 'Bearer $token';
        }
        request.fields['detailId'] = '$detailId';
        request.fields['productId'] = '$productId';
        if (componentId != null) {
          request.fields['componentId'] = '$componentId';
        }
        request.fields['kind'] = canonicalKind;
        if (replaceGalleryImageId != null) {
          request.fields['replaceGalleryImageId'] = '$replaceGalleryImageId';
        }
        if (note != null && note.trim().isNotEmpty) {
          request.fields['note'] = note.trim();
        }
        if (dimensions != null && dimensions.trim().isNotEmpty) {
          request.fields['dimensions'] = dimensions.trim();
        }
        request.files.add(
          await http.MultipartFile.fromPath('image', filePath),
        );
        final streamed = await request.send().timeout(
          const Duration(seconds: 60),
        );
        final res = await http.Response.fromStream(streamed);
        final data = _map(
          _api.decode(res, allowEmpty: true) ?? const {},
          'إضافة صورة المعرض',
        );
        await _invalidate();
        return data;
      },
      fallback: 'تعذر إضافة صورة الجوب أوردر. حاول مرة أخرى.',
    );
  }

  /// تبنّي اقتراح كتالوج على بند بعينه في هذا الجوب أوردر:
  /// تُنسخ الصورة لصف خاص بالفاتورة «جاهزة» ولا يمس
  /// الكتالوج الأصلي. استبدال صورة معرض إضافي بعينها
  /// بـ[replaceGalleryImageId]. نوع الخانة يُرسل صريحًا
  /// وبصيغته الكاملة: صورة منتج بلا نوع تعني Model3D،
  /// واقتراح مكوّن بلا نوع يُرفض بدل إيداعه خانة خاطئة.
  Future<Map<String, dynamic>> adoptCatalogImage(
    int invoiceId, {
    required int detailId,
    required int productId,
    int? componentId,
    int? catalogImageId,
    int? componentImageId,
    String? note,
    String? dimensions,
    String? kind,
    int? replaceGalleryImageId,
  }) {
    return _galleryGuard(
      () async {
        if (detailId <= 0 || productId <= 0) {
          throw const ApiException(
            statusCode: 400,
            message: 'بند الجوب أوردر غير محدد. حدّث المعرض وحاول مرة أخرى.',
          );
        }
        final hasCatalog = catalogImageId != null && catalogImageId > 0;
        final hasComponent =
            componentImageId != null && componentImageId > 0;
        if (hasCatalog == hasComponent) {
          throw const ApiException(
            statusCode: 400,
            message: 'اختر صورة كتالوج مقترحة واحدة لتبنيها.',
          );
        }
        if (componentId != null && !hasComponent) {
          throw const ApiException(
            statusCode: 400,
            message: 'اقتراح المكوّن يُتبنى من صور كتالوج المكوّن نفسه.',
          );
        }
        if (componentId == null && !hasCatalog) {
          throw const ApiException(
            statusCode: 400,
            message: 'اقتراح المنتج يُتبنى من صور كتالوج المنتج نفسه.',
          );
        }
        final canonicalKind = _requireGalleryKind(
          kind ?? (hasCatalog ? 'Model3D' : null),
        );
        final res = await _api.post(
          '$_base/gallery/invoice/$invoiceId/approve-catalog',
          body: {
            'detailId': detailId,
            'productId': productId,
            'componentId': componentId,
            'catalogImageId': hasCatalog ? catalogImageId : null,
            'componentImageId': hasComponent ? componentImageId : null,
            'note': (note == null || note.trim().isEmpty) ? null : note.trim(),
            'dimensions': (dimensions == null || dimensions.trim().isEmpty)
                ? null
                : dimensions.trim(),
            'kind': canonicalKind,
            'replaceGalleryImageId': replaceGalleryImageId,
          },
        );
        final data = _map(_api.decode(res), 'تبنّي اقتراح الكتالوج');
        await _invalidate();
        return data;
      },
      fallback: 'تعذر تبنّي صورة الكتالوج في خانة الصورة. حاول مرة أخرى.',
    );
  }

  /// تبنّي كل مقترحات الكتالوج للأمر كله أو لبند واحد
  /// بعينه ([detailId]). الرد فيه adoptedCount و
  /// skippedCount للعرض على المستخدم.
  Future<Map<String, dynamic>> adoptAllCatalog(
    int invoiceId, {
    int? detailId,
    int? productId,
  }) {
    return _galleryGuard(
      () async {
        final res = await _api.post(
          '$_base/gallery/invoice/$invoiceId/approve-all-catalog',
          body: {'detailId': detailId, 'productId': productId},
        );
        final data = _map(_api.decode(res), 'تبنّي مقترحات الكتالوج');
        await _invalidate();
        return data;
      },
      fallback: 'تعذر تبنّي مقترحات الكتالوج. حاول مرة أخرى.',
    );
  }

  /// «اعتماد الصورة» الجاهزة: لمدير المصنع أو مدير
  /// الإنتاج أو الأدمن فقط، والخادم يفرض ذلك والتجميد.
  Future<Map<String, dynamic>> approveGalleryImage(
    int invoiceId,
    int galleryImageId,
  ) {
    return _galleryGuard(
      () async {
        final res = await _api.post(
          '$_base/gallery/invoice/$invoiceId/images/$galleryImageId/approve',
        );
        final data = _map(_api.decode(res), 'اعتماد الصورة');
        await _invalidate();
        return data;
      },
      fallback: 'تعذر اعتماد صورة الجوب أوردر. حاول مرة أخرى.',
    );
  }

  /// «لا ينطبق» (NotApplicable)/«إعفاء المدير»
  /// (ExceptionApproved) لخانة مطلوبة في بند بعينه بسبب
  /// إلزامي. الإعفاء للمديرين/الأدمن فقط على الخادم.
  /// النوع يُرسل بصيغته الكاملة المعتمدة.
  Future<Map<String, dynamic>> setGallerySlotState(
    int invoiceId, {
    required int detailId,
    required int productId,
    int? componentId,
    required String kind,
    required String state,
    required String reason,
  }) {
    return _galleryGuard(
      () async {
        final canonicalKind = _requireGalleryKind(kind);
        final res = await _api.post(
          '$_base/gallery/invoice/$invoiceId/slot-state',
          body: {
            'detailId': detailId,
            'productId': productId,
            'componentId': componentId,
            'kind': canonicalKind,
            'state': state,
            'reason': reason.trim(),
          },
        );
        final data = _map(_api.decode(res), 'حالة خانة الصورة');
        await _invalidate();
        return data;
      },
      fallback: 'تعذر حفظ حالة خانة الصورة. حاول مرة أخرى.',
    );
  }

  /// إلغاء حالة خانة صورة فتعود مطلوبة.
  Future<Map<String, dynamic>> clearGallerySlotState(
    int invoiceId,
    int slotStateId,
  ) {
    return _galleryGuard(
      () async {
        final res = await _api.delete(
          '$_base/gallery/invoice/$invoiceId/slot-state/$slotStateId',
        );
        final data = _map(_api.decode(res), 'إلغاء حالة خانة الصورة');
        await _invalidate();
        return data;
      },
      fallback: 'تعذر إلغاء حالة خانة الصورة. حاول مرة أخرى.',
    );
  }

  /// حذف صورة من المعرض: تصبح مستبدلة بحدث مسجل، وصور
  /// الكتالوج الأصلية لا تُمس.
  Future<Map<String, dynamic>> deleteGalleryImage(
    int invoiceId,
    int galleryImageId,
  ) {
    return _galleryGuard(
      () async {
        final res = await _api.delete(
          '$_base/gallery/invoice/$invoiceId/images/$galleryImageId',
        );
        final data = _map(_api.decode(res), 'حذف صورة المعرض');
        await _invalidate();
        return data;
      },
      fallback: 'تعذر حذف صورة الجوب أوردر. حاول مرة أخرى.',
    );
  }

  /// رابط محتوى صورة معرض مرفوعة بمعرفها.
  static String galleryImageUrl(dynamic galleryImageId) {
    final id = int.tryParse((galleryImageId ?? '').toString());
    if (id == null || id <= 0) return '';
    return '$baseUrl/api/job-order/gallery/images/$id/content';
  }

  /// رابط صورة 3D الحية للبند (model3D: جاهزة Ready أو
  /// معتمدة Approved) إن وُجدت، وإلا فارغ فتبقى صورة
  /// الكتالوج اقتراحًا معنونًا لا تُحتسب. المحتوى المرفوع
  /// أولًا، ثم صورة الكتالوج المتبناة، ثم مسار الويب.
  static String model3DUrl(dynamic model3D) {
    if (model3D is! Map) return '';
    final url = (model3D['url'] ?? '').toString().trim();
    if (url.isNotEmpty) return imageUrl(url);
    if (model3D['hasContent'] == true) {
      return galleryImageUrl(model3D['galleryImageId']);
    }
    final catalogId = model3D['catalogImageId'];
    if (catalogId != null) return productImageUrl(catalogId);
    final sourcePath = (model3D['sourcePath'] ?? '').toString().trim();
    if (sourcePath.isNotEmpty) return imageUrl(sourcePath);
    return galleryImageUrl(model3D['galleryImageId']);
  }

  /// توافق خلفي لاسم الرابط القديم.
  static String approvedThreeDUrl(dynamic approved) => model3DUrl(approved);

  /// تسمية حالة صورة 3D الحية عربيًا كما يرسلها الخادم:
  /// Ready «جاهزة» وتكفي، Approved «معتمدة». الغياب ناقص.
  static String model3DStatusLabel(dynamic model3D) {
    if (model3D is! Map) return 'ناقصة';
    final label = (model3D['statusLabel'] ?? '').toString().trim();
    if (label.isNotEmpty && _hasArabic(label)) return label;
    return switch ((model3D['status'] ?? '').toString()) {
      'Ready' => 'جاهزة',
      'Approved' => 'معتمدة',
      'NotApplicable' => 'لا ينطبق',
      'ExceptionApproved' => 'إعفاء المدير',
      _ => 'ناقصة',
    };
  }

  /// رابط صورة من مسار مخزن أو معرف صورة منتج.
  static String imageUrl(dynamic url) {
    final raw = (url ?? '').toString().trim();
    if (raw.isEmpty) return '';
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    return raw.startsWith('/') ? '$baseUrl$raw' : '$baseUrl/$raw';
  }

  static String productImageUrl(dynamic imageId) {
    final id = int.tryParse((imageId ?? '').toString());
    if (id == null || id <= 0) return '';
    return '$baseUrl/api/product-image-by-id/$id';
  }

  /// ترويسات جلب بايتات الصورة (المسار محمي بالجلسة).
  static Map<String, String> get imageHeaders {
    final token = SessionService.instance.accessToken;
    return {
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }
}
