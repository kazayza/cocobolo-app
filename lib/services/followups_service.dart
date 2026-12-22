import 'dart:convert';

import 'package:http/http.dart' as http;

import '../constants.dart';
import '../core/auth/session_service.dart';

/// Unified follow-ups API (Blazor TaskService merge model)
class FollowUpsService {
  static Uri _uri(String path, [Map<String, String>? q]) =>
      Uri.parse('$baseUrl$path').replace(queryParameters: q);

  /// scope: overdue | today | tomorrow | upcoming | all
  /// (لا توجد قيمة scope للمكتملة في الكود الحالي؛ المكتملة تُفلتر
  /// محليًا من عناصر scope=all عبر [isCompletedItem]، بلا API جديد.)
  /// source: all | lead | client | task | opportunity
  static Future<Map<String, dynamic>> getFollowUps({
    String scope = 'all',
    String source = 'all',
    int? employeeId,
    String? search,
    int limit = 150,
  }) async {
    try {
      final q = <String, String>{
        'scope': scope,
        'source': source,
        'limit': '$limit',
      };
      if (employeeId != null && employeeId > 0) {
        q['employeeId'] = '$employeeId';
      }
      if (search != null && search.trim().isNotEmpty) {
        q['search'] = search.trim();
      }
      final res = await http.get(
        _uri('/api/followups', q),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode != 200) {
        return {
          'items': <dynamic>[],
          'summary': _emptySummary(),
          'error': 'تعذر تحميل المتابعات (رمز الخادم ${res.statusCode})',
        };
      }
      final data = jsonDecode(res.body);
      // نفس الـ endpoint، مع قبول أشكال التغليف الشائعة حتى لا تختفي
      // البيانات بصمت لو رجع الخادم قائمة مباشرة أو مفاتيح بحروف كبيرة.
      if (data is List) {
        return {'items': data, 'summary': _emptySummary()};
      }
      if (data is Map) {
        final map = Map<String, dynamic>.from(data);
        final rawItems = _extractItems(map);
        final rawSummary = map['summary'] ?? map['Summary'];
        return {
          'items': rawItems ?? <dynamic>[],
          'summary': rawSummary is Map
              ? Map<String, dynamic>.from(rawSummary)
              : _emptySummary(),
          if (rawItems == null)
            'error': 'تعذر قراءة بيانات المتابعات من الخادم',
        };
      }
      return {
        'items': <dynamic>[],
        'summary': _emptySummary(),
        'error': 'تعذر قراءة بيانات المتابعات من الخادم',
      };
    } catch (e) {
      print('❌ FollowUpsService.getFollowUps: $e');
      return {
        'items': <dynamic>[],
        'summary': _emptySummary(),
        'error': 'تعذر تحميل المتابعات، تحقق من الاتصال وحاول مرة أخرى',
      };
    }
  }

  static Future<Map<String, dynamic>> getSummary({
    int? employeeId,
    String source = 'all',
    String? search,
  }) async {
    try {
      final q = <String, String>{'source': source};
      if (employeeId != null && employeeId > 0) q['employeeId'] = '$employeeId';
      if (search != null && search.trim().isNotEmpty) {
        q['search'] = search.trim();
      }
      final res = await http.get(
        _uri('/api/followups/summary', q),
        headers: SessionService.instance.authHeaders,
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (data is Map) {
          final map = Map<String, dynamic>.from(data);
          final nested = map['summary'] ?? map['Summary'];
          return nested is Map ? Map<String, dynamic>.from(nested) : map;
        }
      }
    } catch (e) {
      print('❌ FollowUpsService.getSummary: $e');
    }
    return _emptySummary();
  }

