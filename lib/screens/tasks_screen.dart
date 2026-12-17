import 'dart:async';

import '../services/app_colors.dart';
import '../services/design_tokens.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';
import 'add_interaction_screen.dart';
import 'opportunity_details_screen.dart';
import '../core/auth/session_service.dart';

import '../widgets/app_drawer.dart';
import '../widgets/design_kit.dart';

// ══════════════════════════════════════════════
//  📱 الشاشة الرئيسية
// ══════════════════════════════════════════════
class TasksScreen extends StatefulWidget {
  final int userId;
  final String username;

  const TasksScreen({super.key, required this.userId, required this.username});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  List<dynamic> overdueTasks = [];
  List<dynamic> todayTasks = [];
  List<dynamic> tomorrowTasks = [];
  List<dynamic> upcomingTasks = [];
  List<dynamic> completedTasks = [];
  List<dynamic> employees = [];

  int? selectedEmployeeId;
  String? selectedEmployeeName;
  bool loading = true;
  bool hasError = false;
  String errorMessage = '';
  String searchQuery = '';
  bool _searchVisible = false;

  final List<_TabConfig> _tabConfigs = [
    _TabConfig(
      'متأخرة',
      FontAwesomeIcons.triangleExclamation,
      AppStatus.overdue,
    ),
    _TabConfig('اليوم', FontAwesomeIcons.calendarDay, AppColors.warning),
    _TabConfig('غداً', FontAwesomeIcons.calendarPlus, AppColors.info),
    _TabConfig('قادمة', FontAwesomeIcons.calendarWeek, AppColors.infoLight),
    _TabConfig('مكتملة', FontAwesomeIcons.circleCheck, AppColors.success),
  ];

