import '../core/network/api_client.dart';

/// خدمة كشف حساب العملاء والموردين — /api/reports/party-statement
/// (مرآة PartyStatementService في بلازور، الشكل النهائي
/// 2026-12-22). الخادم يفرض البوابة وحده: Admin وAccountManager
/// والمحاسب بصيغتي دوره (Account/Accountant) فقط، قبل أي رصيد.
/// البحث فقط: بلا نص بحث لا اقتراحات عند الفتح أو تبديل التبويب.
/// كل القراءات حديثة دائمًا (forceRefresh) لأنها أرصدة حساسة،
/// والأخطاء تصل برسالة الخادم العربية كما هي بلا ابتلاع صامت.
class PartyStatementService {
  final ApiClient _api = ApiClient.instance;

  static const String _base = '/api/reports/party-statement';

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

  List<Map<String, dynamic>> _rows(dynamic data, String key, String what) {
    final envelope = _map(data, what);
    final list = envelope[key];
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

  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  /// الفروع لفلتر الفرع — GET /branches: branchId وname.
  Future<List<Map<String, dynamic>>> getBranches() async {
    final res = await _api.get('$_base/branches', forceRefresh: true);
    return _rows(_api.decode(res), 'branches', 'الفروع');
  }

  /// بحث الأطراف بالاسم أو الهاتف — GET /parties.
  /// بلا نص بحث يعيد الخادم قائمة فارغة (بحث فقط، لا اقتراحات).
  Future<List<Map<String, dynamic>>> searchParties({
    required String kind,
    required String search,
  }) async {
    final res = await _api.get(
      '$_base/parties',
      query: {'kind': kind, 'search': search},
      forceRefresh: true,
    );
    return _rows(_api.decode(res), 'parties', 'نتائج البحث');
  }

  /// كشف حساب طرف واحد — GET /statement: الافتتاحي والختامي
  /// والمتأخر وآخر حركة، والحركات برصيدها الجاري، وأعمار
  /// الفواتير، وملخص الفواتير، ورابط ملخص الواتساب.
  Future<Map<String, dynamic>> getStatement({
    required String kind,
    required int partyId,
    DateTime? from,
    DateTime? to,
    int? branchId,
  }) async {
    final res = await _api.get(
      '$_base/statement',
      query: {
        'kind': kind,
        'partyId': partyId,
        if (from != null) 'from': _date(from),
        if (to != null) 'to': _date(to),
        if (branchId != null) 'branchId': branchId,
      },
      forceRefresh: true,
    );
    final data = _map(_api.decode(res), 'كشف الحساب');
    final statement = data['statement'];
    if (statement is Map) return Map<String, dynamic>.from(statement);
    throw const ApiException(
      statusCode: 200,
      message: 'استجابة غير متوقعة من الخادم عند جلب كشف الحساب',
    );
  }

  /// تقرير الأرصدة المجمع — GET /balances مرتبًا بالقيمة
  /// المطلقة للرصيد تنازليًا كما في بلازور.
  Future<List<Map<String, dynamic>>> getBalances({
    required String kind,
    String? search,
    int? branchId,
    bool onlyWithBalance = true,
  }) async {
    final res = await _api.get(
      '$_base/balances',
      query: {
        'kind': kind,
        if (search != null && search.isNotEmpty) 'search': search,
        if (branchId != null) 'branchId': branchId,
        'onlyWithBalance': onlyWithBalance ? '1' : '0',
      },
      forceRefresh: true,
    );
    return _rows(_api.decode(res), 'balances', 'تقرير الأرصدة');
  }
}
