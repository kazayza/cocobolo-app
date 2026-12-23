import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/network/api_client.dart';

/// خدمة وحدة L — إكمالات التطابق المتنوعة: إدارة B2B، سجل
/// التدقيق، لوحة التسويق، متغيرات المنتج، الفروع وبيانات
/// الشركة، كتالوج الصلاحيات ونسخها، سلف العملاء، أنواع
/// الشكاوى وتصديرها. كلها عبر ApiClient الموحد (Bearer
/// ومهلة ورسائل عربية)، والقراءات الحساسة forceRefresh.
class MiscService {
  MiscService._();
  static final MiscService instance = MiscService._();

  final ApiClient _api = ApiClient.instance;

  Map<String, dynamic> _map(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  List<Map<String, dynamic>> _list(dynamic value) => value is List
      ? value
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList()
      : <Map<String, dynamic>>[];

  dynamic _data(dynamic decoded) =>
      decoded is Map && decoded.containsKey('data')
          ? decoded['data']
          : decoded;

  Future<Map<String, dynamic>> _getMap(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final response =
        await _api.get(path, query: query, forceRefresh: true);
    return _map(_data(_api.decode(response)));
  }

  Future<List<Map<String, dynamic>>> _getList(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final response =
        await _api.get(path, query: query, forceRefresh: true);
    return _list(_data(_api.decode(response)));
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final http.Response response;
    switch (method) {
      case 'POST':
        response = await _api.post(path, body: body);
        break;
      case 'PUT':
        response = await _api.put(path, body: body);
        break;
      case 'DELETE':
        response = await _api.delete(path, body: body);
        break;
      default:
        throw ArgumentError('طريقة غير مدعومة: $method');
    }
    final decoded = _api.decode(response);
    final result = _map(decoded);
    if (result['message'] == null && decoded is Map) {
      result['message'] = decoded['message'];
    }
    return result;
  }

  /// جلب ملف CSV خام (تصدير التدقيق/الشكاوى) لمشاركته.
  Future<List<int>> getCsvBytes(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final response =
        await _api.get(path, query: query, forceRefresh: true);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      // decode يرمي ApiException برسالة الخادم العربية.
      _api.decode(response);
    }
    return response.bodyBytes;
  }

  // ── إدارة B2B ─────────────────────────────────────────────
  Future<Map<String, dynamic>> b2bDashboard() =>
      _getMap('/api/b2b-admin/dashboard');

  Future<List<Map<String, dynamic>>> b2bRequests({
    String? status,
    String? search,
  }) =>
      _getList('/api/b2b-admin/requests', query: {
        'status': status,
        'search': search,
      });

  Future<Map<String, dynamic>> b2bRequest(int id) =>
      _getMap('/api/b2b-admin/requests/$id');

  Future<Map<String, dynamic>> b2bCreateRequest(
    Map<String, dynamic> body,
  ) =>
      _send('POST', '/api/b2b-admin/requests', body: body);

  Future<Map<String, dynamic>> b2bUpdateStatus(
    int id,
    Map<String, dynamic> body,
  ) =>
      _send('PUT', '/api/b2b-admin/requests/$id/status', body: body);

  Future<List<Map<String, dynamic>>> b2bPortalUsers() =>
      _getList('/api/b2b-admin/portal-users');

  Future<Map<String, dynamic>> b2bSavePortalUser(
    Map<String, dynamic> body,
  ) =>
      _send('POST', '/api/b2b-admin/portal-users', body: body);

  Future<Map<String, dynamic>> b2bSetPortalUserActive(
    int id,
    bool isActive,
  ) =>
      _send('PUT', '/api/b2b-admin/portal-users/$id/active',
          body: {'isActive': isActive});

  Future<Map<String, dynamic>> b2bLookups({
    String? search,
    String? productSearch,
    int? partyId,
  }) =>
      _getMap('/api/b2b-admin/lookups', query: {
        'search': search,
        'productSearch': productSearch,
        'partyId': partyId,
      });

  // ── سجل التدقيق ───────────────────────────────────────────
  Future<Map<String, dynamic>> auditDashboard({int days = 30}) =>
      _getMap('/api/audit/dashboard', query: {'days': days});

  Future<Map<String, dynamic>> auditLookups() =>
      _getMap('/api/audit/lookups');

  Future<Map<String, dynamic>> auditLogs(
    Map<String, String> query,
  ) =>
      _getMap('/api/audit', query: query);

  Future<Map<String, dynamic>> auditLog(int id) =>
      _getMap('/api/audit/$id');

  // ── لوحة التسويق ──────────────────────────────────────────
  Future<Map<String, dynamic>> marketingDashboard({
    required String dateFrom,
    required String dateTo,
    String channel = 'all',
  }) =>
      _getMap('/api/marketing', query: {
        'dateFrom': dateFrom,
        'dateTo': dateTo,
        'channel': channel,
      });

  // ── متغيرات المنتج ────────────────────────────────────────
  Future<List<Map<String, dynamic>>> productVariableLists() =>
      _getList('/api/product-variables/lists');

  Future<Map<String, dynamic>> addProductVariableList(String nameAr) =>
      _send('POST', '/api/product-variables/lists',
          body: {'nameAr': nameAr});