  /// أيقونات Material لحالات التبويبات الفارغة — AppEmpty يقبل IconData فقط
  static const List<IconData> _tabEmptyIcons = [
    Icons.warning_amber_rounded,
    Icons.today_rounded,
    Icons.event_rounded,
    Icons.calendar_month_rounded,
    Icons.check_circle_rounded,
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _searchController.addListener(_onSearchChanged);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  // ══════════════════════════════════════════
  //  🔄 تحميل البيانات
  // ══════════════════════════════════════════

  void _onSearchChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        setState(() => searchQuery = _searchController.text.toLowerCase());
      }
    });
  }

  Future<void> _loadData() async {
    setState(() {
      loading = true;
      hasError = false;
    });

    try {
      await Future.wait([_fetchEmployees(), _fetchTasks()]);
    } catch (e) {
      if (mounted) {
        setState(() {
          hasError = true;
          errorMessage = 'حدث خطأ أثناء تحميل البيانات';
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _fetchEmployees() async {
    try {
      final res = await http
          .get(
            Uri.parse('$baseUrl/api/opportunities/employees'),
            headers: SessionService.instance.authHeaders,
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (mounted) {
          setState(() => employees = data is List ? data : []);
        }
      }
    } catch (e) {
      debugPrint('❌ Error fetching employees: $e');
    }
  }

  Future<void> _fetchTasks() async {
    try {
      String url = '$baseUrl/api/tasks';
      if (selectedEmployeeId != null) {
        url += '?opportunityEmployeeId=$selectedEmployeeId';
      }

      final res = await http
          .get(Uri.parse(url), headers: SessionService.instance.authHeaders)
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final List<dynamic> allTasks = jsonDecode(res.body);

        final overdue = <dynamic>[];
        final today = <dynamic>[];
        final tomorrow = <dynamic>[];
        final upcoming = <dynamic>[];
        final completed = <dynamic>[];

        for (final task in allTasks) {
          final status = task['TaskDueStatus'] ?? '';
          final taskStatus = task['Status'] ?? '';

          if (taskStatus == 'Completed') {
            completed.add(task);
          } else if (status == 'Overdue') {
            overdue.add(task);
          } else if (status == 'Today') {
            today.add(task);
          } else if (status == 'Tomorrow') {
            tomorrow.add(task);
          } else {
            upcoming.add(task);
          }
        }

        if (mounted) {
          setState(() {
            overdueTasks = overdue;
            todayTasks = today;
            tomorrowTasks = tomorrow;
            upcomingTasks = upcoming;
            completedTasks = completed;
          });
        }
      } else {
        throw Exception('Server returned ${res.statusCode}');
      }
    } catch (e) {
      debugPrint('❌ Error fetching tasks: $e');
      rethrow;
    }
  }

  List<dynamic> _filterTasks(List<dynamic> tasks) {
    if (searchQuery.isEmpty) return tasks;

    return tasks.where((task) {
      final name = (task['ClientName'] ?? '').toString().toLowerCase();
      final phone = (task['Phone'] ?? '').toString().toLowerCase();
      final desc = (task['TaskDescription'] ?? '').toString().toLowerCase();
      final owner = (task['OpportunityOwnerName'] ?? '')
          .toString()
          .toLowerCase();
      final assigned = (task['AssignedToName'] ?? '').toString().toLowerCase();

      return name.contains(searchQuery) ||
          phone.contains(searchQuery) ||
          desc.contains(searchQuery) ||
          owner.contains(searchQuery) ||
          assigned.contains(searchQuery);
    }).toList();
  }

  List<List<dynamic>> get _allFilteredLists => [
    _filterTasks(overdueTasks),
    _filterTasks(todayTasks),
    _filterTasks(tomorrowTasks),
    _filterTasks(upcomingTasks),
    _filterTasks(completedTasks),
  ];

  // ══════════════════════════════════════════
  //  📞 دوال الاتصال والواتساب
  // ══════════════════════════════════════════

  Future<bool> _showConfirmDialog({
    required String title,
    required String message,
    required FaIconData icon,
    required Color color,
  }) async {
    HapticFeedback.lightImpact();
    return await showDialog<bool>(
          context: context,
          builder: (ctx) {
            final dialogTheme = Theme.of(ctx);
            return AlertDialog(
              backgroundColor: dialogTheme.colorScheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: AppRadius.all(AppRadius.xxl),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.15),
                      borderRadius: AppRadius.all(AppRadius.xs),
                    ),
                    child: FaIcon(icon, color: color, size: 18),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Text(
                    title,
                    style: TextStyle(
                      color: dialogTheme.colorScheme.onSurface,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
              content: Text(
                message,
                style: TextStyle(
                  color: dialogTheme.colorScheme.onSurfaceVariant,
                  fontSize: 14,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(
                    'إلغاء',
                    style: TextStyle(
                      color: dialogTheme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: color,
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.all(AppRadius.xs),
                    ),
                  ),
                  child: Text('تأكيد', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  Future<void> _makePhoneCall(String? phone) async {
    if (phone == null || phone.trim().isEmpty) {
      _showSnackBar(
        'لا يوجد رقم هاتف متاح',
        AppColors.error,
        FontAwesomeIcons.phoneSlash,
      );
      return;
    }

    final confirmed = await _showConfirmDialog(
      title: 'اتصال',
      message: 'هل تريد الاتصال بـ $phone؟',
      icon: FontAwesomeIcons.phone,
      color: AppColors.success,
    );
    if (!confirmed) return;

    final uri = Uri.parse('tel:$phone');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      _showSnackBar(
        'فشل في فتح تطبيق الهاتف',
        AppColors.error,
        FontAwesomeIcons.circleExclamation,
      );
    }
  }

  Future<void> _openWhatsApp(String? phone) async {
    if (phone == null || phone.trim().isEmpty) {
      _showSnackBar(
        'لا يوجد رقم هاتف متاح',
        AppColors.error,
        FontAwesomeIcons.phoneSlash,
      );
      return;
    }

    final confirmed = await _showConfirmDialog(
      title: 'واتساب',
      message: 'هل تريد مراسلة $phone عبر واتساب؟',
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

    final businessUri = Uri.parse('whatsapp://send?phone=$cleanPhone');
    final normalUri = Uri.parse('https://wa.me/$cleanPhone');

    if (await canLaunchUrl(businessUri)) {
      await launchUrl(businessUri);
    } else if (await canLaunchUrl(normalUri)) {
      await launchUrl(normalUri, mode: LaunchMode.externalApplication);
    } else {
      _showSnackBar(
        'فشل في فتح واتساب',
        AppColors.error,
        FontAwesomeIcons.circleExclamation,
      );
    }
  }

  // ══════════════════════════════════════════
  //  🔧 دوال مساعدة
  // ══════════════════════════════════════════

  String _formatTime(dynamic time) {
    if (time == null) return '';
    try {
      if (time.toString().contains(':')) {
        final parts = time.toString().split(':');
        final hour = int.parse(parts[0]);
        final minute = parts[1];
        final period = hour >= 12 ? 'م' : 'ص';
        final hour12 = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);
        return '$hour12:$minute $period';
      }
    } catch (_) {}
    return time.toString();
  }

  void _showSnackBar(String message, Color color, FaIconData icon) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            FaIcon(icon, color: Colors.white, size: 16),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message, style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
        backgroundColor: color.withValues(alpha: 0.9),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.all(AppRadius.sm),
        ),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _openOpportunityDetails(dynamic task) async {
    if (task['OpportunityID'] == null) {
      _showSnackBar(
        'لا توجد فرصة مرتبطة',
        AppColors.warning,
        FontAwesomeIcons.circleExclamation,
      );
      return;
    }

    try {
      final res = await http.get(
        Uri.parse('$baseUrl/api/opportunities/${task['OpportunityID']}'),
        headers: SessionService.instance.authHeaders,
      );

      if (res.statusCode == 200) {
        final opportunity = jsonDecode(res.body);
        if (mounted) {
          final result = await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => OpportunityDetailsScreen(
                opportunity: opportunity,
                userId: widget.userId,
                username: widget.username,
              ),
            ),
          );
          if (result == true) _loadData();
        }
      }
    } catch (e) {
      _showSnackBar(
        'خطأ في تحميل الفرصة',
        AppColors.error,
        FontAwesomeIcons.circleExclamation,
      );
    }
  }

  void _openAddInteraction(dynamic task) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddInteractionScreen(
          userId: widget.userId,
          username: widget.username,
          preSelectedPartyId: task['PartyID'],
          preSelectedOpportunityId: task['OpportunityID'],
        ),
      ),
    );

    if (result == true) _loadData();
  }

  // ══════════════════════════════════════════
  //  🎨 بناء الواجهة الرئيسية
  // ══════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: 'frmCrmTasksLegacy'),
      backgroundColor: isDark
          ? AppColors.background(true)
          : const Color(0xFFF7F3EA),
      appBar: _buildAppBar(),
      body: _buildBody(),
    );
  }

  static const _navy = Color(0xFF0E1A2E);
  static const _navyMid = Color(0xFF22406E);
  static const _gold = Color(0xFFC9A227);

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      elevation: 0,
      toolbarHeight: 76,
      flexibleSpace: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [_navyMid, _navy],
          ),
        ),
      ),
      leading: const AppDrawerMenuButton(),
      titleSpacing: 0,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'إدارة المهام',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 24,
              height: 1.1,
            ),
          ),
          Text(
            'تابع مهامك وتابع عملاءك بسهولة',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.75),
              fontSize: 12,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      actions: [
        _headerCircleButton(
          icon: Icons.search_rounded,
          active: _searchVisible || searchQuery.isNotEmpty,
          onTap: () => setState(() => _searchVisible = !_searchVisible),
        ),
        const SizedBox(width: 8),
        _buildFilterButton(),
        const SizedBox(width: 16),
      ],
    );
  }

  Widget _headerCircleButton({
    required IconData icon,
    required VoidCallback onTap,
    bool active = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active
              ? _gold.withValues(alpha: 0.25)
              : Colors.white.withValues(alpha: 0.10),
          border: Border.all(
            color: active
                ? _gold.withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.35),
          ),
        ),
        child: Icon(icon, color: active ? _gold : Colors.white, size: 20),
      ),
    );
  }

  // ─── زر الفلتر ───
  Widget _buildFilterButton() {
    final bool hasFilter = selectedEmployeeId != null;
    return GestureDetector(
      onTap: _showEmployeeFilter,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: hasFilter
                  ? _gold.withValues(alpha: 0.25)
                  : Colors.white.withValues(alpha: 0.10),
              border: Border.all(
                color: hasFilter
                    ? _gold.withValues(alpha: 0.6)
                    : Colors.white.withValues(alpha: 0.35),
              ),
            ),
            child: Icon(
              Icons.filter_list_rounded,
              color: hasFilter ? _gold : Colors.white,
              size: 20,
            ),
          ),
          if (hasFilter)
            PositionedDirectional(
              top: -2,
              end: -2,
              child: Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: _gold,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ─── شريط البحث ───
  Widget _buildSearchBar() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.page,
        AppSpacing.md,
        AppSpacing.page,
        0,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkCard : Colors.white,
          borderRadius: BorderRadius.circular(999),
          boxShadow: [
            BoxShadow(
              color: _navy.withValues(alpha: 0.06),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: TextField(
          controller: _searchController,
          autofocus: true,
          style: TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: 'بحث بالاسم، الهاتف، الوصف...',
            hintStyle: TextStyle(fontSize: 13),
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => searchQuery = '');
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
          ),
        ),
      ),
    );
  }

  // ─── حبوب التبويبات ───
  Widget _buildTabPills() {
    final filtered = _allFilteredLists;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.page,
        AppSpacing.lg,
        AppSpacing.page,
        AppSpacing.xs,
      ),
      child: Row(
        children: List.generate(5, (i) {
          final selected = _tabController.index == i;
          final count = filtered[i].length;
          return Padding(
            padding: EdgeInsetsDirectional.only(end: i == 4 ? 0 : 8),
            child: GestureDetector(
              onTap: () => _tabController.animateTo(i),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? _navy
                      : (isDark ? AppColors.darkCard : Colors.white),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selected ? _navy : const Color(0xFFE7E1D2),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _navy.withValues(alpha: 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _tabConfigs[i].label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: selected
                            ? Colors.white
                            : (isDark ? Colors.white : _navy),
                      ),
                    ),
                    if (count > 0) ...[
                      const SizedBox(width: 7),
                      Container(
                        constraints: const BoxConstraints(minWidth: 22),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: i == 0
                              ? const Color(0xFFD93A2B)
                              : (selected
                                    ? Colors.white.withValues(alpha: 0.2)
                                    : const Color(0xFFEDE4D3)),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$count',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: i == 0 || selected
                                ? Colors.white
                                : const Color(0xFF8A6A3F),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ─── الجسم ───
  Widget _buildBody() {
    if (loading) return const AppLoading();
    if (hasError) return _buildErrorView();

    final filtered = _allFilteredLists;

    return Column(
      children: [
        // كارت الملخص متداخل مع أسفل الهيدر الكحلي
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              height: 54,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                  colors: [_navyMid, _navy],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.page,
                0,
                AppSpacing.page,
                0,
              ),
              child: _buildSummaryCard(),
            ),
          ],
        ),
        if (_searchVisible || searchQuery.isNotEmpty) _buildSearchBar(),
        _buildTabPills(),
        Expanded(child: _buildTabViews(filtered)),
      ],
    );
  }

  Widget _buildTabViews(List<List<dynamic>> filtered) {
    return TabBarView(
      controller: _tabController,
      children: List.generate(5, (i) {
        return RefreshIndicator(
          color: AppColors.gold,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
          onRefresh: _loadData,
          child: _buildTaskList(filtered[i], i),
        );
      }),
    );
  }

  int get _doneTodayCount {
    final now = DateTime.now();
    return completedTasks.where((t) {
      try {
        final dt = DateTime.parse(t['DueDate'].toString());
        return dt.year == now.year &&
            dt.month == now.month &&
            dt.day == now.day;
      } catch (_) {
        return false;
      }
    }).length;
  }

  String _remainingTodayText(int remaining) {
    if (remaining == 0) return 'خلصت مهام النهارده';
    if (remaining == 1) return 'باقي مهمة واحدة النهارده';
    if (remaining == 2) return 'باقي مهمتين النهارده';
    if (remaining <= 10) return 'باقي $remaining مهام النهارده';
    return 'باقي $remaining مهمة النهارده';
  }

  dynamic get _nextTask {
    if (overdueTasks.isNotEmpty) {
      final sorted = [...overdueTasks]
        ..sort((a, b) {
          DateTime parse(dynamic t) {
            try {
              return DateTime.parse(t['DueDate'].toString());
            } catch (_) {
              return DateTime(2100);
            }
          }

          return parse(a).compareTo(parse(b));
        });
      return sorted.first;
    }
    if (todayTasks.isNotEmpty) return todayTasks.first;
    return null;
  }

  // ─── كارت الملخص ───
  Widget _buildSummaryCard() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final remaining = todayTasks.length;
    final doneToday = _doneTodayCount;
    final totalToday = remaining + doneToday;
    final percent = totalToday == 0 ? 1.0 : doneToday / totalToday;
    final next = _nextTask;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: _navy.withValues(alpha: 0.10),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              // حلقة التقدم
              SizedBox(
                width: 92,
                height: 92,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: percent,
                        strokeWidth: 9,
                        backgroundColor: _gold.withValues(alpha: 0.15),
                        valueColor: const AlwaysStoppedAnimation<Color>(_gold),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${(percent * 100).round()}%',
                          style: TextStyle(
                            color: isDark ? Colors.white : _navy,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                          ),
                        ),
                        Text(
                          '$doneToday من $totalToday',
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _remainingTodayText(remaining),
                      style: TextStyle(
                        color: isDark ? Colors.white : _navy,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'أنجزت $doneToday مهام من إجمالي $totalToday اليوم • استمر',
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: percent,
                        minHeight: 8,
                        backgroundColor: const Color(0xFFEDE4D3),
                        valueColor: const AlwaysStoppedAnimation<Color>(_gold),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // زرار المهمة الجاية
          Material(
            color: next == null ? const Color(0xFFE7E1D2) : _gold,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: next == null ? null : () => _openOpportunityDetails(next),
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 54,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'ابدأ بالمهمة الجاية',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: next == null
                              ? const Color(0xFF8B97A6)
                              : Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: const BorderRadiusDirectional.only(
                          topEnd: Radius.circular(16),
                          bottomEnd: Radius.circular(16),
                        ),
                      ),
                      child: Icon(
                        Icons.arrow_back_rounded,
                        color: next == null
                            ? const Color(0xFF8B97A6)
                            : Colors.white,
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorView() {
    return AppError(
      message: '$errorMessage\nتأكد من اتصالك بالإنترنت وحاول مرة أخرى',
      onRetry: _loadData,
      retryLabel: 'إعادة المحاولة',
    );
  }

  Widget _buildTaskList(List<dynamic> tasks, int tabIndex) {
    if (tasks.isEmpty) return _buildEmptyState(tabIndex);

    var display = tasks;
    if (tabIndex == 0) {
      // الأقدم أولاً
      display = [...tasks]
        ..sort((a, b) {
          DateTime parse(dynamic t) {
            try {
              return DateTime.parse(t['DueDate'].toString());
            } catch (_) {
              return DateTime(2100);
            }
          }

          return parse(a).compareTo(parse(b));
        });
    }

    return ListView.builder(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        24,
      ),
      itemCount: display.length + 1,
      itemBuilder: (_, index) {
        if (index == 0) {
          return _buildGroupHeader(tabIndex, display.length);
        }
        final task = display[index - 1];
        return _TaskCard(
          task: task,
          index: index - 1,
          onCall: () => _makePhoneCall(task['Phone']),
          onWhatsApp: () => _openWhatsApp(task['Phone']),
          onInteraction: () => _openAddInteraction(task),
          onDetails: () => _openOpportunityDetails(task),
          formatTime: _formatTime,
        );
      },
    );
  }

  String _arabicDate(DateTime d) {
    const weekdays = [
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    const months = [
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
    return '${weekdays[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
  }

  Widget _buildGroupHeader(int tabIndex, int count) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();
    final trailing = switch (tabIndex) {
      0 => 'الأقدم أولاً',
      1 => _arabicDate(now),
      _ => '',
    };
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 10, bottom: 12),
      child: Row(
        children: [
          Text(
            _tabConfigs[tabIndex].label,
            style: TextStyle(
              color: isDark ? Colors.white : _navy,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFEDE4D3),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              count == 1
                  ? 'مهمة واحدة'
                  : count == 2
                  ? 'مهمتين'
                  : '$count مهام',
              style: TextStyle(
                color: const Color(0xFF8A6A3F),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          if (trailing.isNotEmpty)
            Expanded(
              child: Text(
                trailing,
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: const Color(0xFF8B97A6),
                  fontSize: 12.5,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(int tabIndex) {
    final config = _tabConfigs[tabIndex];
    final messages = [
      'لا توجد مهام متأخرة ',
      'لا توجد مهام لليوم',
      'لا توجد مهام للغد',
      'لا توجد مهام قادمة',
      'لا توجد مهام مكتملة',
    ];

    return ListView(
      children: [
        SizedBox(
          height: MediaQuery.of(context).size.height * 0.4,
          child:
              AppEmpty(
                    message: messages[tabIndex],
                    hint: searchQuery.isNotEmpty
                        ? 'جرب تغيير كلمة البحث'
                        : null,
                    icon: _tabEmptyIcons[tabIndex],
                  )
                  .animate()
                  .fadeIn(duration: 400.ms)
                  .scale(begin: const Offset(0.9, 0.9)),
        ),
      ],
    );
  }

  // ─── فلتر الموظفين ───
  void _showEmployeeFilter() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final sheetTheme = Theme.of(ctx);
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7,
          ),
          decoration: BoxDecoration(
            color: sheetTheme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.xxxl),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(top: AppSpacing.md),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: sheetTheme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.4,
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.15),
                        borderRadius: AppRadius.all(AppRadius.xs),
                      ),
                      child: FaIcon(
                        FontAwesomeIcons.filter,
                        color: AppColors.gold,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Text(
                      'فلتر حسب صاحب الفرصة',
                      style: TextStyle(
                        color: sheetTheme.colorScheme.onSurface,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    if (selectedEmployeeId != null)
                      TextButton(
                        onPressed: () {
                          setState(() {
                            selectedEmployeeId = null;
                            selectedEmployeeName = null;
                          });
                          Navigator.pop(ctx);
                          _fetchTasks();
                        },
                        child: Text(
                          'مسح',
                          style: TextStyle(
                            color: AppColors.error,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Divider(color: sheetTheme.colorScheme.outlineVariant, height: 1),
              _buildEmployeeOption(
                name: 'كل الموظفين',
                icon: Icons.groups_rounded,
                isSelected: selectedEmployeeId == null,
                onTap: () {
                  setState(() {
                    selectedEmployeeId = null;
                    selectedEmployeeName = null;
                  });
                  Navigator.pop(ctx);
                  _fetchTasks();
                },
              ),
              Divider(color: sheetTheme.colorScheme.outlineVariant, height: 1),
              Flexible(
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xl),
                  itemCount: employees.length,
                  itemBuilder: (_, i) {
                    final emp = employees[i];
                    final isSelected = selectedEmployeeId == emp['EmployeeID'];
                    return _buildEmployeeOption(
                      name: emp['FullName'] ?? '',
                      isSelected: isSelected,
                      onTap: () {
                        setState(() {
                          selectedEmployeeId = emp['EmployeeID'];
                          selectedEmployeeName = emp['FullName'];
                        });
                        Navigator.pop(ctx);
                        _fetchTasks();
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmployeeOption({
    required String name,
    IconData? icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.md,
        ),
        color: isSelected ? AppColors.gold.withValues(alpha: 0.08) : null,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: isSelected
                    ? AppColors.gold.withValues(alpha: 0.2)
                    : onSurface.withValues(alpha: 0.06),
                borderRadius: AppRadius.all(AppRadius.sm),
              ),
              child: Center(
                child: icon != null
                    ? Icon(
                        icon,
                        color: isSelected ? AppColors.gold : onSurface,
                        size: 20,
                      )
                    : Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: TextStyle(
                          color: isSelected ? AppColors.gold : onSurface,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                name,
                style: TextStyle(
                  color: isSelected ? AppColors.gold : onSurface,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 14,
                ),
              ),
            ),
            if (isSelected)
              FaIcon(
                FontAwesomeIcons.circleCheck,
                color: AppColors.gold,
                size: 16,
              ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════
//  🃏 كارد المهمة
// ══════════════════════════════════════════════
class _TaskCard extends StatelessWidget {
  final dynamic task;
  final int index;
  final VoidCallback onCall;
  final VoidCallback onWhatsApp;
  final VoidCallback onInteraction;
  final VoidCallback onDetails;
  final String Function(dynamic) formatTime;

  const _TaskCard({
    required this.task,
    required this.index,
    required this.onCall,
    required this.onWhatsApp,
    required this.onInteraction,
    required this.onDetails,
    required this.formatTime,
  });

  static const _navy = Color(0xFF0E1A2E);
  static const _gold = Color(0xFFC9A227);
  static const _red = Color(0xFFD93A2B);
  static const _green = Color(0xFF2E9E5B);

  bool get _isCompleted => task['Status'] == 'Completed';
  bool get _isOverdue => !_isCompleted && task['TaskDueStatus'] == 'Overdue';
  bool get _isToday => !_isCompleted && task['TaskDueStatus'] == 'Today';
  bool get _isHigh => task['Priority'] == 'High';

  Color get _stripColor {
    if (_isCompleted) return _green;
    if (_isOverdue) return _red;
    if (_isToday) return _gold;
    return AppColors.info;
  }

  int get _overdueDays {
    try {
      final due = DateTime.parse(task['DueDate'].toString());
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final dueDay = DateTime(due.year, due.month, due.day);
      return today.difference(dueDay).inDays;
    } catch (_) {
      return 0;
    }
  }

  String get _overdueLabel {
    final d = _overdueDays;
    if (d <= 1) return 'متأخرة من يوم';
    if (d == 2) return 'متأخرة من يومين';
    if (d <= 10) return 'متأخرة من $d أيام';
    return 'متأخرة من $d يوم';
  }

  String _field(String key) {
    final value = task[key];
    if (value == null) return '';
    final text = value.toString().trim();
    return text == 'null' ? '' : text;
  }

  DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString().trim());
  }

  /// التاريخ والوقت: DueDate + DueTime
  String _dueText(String timeText) {
    final raw = _field('DueDate');
    final due = _parseDate(raw);
    final dateText = due != null
        ? '${due.day}/${due.month}/${due.year}'
        : raw.split('T').first.split(' ').first;
    if (dateText.isEmpty) return timeText;
    return timeText.isEmpty ? dateText : '$dateText • $timeText';
  }

  /// آخر تواصل بصيغة نسبية عربية
  String _lastContactText() {
    final raw = _field('LastContactDate');
    if (raw.isEmpty) return '';
    final date = _parseDate(raw);
    if (date == null) return raw.split('T').first.split(' ').first;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'اليوم';
    if (diff == 1) return 'أمس';
    if (diff == 2) return 'من يومين';
    if (diff > 2 && diff <= 10) return 'من $diff أيام';
    if (diff > 10) return 'من $diff يوم';
    if (diff == -1) return 'غداً';
    if (diff == -2) return 'بعد يومين';
    return 'بعد ${-diff} يوم';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final clientName = _field('ClientName').isEmpty
        ? 'بدون اسم'
        : _field('ClientName');
    final description = _field('TaskDescription').isEmpty
        ? 'مهمة'
        : _field('TaskDescription');
    final typeName = _field('TaskTypeNameAr');
    final phone = _field('Phone');
    final owner = _field('OpportunityOwnerName');
    final assignee = _field('AssignedToName');
    final lastContact = _lastContactText();
    final timeText = formatTime(task['DueTime']);
    final dueText = _dueText(timeText);
    final initial = clientName.trim().isEmpty
        ? '؟'
        : clientName.trim().characters.first;

    // شبكة البيانات: حقول حقيقية فقط، والفارغ يُخفى
    final metaItems = <({String label, String value, IconData icon})>[
      if (typeName.isNotEmpty)
        (
          label: 'نوع المهمة',
          value: typeName,
          icon: Icons.label_outline_rounded,
        ),
      if (phone.isNotEmpty)
        (label: 'الهاتف', value: phone, icon: Icons.phone_iphone_rounded),
      if (owner.isNotEmpty && owner != assignee)
        (
          label: 'مالك الفرصة',
          value: owner,
          icon: Icons.workspace_premium_outlined,
        ),
      if (assignee.isNotEmpty)
        (label: 'المسؤول', value: assignee, icon: Icons.person_outline_rounded),
      if (lastContact.isNotEmpty)
        (label: 'آخر تواصل', value: lastContact, icon: Icons.history_rounded),
      if (dueText.isNotEmpty)
        (label: 'التاريخ والوقت', value: dueText, icon: Icons.event_outlined),
    ];

    return Dismissible(
          key: Key('task_${task['TaskID']}'),
          background: _SwipeBackground(
            color: AppColors.success,
            icon: FontAwesomeIcons.phone,
            label: 'اتصال',
            alignment: Alignment.centerRight,
          ),
          secondaryBackground: _SwipeBackground(
            color: AppColors.whatsapp,
            icon: FontAwesomeIcons.whatsapp,
            label: 'واتساب',
            alignment: Alignment.centerLeft,
          ),
          confirmDismiss: (direction) async {
            HapticFeedback.mediumImpact();
            if (direction == DismissDirection.startToEnd) {
              onCall();
            } else {
              onWhatsApp();
            }
            return false;
          },
          child: GestureDetector(
            onTap: onDetails,
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: _navy.withValues(alpha: 0.06),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // شريط الحالة عند حافة البداية
                    Container(
                      width: 5,
                      decoration: BoxDecoration(
                        color: _stripColor,
                        borderRadius: const BorderRadiusDirectional.only(
                          topStart: Radius.circular(24),
                          bottomStart: Radius.circular(24),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          16,
                          16,
                          16,
                          16,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // ── المنطقة 1: الأفاتار والاسم والشارات ──
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Container(
                                      width: 52,
                                      height: 52,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: LinearGradient(
                                          begin: AlignmentDirectional.topStart,
                                          end: AlignmentDirectional.bottomEnd,
                                          colors: _isCompleted
                                              ? const [
                                                  _green,
                                                  Color(0xFF1E7A44),
                                                ]
                                              : const [
                                                  Color(0xFF22406E),
                                                  _navy,
                                                ],
                                        ),
                                      ),
                                      child: Center(
                                        child: Text(
                                          initial,
                                          maxLines: 1,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 22,
                                            fontWeight: FontWeight.w800,
                                            height: 1,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (_isCompleted)
                                      PositionedDirectional(
                                        bottom: -2,
                                        end: -2,
                                        child: Container(
                                          width: 20,
                                          height: 20,
                                          decoration: BoxDecoration(
                                            color: _green,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: isDark
                                                  ? AppColors.darkCard
                                                  : Colors.white,
                                              width: 2,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.check_rounded,
                                            color: Colors.white,
                                            size: 12,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        clientName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: _isCompleted
                                              ? theme
                                                    .colorScheme
                                                    .onSurfaceVariant
                                              : (isDark ? Colors.white : _navy),
                                          fontSize: 17.5,
                                          fontWeight: FontWeight.w800,
                                          height: 1.25,
                                          decoration: _isCompleted
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                      const SizedBox(height: 7),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: [
                                          if (typeName.isNotEmpty)
                                            _typeChip(typeName),
                                          if (_isCompleted)
                                            _pill(
                                              label: 'مكتملة',
                                              bg: _green.withValues(
                                                alpha: 0.12,
                                              ),
                                              fg: _green,
                                              icon: Icons.check_rounded,
                                            )
                                          else if (_isOverdue)
                                            _pill(
                                              label: _overdueLabel,
                                              bg: _red.withValues(alpha: 0.10),
                                              fg: _red,
                                              icon: Icons.schedule_rounded,
                                            )
                                          else if (_isToday)
                                            _pill(
                                              label: timeText.isEmpty
                                                  ? 'اليوم'
                                                  : 'اليوم $timeText',
                                              bg: const Color(0xFFF3E5C3),
                                              fg: const Color(0xFF8A6A3F),
                                              icon: Icons.schedule_rounded,
                                            ),
                                          if (_isHigh && !_isCompleted)
                                            _pill(
                                              label: 'عاجل',
                                              bg: _red.withValues(alpha: 0.10),
                                              fg: _red,
                                              icon: Icons.priority_high_rounded,
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            _hairline(theme),
                            const SizedBox(height: 12),

                            // ── المنطقة 2: الوصف ──
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 3,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: _gold,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    description,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: isDark ? Colors.white : _navy,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      height: 1.45,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            // ── المنطقة 3: شبكة البيانات ──
                            if (metaItems.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _hairline(theme),
                              const SizedBox(height: 14),
                              for (var i = 0; i < metaItems.length; i += 2) ...[
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: _metaCell(
                                        metaItems[i],
                                        theme,
                                        isDark,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: i + 1 < metaItems.length
                                          ? _metaCell(
                                              metaItems[i + 1],
                                              theme,
                                              isDark,
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ],
                                ),
                                if (i + 2 < metaItems.length)
                                  const SizedBox(height: 14),
                              ],
                            ],

                            const SizedBox(height: 14),
                            _hairline(theme),
                            const SizedBox(height: 12),

                            // ── المنطقة 4: أزرار الإجراءات ──
                            Row(
                              children: [
                                Expanded(
                                  child: _actionButton(
                                    label: 'اتصال',
                                    icon: const Icon(
                                      Icons.call_rounded,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                    background: _navy,
                                    foreground: Colors.white,
                                    onTap: onCall,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _actionButton(
                                    label: 'واتساب',
                                    icon: const FaIcon(
                                      FontAwesomeIcons.whatsapp,
                                      color: Colors.white,
                                      size: 19,
                                    ),
                                    background: const Color(0xFF1E9E57),
                                    foreground: Colors.white,
                                    onTap: onWhatsApp,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _actionButton(
                                    label: 'تسجيل تواصل',
                                    icon: Icon(
                                      Icons.note_add_outlined,
                                      color: isDark
                                          ? _gold
                                          : const Color(0xFF8A6A3F),
                                      size: 18,
                                    ),
                                    background: isDark
                                        ? Colors.transparent
                                        : Colors.white,
                                    foreground: isDark
                                        ? _gold
                                        : const Color(0xFF8A6A3F),
                                    borderColor: _gold,
                                    onTap: onInteraction,
                                  ),
                                ),
                              ],
                            ),
                            if (_isCompleted) ...[
                              const SizedBox(height: 8),
                              Text(
                                'تم الإنجاز',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _green,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        )
        .animate()
        .fadeIn(
          delay: Duration(milliseconds: 40 * index),
          duration: 400.ms,
        )
        .slideX(begin: 0.06);
  }

  Widget _hairline(ThemeData theme) {
    return Divider(
      height: 1,
      thickness: 1,
      color: theme.brightness == Brightness.dark
          ? theme.colorScheme.outlineVariant.withValues(alpha: 0.5)
          : const Color(0xFFEBE4D3),
    );
  }

  /// شارة نوع المهمة (ليد / عميل / غيره) من TaskTypeNameAr
  Widget _typeChip(String typeName) {
    final lower = typeName.toLowerCase();
    final isLead = typeName.contains('ليد') || lower.contains('lead');
    final isClient = typeName.contains('عميل') || lower.contains('client');
    final (bg, fg) = isLead
        ? (const Color(0xFFFBE3E8), const Color(0xFFC21847))
        : isClient
        ? (const Color(0xFFDCEBFA), const Color(0xFF1D5FA8))
        : (const Color(0xFFF3E5C3), const Color(0xFF8A6A3F));
    return _pill(label: typeName, bg: bg, fg: fg);
  }

  Widget _pill({
    required String label,
    required Color bg,
    required Color fg,
    IconData? icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaCell(
    ({String label, String value, IconData icon}) item,
    ThemeData theme,
    bool isDark,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.07)
                : const Color(0xFFF4EFE2),
            shape: BoxShape.circle,
          ),
          child: Icon(
            item.icon,
            size: 17,
            color: isDark ? _gold : const Color(0xFF8A6A3F),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 11,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isDark ? Colors.white : _navy,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _actionButton({
    required String label,
    required Widget icon,
    required Color background,
    required Color foreground,
    Color? borderColor,
    required VoidCallback onTap,
  }) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: borderColor == null ? null : Border.all(color: borderColor),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                icon,
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════
//  🧩 Widgets مساعدة
// ══════════════════════════════════════════════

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
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: AppRadius.all(AppRadius.xl),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      alignment: alignment,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (alignment == Alignment.centerLeft) ...[
            Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: FaIcon(icon, color: color, size: 20),
          ),
          if (alignment == Alignment.centerRight) ...[
            const SizedBox(width: 10),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TabConfig {
  final String label;
  final FaIconData icon;
  final Color color;

  const _TabConfig(this.label, this.icon, this.color);
}
