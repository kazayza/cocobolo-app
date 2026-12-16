import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../constants.dart';
import '../../../core/network/api_client.dart';
import '../models/home_dashboard_model.dart';
import '../../../services/cashbox_service.dart';
import '../../../services/delivery_service.dart';
import '../../../services/expense_service.dart';
import '../../../services/followups_service.dart';
import '../../../services/permission_service.dart';
import '../../../core/auth/session_service.dart';

class HomeService {
  final PermissionService permissions;

  HomeService({required this.permissions});

  /// تحميل البيانات الرئيسية للـ ERP Dashboard
  Future<HomeDashboardModel> loadDashboard({
    required int userId,
    required String username,
  }) async {
    final role = permissions.role ?? 'User';
    final employeeId = permissions.employeeId ?? 0;

    final uri = Uri.parse('$baseUrl/api/dashboard').replace(
      queryParameters: {
        'userId': userId.toString(),
        'username': username,
        'role': role,
        'employeeId': employeeId.toString(),
      },
    );

    // محاولة ثانية تلقائية عند أي فشل عابر (بدء بارد للخادم مثلًا):
    // فشل واحد لا يعني أن المستخدم غير متصل، ولا يجوز أن يعلّق
    // شريط «أوفلاين» على الشاشة طوال الجلسة.
    http.Response response;
    try {
      response = await http.get(uri, headers: SessionService.instance.authHeaders).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw HomeServiceException(
          'فشل تحميل بيانات لوحة التحكم',
          statusCode: response.statusCode,
        );
      }
    } catch (_) {
      await Future<void>.delayed(const Duration(seconds: 2));
      response = await http.get(uri, headers: SessionService.instance.authHeaders).timeout(const Duration(seconds: 15));
    }

    if (response.statusCode != 200) {
      throw HomeServiceException(
        'فشل تحميل بيانات لوحة التحكم',
        statusCode: response.statusCode,
      );
    }

    final decoded = jsonDecode(response.body);

    if (decoded is! Map) {
      throw const HomeServiceException('استجابة لوحة التحكم غير صالحة');
    }

    final data = Map<String, dynamic>.from(decoded);

    var dashboard = HomeDashboardModel.fromJson(data);

    // التحميلات الفرعية بالتوازي لا بالتتابع: كانت ستة طلبات متسلسلة
    // تطيل زمن تحديث الرئيسية وتطيل معه أي إحساس بعدم الاتصال.
    // كل تحميل منها يبتلع فشله بنفسه فلا يسقط اللوحة كلها.
    final results = await Future.wait<dynamic>([
      loadUrgentTasks(),
      loadFollowUpsSummary(),
      loadClientCount(),
      loadCashboxTotal(),
      loadMonthExpenses(),
      loadDeliveriesUpcomingCount(),
    ]);
    final tasks = results[0] as List<HomeTaskModel>;
    final followUps = results[1] as Map<String, dynamic>;
    final clientCount = results[2] as Map<String, dynamic>;
    final cashbox = results[3] as Map<String, dynamic>;
    final monthExpenses = results[4] as Map<String, dynamic>;
    final deliveries = results[5] as Map<String, dynamic>;

    // مفاتيح أقسام الرئيسية («أرقام اليوم» و«مبيعات الأسبوع»):
    // تُقرأ من ملخص الـ API كما هي متى وُجدت — مبيعات الأسبوع وإجمالي
    // الأسبوع الماضي بمسمياتهما نفسها، والباقي بأسماء الأقسام.
    final homeSections = <String, dynamic>{
      if (dashboard.summary['salesWeek'] != null)
        'salesWeek': dashboard.summary['salesWeek'],
      if (dashboard.summary['salesPrevWeekTotal'] != null)
        'salesPrevWeekTotal': dashboard.summary['salesPrevWeekTotal'],
      if (dashboard.summary['newClientsToday'] != null)
        'leads': dashboard.summary['newClientsToday'],
      if (dashboard.summary['openOpportunities'] != null)
        'opportunities': dashboard.summary['openOpportunities'],
      if (dashboard.summary['pendingInvoices'] != null)
        'pendingInvoices': dashboard.summary['pendingInvoices'],
    };

    final updatedSummary = <String, dynamic>{
      ...dashboard.summary,
      ...clientCount,
      ...followUps,
      ...cashbox,
      ...monthExpenses,
      ...homeSections,
      ...deliveries,
    };

