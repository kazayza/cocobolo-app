import '../core/network/api_client.dart';

/// خدمة أوامر الصيانة (النموذج الجديد) — /api/maintenance (Module H).
/// مرآة بلازور 301b3e9: الأمر من شكوى أو بحث عميل ثم اختيار
/// فاتورة/منتج — لا رقم فاتورة مكتوب أبدًا؛ التكلفة على الشركة
/// (مستند داخلي، لا فاتورة صفرية) أو على العميل (فاتورة بيع
/// صيانة مستقلة، ولا عرض سعر شرطًا لأي خطوة)؛ خطة مراحل
/// بالمراحل اللازمة فقط من العشر الثابتة موسومة «صيانة».
/// الخادم يرسل capabilities وأعلام actions لكل أمر/مرحلة ويحجب
/// المبالغ بحسب الدور — التطبيق يعرض فقط ما يصله، ولا يشتق
/// صلاحية أو مبلغًا محليًا. الأخطاء برسالة الخادم العربية كما هي.
class MaintenanceService {
  final ApiClient _api = ApiClient.instance;

  static const String _base = '/api/maintenance';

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

  /// رسالة الخادم العربية من غلاف الاستجابة إن وُجدت.
  Map<String, dynamic> _withMessage(dynamic decoded, String what) {
    final data = _map(decoded, what);
    if (decoded is Map &&
        decoded['message'] != null &&
        data['message'] == null) {
      data['message'] = decoded['message'].toString();
    }
    return data;
  }

  Future<void> _invalidate() async {
    await _api.invalidateCache(_base);
    // خطط الصيانة تظهر في قوائم التصنيع ومتابعة المراحل كذلك
    await _api.invalidateCache('/api/manufacturing');
  }

  // ═══ القائمة والتفاصيل ═══

  /// قائمة الأوامر — GET /orders: {rows, counters, capabilities}.
  Future<Map<String, dynamic>> getOrders({
    String? status,
    String? reasonClass,
    String? source,
    String? costBearer,
    String? search,
    bool includeTerminal = false,
  }) async {
    final res = await _api.get(
      '$_base/orders',
      query: {
        'status': status,
        'reasonClass': reasonClass,
        'source': source,
        'costBearer': costBearer,
        'search': search,
        'includeTerminal': includeTerminal ? '1' : null,
      },
      forceRefresh: true,
    );
    return _map(_api.decode(res), 'أوامر الصيانة');
  }

  /// تفاصيل أمر — GET /orders/:id: {order, capabilities}.
  Future<Map<String, dynamic>> getOrder(int maintenanceId) async {
    final res = await _api.get('$_base/orders/$maintenanceId',
        forceRefresh: true);
    return _map(_api.decode(res), 'أمر الصيانة');
  }

