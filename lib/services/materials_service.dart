import '../core/network/api_client.dart';

/// خدمة خامات المصنع — /api/materials.
/// مرآة وحدة الخامات في بلازور: لوحة وكتالوج وأرصدة وحركات
/// وطلبات شراء واعتمادها وفواتير شراء واستلامها ومورّدوها.
/// قاعدة الرؤية الصلبة يفرضها الخادم قبل أي استعلام: فواتير
/// الشراء وأسعارها وبنودها للأدمن ومدير الحسابات والمحاسب
/// وصلاحية المصنع فقط — المعرض والمبيعات يرجع لهما 403 بلا
/// أي بيانات. نماذج الطلب والاستلام كميات فقط بلا أسعار.
/// الأخطاء: [ApiClient.decode] يرمي [ApiException] برسالة
/// الخادم العربية كما هي. بعد كل كتابة يُبطَل كاش النطاق.
class MaterialsService {
  final ApiClient _api = ApiClient.instance;

  static const String _base = '/api/materials';

  Map<String, dynamic> _map(dynamic data, String what) {
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String && data.trim().isNotEmpty) {
      return {'message': data.trim()};
    }
    throw ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة من الخادم عند جلب $what',
    );
  }

  Future<Map<String, dynamic>> _get(
    String path,
    String what, {
    Map<String, dynamic>? query,
  }) async {
    final res = await _api.get(path, query: query, forceRefresh: true);
    return _map(_api.decode(res), what);
  }

  Future<Map<String, dynamic>> _write(
    Future<dynamic> Function() call,
    String what,
  ) async {
    final res = await call();
    final data = _map(_api.decode(res, allowEmpty: true) ?? const {}, what);
    await _api.invalidateCache(_base);
    return data;
  }

  // ═══ لوحة خامات المصنع ═══

  /// عدّادات حقيقية من الخادم؛ مال المشتريات وقيمة المخزون
  /// يصلان null لغير أصحابهما فلا تُرسم بلاطتاهما.
  Future<Map<String, dynamic>> getSummary() =>
      _get('$_base/summary', 'لوحة خامات المصنع');

  // ═══ كتالوج الخامات ═══

  Future<Map<String, dynamic>> getCatalog({String? search}) => _get(
        '$_base/catalog',
        'كتالوج الخامات',
        query: {'search': search},
      );

  Future<Map<String, dynamic>> createMaterial(Map<String, dynamic> body) =>
      _write(() => _api.post('$_base/catalog', body: body), 'إضافة الخامة');

  Future<Map<String, dynamic>> updateMaterial(
    int materialId,
    Map<String, dynamic> body,
  ) =>
      _write(
        () => _api.put('$_base/catalog/$materialId', body: body),
        'تعديل الخامة',
      );

  /// آخر سعر شراء تلميحًا في نموذج الفاتورة (بوابة عرض الفواتير).
  Future<Map<String, dynamic>> getLastPrice(int materialId) =>
      _get('$_base/catalog/$materialId/last-price', 'آخر سعر شراء');

  // ═══ مخازن الخامات ═══

  Future<Map<String, dynamic>> getWarehouses() =>
      _get('$_base/warehouses', 'مخازن الخامات');

  Future<Map<String, dynamic>> getFactoryWarehouses() =>
      _get('$_base/warehouses/factory', 'مخازن فرع المصنع');

  Future<Map<String, dynamic>> designateWarehouse(int warehouseId) => _write(
        () => _api.post('$_base/warehouses/$warehouseId/designate'),
        'تعيين المخزن',
      );

  Future<Map<String, dynamic>> undesignateWarehouse(int warehouseId) =>
      _write(
        () => _api.delete('$_base/warehouses/$warehouseId/designate'),
        'إلغاء تعيين المخزن',
      );

  // ═══ أرصدة الخامات وحركاتها ═══

  /// أسعار الحركات تصل null لغير الأدمن ومدير الحسابات والمحاسب.
  Future<Map<String, dynamic>> getStock(int warehouseId) =>
      _get('$_base/stock/$warehouseId', 'أرصدة الخامات وحركاتها');

  // ═══ مورّدو الخامات ═══

  Future<Map<String, dynamic>> searchSuppliers({String? search}) => _get(
        '$_base/suppliers',
        'مورّدي الخامات',
        query: {'search': search},
      );

  Future<Map<String, dynamic>> createQuickSupplier(
    Map<String, dynamic> body,
  ) =>
      _write(() => _api.post('$_base/suppliers', body: body), 'إضافة المورّد');

  // ═══ فواتير شراء الخامات ═══

  Future<Map<String, dynamic>> getInvoices({
    String? search,
    String? from,
    String? to,
    bool? received,
  }) =>
      _get(
        '$_base/invoices',
        'فواتير شراء الخامات',
        query: {
          'search': search,
          'from': from,
          'to': to,
          'received': received == null ? null : (received ? 1 : 0),
        },
      );

  Future<Map<String, dynamic>> getInvoice(int invoiceId) =>
      _get('$_base/invoices/$invoiceId', 'فاتورة شراء الخامات');

  Future<Map<String, dynamic>> getNextInvoiceNumber() =>
      _get('$_base/invoices/next-number', 'رقم الفاتورة');

  Future<Map<String, dynamic>> createInvoice(Map<String, dynamic> body) =>
      _write(() => _api.post('$_base/invoices', body: body), 'إنشاء الفاتورة');

  Future<Map<String, dynamic>> updateInvoice(
    int invoiceId,
    Map<String, dynamic> body,
  ) =>
      _write(
        () => _api.put('$_base/invoices/$invoiceId', body: body),
        'تعديل الفاتورة',
      );

  Future<Map<String, dynamic>> cancelInvoice(int invoiceId) => _write(
        () => _api.post('$_base/invoices/$invoiceId/cancel'),
        'إلغاء الفاتورة',
      );

  // ═══ استلام شراء الخامات (كميات فقط) ═══

  Future<Map<String, dynamic>> getReceipts() =>
      _get('$_base/receipts', 'فواتير بانتظار الاستلام');

  Future<Map<String, dynamic>> getReceipt(int invoiceId) =>
      _get('$_base/receipts/$invoiceId', 'فاتورة الاستلام');

  Future<Map<String, dynamic>> receiveInvoice(
    int invoiceId, {
    String? notes,
  }) =>
      _write(
        () => _api.post(
          '$_base/receipts/$invoiceId/receive',
          body: {
            if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
          },
        ),
        'استلام الفاتورة',
      );

  // ═══ طلبات شراء الخامات ═══

  Future<Map<String, dynamic>> getRequests({String? status}) => _get(
        '$_base/requests',
        'طلبات شراء الخامات',
        query: {'status': status},
      );

  Future<Map<String, dynamic>> getRequest(int requestId) =>
      _get('$_base/requests/$requestId', 'طلب شراء الخامات');

  Future<Map<String, dynamic>> getRequestOptions() =>
      _get('$_base/requests/options', 'خيارات طلب الشراء');

  Future<Map<String, dynamic>> createRequest(Map<String, dynamic> body) =>
      _write(() => _api.post('$_base/requests', body: body), 'حفظ الطلب');

  Future<Map<String, dynamic>> updateRequest(
    int requestId,
    Map<String, dynamic> body,
  ) =>
      _write(
        () => _api.put('$_base/requests/$requestId', body: body),
        'حفظ الطلب',
      );

  Future<Map<String, dynamic>> submitRequest(int requestId) => _write(
        () => _api.post('$_base/requests/$requestId/submit'),
        'إرسال الطلب',
      );

  Future<Map<String, dynamic>> factoryReviewRequest(
    int requestId, {
    required bool pass,
    String? note,
  }) =>
      _write(
        () => _api.post(
          '$_base/requests/$requestId/factory-review',
          body: {
            'pass': pass,
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
          },
        ),
        'مراجعة المصنع',
      );

  Future<Map<String, dynamic>> approveRequest(
    int requestId,
    List<Map<String, dynamic>> lines,
  ) =>
      _write(
        () => _api.post(
          '$_base/requests/$requestId/approve',
          body: {'lines': lines},
        ),
        'اعتماد الكميات',
      );

  Future<Map<String, dynamic>> rejectRequest(
    int requestId, {
    required String reason,
  }) =>
      _write(
        () => _api.post(
          '$_base/requests/$requestId/reject',
          body: {'reason': reason.trim()},
        ),
        'رفض الطلب',
      );

  Future<Map<String, dynamic>> cancelRequest(int requestId) => _write(
        () => _api.post('$_base/requests/$requestId/cancel'),
        'إلغاء الطلب',
      );
}
