import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/home_dashboard_model.dart';
import '../services/home_service.dart';

class HomeProvider extends ChangeNotifier {
  final HomeService service;

  HomeProvider({
    required this.service,
  });

  HomeDashboardModel? _dashboard;

  bool _isLoading = false;
  bool _isRefreshing = false;
  bool _hasError = false;
  bool _isOffline = false;

  String? _errorMessage;

  HomeDashboardModel? get dashboard => _dashboard;

  bool get isLoading => _isLoading;

  bool get isRefreshing => _isRefreshing;

  bool get hasError => _hasError;

  bool get isOffline => _isOffline;

  String? get errorMessage => _errorMessage;

  bool get hasData => _dashboard != null;

  /// البيانات الرئيسية
  Map<String, dynamic> get summary =>
      _dashboard?.summary ?? const {};

  /// المهام العاجلة
  List<HomeTaskModel> get urgentTasks =>
      _dashboard?.urgentTasks ?? const [];

  /// الأنشطة الأخيرة
  List<HomeActivityModel> get recentActivities =>
      _dashboard?.recentActivities ?? const [];

  /// عدد الإشعارات غير المقروءة
  int get unreadCount =>
      _dashboard?.unreadCount ?? 0;

  /// آخر تحديث
  DateTime? get lastUpdated =>
      _dashboard?.lastUpdated;