    return dashboard.copyWith(
      summary: updatedSummary,
      urgentTasks: tasks,
      lastUpdated: DateTime.now(),
      isOffline: false,
    );
  }

  /// مهام اليوم / المهام العاجلة
  Future<List<HomeTaskModel>> loadUrgentTasks() async {
    if (!permissions.canView(FormNames.dailyTasks)) {
      return const [];
    }

    final employeeId = permissions.employeeId ?? 0;

    final uri = Uri.parse(
      '$baseUrl/api/tasks/today',
    ).replace(queryParameters: {'assignedTo': employeeId.toString()});

    try {
      final response = await http.get(uri, headers: SessionService.instance.authHeaders).timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        return const [];
      }

      final decoded = jsonDecode(response.body);

      List<dynamic> rawTasks;

      if (decoded is Map && decoded['tasks'] is List) {
        rawTasks = decoded['tasks'] as List;
      } else if (decoded is List) {
        rawTasks = decoded;
      } else {
        return const [];
      }

      return rawTasks
          .whereType<Map>()
          .map(
            (item) => HomeTaskModel.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList();
    } catch (_) {
      // فشل المهام لا يجب أن يمنع الـDashboard بالكامل.
      return const [];
    }
  }

  /// ملخص المتابعات:
  /// Leads + Clients + Tasks
  Future<Map<String, dynamic>> loadFollowUpsSummary() async {
    if (!permissions.canView(FormNames.dailyTasks) &&
        !permissions.canView(FormNames.leadsCrm)) {
      return const {};
    }

    try {
      final bool mineOnly =
          !(permissions.isAdmin ||
              permissions.isSalesManager ||
              permissions.isGeneralManager);

      final summary = await FollowUpsService.getSummary(
        employeeId: mineOnly ? permissions.employeeId : null,
        source: 'all',
      );

      if (summary.isEmpty) {
        return const {};
      }

      return {
        'followUpsTotal': summary['total'] ?? 0,
        'followUpsOverdue': summary['overdue'] ?? 0,
        'followUpsToday': summary['today'] ?? 0,
        'followUpsTomorrow': summary['tomorrow'] ?? 0,
        'followUpsLeads': summary['leads'] ?? 0,
        'followUpsClients': summary['clients'] ?? 0,
        'tasksToday': summary['today'] ?? 0,
      };
    } catch (_) {
      return const {};
    }
  }

  /// عدد العملاء
  Future<Map<String, dynamic>> loadClientCount() async {
    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/api/clients/summary'),
            headers: SessionService.instance.authHeaders,
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        return const {};
      }

      final decoded = jsonDecode(response.body);

      if (decoded is! Map) {
        return const {};
      }

      final data = Map<String, dynamic>.from(decoded);

      return {'totalClients': data['totalClients'] ?? 0};
    } catch (_) {
      return const {};
    }
  }

  /// رصيد الخزينة — مجموع أرصدة كل الخزائن
  Future<Map<String, dynamic>> loadCashboxTotal() async {
    if (!permissions.canView(FormNames.cashBoxDashboard)) {
      return const {};
    }

    try {
      final balances = await CashboxService.getCashboxBalances();
      if (balances.isEmpty) return const {};

      var total = 0.0;
      for (final b in balances) {
        total += (b['Balance'] ?? 0).toDouble();
      }

      return {'cashboxBalance': total, 'cashboxCount': balances.length};
    } catch (_) {
      return const {};
    }
  }

  /// مصروفات الشهر الحالي
  Future<Map<String, dynamic>> loadMonthExpenses() async {
    if (!permissions.canView(FormNames.expensesList)) {
      return const {};
    }

    try {
      final summary = await ExpenseService.getSummary();
      if (summary == null || summary.isEmpty) return const {};

      return {
        'monthExpenses': summary['monthAmount'] ?? 0,
        'todayExpenses': summary['todayAmount'] ?? 0,
        'expensesPrevMonth': summary['prevMonthAmount'] ?? 0,
      };
    } catch (_) {
      return const {};
    }
  }

  /// عدد مواعيد «التسليمات القادمة» من /api/delivery/home-upcoming —
  /// الإجمالي (total) كما يعيده الخادم، ولا شارة عند أي فشل
  Future<Map<String, dynamic>> loadDeliveriesUpcomingCount() async {
    if (!permissions.canViewDelivery) return const {};
    try {
      final data = await DeliveryService().getHomeUpcoming();
      final total = (data['total'] as num?)?.toInt() ??
          ((data['appointments'] as List?) ?? const []).length;
      return {'deliveriesUpcoming': total};
    } catch (_) {
      return const {};
    }
  }

  /// عدد الإشعارات غير المقروءة — من نفس نقطة نهاية الإشعارات.
  /// forceRefresh: true إجباري: كاش ApiClient صلاحيته ٢٤ ساعة،
  /// وبدونه يقرأ العدّاد نفس النسخة القديمة ولا يتحدث أبدًا.
  /// يعيد null عند أي فشل حتى يحتفظ المستدعي بالقيمة الحالية.
  Future<int?> fetchUnreadCount() async {
    try {
      final response = await ApiClient.instance.get(
        '/api/notifications/unread',
        forceRefresh: true,
      );
      final data = ApiClient.instance.decode(response);
      if (data is! Map) return null;

      final count = data['count'];
      if (count is num) return count.toInt();
      final parsed = int.tryParse('${data['count'] ?? ''}');
      if (parsed != null) return parsed;

      final list = data['notifications'];
      if (list is List) return list.length;

      return null;
    } catch (_) {
      return null;
    }
  }
}

class HomeServiceException implements Exception {
  final String message;
  final int? statusCode;

  const HomeServiceException(this.message, {this.statusCode});

  @override
  String toString() {
    if (statusCode != null) {
      return '$message (HTTP $statusCode)';
    }

    return message;
  }
}