  /// استخراج قائمة العناصر من أشكال التغليف الشائعة، بما فيها
  /// تغليف متداخل مثل {data: {items: [...]}}، حتى لا تُسقط عناصر
  /// رجعت فعلًا من الخادم لمجرد اختلاف اسم المفتاح أو مستوى التغليف.
  static List<dynamic>? _extractItems(Map<String, dynamic> map) {
    const keys = [
      'items',
      'Items',
      'data',
      'Data',
      'results',
      'Results',
      'followUps',
      'FollowUps',
      'followups',
      'tasks',
      'Tasks',
      'leads',
      'Leads',
    ];
    List<dynamic>? empty;
    for (final k in keys) {
      final v = map[k];
      if (v is List && v.isNotEmpty) return v;
      if (v is List) empty ??= v;
      if (v is Map) {
        final nested = _extractItems(Map<String, dynamic>.from(v));
        if (nested != null && nested.isNotEmpty) return nested;
        empty ??= nested;
      }
    }
    if (empty != null) {
      // قائمة فارغة تحت مفتاح معروف لا تحجب قائمة ممتلئة تحت مفتاح آخر.
      for (final v in map.values) {
        if (v is List && v.isNotEmpty) return v;
        if (v is Map) {
          final nested = _extractItems(Map<String, dynamic>.from(v));
          if (nested != null && nested.isNotEmpty) return nested;
        }
      }
      return empty;
    }
    // آخر ملاذ: أي قيمة قائمة في الخريطة هي البيانات غالبًا.
    for (final v in map.values) {
      if (v is List && v.isNotEmpty) return v;
    }
    return null;
  }

  static Future<bool> completeLeadFollowUp(
    int interactionId,
    String userName,
  ) async {
    try {
      final res = await http.post(
        _uri('/api/followups/leads/$interactionId/complete'),
        headers: {
          ...SessionService.instance.authHeaders,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'userName': userName}),
      );
      final data = jsonDecode(res.body);
      return data is Map && data['success'] == true;
    } catch (e) {
      print('❌ completeLeadFollowUp: $e');
      return false;
    }
  }

  /// هل العنصر المرجع مكتمل؟ نفس دلائل الكارت الحالية:
  /// bucket == 'completed' أو isCompleted أو حالة عربية مكتملة/منجزة،
  /// إضافة إلى Status == 'Completed' كما في مركز المهام (/api/tasks).
  /// فلترة محلية فقط فوق ما يرجعه endpoint المتابعات كما هو.
  static bool isCompletedItem(Map item) {
    final bucket = '${item['bucket'] ?? item['Bucket'] ?? ''}';
    final status = '${item['statusLabel'] ?? item['StatusLabel'] ?? ''}';
    final rawStatus = '${item['status'] ?? item['Status'] ?? ''}';
    return bucket == 'completed' ||
        item['isCompleted'] == true ||
        item['IsCompleted'] == true ||
        rawStatus == 'Completed' ||
        status.contains('مكتمل') ||
        status.contains('منجز');
  }

  /// أولوية العنصر إن حملها الرد فعلًا (priority/Priority كما في
  /// مركز المهام: High/Medium/Low)، مُطبَّعة إلى high|medium|low.
  /// ترجع null إن لم يحمل العنصر أولوية معروفة، فلا تُخترع قيمة
  /// ولا يظهر فلتر أولوية على بيانات بلا أولوية.
  static String? priorityOf(Map item) {
    final raw =
        '${item['priority'] ?? item['Priority'] ?? item['priorityLabel'] ?? item['PriorityLabel'] ?? ''}'
            .trim()
            .toLowerCase();
    switch (raw) {
      case 'high':
      case 'urgent':
      case 'عاجل':
      case 'عالية':
      case 'مرتفعة':
        return 'high';
      case 'medium':
      case 'normal':
      case 'متوسطة':
      case 'عادية':
        return 'medium';
      case 'low':
      case 'منخفضة':
        return 'low';
      default:
        return null;
    }
  }

  static Map<String, dynamic> _emptySummary() => {
    'total': 0,
    'overdue': 0,
    'today': 0,
    'tomorrow': 0,
    'upcoming': 0,
    'leads': 0,
    'clients': 0,
    'opportunities': 0,
    'tasks': 0,
  };
}
