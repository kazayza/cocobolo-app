import '../core/network/api_client.dart';

/// خدمة المدفوعات — /api/payments (وحدة بلازور PaymentService).
/// عقد الأخطاء الموحّد: [ApiClient.decode] يرمي [ApiException] برسالة
/// الخادم العربية كما هي؛ لا ابتلاع صامت في أي دالة هنا، والشاشات
/// تعرض الرسالة للمستخدم.
class PaymentService {
  PaymentService._();
  static final PaymentService instance = PaymentService._();
  final ApiClient _api = ApiClient.instance;

  /// طرق الدفع القابلة للاختيار يدويًا (PaymentMethods.Selectable) —
  /// «Advance» نظامية فقط ولا تظهر في أي منتقٍ.
  static const List<Map<String, String>> selectableMethods = [
    {'value': 'Cash', 'label': 'نقدى'},
    {'value': 'Bank', 'label': 'تحويل بنكى'},
    {'value': 'Visa', 'label': 'فيزا'},
    {'value': 'InstaPay', 'label': 'InstaPay'},
    {'value': 'Credit', 'label': 'آجل'},
    {'value': 'Other', 'label': 'أخرى'},
  ];

  static String methodLabel(String? value) {
    for (final m in selectableMethods) {
      if (m['value'] == value) return m['label']!;
    }
    if (value == 'Advance') return 'سلفة مطبقة على الفاتورة';
    return value ?? '—';
  }

