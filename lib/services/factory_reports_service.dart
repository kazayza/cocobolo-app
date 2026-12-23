import '../core/network/api_client.dart';

/// خدمة مركز تقارير المصنع ولوحة متابعة التصنيع وإدارة المراحل
/// — /api/factory-reports (MODULE I).
/// البوابات وحجب المبالغ على الخادم: التقرير المقيد لا يصل
/// أصلًا لغير صاحبه، والتكلفة والأسعار والجزاءات تصل «محجوبة»
/// كما في بلازور. التصدير هنا من نفس DTO المحجوب الذي وصل
/// الشاشة، فلا يفتح بابًا خلفيًا لأي رقم.
/// الأخطاء: [ApiClient.decode] يرمي [ApiException] برسالة
/// الخادم العربية كما هي.
class FactoryReportsService {
  final ApiClient _api = ApiClient.instance;

  static const String _base = '/api/factory-reports';

  Map<String, dynamic> _map(dynamic data, String what) {
    if (data is Map && data['data'] is Map) {
      return Map<String, dynamic>.from(data['data'] as Map);
    }
    if (data is Map) return Map<String, dynamic>.from(data);
    throw ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة من الخادم عند جلب $what',
    );
  }

  Map<String, dynamic> _inner(
    Map<String, dynamic> data,
    String key,
    String what,
  ) {
    final inner = data[key];
    if (inner is Map) return Map<String, dynamic>.from(inner);
    throw ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة من الخادم عند جلب $what',
    );
  }

  /// مركز تقارير المصنع — GET /center بفلاتر الفترة والقسم
  /// والمسؤول والحالة والبحث. اللوحة التنفيذية والتقارير
  /// السبعة ببوابات المستخدم، وكل رقم يفتح تقريره مفلترًا.
  Future<Map<String, dynamic>> getCenter({
    String? from,
    String? to,
    String? dept,
    String? responsible,
    String? status,
    String? search,
  }) async {
    final res = await _api.get(
      '$_base/center',
      query: {
        'from': from,
        'to': to,
        'dept': dept,
        'responsible': responsible,
        'status': status,
        'search': search,
      },
      forceRefresh: true,
    );
    return _inner(_map(_api.decode(res), 'مركز تقارير المصنع'), 'center',
        'مركز تقارير المصنع');
  }

  /// لوحة متابعة التصنيع — GET /production-dashboard: كل أمر
  /// تنفيذ وصيانة بمرحلته الحالية وما اكتمل وما تبقّى والتأخير.
  /// لا مبالغ في أي صف.
  Future<Map<String, dynamic>> getProductionDashboard() async {
    final res = await _api.get(
      '$_base/production-dashboard',
      forceRefresh: true,
    );
    return _inner(_map(_api.decode(res), 'متابعة التصنيع'), 'dashboard',
        'متابعة التصنيع');
  }

  /// إدارة المراحل — GET /stage-management (الأدمن فقط):
  /// المراحل العشر الثابتة بإعداداتها وقائمة الإسناد.
  Future<Map<String, dynamic>> getStageManagement() async {
    final res = await _api.get(
      '$_base/stage-management',
      forceRefresh: true,
    );
    return _inner(_map(_api.decode(res), 'إدارة المراحل'), 'catalog',
        'إدارة المراحل');
  }

  /// حفظ إعداد مرحلة واحد — PUT /stage-management/:id بحقل
  /// واحد (standardDays أو sortOrder أو
  /// defaultResponsibleEmployeeId أو defaultQualityEmployeeId)،
  /// والقيمة الفارغة إزالة، كما يحفظ بلازور كل حقل وحده.
  Future<Map<String, dynamic>> saveStageSetting(
    int stageId,
    String field,
    int? value,
  ) async {
    final res = await _api.put(
      '$_base/stage-management/$stageId',
      body: {field: value},
    );
    final data =
        _map(_api.decode(res, allowEmpty: true) ?? const {}, 'إعداد المرحلة');
    await _api.invalidateCache(_base);
    return data;
  }
}