  /// تحميل الـDashboard لأول مرة
  Future<void> load({
    required int userId,
    required String username,
  }) async {
    if (_isLoading) return;

    _isLoading = true;
    _hasError = false;
    _errorMessage = null;

    notifyListeners();

    // ترطيب فوري من آخر لقطة محفوظة لهذا المستخدم على الجهاز:
    // تظهر البيانات السابقة مباشرة (بلا هيكل تحميل)، ثم يُحدّثها
    // طلب الشبكة بصمت في الخلفية دون أن تختفي أبدًا.
    // ملحوظة مهمة: عرض اللقطة لا يعني «غير متصل» — علم عدم الاتصال
    // لا يُرفع إلا بعد فشل طلب شبكة فعلي، وإلا ظهر شريط «أوفلاين»
    // عند كل فتح رغم أن الاتصال سليم والإشعارات تعمل.
    if (_dashboard == null) {
      final snapshot = await _readSnapshot(userId);
      if (snapshot != null) {
        _dashboard = snapshot;
        notifyListeners();
      }
    }

    try {
      final result = await service.loadDashboard(
        userId: userId,
        username: username,
      );

      _dashboard = result;
      _isOffline = false;
      _hasError = false;
      await _persistSnapshot(userId, result);
    } catch (e) {
      if (_dashboard != null) {
        // توجد بيانات معروضة (لقطة محفوظة): تبقى كما هي بصمت
        // مع علم عدم الاتصال، ولا تتحول الشاشة إلى حالة خطأ.
        _isOffline = true;
        _hasError = false;
        _errorMessage = null;
      } else {
        _hasError = true;
        _errorMessage = e.toString();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// تحديث يدوي للـDashboard
  Future<void> refresh({
    required int userId,
    required String username,
  }) async {
    if (_isRefreshing) return;

    _isRefreshing = true;
    _hasError = false;
    _errorMessage = null;

    notifyListeners();

    try {
      final result = await service.loadDashboard(
        userId: userId,
        username: username,
      );

      _dashboard = result;
      _isOffline = false;
      _hasError = false;
      await _persistSnapshot(userId, result);
    } catch (e) {
      _hasError = true;
      _errorMessage = e.toString();

      // لو عندنا بيانات قديمة، لا نمسحها.
      if (_dashboard != null) {
        _isOffline = true;
      }
    } finally {
      _isRefreshing = false;
      notifyListeners();
    }
  }

  /// إعادة المحاولة بعد الخطأ
  Future<void> retry({
    required int userId,
    required String username,
  }) async {
    await load(
      userId: userId,
      username: username,
    );
  }

  /// تحديث البيانات المحلية للـSummary
  void updateSummaryValue(
    String key,
    dynamic value,
  ) {
    if (_dashboard == null) return;

    final updatedSummary = {
      ..._dashboard!.summary,
      key: value,
    };

    _dashboard = _dashboard!.copyWith(
      summary: updatedSummary,
    );

    notifyListeners();
  }

  /// تحديث عدد الإشعارات
  void updateUnreadCount(int count) {
    if (_dashboard == null) return;

    _dashboard = _dashboard!.copyWith(
      unreadCount: count,
    );

    notifyListeners();
  }

  bool _isSyncingUnread = false;

  /// إعادة قراءة عدد غير المقروء من الخادم وتحديث الشارة.
  /// مصدر الحقيقة الوحيد للعدّاد هو الخادم؛ تُستدعى عند عودة المستخدم
  /// للرئيسية (إغلاق شاشة فوقها) وعند استئناف التطبيق واكتشاف إشعارات جديدة.
  /// عند فشل الشبكة تبقى القيمة الحالية كما هي (لا تصفير كاذب).
  Future<void> refreshUnreadCount() async {
    if (_dashboard == null || _isSyncingUnread) return;
    _isSyncingUnread = true;

    try {
      final count = await service.fetchUnreadCount();
      if (count != null && count != _dashboard!.unreadCount) {
        updateUnreadCount(count);
      }
    } catch (_) {
      // تجاهل: القيمة الحالية تبقى معروضة حتى المحاولة التالية.
    } finally {
      _isSyncingUnread = false;
    }
  }

  /// مسح الخطأ فقط
  void clearError() {
    if (!_hasError && _errorMessage == null) {
      return;
    }

    _hasError = false;
    _errorMessage = null;

    notifyListeners();
  }

  /// إعادة تعيين الـProvider
  void reset() {
    _dashboard = null;

    _isLoading = false;
    _isRefreshing = false;
    _hasError = false;
    _isOffline = false;

    _errorMessage = null;

    notifyListeners();
  }

  // ═══════════════════════════════════════════════════════════════
  // لقطة اللوحة المحفوظة على الجهاز (التحميل الصامت)
  // آخر لوحة حُمّلت بنجاح تُحفظ بمفتاح خاص بالمستخدم، وتُستعاد
  // فور بدء التحميل التالي فلا تظهر الشاشة فارغة أبدًا.
  // ═══════════════════════════════════════════════════════════════

  static String _snapshotKey(int userId) =>
      'home_dashboard_snapshot_v1_$userId';

  /// حفظ آخر لوحة محمّلة بنجاح على الجهاز.
  Future<void> _persistSnapshot(
    int userId,
    HomeDashboardModel dashboard,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _snapshotKey(userId),
        jsonEncode(_snapshotToJson(dashboard)),
      );
    } catch (_) {
      // فشل الحفظ لا يؤثر في عمل الشاشة إطلاقًا.
    }
  }

  /// قراءة اللقطة المحفوظة للمستخدم إن وُجدت وكانت صالحة.
  Future<HomeDashboardModel?> _readSnapshot(int userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_snapshotKey(userId));
      if (raw == null || raw.isEmpty) return null;

      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;

      return HomeDashboardModel.fromJson(
        Map<String, dynamic>.from(decoded),
      );
    } catch (_) {
      return null;
    }
  }

  /// تحويل اللوحة إلى خريطة قابلة للحفظ — بمفاتيح معيارية يقرؤها
  /// HomeDashboardModel.fromJson كما هي عند الاستعادة.
  Map<String, dynamic> _snapshotToJson(HomeDashboardModel dashboard) {
    return {
      'summary': dashboard.summary,
      'urgentTasks': [
        for (final task in dashboard.urgentTasks)
          {
            'id': task.id,
            'title': task.title,
            'description': task.description,
            'priority': task.priority,
            'isCompleted': task.isCompleted,
            'dueDate': task.dueDate?.toIso8601String(),
          },
      ],
      'recentActivities': [
        for (final activity in dashboard.recentActivities)
          {
            'id': activity.id,
            'title': activity.title,
            'description': activity.description,
            'amount': activity.amount,
            'date': activity.date?.toIso8601String(),
          },
      ],
      'unreadCount': dashboard.unreadCount,
      'lastUpdated': dashboard.lastUpdated?.toIso8601String(),
      'isOffline': false,
    };
  }
}