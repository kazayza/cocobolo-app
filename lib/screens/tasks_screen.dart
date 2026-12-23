import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart' as intl;
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';
import '../core/auth/session_service.dart';
import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/design_tokens.dart';
import '../widgets/app_drawer.dart';

import 'add_opportunity_screen.dart';
import 'opportunity_details_screen.dart';

/// مركز المهام والمتابعة
///
/// نسخة بديلة مباشرة للشاشة الأصلية، مع الحفاظ على مصادر البيانات
/// ومسارات التنقل الحالية وإضافة البحث والتصفية والترتيب محلياً.
// فك رد المهام وتصنيفه — يعمل في عزلة عبر compute.
Map<String, List<dynamic>> _parseTaskBuckets(String body) {
  final dynamic decoded = jsonDecode(body);
  if (decoded is! List) {
    throw const FormatException('Tasks response is not a list');
  }
  final Map<String, List<dynamic>> buckets = <String, List<dynamic>>{
    'overdue': <dynamic>[],
    'today': <dynamic>[],
    'tomorrow': <dynamic>[],
    'upcoming': <dynamic>[],
    'completed': <dynamic>[],
  };
  for (final dynamic task in decoded) {
    final String dueStatus = (task['TaskDueStatus'] ?? '').toString();
    final String taskStatus = (task['Status'] ?? '').toString();
    if (taskStatus == 'Completed') {
      buckets['completed']!.add(task);
    } else if (dueStatus == 'Overdue') {
      buckets['overdue']!.add(task);
    } else if (dueStatus == 'Today') {
      buckets['today']!.add(task);
    } else if (dueStatus == 'Tomorrow') {
      buckets['tomorrow']!.add(task);
    } else {
      buckets['upcoming']!.add(task);
    }
  }
  return buckets;
}

