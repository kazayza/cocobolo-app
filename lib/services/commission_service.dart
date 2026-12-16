import '../core/network/api_client.dart';

/// خدمة العمولات — /api/commissions.
/// العقد كما هو في الـAPI (modules/commissions): القائمة بمرشحات
/// employeeId/year/month، وملخص شهري لكل موظف، وملخص موظف، وإنشاء،
/// واعتماد واحدة أو شهر كامل، وحذف. لا توجد نقطة تعديل.
/// ملحوظة بوابة: مسارات الوحدة في الـAPI تطلب جلسة صالحة فقط
/// (authenticate) بلا بوابة دور أو صلاحية؛ بوابة الشاشة في التطبيق
/// هي صلاحية frm_Commissions وأدوار إدارة الحسابات والموارد
/// (انظر PermissionService) — والفرض الخادمي غائب ويحتاج إغلاقًا
/// في الـAPI نفسه.
/// الأخطاء: [ApiClient.decode] يرمي [ApiException] برسالة الخادم
/// العربية كما هي، ولا ابتلاع صامت هنا إطلاقًا.
class CommissionService {
  final ApiClient _api = ApiClient.instance;

  List<Map<String, dynamic>> _rows(dynamic data) {
    final list = data is List
        ? data
        : (data is Map && data['data'] is List ? data['data'] as List : null);
    if (list == null) {
      throw const ApiException(
        statusCode: 200,
        message: 'استجابة غير متوقعة من الخادم عند جلب العمولات',
      );
    }
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Map<String, dynamic> _map(dynamic data) {
    if (data is Map && data['data'] is Map) {
      return Map<String, dynamic>.from(data['data'] as Map);
    }
    if (data is Map) return Map<String, dynamic>.from(data);
    throw const ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة من الخادم عند جلب ملخص العمولات',
    );
  }

  /// قائمة العمولات — GET /api/commissions بمرشحات اختيارية
  /// (employeeId/year/month). الصف يحمل بيانات التكليف واسم
  /// الموظف وتاريخ الفاتورة وإجماليها واسم العميل.
  Future<List<Map<String, dynamic>>> getCommissions({
    int? employeeId,
    int? year,
    int? month,
  }) async {
    final res = await _api.get(
      '/api/commissions',
      query: {
        'employeeId': employeeId,
        'year': year,
        'month': month,
      },
      forceRefresh: true,
    );
    return _rows(_api.decode(res));
  }

  /// ملخص شهر لكل موظف نشط — GET /api/commissions/summary/monthly
  /// (السنة والشهر إلزاميان في الخادم). يعيد كل الموظفين النشطين
  /// بمن فيهم من لا عمولة له في الشهر (أصفار).
  Future<List<Map<String, dynamic>>> getMonthlySummary({
    required int year,
    required int month,
  }) async {
    final res = await _api.get(
      '/api/commissions/summary/monthly',
      query: {'year': year, 'month': month},
      forceRefresh: true,
    );
    return _rows(_api.decode(res));
  }

  /// ملخص عمولات موظف — GET /api/commissions/summary/employee/:id
  /// بسنة اختيارية: عدد العمليات وإجمالي المبيعات والعمولة
  /// والمعتمد منها وقيد الاعتماد.
  Future<Map<String, dynamic>> getEmployeeSummary(
    int employeeId, {
    int? year,
  }) async {
    final res = await _api.get(
      '/api/commissions/summary/employee/$employeeId',
      query: {'year': year},
      forceRefresh: true,
    );
    return _map(_api.decode(res));
  }

  /// إنشاء تكليف عمولة — POST /api/commissions. الخادم يشترط
  /// transactionId وemployeeId وcommissionRate، ولا يحسب مبلغ
  /// العمولة بنفسه: ما يُرسل في commissionAmount هو ما يُحفظ
  /// (وغيابه يحفظ فارغًا)، لذا تحسبه الشاشة من قيمة الفاتورة
  /// والنسبة قبل الإرسال وتعرضه للمستخدم.
  Future<Map<String, dynamic>> createCommission({
    required int transactionId,
    required int employeeId,
    required int commissionMonth,
    required int commissionYear,
    required double transactionAmount,
    required double commissionRate,
    required double commissionAmount,
    required String createdBy,
  }) async {
    final res = await _api.post('/api/commissions', body: {
      'transactionId': transactionId,
      'employeeId': employeeId,
      'commissionMonth': commissionMonth,
      'commissionYear': commissionYear,
      'transactionAmount': transactionAmount,
      'commissionRate': commissionRate,
      'commissionAmount': commissionAmount,
      'createdBy': createdBy,
    });
    final data = _map(_api.decode(res));
    await _api.invalidateCache('/api/commissions');
    return data;
  }

  /// اعتماد عمولة واحدة — PUT /api/commissions/:id/approve،
  /// واسم المعتمد إلزامي في الخادم ويُحفظ مع وقت الاعتماد.
  Future<Map<String, dynamic>> approveCommission(
    int assignmentId, {
    required String approvedBy,
  }) async {
    final res = await _api.put(
      '/api/commissions/$assignmentId/approve',
      body: {'approvedBy': approvedBy},
    );
    final data = _map(_api.decode(res));
    await _api.invalidateCache('/api/commissions');
    return data;
  }

  /// اعتماد كل عمولات شهر قيد الاعتماد —
  /// PUT /api/commissions/approve/monthly.
  Future<Map<String, dynamic>> approveMonthly({
    required int year,
    required int month,
    required String approvedBy,
  }) async {
    final res = await _api.put('/api/commissions/approve/monthly', body: {
      'year': year,
      'month': month,
      'approvedBy': approvedBy,
    });
    final data = _map(_api.decode(res));
    await _api.invalidateCache('/api/commissions');
    return data;
  }

  /// حذف تكليف عمولة — DELETE /api/commissions/:id. الخادم يحذف
  /// أي صف بلا قيد؛ الشاشة تقصر الحذف على قيد الاعتماد فقط حتى
  /// لا يُمحى اعتماد قائم بضغطة.
  Future<Map<String, dynamic>> deleteCommission(int assignmentId) async {
    final res = await _api.delete('/api/commissions/$assignmentId');
    final data = _map(_api.decode(res));
    await _api.invalidateCache('/api/commissions');
    return data;
  }
}