  Future<Map<String, dynamic>> renameProductVariableList(
    int id,
    String nameAr,
  ) =>
      _send('PUT', '/api/product-variables/lists/$id',
          body: {'nameAr': nameAr});

  Future<Map<String, dynamic>> removeProductVariableList(int id) =>
      _send('DELETE', '/api/product-variables/lists/$id');

  Future<Map<String, dynamic>> addProductVariableOption(
    int listId,
    String nameAr,
  ) =>
      _send('POST', '/api/product-variables/lists/$listId/options',
          body: {'nameAr': nameAr});

  Future<Map<String, dynamic>> renameProductVariableOption(
    int id,
    String nameAr,
  ) =>
      _send('PUT', '/api/product-variables/options/$id',
          body: {'nameAr': nameAr});

  Future<Map<String, dynamic>> removeProductVariableOption(int id) =>
      _send('DELETE', '/api/product-variables/options/$id');

  // ── الفروع وبيانات الشركة ─────────────────────────────────
  Future<Map<String, dynamic>> branches() => _getMap('/api/branches');

  Future<Map<String, dynamic>> createBranch(Map<String, dynamic> body) =>
      _send('POST', '/api/branches', body: body);

  Future<Map<String, dynamic>> updateBranch(
    int id,
    Map<String, dynamic> body,
  ) =>
      _send('PUT', '/api/branches/$id', body: body);

  Future<Map<String, dynamic>> toggleBranch(int id, bool isActive) =>
      _send('PUT', '/api/branches/$id/active',
          body: {'isActive': isActive});

  Future<Map<String, dynamic>> companyInfo() async {
    final response =
        await _api.get('/api/settings/company', forceRefresh: true);
    return _map(_data(_api.decode(response)));
  }

  Future<Map<String, dynamic>> updateCompanyInfo(
    Map<String, dynamic> body,
  ) =>
      _send('PUT', '/api/settings/company', body: body);

  // ── كتالوج الصلاحيات ونسخها ───────────────────────────────
  Future<List<Map<String, dynamic>>> permissionsCatalog() =>
      _getList('/api/admin/permissions');

  Future<Map<String, dynamic>> createPermission(
    Map<String, dynamic> body,
  ) =>
      _send('POST', '/api/admin/permissions', body: body);

  Future<Map<String, dynamic>> updatePermission(
    int id,
    Map<String, dynamic> body,
  ) =>
      _send('PUT', '/api/admin/permissions/$id', body: body);

  Future<Map<String, dynamic>> deletePermission(int id) =>
      _send('DELETE', '/api/admin/permissions/$id');

  Future<List<Map<String, dynamic>>> adminUsers() =>
      _getList('/api/admin/users');

  Future<Map<String, dynamic>> copyUserPermissions({
    required int targetUserId,
    required int sourceUserId,
  }) =>
      _send('POST', '/api/admin/users/$targetUserId/permissions/copy',
          body: {'sourceUserId': sourceUserId});

  // ── سلف العملاء ───────────────────────────────────────────
  Future<List<Map<String, dynamic>>> searchClients(String query) async {
    final response = await _api.get(
      '/api/clients/search',
      query: {'q': query},
      forceRefresh: true,
    );
    return _list(_data(_api.decode(response)));
  }

  Future<List<Map<String, dynamic>>> clientAdvances(int partyId) async {
    final response = await _api.get(
      '/api/clients/$partyId/advances',
      forceRefresh: true,
    );
    return _list(_data(_api.decode(response)));
  }

  Future<Map<String, dynamic>> addClientAdvance(
    int partyId, {
    required double amount,
    required String description,
    String? notes,
  }) =>
      _send('POST', '/api/clients/$partyId/advances', body: {
        'amount': amount,
        'description': description,
        'notes': notes,
      });

  Future<Map<String, dynamic>> deleteClientAdvance(
    int partyId,
    int chargeId,
  ) =>
      _send('DELETE', '/api/clients/$partyId/advances/$chargeId');

  // ── أنواع الشكاوى ─────────────────────────────────────────
  Future<List<Map<String, dynamic>>> complaintTypesAll() =>
      _getList('/api/complaints/types/all');

  Future<Map<String, dynamic>> createComplaintType(
    Map<String, dynamic> body,
  ) =>
      _send('POST', '/api/complaints/types', body: body);

  Future<Map<String, dynamic>> updateComplaintType(
    int id,
    Map<String, dynamic> body,
  ) =>
      _send('PUT', '/api/complaints/types/$id', body: body);

  Future<Map<String, dynamic>> deleteComplaintType(int id) =>
      _send('DELETE', '/api/complaints/types/$id');
}

/// فك ترميز JSON دفاعي لعرض OldData/NewData في التدقيق.
Map<String, dynamic>? tryDecodeJson(dynamic value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  final text = value?.toString().trim() ?? '';
  if (text.isEmpty) return null;
  try {
    final decoded = jsonDecode(text);
    return decoded is Map
        ? Map<String, dynamic>.from(decoded)
        : null;
  } catch (_) {
    return null;
  }
}