class TasksScreen extends StatefulWidget {
  final int userId;
  final String username;
  const TasksScreen({super.key, required this.userId, required this.username});
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

enum _TaskSort { due, priority, recent }

class _TasksScreenState extends State<TasksScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  List<dynamic> overdueTasks = [];
  List<dynamic> todayTasks = [];
  List<dynamic> tomorrowTasks = [];
  List<dynamic> upcomingTasks = [];
  List<dynamic> completedTasks = [];
  List<dynamic> employees = [];
  int _selectedTabIndex = 1;
  int? selectedEmployeeId;
  String? selectedEmployeeName;
  String _selectedPriority = 'All';
  _TaskSort _sortMode = _TaskSort.due;
  bool loading = true;
  bool hasError = false;
  String errorMessage = '';
  String searchQuery = '';
  DateTime? _lastSyncedAt;
  int? _completedTotal;
  int _dataVersion = 0;
  String _filteredCacheKey = '';
  List<List<dynamic>>? _filteredCache;
  static const List<String> _weekdays = <String>[
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];
  static const List<String> _months = <String>[
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];
  final List<_TabConfig> _tabConfigs = const <_TabConfig>[
    _TabConfig('متأخرة', Icons.alarm_rounded, AppStatus.overdue),
    _TabConfig('اليوم', Icons.calendar_today_rounded, AppColors.gold),
    _TabConfig('غداً', Icons.event_available_rounded, AppColors.info),
    _TabConfig('قادمة', Icons.date_range_rounded, AppColors.infoLight),
    _TabConfig('مكتملة', Icons.check_circle_rounded, AppColors.success),
  ];
  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // البيانات والتصفية
  // ---------------------------------------------------------------------------
  void _onSearchChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 260), () {
      if (!mounted) return;
      setState(() {
        searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  Future<void> _loadData() async {
    if (mounted) {
      setState(() {
        loading = true;
        hasError = false;
        errorMessage = '';
      });
    }
    try {
      await Future.wait<void>(<Future<void>>[_fetchEmployees(), _fetchTasks()]);
      if (mounted) _lastSyncedAt = DateTime.now();
    } catch (error) {
      debugPrint('Tasks loading error: $error');
      if (mounted) {
        setState(() {
          hasError = true;
          errorMessage = 'تعذر تحميل بيانات المهام';
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _fetchEmployees() async {
    try {
      final http.Response response = await http
          .get(
            Uri.parse('$baseUrl/api/opportunities/employees'),
            headers: SessionService.instance.authHeaders,
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final dynamic data = jsonDecode(response.body);
        if (mounted) {
          setState(() => employees = data is List ? data : <dynamic>[]);
        }
      }
    } catch (error) {
      // فشل قائمة الموظفين لا يمنع عرض المهام.
      debugPrint('Employees loading error: $error');
    }
  }

  Future<void> _fetchTasks() async {
    try {
      // أداء: المفتوحة كلها + أحدث 300 مكتملة فقط؛ العدد الكلي للمكتملة
      // يعود في ترويسة X-Completed-Total لعدّاد التبويب ونسبة الإنجاز.
      // قبل ذلك كان تاريخ المكتملة كاملًا يُرسل ويُفك في كل فتح للشاشة.
      String url = '$baseUrl/api/tasks?completedLimit=300';
      if (selectedEmployeeId != null) {
        url += '&opportunityEmployeeId=$selectedEmployeeId';
      }
      final http.Response response = await http
          .get(Uri.parse(url), headers: SessionService.instance.authHeaders)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw Exception('Server returned ${response.statusCode}');
      }
      // فك JSON وتصنيفه خارج خيط الواجهة حتى لا تتجمد الشاشة.
      final Map<String, List<dynamic>> buckets = await compute(
        _parseTaskBuckets,
        response.body,
      );
      if (!mounted) return;
      setState(() {
        overdueTasks = buckets['overdue']!;
        todayTasks = buckets['today']!;
        tomorrowTasks = buckets['tomorrow']!;
        upcomingTasks = buckets['upcoming']!;
        completedTasks = buckets['completed']!;
        _completedTotal =
            int.tryParse(response.headers['x-completed-total'] ?? '') ??
            completedTasks.length;
        _dataVersion++;
      });
    } catch (error) {
      debugPrint('Tasks request error: $error');
      rethrow;
    }
  }

  List<dynamic> _filterTasks(List<dynamic> tasks, {bool includeSearch = true}) {
    final List<dynamic> result = tasks.where((dynamic task) {
      final String priority = (task['Priority'] ?? '').toString();
      final bool priorityMatches =
          _selectedPriority == 'All' ||
          priority.toLowerCase() == _selectedPriority.toLowerCase();
      if (!priorityMatches) return false;
      if (!includeSearch || searchQuery.isEmpty) return true;
      final String haystack =
          <dynamic>[
                task['ClientName'],
                task['CompanyName'],
                task['AccountName'],
                task['Phone'],
                task['TaskDescription'],
                task['TaskTypeNameAr'],
                task['OpportunityTitle'],
                task['OpportunityOwnerName'],
                task['AssignedToName'],
                task['TaskID'],
              ]
              .map((dynamic value) => (value ?? '').toString())
              .join(' ')
              .toLowerCase();
      return haystack.contains(searchQuery);
    }).toList();
    result.sort((dynamic a, dynamic b) {
      if (_sortMode == _TaskSort.priority) {
        final int priorityComparison = _priorityWeight(a)
            .compareTo(_priorityWeight(b));
        if (priorityComparison != 0) return priorityComparison;
      }
      if (_sortMode == _TaskSort.recent) {
        final DateTime aContact =
            DateTime.tryParse((a['LastContactDate'] ?? '').toString()) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final DateTime bContact =
            DateTime.tryParse((b['LastContactDate'] ?? '').toString()) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final int contactComparison = bContact.compareTo(aContact);
        if (contactComparison != 0) return contactComparison;
      }
      final DateTime aDate =
          DateTime.tryParse((a['DueDate'] ?? '').toString()) ?? DateTime(2100);
      final DateTime bDate =
          DateTime.tryParse((b['DueDate'] ?? '').toString()) ?? DateTime(2100);
      final int dateComparison = aDate.compareTo(bDate);
      if (dateComparison != 0) return dateComparison;
      final String aTime = (a['DueTime'] ?? '23:59').toString();
      final String bTime = (b['DueTime'] ?? '23:59').toString();
      final int timeComparison = aTime.compareTo(bTime);
      if (timeComparison != 0) return timeComparison;
      return _priorityWeight(a).compareTo(_priorityWeight(b));
    });
    return result;
  }

  int _priorityWeight(dynamic task) {
    switch ((task['Priority'] ?? '').toString().toLowerCase()) {
      case 'high':
        return 0;
      case 'medium':
      case 'normal':
        return 1;
      case 'low':
        return 2;
      default:
        return 3;
    }
  }

  // النتائج المفلترة والمفرزة تُحسب مرة واحدة لكل تغير فعلي؛ قبل ذلك
  // كانت تُعاد خمس مرات في كل بناء للشاشة (وخمسًا أخرى للوحة المؤشرات).
  List<List<dynamic>> get _allFilteredLists {
    final String key =
        '$_dataVersion|$searchQuery|$_selectedPriority|${_sortMode.name}';
    if (_filteredCache != null && _filteredCacheKey == key) {
      return _filteredCache!;
    }
    _filteredCacheKey = key;
    _filteredCache = <List<dynamic>>[
      _filterTasks(overdueTasks),
      _filterTasks(todayTasks),
      _filterTasks(tomorrowTasks),
      _filterTasks(upcomingTasks),
      _filterTasks(completedTasks),
    ];
    return _filteredCache!;
  }

  // لوحة المؤشرات تحتاج العدّ فقط — بلا فرز ولا بحث.
  List<int> get _dashboardCounts {
    int countOf(List<dynamic> tasks) => tasks
        .where(
          (dynamic task) =>
              _selectedPriority == 'All' ||
              (task['Priority'] ?? '').toString().toLowerCase() ==
                  _selectedPriority.toLowerCase(),
        )
        .length;
    return <int>[
      countOf(overdueTasks),
      countOf(todayTasks),
      countOf(tomorrowTasks),
      countOf(upcomingTasks),
      _selectedPriority == 'All' && _completedTotal != null
          ? _completedTotal!
          : countOf(completedTasks),
    ];
  }
  int get _activeFilterCount {
    int count = 0;
    if (selectedEmployeeId != null) count++;
    if (_selectedPriority != 'All') count++;
    if (_sortMode != _TaskSort.due) count++;
    return count;
  }

  bool get _hasResultFilters =>
      searchQuery.isNotEmpty ||
      selectedEmployeeId != null ||
      _selectedPriority != 'All';
  // ---------------------------------------------------------------------------
  // أدوات التنسيق
  // ---------------------------------------------------------------------------
  String _formatTime(dynamic time) {
    if (time == null) return '';
    try {
      final String value = time.toString();
      if (!value.contains(':')) return value;
      final List<String> parts = value.split(':');
      final int hour = int.parse(parts[0]);
      final String minute = parts[1].padLeft(2, '0');
      final String period = hour >= 12 ? 'م' : 'ص';
      final int hour12 = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
      return '$hour12:$minute $period';
    } catch (_) {
      return time.toString();
    }
  }

  String _formatLastContact(dynamic value) {
    if (value == null || value.toString().isEmpty) return 'بدون تواصل سابق';
    try {
      final DateTime date = DateTime.parse(value.toString());
      final String actual =
          '${date.day} ${_months[date.month - 1]} ${date.year}';
      final int days = DateTime.now().difference(date).inDays;
      if (days < 0) return 'موعد قادم';
      if (days == 0) return 'تواصل اليوم • $actual';
      if (days == 1) return 'تواصل أمس • $actual';
      if (days == 2) return 'منذ يومين • $actual';
      if (days >= 3 && days <= 10) return 'منذ $days أيام • $actual';
      if (days < 30) return 'منذ $days يوماً • $actual';
      if (days < 60) return 'منذ شهر • $actual';
      final int months = (days / 30).floor();
      if (months == 2) return 'منذ شهرين • $actual';
      if (months <= 10) return 'منذ $months أشهر • $actual';
      return 'منذ $months شهراً • $actual';
    } catch (_) {
      return 'غير محدد';
    }
  }

  String _formatFullDate(DateTime date) {
    return '${_weekdays[date.weekday - 1]}، ${date.day} ${_months[date.month - 1]}';
  }

  String _formatShortDate(dynamic value) {
    final DateTime? date = DateTime.tryParse((value ?? '').toString());
    if (date == null) return '--/--';
    return '${date.day} ${_months[date.month - 1]} ${date.year}';
  }

  String _formatWeekday(dynamic value) {
    final DateTime? date = DateTime.tryParse((value ?? '').toString());
    if (date == null) return '';
    return _weekdays[date.weekday - 1];
  }

  String _formatMoney(dynamic value) {
    final num? amount = num.tryParse((value ?? '').toString());
    if (amount == null || amount <= 0) return '';
    if (amount >= 1000000) {
      final String formatted = (amount / 1000000).toStringAsFixed(
        amount % 1000000 == 0 ? 0 : 1,
      );
      return '$formatted مليون ج.م';
    }
    if (amount >= 1000) {
      final String formatted = (amount / 1000).toStringAsFixed(
        amount % 1000 == 0 ? 0 : 1,
      );
      return '$formatted ألف ج.م';
    }
    return '${intl.NumberFormat('#,##0').format(amount)} ج.م';
  }

  String _companyName(dynamic task) {
    return (task['CompanyName'] ?? task['AccountName'] ?? task['Company'] ?? '')
        .toString();
  }

  String _opportunityValue(dynamic task) {
    return _formatMoney(
      task['OpportunityValue'] ?? task['ExpectedRevenue'] ?? task['Value'],
    );
  }

  String _overdueLabel(dynamic task) {
    final DateTime? due = DateTime.tryParse((task['DueDate'] ?? '').toString());
    if (due == null) return '';
    final DateTime now = DateTime.now();
    final DateTime dueDay = DateTime(due.year, due.month, due.day);
    final DateTime today = DateTime(now.year, now.month, now.day);
    final int days = today.difference(dueDay).inDays;
    if (days <= 0) return '';
    if (days == 1) return 'متأخرة يوم واحد';
    if (days == 2) return 'متأخرة يومين';
    if (days <= 10) return 'متأخرة $days أيام';
    return 'متأخرة $days يوماً';
  }

  // ---------------------------------------------------------------------------
  // التواصل والتنقل
  // ---------------------------------------------------------------------------
  Future<bool> _showConfirmDialog({
    required String title,
    required String message,
    required FaIconData icon,
    required Color color,
  }) async {
    AppHaptics.tap();
    return await showDialog<bool>(
          context: context,
          builder: (BuildContext dialogContext) {
            final ThemeData theme = Theme.of(dialogContext);
            return AlertDialog(
                  backgroundColor: theme.colorScheme.surfaceContainerLow,
                  surfaceTintColor: Colors.transparent,
                  insetPadding: const EdgeInsets.symmetric(horizontal: 24),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(17),
                        ),
                        child: Center(
                          child: FaIcon(icon, color: color, size: 22),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 15,
                          height: 1.8,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, false),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 46),
                                side: BorderSide(
                                  color: theme.dividerColor.withValues(
                                    alpha: 0.15,
                                  ),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(13),
                                ),
                              ),
                              child: Text(
                                'إلغاء',
                                style: TextStyle(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              onPressed: () =>
                                  Navigator.pop(dialogContext, true),
                              icon: FaIcon(icon, size: 14),
                              label: Text(
                                title.contains('واتساب')
                                    ? 'متابعة'
                                    : 'اتصال الآن',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                ),
                              ),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 46),
                                backgroundColor: AppColors.navy,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(13),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
                .animate()
                .fadeIn(duration: 180.ms)
                .scale(
                  begin: const Offset(0.96, 0.96),
                  duration: 220.ms,
                  curve: Curves.easeOutCubic,
                );
          },
        ) ??
        false;
  }

  Future<void> _makePhoneCall(String? phone) async {
    if (phone == null || phone.trim().isEmpty) {
      _showSnackBar(
        'لا يوجد رقم هاتف مسجل',
        AppColors.error,
        FontAwesomeIcons.phoneSlash,
      );
      return;
    }
    final bool confirmed = await _showConfirmDialog(
      title: 'اتصال مباشر',
      message: 'سيتم فتح تطبيق الهاتف للاتصال بالرقم التالي:\n$phone',
      icon: FontAwesomeIcons.phone,
      color: AppColors.success,
    );
    if (!confirmed) return;
    final Uri uri = Uri.parse('tel:${phone.trim()}');
    try {
      if (await canLaunchUrl(uri)) {
        final bool launched = await launchUrl(uri);
        if (!launched) throw StateError('Dialer did not open');
      } else {
        _showSnackBar(
          'تعذر فتح تطبيق الهاتف على هذا الجهاز',
          AppColors.error,
          FontAwesomeIcons.circleExclamation,
        );
      }
    } catch (_) {
      _showSnackBar(
        'تعذر بدء المكالمة، حاول مرة أخرى',
        AppColors.error,
        FontAwesomeIcons.circleExclamation,
      );
    }
  }

  Future<void> _openWhatsApp(String? phone) async {
    if (phone == null || phone.trim().isEmpty) {
      _showSnackBar(
        'لا يوجد رقم هاتف مسجل',
        AppColors.error,
        FontAwesomeIcons.phoneSlash,
      );
      return;
    }
    final bool confirmed = await _showConfirmDialog(
      title: 'محادثة واتساب',
      message: 'سيتم فتح واتساب لبدء محادثة مع:\n$phone',
      icon: FontAwesomeIcons.whatsapp,
      color: AppColors.whatsapp,
    );
    if (!confirmed) return;
    String cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanPhone.startsWith('00')) {
      cleanPhone = cleanPhone.substring(2);
    } else if (cleanPhone.startsWith('0')) {
      cleanPhone = '20${cleanPhone.substring(1)}';
    } else if (cleanPhone.length == 10 && !cleanPhone.startsWith('20')) {
      cleanPhone = '20$cleanPhone';
    }
    final Uri appUri = Uri.parse('whatsapp://send?phone=$cleanPhone');
    final Uri webUri = Uri.parse('https://wa.me/$cleanPhone');
    try {
      if (await canLaunchUrl(appUri)) {
        await launchUrl(appUri);
      } else if (await canLaunchUrl(webUri)) {
        await launchUrl(webUri, mode: LaunchMode.externalApplication);
      } else {
        _showSnackBar(
          'تطبيق واتساب غير مثبت أو المتصفح غير متاح',
          AppColors.error,
          FontAwesomeIcons.circleExclamation,
        );
      }
    } catch (_) {
      _showSnackBar(
        'تعذر فتح واتساب، حاول مرة أخرى',
        AppColors.error,
        FontAwesomeIcons.circleExclamation,
      );
    }
  }

  void _showSnackBar(String message, Color color, FaIconData icon) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: <Widget>[
              FaIcon(icon, color: Colors.white, size: 15),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: color.withValues(alpha: 0.96),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 3),
        ),
      );
  }

  Future<void> _openOpportunityDetails(dynamic task) async {
    if (task['OpportunityID'] == null) {
      _showSnackBar(
        'لا توجد فرصة مرتبطة بهذه المهمة',
        AppColors.warning,
        FontAwesomeIcons.circleExclamation,
      );
      return;
    }
    try {
      final http.Response response = await http.get(
        Uri.parse('$baseUrl/api/opportunities/${task['OpportunityID']}'),
        headers: SessionService.instance.authHeaders,
      );
      if (response.statusCode != 200) {
        throw Exception('Opportunity request failed');
      }
      final dynamic opportunity = jsonDecode(response.body);
      if (!mounted) return;
      final dynamic result = await Navigator.push(
        context,
        MaterialPageRoute<dynamic>(
          builder: (_) => OpportunityDetailsScreen(
            opportunity: opportunity,
            userId: widget.userId,
            username: widget.username,
          ),
        ),
      );
      if (result == true) _loadData();
    } catch (error) {
      debugPrint('Opportunity details error: $error');
      _showSnackBar(
        'خطأ في تحميل بيانات الفرصة',
        AppColors.error,
        FontAwesomeIcons.circleExclamation,
      );
    }
  }

  Future<void> _openAddInteraction(dynamic task) async {
    final dynamic result = await Navigator.push(
      context,
      MaterialPageRoute<dynamic>(
        builder: (_) => AddOpportunityScreen(
          userId: widget.userId,
          username: widget.username,
          preSelectedPartyId: task['PartyID'],
          preSelectedOpportunityId: task['OpportunityID'],
          lockPreSelection: true,
        ),
      ),
    );
    if (result == true) _loadData();
  }

  // ---------------------------------------------------------------------------
  // بناء الواجهة
  // ---------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final List<List<dynamic>> filtered = _allFilteredLists;
    final List<dynamic> currentTasks = filtered[_selectedTabIndex];
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frmCrmTasksLegacy'),
        backgroundColor: AppColors.background(isDark),
        body: RefreshIndicator(
          color: AppColors.gold,
          backgroundColor: AppColors.navy,
          onRefresh: _loadData,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: <Widget>[
              SliverAppBar(
                pinned: true,
                elevation: 0,
                scrolledUnderElevation: 0,
                toolbarHeight: 60,
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                leading: const AppDrawerMenuButton(),
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'مركز المهام',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      _formatFullDate(DateTime.now()),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.48),
                        fontWeight: FontWeight.w500,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
                actions: <Widget>[
                  IconButton(
                    tooltip: 'تحديث وإعادة حساب القوائم',
                    onPressed: loading ? null : _loadData,
                    icon: loading
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.gold,
                            ),
                          )
                        : const Icon(Icons.refresh_rounded, size: 21),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 12, right: 2),
                    child: _buildFilterButton(),
                  ),
                ],
              ),
              SliverToBoxAdapter(child: _buildExecutiveDashboard(isDark)),
              SliverPersistentHeader(
                pinned: true,
                delegate: _PillTabsHeaderDelegate(
                  fontScale: MediaQuery.textScalerOf(context)
                      .scale(1)
                      .clamp(1.0, 1.6),
                  isDark: isDark,
                  selectedIndex: _selectedTabIndex,
                  tabConfigs: _tabConfigs,
                  counts: List<int>.generate(_tabConfigs.length, (int index) {
                    if (index == 4 &&
                        searchQuery.isEmpty &&
                        _selectedPriority == 'All' &&
                        _completedTotal != null) {
                      return _completedTotal!;
                    }
                    return filtered[index].length;
                  }),
                  onSelect: _selectTab,
                ),
              ),
              if (loading)
                const SliverToBoxAdapter(child: _TasksSkeleton())
              else if (hasError)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _TasksErrorState(
                    message:
                        '$errorMessage\nتحقق من اتصالك بالإنترنت ثم حاول مرة أخرى.',
                    onRetry: _loadData,
                  ),
                )
              else if (currentTasks.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildEmptyState(),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 36),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((
                      BuildContext context,
                      int index,
                    ) {
                      final dynamic task = currentTasks[index];
                      final Widget card = _ExecutiveTaskCard(
                        key: ValueKey<String>(
                          '${task['TaskID']}_${_selectedTabIndex}_${searchQuery}_${selectedEmployeeId}_${_selectedPriority}_${_sortMode.name}',
                        ),
                        task: task,
                        tabColor: _tabConfigs[_selectedTabIndex].color,
                        showOverdueLabel: _selectedTabIndex == 0,
                        overdueLabel: _overdueLabel(task),
                        companyName: _companyName(task),
                        opportunityValue: _opportunityValue(task),
                        onCall: () => _makePhoneCall(task['Phone']?.toString()),
                        onWhatsApp: () =>
                            _openWhatsApp(task['Phone']?.toString()),
                        onInteraction: () => _openAddInteraction(task),
                        onDetails: () => _openOpportunityDetails(task),
                        formatTime: _formatTime,
                        formatDate: _formatShortDate,
                        formatWeekday: _formatWeekday,
                        formatLastContact: _formatLastContact,
                      );
                      if (index >= 8) return card;
                      return card
                          .animate()
                          .fadeIn(
                            delay: Duration(milliseconds: 35 * index),
                            duration: 260.ms,
                          )
                          .slideY(
                            begin: 0.045,
                            end: 0,
                            curve: Curves.easeOutCubic,
                          );
                    }, childCount: currentTasks.length),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _selectTab(int index) {
    if (_selectedTabIndex == index) return;
    AppHaptics.selection();
    setState(() => _selectedTabIndex = index);
  }

  Widget _buildExecutiveDashboard(bool isDark) {
    final double fontScale = MediaQuery.textScalerOf(context)
        .scale(1)
        .clamp(1.0, 1.6);
    final List<int> dashboard = _dashboardCounts;
    final int totalActive = dashboard
        .take(4)
        .fold<int>(0, (int total, int count) => total + count);
    final int completed = dashboard[4];
    final int total = totalActive + completed;
    final double completionRate = total == 0 ? 0 : completed / total;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(30)),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: <Color>[
              AppColors.navy,
              Color.lerp(AppColors.navy, Colors.black, 0.34)!,
            ],
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: AppColors.navy.withValues(alpha: 0.20),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _HeaderGridPainter()),
              ),
            ),
            Positioned(
              left: -95,
              top: -115,
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.12),
                  ),
                ),
                child: Center(
                  child: Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.045),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 18),
              child: Column(
                children: <Widget>[
                  SizedBox(
                    height: 142 * fontScale,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Expanded(
                          flex: 13,
                          child: _ActiveMetricCard(
                            count: totalActive,
                            completionRate: completionRate,
                            onTap: () => _selectTab(1),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 9,
                          child: Column(
                            children: <Widget>[
                              Expanded(
                                child: _MiniMetricCard(
                                  label: 'متأخرة',
                                  count: dashboard[0],
                                  color: AppStatus.overdue,
                                  icon: Icons.alarm_rounded,
                                  isSelected: _selectedTabIndex == 0,
                                  onTap: () => _selectTab(0),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Expanded(
                                child: _MiniMetricCard(
                                  label: 'مهام اليوم',
                                  count: dashboard[1],
                                  color: AppColors.gold,
                                  icon: Icons.calendar_today_rounded,
                                  isSelected: _selectedTabIndex == 1,
                                  onTap: () => _selectTab(1),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ).animate().fadeIn(duration: 350.ms).slideY(begin: -0.04),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Container(
                          height: 54,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.11),
                            ),
                          ),
                          child: TextField(
                            controller: _searchController,
                            textInputAction: TextInputAction.search,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14.5,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText:
                                  'ابحث بالعميل، الشركة، الهاتف أو المهمة...',
                              hintStyle: TextStyle(
                                color: Colors.white.withValues(alpha: 0.40),
                                fontSize: 13.5,
                              ),
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                color: AppColors.gold,
                                size: 20,
                              ),
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? IconButton(
                                      tooltip: 'مسح البحث',
                                      icon: Icon(
                                        Icons.close_rounded,
                                        color: Colors.white.withValues(
                                          alpha: 0.55,
                                        ),
                                        size: 18,
                                      ),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => searchQuery = '');
                                      },
                                    )
                                  : null,
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 13,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _HeroFilterButton(
                        activeCount: _activeFilterCount,
                        onTap: _showFiltersSheet,
                      ),
                    ],
                  ).animate().fadeIn(delay: 100.ms, duration: 350.ms),
                  if (_activeFilterCount > 0 ||
                      _lastSyncedAt != null) ...<Widget>[
                    const SizedBox(height: 10),
                    _buildDashboardFooter(),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDashboardFooter() {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: <Widget>[
          if (selectedEmployeeId != null)
            _ActiveFilterChip(
              label: selectedEmployeeName ?? 'موظف محدد',
              icon: Icons.person_rounded,
              onClear: () async {
                setState(() {
                  selectedEmployeeId = null;
                  selectedEmployeeName = null;
                });
                await _loadData();
              },
            ),
          if (_selectedPriority != 'All') ...<Widget>[
            if (selectedEmployeeId != null) const SizedBox(width: 6),
            _ActiveFilterChip(
              label: _selectedPriority == 'High'
                  ? 'الأولوية: عاجل'
                  : _selectedPriority == 'Medium'
                  ? 'الأولوية: متوسطة'
                  : 'الأولوية: منخفضة',
              icon: Icons.flag_rounded,
              onClear: () => setState(() => _selectedPriority = 'All'),
            ),
          ],
          if (_activeFilterCount == 0 && _lastSyncedAt != null)
            Row(
              children: <Widget>[
                Icon(
                  Icons.check_circle_rounded,
                  size: 12,
                  color: AppColors.success.withValues(alpha: 0.85),
                ),
                const SizedBox(width: 5),
                Text(
                  'تم التحديث ${_formatTime('${_lastSyncedAt!.hour}:${_lastSyncedAt!.minute}')}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.40),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildFilterButton() {
    final bool active = _activeFilterCount > 0;
    return Semantics(
      button: true,
      label: 'تصفية وترتيب المهام',
      child: InkWell(
        onTap: _showFiltersSheet,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: active
                ? AppColors.gold.withValues(alpha: 0.16)
                : Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: active
                  ? AppColors.gold.withValues(alpha: 0.45)
                  : Colors.white.withValues(alpha: 0.10),
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Icon(
                Icons.tune_rounded,
                color: active ? AppColors.gold : Colors.white70,
                size: 19,
              ),
              if (_activeFilterCount > 0)
                Positioned(
                  top: 3,
                  left: 3,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 13),
                    height: 13,
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: const BoxDecoration(
                      color: AppColors.gold,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        '$_activeFilterCount',
                        style: TextStyle(
                          color: AppColors.navy,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final List<String> titles = <String>[
      'لا توجد مهام متأخرة',
      'لا توجد مهام لليوم',
      'لا توجد مهام للغد',
      'لا توجد مهام قادمة',
      'لم تكتمل أي مهمة بعد',
    ];
    return _TasksEmptyState(
      icon: _hasResultFilters
          ? Icons.search_off_rounded
          : _tabConfigs[_selectedTabIndex].icon,
      title: _hasResultFilters
          ? 'لا توجد نتائج مطابقة'
          : titles[_selectedTabIndex],
      message: _hasResultFilters
          ? 'جرّب كلمة بحث أخرى أو امسح الفلاتر لعرض نطاق أوسع من المهام.'
          : _selectedTabIndex == 0
          ? 'أنت على المسار الصحيح. راجع مهام اليوم وحافظ على هذا الإيقاع.'
          : 'ستظهر المهام هنا تلقائياً عند إضافتها أو انتقال موعدها إلى هذه القائمة.',
      actionLabel: _hasResultFilters ? 'مسح البحث والفلاتر' : null,
      onAction: _hasResultFilters ? _clearResultFilters : null,
    );
  }

  void _clearResultFilters() {
    _searchController.clear();
    setState(() {
      searchQuery = '';
      _selectedPriority = 'All';
    });
    if (selectedEmployeeId != null) {
      setState(() {
        selectedEmployeeId = null;
        selectedEmployeeName = null;
      });
      _loadData();
    }
  }

  Future<void> _showFiltersSheet() async {
    AppHaptics.tap();
    final _FilterResult? result = await showModalBottomSheet<_FilterResult>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext context) {
        return _TaskFiltersSheet(
          employees: employees,
          initialEmployeeId: selectedEmployeeId,
          initialPriority: _selectedPriority,
          initialSort: _sortMode,
        );
      },
    );
    if (result == null || !mounted) return;
    final bool employeeChanged = result.employeeId != selectedEmployeeId;
    setState(() {
      selectedEmployeeId = result.employeeId;
      selectedEmployeeName = result.employeeName;
      _selectedPriority = result.priority;
      _sortMode = result.sort;
    });
    if (employeeChanged) await _loadData();
  }
}

// =============================================================================
// لوحة المؤشرات التنفيذية
// =============================================================================
class _ActiveMetricCard extends StatelessWidget {
  final int count;
  final double completionRate;
  final VoidCallback onTap;
  const _ActiveMetricCard({
    required this.count,
    required this.completionRate,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(21),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: <Color>[
                AppColors.gold.withValues(alpha: 0.17),
                AppColors.gold.withValues(alpha: 0.055),
              ],
            ),
            borderRadius: BorderRadius.circular(21),
            border: Border.all(color: AppColors.gold.withValues(alpha: 0.28)),
          ),
          child: Stack(
            children: <Widget>[
              Positioned(
                left: -30,
                bottom: -42,
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.08),
                    ),
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 25,
                        height: 25,
                        decoration: BoxDecoration(
                          color: AppColors.gold,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.bolt_rounded,
                          color: AppColors.navy,
                          size: 15,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        'قيد المتابعة',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        Icons.north_west_rounded,
                        color: AppColors.gold.withValues(alpha: 0.55),
                        size: 13,
                      ),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        '$count',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          height: 1,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          'مهمة نشطة',
                          style: TextStyle(
                            color: AppColors.gold,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          '${(completionRate * 100).round()}% إنجاز',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.45),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: completionRate),
                      duration: const Duration(milliseconds: 650),
                      curve: Curves.easeOutCubic,
                      builder: (BuildContext context, double value, _) {
                        return LinearProgressIndicator(
                          value: value,
                          minHeight: 4,
                          backgroundColor: Colors.white.withValues(alpha: 0.10),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.gold,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniMetricCard extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;
  const _MiniMetricCard({
    required this.label,
    required this.count,
    required this.color,
    required this.icon,
    required this.isSelected,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? Colors.white.withValues(alpha: 0.11)
                : Colors.white.withValues(alpha: 0.045),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: isSelected
                  ? Colors.white.withValues(alpha: 0.24)
                  : Colors.white.withValues(alpha: 0.08),
            ),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 25,
                height: 25,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: color, size: 13),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.55),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '$count',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroFilterButton extends StatelessWidget {
  final int activeCount;
  final VoidCallback onTap;
  const _HeroFilterButton({required this.activeCount, required this.onTap});
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(15),
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        decoration: BoxDecoration(
          color: activeCount > 0
              ? AppColors.gold.withValues(alpha: 0.14)
              : Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: activeCount > 0
                ? AppColors.gold.withValues(alpha: 0.40)
                : Colors.white.withValues(alpha: 0.11),
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.filter_list_rounded,
              size: 18,
              color: activeCount > 0 ? AppColors.gold : Colors.white60,
            ),
            if (activeCount > 0) ...<Widget>[
              const SizedBox(width: 5),
              Text(
                '$activeCount',
                style: TextStyle(
                  color: AppColors.gold,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActiveFilterChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onClear;
  const _ActiveFilterChip({
    required this.label,
    required this.icon,
    required this.onClear,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(right: 12, left: 6, top: 6, bottom: 6),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 16, color: AppColors.gold),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.gold,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 3),
          InkWell(
            onTap: onClear,
            borderRadius: BorderRadius.circular(7),
            child: const Padding(
              padding: EdgeInsets.all(3),
              child: Icon(Icons.close_rounded, size: 16, color: AppColors.gold),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// التبويبات الثابتة
// =============================================================================
class _PillTabsHeaderDelegate extends SliverPersistentHeaderDelegate {
  final double fontScale;
  final bool isDark;
  final int selectedIndex;
  final List<_TabConfig> tabConfigs;
  final List<int> counts;
  final ValueChanged<int> onSelect;
  _PillTabsHeaderDelegate({
    required this.fontScale,
    required this.isDark,
    required this.selectedIndex,
    required this.tabConfigs,
    required this.counts,
    required this.onSelect,
  });
  @override
  double get minExtent => 72 * fontScale;
  @override
  double get maxExtent => 72 * fontScale;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: AppColors.background(isDark),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: tabConfigs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int index) {
          final _TabConfig config = tabConfigs[index];
          final bool selected = selectedIndex == index;
          return GestureDetector(
            onTap: () => onSelect(index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 230),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: selected ? AppColors.navy : AppColors.card(isDark),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected
                      ? AppColors.navy
                      : Theme.of(context).dividerColor.withValues(alpha: 0.09),
                ),
                boxShadow: selected
                    ? <BoxShadow>[
                        BoxShadow(
                          color: AppColors.navy.withValues(alpha: 0.14),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    config.icon,
                    size: 14,
                    color: selected ? AppColors.gold : config.color,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    config.label,
                    style: TextStyle(
                      color: selected
                          ? Colors.white
                          : Theme.of(context).colorScheme.onSurface,
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 230),
                    constraints: const BoxConstraints(minWidth: 21),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.gold
                          : config.color.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      '${counts[index]}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: selected ? AppColors.navy : config.color,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _PillTabsHeaderDelegate oldDelegate) {
    return oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.fontScale != fontScale ||
        oldDelegate.isDark != isDark ||
        oldDelegate.counts != counts;
  }
}

// =============================================================================
// بطاقة المهمة التنفيذية
// =============================================================================
class _ExecutiveTaskCard extends StatelessWidget {
  final dynamic task;
  final Color tabColor;
  final bool showOverdueLabel;
  final String overdueLabel;
  final String companyName;
  final String opportunityValue;
  final VoidCallback onCall;
  final VoidCallback onWhatsApp;
  final VoidCallback onInteraction;
  final VoidCallback onDetails;
  final String Function(dynamic) formatTime;
  final String Function(dynamic) formatDate;
  final String Function(dynamic) formatWeekday;
  final String Function(dynamic) formatLastContact;
  const _ExecutiveTaskCard({
    super.key,
    required this.task,
    required this.tabColor,
    required this.showOverdueLabel,
    required this.overdueLabel,
    required this.companyName,
    required this.opportunityValue,
    required this.onCall,
    required this.onWhatsApp,
    required this.onInteraction,
    required this.onDetails,
    required this.formatTime,
    required this.formatDate,
    required this.formatWeekday,
    required this.formatLastContact,
  });
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final bool isHigh = task['Priority'] == 'High';
    final bool isCompleted = task['Status'] == 'Completed';
    final Color statusColor = isCompleted
        ? AppColors.success
        : (isHigh ? AppColors.error : tabColor);
    final String clientName = (task['ClientName'] ?? 'عميل بدون اسم')
        .toString();
    final String initial = clientName.isNotEmpty ? clientName[0] : '?';
    final String timeText = formatTime(task['DueTime']);
    final String owner = (task['OpportunityOwnerName'] ?? '').toString().trim();
    final String assigned = (task['AssignedToName'] ?? '').toString().trim();
    final String lastContact = formatLastContact(task['LastContactDate']);
    final int colorSeed = clientName.codeUnits.fold<int>(
      0,
      (int total, int code) => total + code,
    );
    final Color avatarColor = HSLColor.fromAHSL(
      1,
      (colorSeed % 360).toDouble(),
      0.28,
      isDark ? 0.34 : 0.30,
    ).toColor();
    return Dismissible(
      key: Key('task_${task['TaskID']}'),
      direction: DismissDirection.horizontal,
      background: _SwipeBackground(
        color: AppColors.success,
        icon: FontAwesomeIcons.phone,
        label: 'اتصال سريع',
        alignment: Alignment.centerRight,
      ),
      secondaryBackground: _SwipeBackground(
        color: AppColors.whatsapp,
        icon: FontAwesomeIcons.whatsapp,
        label: 'واتساب سريع',
        alignment: Alignment.centerLeft,
      ),
      confirmDismiss: (DismissDirection direction) async {
        AppHaptics.tap();
        if (direction == DismissDirection.startToEnd) {
          onCall();
        } else {
          onWhatsApp();
        }
        return false;
      },
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onDetails,
          borderRadius: BorderRadius.circular(22),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: AppColors.card(isDark),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isHigh && !isCompleted
                    ? AppColors.error.withValues(alpha: 0.24)
                    : theme.dividerColor.withValues(alpha: 0.075),
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.04),
                  blurRadius: 20,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(
                children: <Widget>[
                  Positioned(
                    right: 0,
                    top: 20,
                    bottom: 20,
                    child: Container(
                      width: 3,
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.85),
                        borderRadius: const BorderRadius.horizontal(
                          left: Radius.circular(5),
                        ),
                      ),
                    ),
                  ),
                  Column(
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 15, 13),
                        child: Column(
                          children: <Widget>[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Container(
                                  width: 45,
                                  height: 45,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topRight,
                                      end: Alignment.bottomLeft,
                                      colors: <Color>[
                                        avatarColor,
                                        Color.lerp(
                                          avatarColor,
                                          Colors.black,
                                          0.25,
                                        )!,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
                                    ),
                                  ),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: <Widget>[
                                      Text(
                                        initial,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Positioned(
                                        bottom: -1,
                                        left: -1,
                                        child: Container(
                                          width: 12,
                                          height: 12,
                                          decoration: BoxDecoration(
                                            color: statusColor,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: AppColors.card(isDark),
                                              width: 3,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      const SizedBox(height: 1),
                                      Row(
                                        children: <Widget>[
                                          Flexible(
                                            child: Text(
                                              clientName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.w800,
                                                color: isCompleted
                                                    ? theme
                                                          .colorScheme
                                                          .onSurfaceVariant
                                                    : theme
                                                          .colorScheme
                                                          .onSurface,
                                              ),
                                            ),
                                          ),
                                          if (isHigh &&
                                              !isCompleted) ...<Widget>[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 5,
                                                    vertical: 1,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: AppColors.error
                                                    .withValues(alpha: 0.10),
                                                borderRadius:
                                                    BorderRadius.circular(5),
                                              ),
                                              child: Text(
                                                'عاجل',
                                                style: TextStyle(
                                                  color: AppColors.error,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (companyName.isNotEmpty) ...<Widget>[
                                        const SizedBox(height: 2),
                                        Text(
                                          companyName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 5),
                                      Row(
                                        children: <Widget>[
                                          Icon(
                                            _taskTypeIcon(
                                              (task['TaskTypeNameAr'] ?? '')
                                                  .toString(),
                                            ),
                                            size: 11,
                                            color: statusColor,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              (task['TaskTypeNameAr'] ??
                                                      'متابعة عميل')
                                                  .toString(),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: statusColor,
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          if (showOverdueLabel &&
                                              overdueLabel.isNotEmpty)
                                            Flexible(
                                              child: Text(
                                                ' • $overdueLabel',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: AppStatus.overdue,
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  constraints: const BoxConstraints(
                                    minWidth: 66,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.035)
                                        : AppColors.classicInner(isDark),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: theme.dividerColor.withValues(
                                        alpha: 0.07,
                                      ),
                                    ),
                                  ),
                                  child: Column(
                                    children: <Widget>[
                                      Text(
                                        formatWeekday(task['DueDate']),
                                        style: TextStyle(
                                          color: statusColor,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          height: 1.3,
                                        ),
                                      ),
                                      Text(
                                        formatDate(task['DueDate']),
                                        style: TextStyle(
                                          color: theme.colorScheme.onSurface,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w800,
                                          height: 1.35,
                                        ),
                                      ),
                                      if (timeText.isNotEmpty)
                                        Text(
                                          timeText,
                                          textDirection: ui.TextDirection.rtl,
                                          style: TextStyle(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            height: 1.4,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.028)
                                    : AppColors.classicInner(isDark),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: theme.dividerColor.withValues(
                                    alpha: 0.055,
                                  ),
                                ),
                              ),
                              child: Text(
                                (task['TaskDescription'] ??
                                        'متابعة العميل وتحديث حالة الفرصة')
                                    .toString(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1.75,
                                  fontWeight: FontWeight.w500,
                                  color: isCompleted
                                      ? theme.colorScheme.onSurfaceVariant
                                      : theme.colorScheme.onSurface,
                                  decoration: isCompleted
                                      ? TextDecoration.lineThrough
                                      : null,
                                  decorationColor: theme.dividerColor
                                      .withValues(alpha: 0.3),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            _TaskInfoGrid(
                              isDark: isDark,
                              cells: <_TaskInfoCell>[
                                if ((task['Phone'] ?? '')
                                    .toString()
                                    .trim()
                                    .isNotEmpty)
                                  _TaskInfoCell(
                                    label: 'الهاتف',
                                    value: (task['Phone'] ?? '')
                                        .toString()
                                        .trim(),
                                    ltr: true,
                                  ),
                                if (opportunityValue.isNotEmpty)
                                  _TaskInfoCell(
                                    label: 'قيمة الفرصة',
                                    value: opportunityValue,
                                  ),
                                if (owner.isNotEmpty)
                                  _TaskInfoCell(
                                    label: 'مالك الفرصة',
                                    value: owner,
                                  ),
                                if (assigned.isNotEmpty && assigned != owner)
                                  _TaskInfoCell(
                                    label: 'المسؤول',
                                    value: assigned,
                                  ),
                                _TaskInfoCell(
                                  label: 'آخر تواصل',
                                  value: lastContact,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (!isCompleted)
                        Container(
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.022)
                                : AppColors.classicInner(isDark),
                            border: Border(
                              top: BorderSide(
                                color: theme.dividerColor.withValues(
                                  alpha: 0.07,
                                ),
                              ),
                            ),
                          ),
                          child: IntrinsicHeight(
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: _DockButton(
                                    label: 'اتصال',
                                    icon: Icons.call_rounded,
                                    color: AppColors.success,
                                    onTap: onCall,
                                  ),
                                ),
                                VerticalDivider(
                                  width: 1,
                                  thickness: 1,
                                  color: theme.dividerColor.withValues(
                                    alpha: 0.07,
                                  ),
                                ),
                                Expanded(
                                  child: _DockButton(
                                    label: 'واتساب',
                                    faIcon: FontAwesomeIcons.whatsapp,
                                    color: AppColors.whatsapp,
                                    onTap: onWhatsApp,
                                  ),
                                ),
                                Expanded(
                                  flex: 2,
                                  child: _DockButton(
                                    label: 'تسجيل تواصل',
                                    icon: Icons.add_comment_rounded,
                                    color: AppColors.gold,
                                    isHighlight: true,
                                    onTap: onInteraction,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 15),
                          decoration: BoxDecoration(
                            color: AppColors.success.withValues(alpha: 0.045),
                            border: Border(
                              top: BorderSide(
                                color: theme.dividerColor.withValues(
                                  alpha: 0.07,
                                ),
                              ),
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              const Icon(
                                Icons.check_circle_rounded,
                                size: 14,
                                color: AppColors.success,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'اكتملت المهمة بنجاح',
                                style: TextStyle(
                                  color: AppColors.success,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                formatDate(task['DueDate']),
                                style: TextStyle(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  IconData _taskTypeIcon(String type) {
    if (type.contains('اجتماع')) return Icons.videocam_outlined;
    if (type.contains('زيارة')) return Icons.location_on_outlined;
    if (type.contains('عرض')) return Icons.description_outlined;
    if (type.contains('اتصال') || type.contains('مكالمة')) {
      return Icons.phone_outlined;
    }
    return Icons.chat_bubble_outline_rounded;
  }
}

class _TaskInfoCell {
  final String label;
  final String value;
  final bool ltr;
  const _TaskInfoCell({
    required this.label,
    required this.value,
    this.ltr = false,
  });
}

class _TaskInfoGrid extends StatelessWidget {
  final bool isDark;
  final List<_TaskInfoCell> cells;
  const _TaskInfoGrid({required this.isDark, required this.cells});

  @override
  Widget build(BuildContext context) {
    if (cells.isEmpty) return const SizedBox.shrink();
    final double fontScale = MediaQuery.textScalerOf(context)
        .scale(1)
        .clamp(1.0, 1.6);
    final int columns = fontScale > 1.3 ? 1 : 2;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double cellWidth =
            (constraints.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: cells
              .map(
                (_TaskInfoCell cell) => SizedBox(
                  width: cellWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        cell.label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.classicHint(isDark),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        cell.value,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textDirection: cell.ltr ? ui.TextDirection.ltr : null,
                        textAlign: cell.ltr ? TextAlign.right : null,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.classicText(isDark),
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _DockButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final FaIconData? faIcon;
  final Color color;
  final bool isHighlight;
  final VoidCallback onTap;
  const _DockButton({
    required this.label,
    this.icon,
    this.faIcon,
    required this.color,
    this.isHighlight = false,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 54,
        color: isHighlight ? AppColors.navy : null,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (faIcon != null)
              FaIcon(faIcon!, size: 14, color: color)
            else if (icon != null)
              Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: isHighlight
                        ? (isDark ? AppColors.gold : Colors.white)
                        : color,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (isHighlight) ...<Widget>[
              const SizedBox(width: 4),
              const Icon(
                Icons.north_west_rounded,
                size: 12,
                color: AppColors.gold,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SwipeBackground extends StatelessWidget {
  final Color color;
  final FaIconData icon;
  final String label;
  final Alignment alignment;
  const _SwipeBackground({
    required this.color,
    required this.icon,
    required this.label,
    required this.alignment,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(22),
      ),
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (alignment == Alignment.centerLeft) ...<Widget>[
            Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            const SizedBox(width: 9),
          ],
          FaIcon(icon, color: Colors.white, size: 18),
          if (alignment == Alignment.centerRight) ...<Widget>[
            const SizedBox(width: 9),
            Text(
              label,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// =============================================================================
// نافذة التصفية والترتيب
// =============================================================================
class _TaskFiltersSheet extends StatefulWidget {
  final List<dynamic> employees;
  final int? initialEmployeeId;
  final String initialPriority;
  final _TaskSort initialSort;
  const _TaskFiltersSheet({
    required this.employees,
    required this.initialEmployeeId,
    required this.initialPriority,
    required this.initialSort,
  });
  @override
  State<_TaskFiltersSheet> createState() => _TaskFiltersSheetState();
}

class _TaskFiltersSheetState extends State<_TaskFiltersSheet> {
  late int? employeeId = widget.initialEmployeeId;
  late String employeeName = _initialEmployeeName();
  late String priority = widget.initialPriority;
  late _TaskSort sort = widget.initialSort;
  String _initialEmployeeName() {
    if (widget.initialEmployeeId == null) return '';
    for (final dynamic employee in widget.employees) {
      if (employee['EmployeeID'] == widget.initialEmployeeId) {
        return (employee['FullName'] ?? '').toString();
      }
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: <Widget>[
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 15, 18, 13),
            child: Row(
              children: <Widget>[
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.gold.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.tune_rounded,
                    color: AppColors.gold,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'تصفية وترتيب المهام',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'خصّص القائمة بما يناسب أولويات عملك',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: theme.dividerColor.withValues(alpha: 0.08)),
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _FilterSectionTitle(
                    icon: Icons.groups_rounded,
                    title: 'صاحب الفرصة',
                  ),
                  const SizedBox(height: 11),
                  GridView.count(
                    crossAxisCount: 2,
                    childAspectRatio: 3.25,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    children: <Widget>[
                      _EmployeeFilterCard(
                        name: 'كل الفريق',
                        subtitle: 'عرض جميع المهام',
                        selected: employeeId == null,
                        isAll: true,
                        onTap: () => setState(() {
                          employeeId = null;
                          employeeName = '';
                        }),
                      ),
                      ...widget.employees.map((dynamic employee) {
                        final int? id = employee['EmployeeID'] is int
                            ? employee['EmployeeID'] as int
                            : int.tryParse(
                                (employee['EmployeeID'] ?? '').toString(),
                              );
                        final String name = (employee['FullName'] ?? '')
                            .toString();
                        return _EmployeeFilterCard(
                          name: name,
                          subtitle:
                              (employee['JobTitle'] ??
                                      employee['Role'] ??
                                      'فريق المبيعات')
                                  .toString(),
                          selected: id != null && employeeId == id,
                          onTap: () => setState(() {
                            employeeId = id;
                            employeeName = name;
                          }),
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 22),
                  _FilterSectionTitle(
                    icon: Icons.flag_outlined,
                    title: 'الأولوية',
                  ),
                  const SizedBox(height: 11),
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.035)
                          : AppColors.classicInner(isDark),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Row(
                      children: <Widget>[
                        _PriorityOption(
                          label: 'الكل',
                          value: 'All',
                          groupValue: priority,
                          onChanged: (String value) =>
                              setState(() => priority = value),
                        ),
                        _PriorityOption(
                          label: 'عاجل',
                          value: 'High',
                          groupValue: priority,
                          onChanged: (String value) =>
                              setState(() => priority = value),
                        ),
                        _PriorityOption(
                          label: 'متوسطة',
                          value: 'Medium',
                          groupValue: priority,
                          onChanged: (String value) =>
                              setState(() => priority = value),
                        ),
                        _PriorityOption(
                          label: 'منخفضة',
                          value: 'Low',
                          groupValue: priority,
                          onChanged: (String value) =>
                              setState(() => priority = value),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  _FilterSectionTitle(
                    icon: Icons.swap_vert_rounded,
                    title: 'ترتيب العرض',
                  ),
                  const SizedBox(height: 11),
                  _SortOption(
                    title: 'الأقرب استحقاقاً',
                    subtitle: 'ابدأ بالمواعيد الأكثر إلحاحاً',
                    icon: Icons.schedule_rounded,
                    selected: sort == _TaskSort.due,
                    onTap: () => setState(() => sort = _TaskSort.due),
                  ),
                  const SizedBox(height: 8),
                  _SortOption(
                    title: 'الأولوية الأعلى',
                    subtitle: 'المهام العاجلة في المقدمة',
                    icon: Icons.priority_high_rounded,
                    selected: sort == _TaskSort.priority,
                    onTap: () => setState(() => sort = _TaskSort.priority),
                  ),
                  const SizedBox(height: 8),
                  _SortOption(
                    title: 'الأحدث تواصلاً',
                    subtitle: 'حسب آخر نشاط مسجل مع العميل',
                    icon: Icons.history_rounded,
                    selected: sort == _TaskSort.recent,
                    onTap: () => setState(() => sort = _TaskSort.recent),
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(
                top: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.08),
                ),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: () => setState(() {
                      employeeId = null;
                      employeeName = '';
                      priority = 'All';
                      sort = _TaskSort.due;
                    }),
                    icon: const Icon(Icons.restart_alt_rounded, size: 16),
                    label: Text(
                      'إعادة ضبط',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      foregroundColor: theme.colorScheme.onSurfaceVariant,
                      side: BorderSide(
                        color: theme.dividerColor.withValues(alpha: 0.12),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(
                          context,
                          _FilterResult(
                            employeeId: employeeId,
                            employeeName: employeeId == null
                                ? null
                                : employeeName,
                            priority: priority,
                            sort: sort,
                          ),
                        );
                      },
                      icon: const Icon(Icons.arrow_back_rounded, size: 16),
                      label: Text(
                        'عرض النتائج',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        backgroundColor: AppColors.navy,
                        foregroundColor: Colors.white,
                        iconColor: AppColors.gold,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ).animate().slideY(
      begin: 0.06,
      end: 0,
      duration: 280.ms,
      curve: Curves.easeOutCubic,
    );
  }
}

class _FilterSectionTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  const _FilterSectionTitle({required this.icon, required this.title});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 16, color: AppColors.gold),
        const SizedBox(width: 7),
        Text(
          title,
          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}

class _EmployeeFilterCard extends StatelessWidget {
  final String name;
  final String subtitle;
  final bool selected;
  final bool isAll;
  final VoidCallback onTap;
  const _EmployeeFilterCard({
    required this.name,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.isAll = false,
  });
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.gold.withValues(alpha: 0.09)
              : theme.colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppColors.gold.withValues(alpha: 0.55)
                : theme.dividerColor.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 31,
              height: 31,
              decoration: BoxDecoration(
                color: selected
                    ? AppColors.navy
                    : AppColors.gold.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: isAll
                    ? const Icon(
                        Icons.groups_rounded,
                        size: 15,
                        color: AppColors.gold,
                      )
                    : Text(
                        name.isNotEmpty ? name[0] : '?',
                        style: TextStyle(
                          color: selected ? AppColors.gold : AppColors.gold,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_circle_rounded,
                size: 14,
                color: AppColors.gold,
              ),
          ],
        ),
      ),
    );
  }
}

class _PriorityOption extends StatelessWidget {
  final String label;
  final String value;
  final String groupValue;
  final ValueChanged<String> onChanged;
  const _PriorityOption({
    required this.label,
    required this.value,
    required this.groupValue,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) {
    final bool selected = value == groupValue;
    return Expanded(
      child: GestureDetector(
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Theme.of(context).colorScheme.surface : null,
            borderRadius: BorderRadius.circular(11),
            boxShadow: selected
                ? <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected
                  ? Theme.of(context).colorScheme.onSurface
                  : Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _SortOption extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _SortOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? AppColors.gold.withValues(alpha: 0.065) : null,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? AppColors.gold.withValues(alpha: 0.45)
                : theme.dividerColor.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 17,
              height: 17,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected
                      ? AppColors.gold
                      : theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.35,
                        ),
                  width: 1.3,
                ),
              ),
              child: selected
                  ? Center(
                      child: Container(
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(
                          color: AppColors.gold,
                          shape: BoxShape.circle,
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              icon,
              size: 17,
              color: selected
                  ? AppColors.gold
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// حالات التحميل والفراغ والخطأ
// =============================================================================
class _TasksSkeleton extends StatelessWidget {
  const _TasksSkeleton();
  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 30),
          child: Column(
            children: List<Widget>.generate(4, (int index) {
              return Container(
                height: 210,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.card(isDark),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: Theme.of(context).dividerColor
                        .withValues(alpha: 0.06),
                  ),
                ),
                child: Column(
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        _SkeletonBox(width: 45, height: 45, radius: 14),
                        const SizedBox(width: 11),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              _SkeletonBox(width: 130, height: 12, radius: 5),
                              SizedBox(height: 8),
                              _SkeletonBox(width: 90, height: 8, radius: 4),
                            ],
                          ),
                        ),
                        _SkeletonBox(width: 66, height: 52, radius: 12),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const _SkeletonBox(
                      width: double.infinity,
                      height: 60,
                      radius: 14,
                    ),
                    const SizedBox(height: 16),
                    const Row(
                      children: <Widget>[
                        _SkeletonBox(width: 90, height: 9, radius: 4),
                        Spacer(),
                        _SkeletonBox(width: 75, height: 9, radius: 4),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ),
        )
        .animate(
          onPlay: (AnimationController controller) => controller.repeat(),
        )
        .shimmer(
          duration: 1300.ms,
          color: AppColors.gold.withValues(alpha: 0.08),
        );
  }
}

class _SkeletonBox extends StatelessWidget {
  final double width;
  final double height;
  final double radius;
  const _SkeletonBox({
    required this.width,
    required this.height,
    required this.radius,
  });
  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class _TasksEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  const _TasksEmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(30, 40, 30, 60),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                color: AppColors.gold.withValues(alpha: 0.075),
                borderRadius: BorderRadius.circular(25),
                border: Border.all(
                  color: AppColors.gold.withValues(alpha: 0.12),
                ),
              ),
              child: Icon(icon, size: 30, color: AppColors.gold),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.8,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (actionLabel != null && onAction != null) ...<Widget>[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
                label: Text(
                  actionLabel!,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  foregroundColor: Colors.white,
                  iconColor: AppColors.gold,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.04);
  }
}

class _TasksErrorState extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;
  const _TasksErrorState({required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(23),
              ),
              child: const Icon(
                Icons.cloud_off_rounded,
                color: AppColors.error,
                size: 30,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'حدثت مشكلة في التحميل',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.8,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: Text(
                'إعادة المحاولة',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.navy,
                foregroundColor: Colors.white,
                iconColor: AppColors.gold,
                minimumSize: const Size(150, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// نماذج مساعدة
// =============================================================================
class _TabConfig {
  final String label;
  final IconData icon;
  final Color color;
  const _TabConfig(this.label, this.icon, this.color);
}

class _FilterResult {
  final int? employeeId;
  final String? employeeName;
  final String priority;
  final _TaskSort sort;
  const _FilterResult({
    required this.employeeId,
    required this.employeeName,
    required this.priority,
    required this.sort,
  });
}

class _HeaderGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.018)
      ..strokeWidth = 1;
    const double spacing = 42;
    for (double x = 0; x < size.width; x += spacing) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