  /// موظفون لاختيار المتسبب/العامل — GET /employees: {rows}.
  Future<List<Map<String, dynamic>>> getEmployees() async {
    final res = await _api.get('$_base/employees', forceRefresh: true);
    final data = _map(_api.decode(res), 'الموظفين');
    final rows = data['rows'];
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  // ═══ الإنشاء: بحث عميل أو شكوى ═══

  /// بحث عميل بالاسم أو الهاتف (حرفان على الأقل) — {rows}.
  Future<List<Map<String, dynamic>>> searchClients(String term) async {
    final res = await _api.get('$_base/clients/search',
        query: {'q': term}, forceRefresh: true);
    final data = _map(_api.decode(res), 'العملاء');
    final rows = data['rows'];
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// فواتير بيع العميل بمنتجاتها للاختيار منها — {rows}.
  Future<List<Map<String, dynamic>>> clientInvoices(int partyId) async {
    final res = await _api.get('$_base/clients/$partyId/invoices',
        forceRefresh: true);
    final data = _map(_api.decode(res), 'فواتير العميل');
    final rows = data['rows'];
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// إنشاء من اختيار عميل/فاتورة/منتج — لا رقم مكتوب.
  Future<Map<String, dynamic>> createOrder({
    required int transactionId,
    int? transactionDetailId,
    required String issue,
    String? dueDate,
  }) async {
    final res = await _api.post('$_base/orders', body: {
      'transactionId': transactionId,
      if (transactionDetailId != null)
        'transactionDetailId': transactionDetailId,
      'issue': issue,
      if (dueDate != null) 'dueDate': dueDate,
    });
    final data = _withMessage(_api.decode(res), 'إنشاء أمر الصيانة');
    await _invalidate();
    return data;
  }

  /// إنشاء من شكوى مرتبطة بفاتورة بيع.
  Future<Map<String, dynamic>> createFromComplaint({
    required int complaintId,
    String? issue,
    String? dueDate,
  }) async {
    final res = await _api.post('$_base/orders/from-complaint', body: {
      'complaintId': complaintId,
      if (issue != null && issue.trim().isNotEmpty) 'issue': issue.trim(),
      if (dueDate != null) 'dueDate': dueDate,
    });
    final data = _withMessage(_api.decode(res), 'إنشاء أمر الصيانة');
    await _invalidate();
    return data;
  }

  // ═══ انتقالات الطابور والإغلاق ═══

  /// start|ready|unrepairable|close-replacement|close-credit|
  /// cancel|reclassify — الجسم بحسب الإجراء.
  Future<Map<String, dynamic>> transition(
    int maintenanceId,
    String action, {
    Map<String, dynamic> body = const {},
  }) async {
    final res =
        await _api.post('$_base/orders/$maintenanceId/$action', body: body);
    final data = _withMessage(_api.decode(res), 'إجراء الصيانة');
    await _invalidate();
    return data;
  }

  /// إغلاق أمر الشكوى/المباشر بعد الجاهزية (تسليم للعميل).
  Future<Map<String, dynamic>> closeOrder(
    int maintenanceId, {
    String? notes,
    bool paymentOverride = false,
  }) async {
    final res = await _api.post('$_base/orders/$maintenanceId/close', body: {
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      if (paymentOverride) 'paymentOverride': true,
    });
    final data = _withMessage(_api.decode(res), 'إغلاق أمر الصيانة');
    await _invalidate();
    return data;
  }

  // ═══ متحمّل التكلفة وبنودها ═══

  Future<Map<String, dynamic>> setBearer(
    int maintenanceId, {
    required String bearer,
    int? responsibleEmployeeId,
  }) async {
    final res = await _api.post('$_base/orders/$maintenanceId/bearer', body: {
      'bearer': bearer,
      if (responsibleEmployeeId != null)
        'responsibleEmployeeId': responsibleEmployeeId,
    });
    final data = _withMessage(_api.decode(res), 'متحمّل التكلفة');
    await _invalidate();
    return data;
  }

  Future<Map<String, dynamic>> addCostLine(
    int maintenanceId, {
    required String lineType,
    required double amount,
    String? description,
  }) async {
    final res =
        await _api.post('$_base/orders/$maintenanceId/cost-lines', body: {
      'lineType': lineType,
      'amount': amount,
      if (description != null && description.trim().isNotEmpty)
        'description': description.trim(),
    });
    final data = _withMessage(_api.decode(res), 'بند التكلفة');
    await _invalidate();
    return data;
  }

  Future<Map<String, dynamic>> deleteCostLine(int costLineId) async {
    final res = await _api.delete('$_base/cost-lines/$costLineId');
    final data = _withMessage(_api.decode(res), 'حذف بند التكلفة');
    await _invalidate();
    return data;
  }

  // ═══ عرض السعر وفاتورة الصيانة والجزاء ═══

  Future<Map<String, dynamic>> setQuote(
    int maintenanceId, {
    required double amount,
  }) async {
    final res = await _api.post('$_base/orders/$maintenanceId/quote',
        body: {'amount': amount});
    final data = _withMessage(_api.decode(res), 'عرض السعر');
    await _invalidate();
    return data;
  }

  /// موافقة العميل تصدر فاتورة بيع الصيانة؛ رفضه يغلق الأمر.
  Future<Map<String, dynamic>> decideQuote(
    int maintenanceId, {
    required bool approved,
  }) async {
    final res = await _api.post('$_base/orders/$maintenanceId/quote/decide',
        body: {'approved': approved});
    final data = _withMessage(_api.decode(res), 'قرار عرض السعر');
    await _invalidate();
    return data;
  }

  /// ربط فاتورة موجودة مدفوعة بالكامل بلا فاتورة مكررة.
  Future<Map<String, dynamic>> linkPaidInvoice(int maintenanceId) async {
    final res =
        await _api.post('$_base/orders/$maintenanceId/link-paid-invoice');
    final data = _withMessage(_api.decode(res), 'ربط الفاتورة');
    await _invalidate();
    return data;
  }

  /// جزاء على المتسبب أو إعفاء بسبب مكتوب (على الشركة فقط).
  Future<Map<String, dynamic>> decidePenalty(
    int maintenanceId, {
    required bool waive,
    double? amount,
    String? reason,
  }) async {
    final res =
        await _api.post('$_base/orders/$maintenanceId/penalty/decide', body: {
      'waive': waive,
      if (amount != null) 'amount': amount,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
    final data = _withMessage(_api.decode(res), 'حسم الجزاء');
    await _invalidate();
    return data;
  }

  // ═══ خطة مراحل الصيانة ═══

  /// اختيارات الخطة: المراحل العشر وافتراضياتها والعاملون.
  Future<Map<String, dynamic>> planOptions() async {
    final res = await _api.get('$_base/plan-options', forceRefresh: true);
    return _map(_api.decode(res), 'اختيارات خطة الصيانة');
  }

  /// خطة أمر بعينه — {plan, capabilities}، والخطة قد تكون فارغة.
  Future<Map<String, dynamic>> getOrderPlan(int maintenanceId) async {
    final res = await _api.get('$_base/orders/$maintenanceId/plan',
        forceRefresh: true);
    return _map(_api.decode(res), 'خطة الصيانة');
  }

  /// خطة برقمها — {plan, capabilities}.
  Future<Map<String, dynamic>> getPlan(int planId) async {
    final res = await _api.get('$_base/plans/$planId', forceRefresh: true);
    return _map(_api.decode(res), 'خطة الصيانة');
  }

  /// إنشاء الخطة بالمراحل المختارة فقط. إن وُجدت خطة أصلًا يعيد
  /// الخادم 409 مع رقمها — تُرجع هنا بعلامة alreadyExists لفتحها
  /// بدل إظهار خطأ، وأي خطأ آخر يصعد برسالة الخادم كما هي.
  Future<Map<String, dynamic>> createPlan(
    int maintenanceId, {
    required List<Map<String, dynamic>> selections,
  }) async {
    try {
      final res = await _api.post('$_base/orders/$maintenanceId/plan',
          body: {'selections': selections});
      final data = _withMessage(_api.decode(res), 'إنشاء خطة الصيانة');
      await _invalidate();
      return data;
    } on ApiException catch (e) {
      final body = e.body;
      final inner = body is Map ? body['data'] : null;
      final planId = inner is Map ? inner['planId'] : null;
      if (e.statusCode == 409 && planId != null) {
        return {
          'planId': planId,
          'alreadyExists': true,
          'message': e.message,
        };
      }
      rethrow;
    }
  }

  /// بدء مرحلة صيانة — لمسؤولها أو مدير الإنتاج/المصنع.
  Future<Map<String, dynamic>> startStage(int stageId) async {
    final res = await _api.post('$_base/stages/$stageId/start');
    final data = _withMessage(_api.decode(res), 'بدء المرحلة');
    await _invalidate();
    return data;
  }

  /// إنهاء مرحلة صيانة من مسؤولها.
  Future<Map<String, dynamic>> finishStage(int stageId) async {
    final res = await _api.post('$_base/stages/$stageId/finish');
    final data = _withMessage(_api.decode(res), 'إنهاء المرحلة');
    await _invalidate();
    return data;
  }

  /// اعتماد مرحلة: quality|production|factory — لا مهندس تنفيذ.
  Future<Map<String, dynamic>> approveStage(
    int stageId, {
    required String kind,
  }) async {
    final res = await _api.post('$_base/stages/$stageId/approve',
        body: {'kind': kind});
    final data = _withMessage(_api.decode(res), 'اعتماد المرحلة');
    await _invalidate();
    return data;
  }
}
