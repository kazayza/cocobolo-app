import '../core/network/api_client.dart';

/// خدمة تقارير CRM والتقويم وملف العميل الموحد وسجل التواصلات —
/// /api/crm (Module J): تكافؤ موبايل لصفحات ويب CRM المبنية
/// (التقارير الاثنا عشر وفهرسها، تقويمي، سجل التواصلات، ملف
/// العميل الموحد) ببوابات بلازور نفسها خادميًا.
/// الأخطاء: [ApiClient.decode] يرمي [ApiException] برسالة الخادم
/// العربية كما هي، ولا ابتلاع صامت هنا إطلاقًا.
class CrmReportsService {
  final ApiClient _api = ApiClient.instance;

  static const String _base = '/api/crm';

  Map<String, dynamic> _map(dynamic data, String what) {
    if (data is Map) return Map<String, dynamic>.from(data);
    throw ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة من الخادم عند جلب $what',
    );
  }

  /// فهرس التقارير الاثني عشر وموظفو الفلتر.
  Future<Map<String, dynamic>> getReportsIndex() async {
    final res = await _api.get('$_base/reports', forceRefresh: true);
    return _map(_api.decode(res), 'تقارير CRM');
  }

  /// تقرير واحد بمفتاحه وفلاتر صفحته في الويب (فترة وموظف وحد أيام).
  Future<Map<String, dynamic>> getReport(
    String key, {
    String? from,
    String? to,
    int? employeeId,
    int? minDays,
  }) async {
    final res = await _api.get(
      '$_base/reports/$key',
      query: {
        'from': from,
        'to': to,
        'employeeId': employeeId,
        'minDays': minDays,
      },
      forceRefresh: true,
    );
    return _map(_api.decode(res), 'التقرير');
  }

  /// تقويمي لشهر محدد؛ اختيار الموظف للمدير فقط خادميًا.
  Future<Map<String, dynamic>> getCalendar({
    String? month,
    int? employeeId,
  }) async {
    final res = await _api.get(
      '$_base/calendar',
      query: {'month': month, 'employeeId': employeeId},
      forceRefresh: true,
      // تجميع مهام شهر كامل أثقل من طلب عادي؛ مهلة أطول حتى لا
      // يسقط الطلب بمهلة الـ15 ثانية العامة قبل رد الخادم.
      timeout: const Duration(seconds: 45),
    );
    return _map(_api.decode(res), 'التقويم');
  }

  /// سجل التواصلات العام بفلاتر صفحة الويب ومؤشراته.
  Future<Map<String, dynamic>> getInteractionLog({
    String? search,
    int? employeeId,
    int? sourceId,
    int? statusId,
    int? stageAfterId,
    String? dateFrom,
    String? dateTo,
    bool stageChangesOnly = false,
    bool noFollowUpOnly = false,
    bool futureOnly = false,
    int page = 1,
    int pageSize = 25,
  }) async {
    final res = await _api.get(
      '$_base/interactions/log',
      query: {
        'search': search,
        'employeeId': employeeId,
        'sourceId': sourceId,
        'statusId': statusId,
        'stageAfterId': stageAfterId,
        'dateFrom': dateFrom,
        'dateTo': dateTo,
        if (stageChangesOnly) 'stageChangesOnly': 'true',
        if (noFollowUpOnly) 'noFollowUpOnly': 'true',
        if (futureOnly) 'futureOnly': 'true',
        'page': page,
        'pageSize': pageSize,
      },
      forceRefresh: true,
    );
    return _map(_api.decode(res), 'سجل التواصلات');
  }

  /// قوائم فلاتر سجل التواصلات (مصادر وحالات ومراحل وموظفون).
  Future<Map<String, dynamic>> getInteractionOptions() async {
    final res = await _api.get(
      '$_base/interactions/log/options',
      forceRefresh: true,
    );
    return _map(_api.decode(res), 'قوائم الفلاتر');
  }

  /// بحث عملاء ملف العميل الموحد بالاسم أو الهاتف.
  Future<List<Map<String, dynamic>>> searchCustomers(String query) async {
    final res = await _api.get(
      '$_base/customers/search',
      query: {'q': query},
      forceRefresh: true,
    );
    final data = _map(_api.decode(res), 'بحث العملاء');
    final list = data['customers'];
    if (list is! List) return [];
    return list
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// ملف العميل الموحد بأقسامه وتبويباته حسب الصلاحيات.
  Future<Map<String, dynamic>> getClientFile(int partyId) async {
    final res = await _api.get('$_base/customers/$partyId', forceRefresh: true);
    return _map(_api.decode(res), 'ملف العميل');
  }
}