  Map<String, dynamic> _data(dynamic decoded) {
    if (decoded is Map && decoded['data'] is Map) {
      return Map<String, dynamic>.from(decoded['data'] as Map);
    }
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw const ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة من الخادم',
    );
  }

  /// قائمة المدفوعات — type: Sale | Purchase، مع البحث والفلاتر
  /// والترقيم. تعيد { items, totalCount, page, pageSize }.
  Future<Map<String, dynamic>> getPayments({
    required String type,
    String? search,
    String? from,
    String? to,
    String? method,
    int? cashBoxId,
    int? partyId,
    int? transactionId,
    int page = 1,
    int pageSize = 25,
  }) async {
    final res = await _api.get(
      '/api/payments',
      query: {
        'type': type,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (from != null) 'from': from,
        if (to != null) 'to': to,
        if (method != null) 'method': method,
        if (cashBoxId != null) 'cashBoxId': cashBoxId,
        if (partyId != null) 'partyId': partyId,
        if (transactionId != null) 'transactionId': transactionId,
        'page': page,
        'pageSize': pageSize,
      },
      forceRefresh: true,
    );
    return _data(_api.decode(res));
  }

  /// إحصائيات المدفوعات بنفس نطاق القائمة حرفيًا (النوع والبحث
  /// والتاريخ والطريقة والخزينة والطرف والفاتورة).
  Future<Map<String, dynamic>> getStats({
    required String type,
    String? search,
    String? from,
    String? to,
    String? method,
    int? cashBoxId,
    int? partyId,
    int? transactionId,
  }) async {
    final res = await _api.get(
      '/api/payments/stats',
      query: {
        'type': type,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        if (from != null) 'from': from,
        if (to != null) 'to': to,
        if (method != null) 'method': method,
        if (cashBoxId != null) 'cashBoxId': cashBoxId,
        if (partyId != null) 'partyId': partyId,
        if (transactionId != null) 'transactionId': transactionId,
      },
      forceRefresh: true,
    );
    return _data(_api.decode(res));
  }

  /// منتقي خزينة المدفوعات الضيق — نشطة فقط بلا أرصدة، وبوابته
  /// صلاحية عرض أو إضافة أو تعديل دفعة بحسب النوع، لا صلاحية خزينة.
  Future<List<Map<String, dynamic>>> getCashboxes({
    required String type,
  }) async {
    final res = await _api.get(
      '/api/payments/cashboxes',
      query: {'type': type},
      forceRefresh: true,
    );
    final decoded = _api.decode(res);
    final list = decoded is Map ? decoded['data'] : decoded;
    if (list is List) {
      return list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    throw const ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة من الخادم',
    );
  }

  /// بحث فواتير نموذج الإضافة — نوع التبويب، غير ملغاة وبها متبقٍ،
  /// 20 نتيجة كحد أقصى من الخادم.
  Future<List<Map<String, dynamic>>> searchInvoices({
    required String type,
    String? search,
  }) async {
    final res = await _api.get(
      '/api/payments/invoices',
      query: {
        'type': type,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
      forceRefresh: true,
    );
    final decoded = _api.decode(res);
    final list = decoded is Map ? decoded['data'] : decoded;
    if (list is List) {
      return list
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    throw const ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة من الخادم',
    );
  }

  /// إنشاء دفعة مستقلة لفاتورة — الخادم يفرض الخزينة وحد المتبقي
  /// وبوابة الإنشاء بحسب نوع الفاتورة.
  Future<Map<String, dynamic>> createPayment({
    required String type,
    required int transactionId,
    required double amount,
    required int cashBoxId,
    required String paymentMethod,
    String? paymentDate,
    String? notes,
  }) async {
    final res = await _api.post(
      '/api/payments',
      body: {
        'type': type,
        'transactionId': transactionId,
        'amount': amount,
        'cashBoxId': cashBoxId,
        'paymentMethod': paymentMethod,
        if (paymentDate != null) 'paymentDate': paymentDate,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return _data(_api.decode(res));
  }

  /// تعديل دفعة — حد الخادم: المتبقي الحالي + مبلغ الدفعة القديمة.
  Future<Map<String, dynamic>> updatePayment(
    int paymentId, {
    required double amount,
    required int cashBoxId,
    required String paymentMethod,
    String? paymentDate,
    String? notes,
  }) async {
    final res = await _api.put(
      '/api/payments/$paymentId',
      body: {
        'amount': amount,
        'cashBoxId': cashBoxId,
        'paymentMethod': paymentMethod,
        if (paymentDate != null) 'paymentDate': paymentDate,
        'notes': notes,
      },
    );
    return _data(_api.decode(res));
  }

  /// إلغاء دفعة — السبب إلزامي ويُحفظ في سجل التدقيق، والخادم يحذف
  /// الدفعة وحركتها ويعيد حساب الفاتورة (بوابة Delete حصرًا).
  Future<Map<String, dynamic>> deletePayment(
    int paymentId, {
    required String reason,
  }) async {
    final res = await _api.delete(
      '/api/payments/$paymentId',
      body: {'reason': reason},
    );
    return _data(_api.decode(res));
  }

  /// سند قبض/صرف الدفعة — رقم السند والتفقيط يولّدهما الخادم.
  Future<Map<String, dynamic>> getReceipt(int paymentId) async {
    final res = await _api.get(
      '/api/payments/$paymentId/receipt',
      forceRefresh: true,
    );
    return _data(_api.decode(res));
  }

  /// تحليل شرائح السداد 70/20/10 لفاتورة، مع توزيع مبلغ مقترح.
  Future<Map<String, dynamic>> getAnalysis(
    int transactionId, {
    double? amount,
    int? excludePaymentId,
    String? date,
  }) async {
    final res = await _api.get(
      '/api/payments/analysis/$transactionId',
      query: {
        if (amount != null && amount > 0) 'amount': amount,
        if (excludePaymentId != null) 'excludePaymentId': excludePaymentId,
        if (date != null) 'date': date,
      },
      forceRefresh: true,
    );
    return _data(_api.decode(res));
  }

  /// تحصيلات مستحقة — فواتير عليها متبقٍ مرتبة بالأقرب استحقاقًا.
  Future<Map<String, dynamic>> getDueCollections({
    required String type,
    String? search,
  }) async {
    final res = await _api.get(
      '/api/payments/due',
      query: {
        'type': type,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
      forceRefresh: true,
    );
    return _data(_api.decode(res));
  }

  /// وعود الدفع — قائمة بحسب النوع والحالة، مع عدّ المتأخر والمستحق اليوم.
  Future<Map<String, dynamic>> getPromises({
    required String type,
    String? status,
    int? transactionId,
  }) async {
    final res = await _api.get(
      '/api/payments/promises',
      query: {
        'type': type,
        if (status != null) 'status': status,
        if (transactionId != null) 'transactionId': transactionId,
      },
      forceRefresh: true,
    );
    return _data(_api.decode(res));
  }

  Future<Map<String, dynamic>> createPromise({
    required int transactionId,
    required String promiseDate,
    required double amount,
    String? notes,
  }) async {
    final res = await _api.post(
      '/api/payments/promises',
      body: {
        'transactionId': transactionId,
        'promiseDate': promiseDate,
        'amount': amount,
        if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
      },
    );
    return _data(_api.decode(res));
  }

  Future<Map<String, dynamic>> updatePromise(
    int promiseId, {
    String? status,
    String? promiseDate,
    double? amount,
    String? notes,
  }) async {
    final res = await _api.put(
      '/api/payments/promises/$promiseId',
      body: {
        if (status != null) 'status': status,
        if (promiseDate != null) 'promiseDate': promiseDate,
        if (amount != null) 'amount': amount,
        if (notes != null) 'notes': notes,
      },
    );
    return _data(_api.decode(res));
  }

  /// كشف حساب طرف — فواتيره ودفعاته ومتبقيه لنوع واحد.
  Future<Map<String, dynamic>> getPartyStatement({
    required int partyId,
    required String type,
  }) async {
    final res = await _api.get(
      '/api/payments/party-statement',
      query: {'partyId': partyId, 'type': type},
      forceRefresh: true,
    );
    return _data(_api.decode(res));
  }
}
