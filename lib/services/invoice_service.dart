import '../core/network/api_client.dart';

class InvoiceService {
  InvoiceService._();
  static final InvoiceService instance = InvoiceService._();
  final ApiClient _api = ApiClient.instance;

  Future<Map<String, dynamic>> getFull(int transactionId) async {
    final response = await _api.get('/api/transactions/$transactionId/full');
    final decoded = _api.decode(response);
    return Map<String, dynamic>.from((decoded['data'] ?? decoded) as Map);
  }

  Future<Map<String, dynamic>> getEditModel(int transactionId) async {
    final response = await _api.get(
      '/api/transactions/$transactionId/edit-model',
    );
    final decoded = _api.decode(response);
    return Map<String, dynamic>.from(decoded['data'] as Map);
  }

  Future<Map<String, dynamic>> fullEdit(
    int transactionId,
    Map<String, dynamic> body,
  ) async {
    final response = await _api.put(
      '/api/transactions/$transactionId/full-edit',
      body: body,
    );
    return Map<String, dynamic>.from(_api.decode(response) as Map);
  }

  Future<void> limitedEdit(int transactionId, Map<String, dynamic> body) async {
    final response = await _api.put(
      '/api/transactions/$transactionId',
      body: body,
    );
    _api.decode(response);
  }

  /// رقم الفاتورة المولّد التالي — قابل للتغيير قبل الحفظ ويُرسل مع الإنشاء
  Future<String> getNextReference(String type) async {
    final response = await _api.get(
      '/api/transactions/next-number',
      query: {'type': type},
    );
    final decoded = _api.decode(response);
    final data = decoded is Map && decoded['data'] is Map
        ? Map<String, dynamic>.from(decoded['data'] as Map)
        : decoded is Map
        ? Map<String, dynamic>.from(decoded)
        : <String, dynamic>{};
    return (data['nextReferenceNumber'] ??
            data['referenceNumber'] ??
            data['ReferenceNumber'] ??
            '')
        .toString();
  }

  /// مخازن نموذج الفاتورة النشطة مع اسم الفرع وعلم فرع المستخدم
  Future<List<dynamic>> getFormWarehouses() async {
    final response = await _api.get('/api/transactions/form-warehouses');
    final decoded = _api.decode(response);
    if (decoded is List) return decoded;
    if (decoded is Map && decoded['data'] is List) {
      return decoded['data'] as List;
    }
    throw const ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة عند تحميل المخازن',
    );
  }

  /// منتجات نموذج الفاتورة: مخصصة للعميل أو معرض من المخزون
  Future<List<dynamic>> getFormProducts({
    int? partyId,
    int? warehouseId,
    String search = '',
    String source = 'all',
  }) async {
    final response = await _api.get(
      '/api/transactions/form-products',
      query: {
        'partyId': partyId,
        'warehouseId': warehouseId,
        'search': search,
        'source': source,
        'limit': 50,
      },
    );
    final decoded = _api.decode(response);
    if (decoded is List) return decoded;
    if (decoded is Map && decoded['data'] is List) {
      return decoded['data'] as List;
    }
    throw const ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة عند تحميل المنتجات',
    );
  }

  /// تعديل سريع (موعد/خصم) — السبب إلزامي عند الخادم
  Future<void> applyEdit(
    int transactionId,
    Map<String, dynamic> body, {
    required String reason,
  }) async {
    final response = await _api.put(
      '/api/transactions/$transactionId/apply-edit',
      body: {...body, 'reason': reason},
    );
    _api.decode(response);
  }

  /// تعديل سعر بند منفرد — سبب إلزامي
  Future<void> updateDetailPrice(
    int transactionId,
    int detailId,
    double newUnitPrice, {
    required String reason,
  }) async {
    final response = await _api.put(
      '/api/transactions/$transactionId/details/$detailId/price',
      body: {'newUnitPrice': newUnitPrice, 'changeReason': reason},
    );
    _api.decode(response);
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> body) async {
    final response = await _api.post('/api/transactions', body: body);
    return Map<String, dynamic>.from(_api.decode(response) as Map);
  }

  Future<Map<String, dynamic>> list({
    required String type,
    Map<String, dynamic>? filters,
  }) async {
    final response = await _api.get(
      '/api/transactions',
      query: {'type': type, ...?filters},
    );
    return Map<String, dynamic>.from(_api.decode(response) as Map);
  }

  Future<void> requestEdit(int transactionId, String reason) async {
    final response = await _api.post(
      '/api/transactions/$transactionId/request-edit',
      body: {'reason': reason},
    );
    _api.decode(response);
  }

  Future<void> approveEdit(int transactionId, {String? notes}) async {
    final response = await _api.post(
      '/api/transactions/$transactionId/approve-edit',
      body: {'notes': notes},
    );
    _api.decode(response);
  }

  Future<void> rejectEdit(int transactionId, String reason) async {
    final response = await _api.post(
      '/api/transactions/$transactionId/reject-edit',
      body: {'reason': reason},
    );
    _api.decode(response);
  }

  Future<Map<String, dynamic>> getEditHistory(int transactionId) async {
    final response = await _api.get(
      '/api/transactions/$transactionId/edit-history',
    );
    final decoded = _api.decode(response);
    return Map<String, dynamic>.from(decoded['data'] as Map);
  }

  Future<void> restoreSnapshot(
    int transactionId,
    int auditId, {
    required String reason,
  }) async {
    final response = await _api.post(
      '/api/transactions/$transactionId/restore/$auditId',
      body: {'reason': reason},
    );
    _api.decode(response);
  }

  /// إضافة دفعة لاحقة — حدّ المتبقي والخزينة الإلزامية ومجموعة طرق
  /// الدفع القابلة للاختيار يفرضها الخادم (Advance تُرفض يدويًا)
  Future<Map<String, dynamic>> addPayment(
    int transactionId, {
    required double amount,
    required int cashBoxId,
    String? paymentMethod,
    String? notes,
  }) async {
    final response = await _api.post(
      '/api/transactions/$transactionId/payments',
      body: {
        'amount': amount,
        'cashBoxId': cashBoxId,
        if (paymentMethod != null) 'paymentMethod': paymentMethod,
        'notes': notes,
      },
    );
    return Map<String, dynamic>.from(_api.decode(response) as Map);
  }

  /// إلغاء الفاتورة — الخادم يرفض المسددة بالكامل ويفرض صلاحية الإلغاء
  Future<Map<String, dynamic>> cancelInvoice(int transactionId) async {
    final response = await _api.post('/api/transactions/$transactionId/cancel');
    return Map<String, dynamic>.from(_api.decode(response) as Map);
  }

  Future<void> syncMirror(int mirrorTransactionId) async {
    final response = await _api.post(
      '/api/transactions/mirror/$mirrorTransactionId/sync',
    );
    _api.decode(response);
  }
}
