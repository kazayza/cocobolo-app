import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../constants.dart';
import '../core/auth/session_service.dart';
import '../core/network/api_client.dart';

/// خدمة تكافؤ الموارد البشرية (Module K) — معالجة البصمة
/// والتقارير الشهرية ورواتب فرعًا فرعًا و«حضوري/إعفاءاتي».
/// عقد الأخطاء موحّد: رسالة الخادم العربية كما هي، بلا ابتلاع.
class HrParityService {
  final ApiClient _api = ApiClient.instance;

  Map<String, dynamic> _dataMap(dynamic res, String action) {
    final data = _api.decode(res);
    if (data is Map && data['success'] == true) {
      return Map<String, dynamic>.from(data);
    }
    final message = data is Map
        ? (data['message']?.toString() ?? 'فشل $action')
        : 'استجابة غير متوقعة من الخادم عند $action';
    throw ApiException(statusCode: 200, message: message);
  }

  List<Map<String, dynamic>> _rows(dynamic value) => value is List
      ? value
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList()
      : <Map<String, dynamic>>[];

  // ── فروع الرواتب ولوحة تقدم الشهر ──────────────────────────

  /// الفروع النشطة + «بدون فرع» (BranchID صفر).
  Future<List<Map<String, dynamic>>> getPayrollBranches() async {
    final res = await _api.get('/api/payroll/branches', forceRefresh: true);
    return _rows(_dataMap(res, 'تحميل الفروع')['data']);
  }

  Future<List<Map<String, dynamic>>> getBranchBoard(String month) async {
    final res = await _api.get(
      '/api/payroll/branch-board',
      query: {'month': month},
      forceRefresh: true,
    );
    return _rows(_dataMap(res, 'تحميل لوحة تقدم الفروع')['data']);
  }

  /// حساب رواتب فرع واحد بلا حفظ — الفرع إلزامي.
  Future<List<Map<String, dynamic>>> calculateBranch(
    String month,
    int branchId,
  ) async {
    final res = await _api.post('/api/payroll/calculate', body: {
      'month': month,
      'branchId': branchId,
    });
    return _rows(_dataMap(res, 'حساب الرواتب')['data']);
  }

  /// حفظ كشف فرع واحد للمراجعة مع مكافأة داخل الراتب لكل مختار.
  Future<Map<String, dynamic>> createBranchRun({
    required String month,
    required int branchId,
    required List<Map<String, dynamic>> items,
  }) async {
    final res = await _api.post('/api/payroll/runs', body: {
      'month': month,
      'branchId': branchId,
      'items': items,
    });
    final data = _dataMap(res, 'حفظ كشف الرواتب');
    return Map<String, dynamic>.from(data['data'] as Map? ?? {});
  }

