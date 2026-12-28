import '../core/network/api_client.dart';

class AdditionalChargeService {
  final ApiClient _api = ApiClient.instance;

  Map<String, dynamic> _map(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return <String, dynamic>{};
  }

  List<Map<String, dynamic>> _list(dynamic value) {
    if (value is! List) return <Map<String, dynamic>>[];
    return value
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> getCharges({
    String? search,
    String? type,
    bool advanceLike = false,
    String? status,
    int? partyId,
    bool unappliedOnly = false,
    DateTime? dateFrom,
    DateTime? dateTo,
    int page = 1,
    int limit = 25,
  }) async {
    final response =
        await _api.get('/api/additional-charges', forceRefresh: true, query: {
      'search': search,
      'type': type,
      'advanceLike': advanceLike ? true : null,
      'status': status,
      'partyId': partyId,
      'unappliedOnly': unappliedOnly ? true : null,
      'dateFrom': dateFrom?.toIso8601String(),
      'dateTo': dateTo?.toIso8601String(),
      'page': page,
      'limit': limit,
    });
    final decoded = _api.decode(response);
    final root = _map(decoded);
    final rawData = root['data'] ?? decoded;
    // لا نفترض شكلًا واحدًا للاستجابة: الباك الحالي يرجع
    // data.rows، وأي شكل قديم/بديل (قائمة مباشرة أو items/charges)
    // يجب ألا يحوّل الشاشة إلى فراغ صامت.
    final data = rawData is List
        ? <String, dynamic>{'rows': rawData}
        : _map(rawData);
    data['rows'] = _list(
      data['rows'] ?? data['items'] ?? data['charges'] ?? root['rows'],
    );
    data['stats'] = _map(data['stats'] ?? root['stats']);
    data['pagination'] = _map(data['pagination'] ?? root['pagination']);
    if ((data['pagination'] as Map).isEmpty) {
      data['pagination'] = <String, dynamic>{
        'page': page,
        'limit': limit,
        'total': (data['rows'] as List).length,
        'hasMore': false,
      };
    }
    data['capabilities'] = _map(data['capabilities'] ?? root['capabilities']);
    return data;
  }

  Future<Map<String, dynamic>> getCharge(int id) async {
    final response =
        await _api.get('/api/additional-charges/$id', forceRefresh: true);
    return _map(_map(_api.decode(response))['data']);
  }

  Future<Map<String, dynamic>> getReceipt(int id) async {
    final response = await _api.get('/api/additional-charges/$id/receipt',
        forceRefresh: true);
    return _map(_map(_api.decode(response))['data']);
  }

  Future<Map<String, dynamic>> getLookups({
    String search = '',
    int? partyId,
    String invoiceSearch = '',
  }) async {
    final response = await _api.get('/api/additional-charges/lookups/form',
        forceRefresh: true,
        query: {
          'search': search,
          'partyId': partyId,
          'invoiceSearch': invoiceSearch,
        });
    final data = _map(_map(_api.decode(response))['data']);
    data['parties'] = _list(data['parties']);
    data['cashboxes'] = _list(data['cashboxes']);
    data['invoices'] = _list(data['invoices']);
    return data;
  }

  Future<Map<String, dynamic>> create(Map<String, dynamic> body) async {
    final response = await _api.post('/api/additional-charges', body: body);
    return _map(_api.decode(response));
  }

  Future<Map<String, dynamic>> update(
    int id,
    Map<String, dynamic> body,
  ) async {
    final response = await _api.put('/api/additional-charges/$id', body: body);
    return _map(_api.decode(response));
  }

  Future<Map<String, dynamic>> delete(int id) async {
    final response = await _api.delete('/api/additional-charges/$id');
    return _map(_api.decode(response));
  }

  Future<Map<String, dynamic>> applyToInvoice({
    required int id,
    required int transactionId,
  }) async {
    final response = await _api.post(
      '/api/additional-charges/$id/apply',
      body: {'transactionId': transactionId},
    );
    return _map(_api.decode(response));
  }

  /// اعتماد رسم تعديل تسليم معلّق بمبلغ نهائي (Item 13)
  Future<Map<String, dynamic>> approveModification({
    required int id,
    required double amount,
  }) async {
    final response = await _api.post(
      '/api/additional-charges/$id/approve-modification',
      body: {'amount': amount},
    );
    return _map(_api.decode(response));
  }

  /// رفض رسم تعديل تسليم معلّق بسبب إلزامي
  Future<Map<String, dynamic>> rejectModification({
    required int id,
    required String reason,
  }) async {
    final response = await _api.post(
      '/api/additional-charges/$id/reject-modification',
      body: {'reason': reason},
    );
    return _map(_api.decode(response));
  }

  /// تحصيل رسم تعديل معتمَد في خزينة
  Future<Map<String, dynamic>> collectModification({
    required int id,
    int? cashBoxId,
  }) async {
    final response = await _api.post(
      '/api/additional-charges/$id/collect-modification',
      body: {'cashBoxId': cashBoxId},
    );
    return _map(_api.decode(response));
  }

  Future<Map<String, dynamic>> markNonRefundable({
    required int id,
    required String reason,
  }) async {
    final response = await _api.post(
      '/api/additional-charges/$id/non-refundable',
      body: {'reason': reason},
    );
    return _map(_api.decode(response));
  }
}