  Future<void> rejectPayroll(int payrollId, {String? reason}) async {
    final res = await _api.post('/api/payroll/$payrollId/reject', body: {
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
    _dataMap(res, 'رفض المرتب');
  }

  // ── التقارير الشهرية ──────────────────────────────────────

  Future<Map<String, dynamic>> getPayrollMonthlyReport({
    required String month,
    int? branchId,
  }) async {
    final res = await _api.get(
      '/api/payroll/monthly-report',
      query: {'month': month, 'branchId': branchId},
      forceRefresh: true,
    );
    final data = _dataMap(res, 'تحميل تقرير الرواتب الشهري')['data'];
    return Map<String, dynamic>.from(data as Map? ?? {});
  }

  /// أقسام الموظفين الحقيقية من قوائم الموظفين في الباك
  /// (`GET /api/employees/lookups`: قيم Department المميزة).
  Future<List<String>> getDepartments() async {
    final res = await _api.get('/api/employees/lookups', forceRefresh: true);
    final data = _api.decode(res);
    final values = data is Map ? data['departments'] : null;
    if (values is! List) return <String>[];
    final departments = values
        .map((value) => value.toString().trim())
        .where((value) => value.isNotEmpty && value != 'null')
        .toSet()
        .toList()
      ..sort();
    return departments;
  }

  Future<Map<String, dynamic>> getAttendanceMonthlyReport({
    required String month,
    int? branchId,
    String? department,
  }) async {
    final res = await _api.get(
      '/api/attendance/monthly-report',
      query: {'month': month, 'branchId': branchId, 'department': department},
      forceRefresh: true,
    );
    final data = _dataMap(res, 'تحميل تقرير الحضور الشهري')['data'];
    return Map<String, dynamic>.from(data as Map? ?? {});
  }

  // ── معالجة البصمة ─────────────────────────────────────────

  Future<Map<String, dynamic>> previewBiometricProcess({
    required String from,
    required String to,
    int? employeeId,
  }) async {
    final res = await _api.post('/api/attendance/biometric/preview', body: {
      'from': from,
      'to': to,
      if (employeeId != null) 'employeeId': employeeId,
    });
    final data = _api.decode(res);
    if (data is Map && data['data'] is Map) {
      return Map<String, dynamic>.from(data['data'] as Map);
    }
    throw ApiException(
      statusCode: 200,
      message: data is Map
          ? (data['message']?.toString() ?? 'فشلت معاينة المعالجة')
          : 'استجابة غير متوقعة من الخادم عند المعاينة',
    );
  }

  Future<Map<String, dynamic>> processBiometric({
    required String from,
    required String to,
    int? employeeId,
    bool includeManual = false,
    bool payrollConfirmed = false,
  }) async {
    final res = await _api.post('/api/attendance/biometric/process', body: {
      'from': from,
      'to': to,
      if (employeeId != null) 'employeeId': employeeId,
      'includeManual': includeManual,
      'payrollConfirmed': payrollConfirmed,
    });
    final data = _api.decode(res);
    if (data is Map && data['data'] is Map) {
      return Map<String, dynamic>.from(data['data'] as Map);
    }
    throw ApiException(
      statusCode: 200,
      message: data is Map
          ? (data['message']?.toString() ?? 'فشلت معالجة البصمة')
          : 'استجابة غير متوقعة من الخادم عند المعالجة',
    );
  }

  /// استيراد ملف بصمة (xlsx/csv/txt) مع خياري الويب.
  Future<Map<String, dynamic>> importBiometricFile({
    required String filePath,
    required String fileName,
    int? specificBiometricCode,
    bool processAfterImport = true,
    bool generateDailyCoverage = false,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/attendance/biometric/import'),
    );
    request.headers.addAll(SessionService.instance.authHeaders);
    request.fields['processAfterImport'] = processAfterImport.toString();
    request.fields['generateDailyCoverage'] =
        generateDailyCoverage.toString();
    if (specificBiometricCode != null) {
      request.fields['specificBiometricCode'] =
          specificBiometricCode.toString();
    }
    request.files.add(await http.MultipartFile.fromPath(
      'file',
      filePath,
      filename: fileName,
    ));
    final streamed = await request.send().timeout(const Duration(minutes: 2));
    final res = await http.Response.fromStream(streamed);
    final data = jsonDecode(res.body);
    if (data is Map && data['success'] == true && data['data'] is Map) {
      return Map<String, dynamic>.from(data['data'] as Map);
    }
    throw ApiException(
      statusCode: res.statusCode,
      message: data is Map
          ? (data['message']?.toString() ?? 'فشل استيراد ملف البصمة')
          : 'فشل استيراد ملف البصمة',
    );
  }

  // ── الشيفتات: استيراد Excel ───────────────────────────────

  Future<Map<String, dynamic>> importShiftsFile({
    required String filePath,
    required String fileName,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/shifts/import'),
    );
    request.headers.addAll(SessionService.instance.authHeaders);
    request.files.add(await http.MultipartFile.fromPath(
      'file',
      filePath,
      filename: fileName,
    ));
    final streamed = await request.send().timeout(const Duration(minutes: 2));
    final res = await http.Response.fromStream(streamed);
    final data = jsonDecode(res.body);
    if (data is Map && data['success'] == true && data['data'] is Map) {
      return Map<String, dynamic>.from(data['data'] as Map);
    }
    throw ApiException(
      statusCode: res.statusCode,
      message: data is Map
          ? (data['message']?.toString() ?? 'فشل استيراد الشيفتات')
          : 'فشل استيراد الشيفتات',
    );
  }

  // ── «حضوري» و«إعفاءاتي» ───────────────────────────────────

  Future<Map<String, dynamic>> getMyAttendance(String month) async {
    final res = await _api.get(
      '/api/attendance/my',
      query: {'month': month},
      forceRefresh: true,
    );
    final data = _dataMap(res, 'تحميل حضوري')['data'];
    return Map<String, dynamic>.from(data as Map? ?? {});
  }

  Future<Map<String, dynamic>> getMyExemptions({String? status}) async {
    final res = await _api.get(
      '/api/attendance/my-exemptions',
      query: {'status': status},
      forceRefresh: true,
    );
    final data = _dataMap(res, 'تحميل إعفاءاتي')['data'];
    return Map<String, dynamic>.from(data as Map? ?? {});
  }

  // ── تنزيل Excel ومشاركته ──────────────────────────────────

  /// يجلب ملف xlsx من مسار تصدير ويشاركه كملف حقيقي.
  Future<void> downloadAndShareExcel({
    required String path,
    Map<String, dynamic>? query,
    required String fileName,
    required String shareText,
  }) async {
    final uri = _api.uri(path, query);
    final res = await http
        .get(uri, headers: SessionService.instance.authHeaders)
        .timeout(const Duration(minutes: 2));
    if (res.statusCode != 200) {
      String message = 'فشل التصدير (${res.statusCode})';
      try {
        final data = jsonDecode(res.body);
        if (data is Map && data['message'] != null) {
          message = data['message'].toString();
        }
      } catch (_) {}
      throw ApiException(statusCode: res.statusCode, message: message);
    }
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(res.bodyBytes, flush: true);
    await Share.shareXFiles(
      [
        XFile(
          file.path,
          mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ),
      ],
      text: shareText,
    );
  }
}
