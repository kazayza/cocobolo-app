import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/dashboard_model.dart';
import '../../services/app_colors.dart';
import '../../services/app_haptics.dart';
import '../../services/crm_pdf_generator.dart';
import '../../services/dashboard_service.dart';
import '../../services/theme_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'widgets/crm_ad_types.dart';
import 'widgets/crm_categories.dart';
import 'widgets/crm_filter_bar.dart';
import 'widgets/crm_follow_ups.dart';
import 'widgets/crm_funnel_chart.dart';
import 'widgets/crm_interactions.dart';
import 'widgets/crm_leaderboard.dart';
import 'widgets/crm_lost_reasons.dart';
import 'widgets/crm_period_chips.dart';
import 'widgets/crm_section_header.dart';
import 'widgets/crm_shimmer_loading.dart';
import 'widgets/crm_sources_chart.dart';
import 'widgets/crm_story_cards.dart';
import 'widgets/crm_tasks_summary.dart';
import 'widgets/crm_trend_chart.dart';

/// لوحة CRM — تحليل فترة بمقارنة سابقة، بهوية كحلي/عاجي/ذهبي محدود.
/// كل المؤشرات والفلاتر والمشاركة كما هي؛ البحث يفلتر القوائم الظاهرة.
class CrmDashboardScreen extends StatefulWidget {
  final int userId;
  final String username;

  const CrmDashboardScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<CrmDashboardScreen> createState() => _CrmDashboardScreenState();
}

class _CrmDashboardScreenState extends State<CrmDashboardScreen> {
  final DashboardService _service = DashboardService();
  final ScrollController _scrollController = ScrollController();

  DashboardData? _data;
  bool _loading = true;
  bool _hasError = false;
  String _errorMessage = '';
  bool _showScrollToTop = false;
  DateTime _lastUpdate = DateTime.now();

  String _selectedPeriod = 'month';
  String? _dateFrom;
  String? _dateTo;
  int? _selectedEmployeeId;
  int? _selectedSourceId;
  int? _selectedStageId;
  int? _selectedAdTypeId;

  bool _isTrendExpanded = false;
  bool _isSourcesExpanded = false;
  bool _isAdTypesExpanded = false;
  bool _isCategoriesExpanded = false;
  bool _isTasksExpanded = false;
  bool _isInteractionsExpanded = false;
  bool _isLeaderboardExpanded = false;
  bool _isLostReasonsExpanded = false;
  bool _isFollowUpsExpanded = false;

  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _bootstrap();
  }

  /// استرجاع الفلاتر المحفوظة أولًا، ثم أول جلب بها — لا سباق.
  Future<void> _bootstrap() async {
    await _loadSavedFilters();
    if (mounted) await _fetchData();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final show = _scrollController.offset > 300;
    if (show != _showScrollToTop) {
      setState(() => _showScrollToTop = show);
    }
  }

  Future<void> _loadSavedFilters() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _selectedPeriod = prefs.getString('crm_period') ?? 'month';
      _selectedEmployeeId = prefs.getInt('crm_employeeId');
      _selectedSourceId = prefs.getInt('crm_sourceId');
      _selectedStageId = prefs.getInt('crm_stageId');
      _selectedAdTypeId = prefs.getInt('crm_adTypeId');
      _isTrendExpanded = prefs.getBool('crm_trend_expanded') ?? false;
      _isSourcesExpanded = prefs.getBool('crm_sources_expanded') ?? false;
      _isAdTypesExpanded = prefs.getBool('crm_adtypes_expanded') ?? false;
      _isCategoriesExpanded = prefs.getBool('crm_categories_expanded') ?? false;
      _isTasksExpanded = prefs.getBool('crm_tasks_expanded') ?? false;
      _isInteractionsExpanded =
          prefs.getBool('crm_interactions_expanded') ?? false;
      _isLeaderboardExpanded =
          prefs.getBool('crm_leaderboard_expanded') ?? false;
      _isLostReasonsExpanded =
          prefs.getBool('crm_lostreasons_expanded') ?? false;
      _isFollowUpsExpanded = prefs.getBool('crm_followups_expanded') ?? false;
      if (_selectedPeriod == 'custom') {
        _dateFrom = prefs.getString('crm_date_from');
        _dateTo = prefs.getString('crm_date_to');
        if (_dateFrom == null || _dateTo == null) {
          _selectedPeriod = 'month';
        }
      }
    });
    _calculateDates();
  }

  Future<void> _saveFilters() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('crm_period', _selectedPeriod);
    Future<void> putInt(String key, int? value) async {
      if (value != null) {
        await prefs.setInt(key, value);
      } else {
        await prefs.remove(key);
      }
    }

    await putInt('crm_employeeId', _selectedEmployeeId);
    await putInt('crm_sourceId', _selectedSourceId);
    await putInt('crm_stageId', _selectedStageId);
    await putInt('crm_adTypeId', _selectedAdTypeId);
    if (_selectedPeriod == 'custom' && _dateFrom != null && _dateTo != null) {
      await prefs.setString('crm_date_from', _dateFrom!);
      await prefs.setString('crm_date_to', _dateTo!);
    }
    await prefs.setBool('crm_trend_expanded', _isTrendExpanded);
    await prefs.setBool('crm_sources_expanded', _isSourcesExpanded);
    await prefs.setBool('crm_adtypes_expanded', _isAdTypesExpanded);
    await prefs.setBool('crm_categories_expanded', _isCategoriesExpanded);
    await prefs.setBool('crm_tasks_expanded', _isTasksExpanded);
    await prefs.setBool('crm_interactions_expanded', _isInteractionsExpanded);
    await prefs.setBool('crm_leaderboard_expanded', _isLeaderboardExpanded);
    await prefs.setBool('crm_lostreasons_expanded', _isLostReasonsExpanded);
    await prefs.setBool('crm_followups_expanded', _isFollowUpsExpanded);
  }

  void _calculateDates() {
    final now = DateTime.now();
    switch (_selectedPeriod) {
      case 'today':
        _dateFrom = _formatDate(now);
        _dateTo = _formatDate(now);
        break;
      case 'week':
        _dateFrom = _formatDate(now.subtract(Duration(days: now.weekday - 1)));
        _dateTo = _formatDate(now);
        break;
      case 'month':
        _dateFrom = _formatDate(DateTime(now.year, now.month, 1));
        _dateTo = _formatDate(now);
        break;
      case '3months':
        _dateFrom = _formatDate(DateTime(now.year, now.month - 2, 1));
        _dateTo = _formatDate(now);
        break;
      case '6months':
        _dateFrom = _formatDate(DateTime(now.year, now.month - 5, 1));
        _dateTo = _formatDate(now);
        break;
      case 'year':
        _dateFrom = _formatDate(DateTime(now.year, 1, 1));
        _dateTo = _formatDate(now);
        break;
      case 'custom':
        break;
    }
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  Future<void> _fetchData() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _hasError = false;
      });
    }
    try {
      final data = await _service.getDashboardData(
        dateFrom: _dateFrom,
        dateTo: _dateTo,
        employeeId: _selectedEmployeeId,
        sourceId: _selectedSourceId,
        stageId: _selectedStageId,
        adTypeId: _selectedAdTypeId,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
        _lastUpdate = DateTime.now();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _hasError = true;
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  void _onPeriodChanged(String period) {
    AppHaptics.selection();
    setState(() => _selectedPeriod = period);
    _calculateDates();
    _saveFilters();
    _fetchData();
  }

  void _onFiltersChanged({
    int? employeeId,
    int? sourceId,
    int? stageId,
    int? adTypeId,
    bool clear = false,
  }) {
    setState(() {
      if (clear) {
        _selectedEmployeeId = null;
        _selectedSourceId = null;
        _selectedStageId = null;
        _selectedAdTypeId = null;
      } else {
        _selectedEmployeeId = employeeId;
        _selectedSourceId = sourceId;
        _selectedStageId = stageId;
        _selectedAdTypeId = adTypeId;
      }
    });
    _saveFilters();
    _fetchData();
  }

  Future<void> _pickCustomDateRange() async {
    final isDark = ThemeService().isDarkMode;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _dateFrom != null && _dateTo != null
          ? DateTimeRange(
              start: DateTime.parse(_dateFrom!),
              end: DateTime.parse(_dateTo!),
            )
          : null,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme(
              brightness: isDark ? Brightness.dark : Brightness.light,
              primary: AppColors.navy,
              onPrimary: const Color(0xFFF1EDE2),
              secondary: AppColors.gold,
              onSecondary: AppColors.navy,
              error: AppColors.classicError(isDark),
              onError: Colors.white,
              surface: AppColors.classicCard(isDark),
              onSurface: AppColors.classicText(isDark),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedPeriod = 'custom';
        _dateFrom = _formatDate(picked.start);
        _dateTo = _formatDate(picked.end);
      });
      _saveFilters();
      _fetchData();
    }
  }

  int get _activeFiltersCount {
    var count = 0;
    if (_selectedEmployeeId != null) count++;
    if (_selectedSourceId != null) count++;
    if (_selectedStageId != null) count++;
    if (_selectedAdTypeId != null) count++;
    return count;
  }

  void _scrollToTop() {
    AppHaptics.tap();
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOut,
    );
  }

  // بحث يعمل على القوائم الظاهرة (مصادر/حملات/تصنيفات/موظفون/متابعات).
  bool get _searching => _searchQuery.trim().isNotEmpty;

  bool _matches(String? value) {
    if (!_searching) return true;
    return (value ?? '').toLowerCase().contains(
      _searchQuery.trim().toLowerCase(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService().isDarkMode;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: 'frmCRM_Dashboard'),
      backgroundColor: AppColors.classicBg(isDark),
      floatingActionButton: _showScrollToTop
          ? FloatingActionButton(
              mini: true,
              backgroundColor: AppColors.gold,
              onPressed: _scrollToTop,
              child: const Icon(Icons.keyboard_arrow_up, color: AppColors.navy),
            ).animate().fadeIn(duration: 300.ms)
          : null,
      body: _loading && _data == null
          ? CrmShimmerLoading(isDark: isDark)
          : _hasError && _data == null
          ? AppError(message: _errorMessage, onRetry: _fetchData)
          : RefreshIndicator(
              onRefresh: _fetchData,
              color: AppColors.classicGold(isDark),
              child: CustomScrollView(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                slivers: [
                  _buildAppBar(isDark),
                  SliverToBoxAdapter(child: _buildBody(isDark)),
                ],
              ),
            ),
    );
  }

  Widget _buildBody(bool isDark) {
    final data = _data;
    if (data == null) return const SizedBox.shrink();
    final sources = data.sources.where((e) => _matches(e.name)).toList();
    final adTypes = data.adTypes.where((e) => _matches(e.name)).toList();
    final categories = data.categories.where((e) => _matches(e.name)).toList();
    final leaderboard = data.leaderboard
        .where((e) => _matches(e.fullName))
        .toList();
    final lostReasons = data.lostReasons
        .where((e) => _matches(e.name))
        .toList();
    final followUps = data.followUps
        .where(
          (e) =>
              _matches(e.clientName) ||
              _matches(e.phone) ||
              _matches(e.employeeName),
        )
        .toList();
    final stagnant = data.stagnant
        .where(
          (e) =>
              _matches(e.clientName) ||
              _matches(e.phone) ||
              _matches(e.employeeName),
        )
        .toList();

    return Column(
      children: [
        const SizedBox(height: 12),
        CrmPeriodChips(
          selectedPeriod: _selectedPeriod,
          onPeriodChanged: _onPeriodChanged,
          onCustomDatePick: _pickCustomDateRange,
          dateFrom: _dateFrom,
          dateTo: _dateTo,
          isDark: isDark,
        ),
        if (_activeFiltersCount > 0)
          CrmFilterBar(
            filterLists: data.filterLists,
            selectedEmployeeId: _selectedEmployeeId,
            selectedSourceId: _selectedSourceId,
            selectedStageId: _selectedStageId,
            selectedAdTypeId: _selectedAdTypeId,
            onClear: () => _onFiltersChanged(clear: true),
            isDark: isDark,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            style: TextStyle(
              color: AppColors.classicText(isDark),
              fontSize: 14,
            ),
            decoration: InputDecoration(
              hintText: 'ابحث في المصادر والموظفين والمتابعات...',
              hintStyle: TextStyle(
                color: AppColors.classicHint(isDark),
                fontSize: 13,
              ),
              prefixIcon: Icon(
                Icons.search_rounded,
                color: AppColors.classicGold(isDark),
              ),
              suffixIcon: _searching
                  ? IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        color: AppColors.classicHint(isDark),
                      ),
                      onPressed: () => setState(() => _searchQuery = ''),
                    )
                  : null,
              filled: true,
              fillColor: AppColors.classicCard(isDark),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(color: AppColors.classicBorder(isDark)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(color: AppColors.classicBorder(isDark)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(color: AppColors.classicGold(isDark)),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
            onChanged: (value) => setState(() => _searchQuery = value),
          ),
        ),
        CrmStoryCards(kpi: data.kpi, period: data.period, isDark: isDark),
        if (data.funnel.isNotEmpty)
          CrmFunnelChart(funnel: data.funnel, isDark: isDark),
        if (data.trend.data.isNotEmpty)
          _section(
            isDark: isDark,
            title: 'الترند الزمني',
            icon: Icons.trending_up_rounded,
            expanded: _isTrendExpanded,
            onChanged: (v) => setState(() => _isTrendExpanded = v),
            child: CrmTrendChart(trend: data.trend, isDark: isDark),
          ),
        if (sources.isNotEmpty)
          _section(
            isDark: isDark,
            title: 'تحليل المصادر',
            icon: Icons.source_rounded,
            expanded: _isSourcesExpanded,
            onChanged: (v) => setState(() => _isSourcesExpanded = v),
            child: CrmSourcesChart(sources: sources, isDark: isDark),
          ),
        if (adTypes.isNotEmpty)
          _section(
            isDark: isDark,
            title: 'الحملات وأنواع الإعلانات',
            icon: Icons.campaign_rounded,
            expanded: _isAdTypesExpanded,
            onChanged: (v) => setState(() => _isAdTypesExpanded = v),
            child: CrmAdTypes(adTypes: adTypes, isDark: isDark),
          ),
        if (categories.isNotEmpty)
          _section(
            isDark: isDark,
            title: 'تصنيفات الاهتمام',
            icon: Icons.category_rounded,
            expanded: _isCategoriesExpanded,
            onChanged: (v) => setState(() => _isCategoriesExpanded = v),
            child: CrmCategories(categories: categories, isDark: isDark),
          ),
        _section(
          isDark: isDark,
          title: 'ملخص المهام',
          icon: Icons.task_alt_rounded,
          expanded: _isTasksExpanded,
          onChanged: (v) => setState(() => _isTasksExpanded = v),
          child: CrmTasksSummary(tasks: data.tasks, isDark: isDark),
        ),
        _section(
          isDark: isDark,
          title: 'تحليل التفاعلات',
          icon: Icons.touch_app_rounded,
          expanded: _isInteractionsExpanded,
          onChanged: (v) => setState(() => _isInteractionsExpanded = v),
          child: CrmInteractions(
            interactions: data.interactions,
            isDark: isDark,
          ),
        ),
        if (leaderboard.isNotEmpty)
          _section(
            isDark: isDark,
            title: 'لوحة الشرف',
            icon: Icons.leaderboard_rounded,
            expanded: _isLeaderboardExpanded,
            onChanged: (v) => setState(() => _isLeaderboardExpanded = v),
            child: CrmLeaderboard(leaderboard: leaderboard, isDark: isDark),
          ),
        if (lostReasons.isNotEmpty)
          _section(
            isDark: isDark,
            title: 'أسباب الخسارة',
            icon: Icons.cancel_rounded,
            expanded: _isLostReasonsExpanded,
            onChanged: (v) => setState(() => _isLostReasonsExpanded = v),
            child: CrmLostReasons(lostReasons: lostReasons, isDark: isDark),
          ),
        _section(
          isDark: isDark,
          title: 'المتابعات والراكدة',
          icon: Icons.follow_the_signs_rounded,
          expanded: _isFollowUpsExpanded,
          onChanged: (v) => setState(() => _isFollowUpsExpanded = v),
          child: CrmFollowUps(
            followUps: followUps,
            stagnant: stagnant,
            isDark: isDark,
          ),
        ),
        const SizedBox(height: 100),
      ],
    );
  }

  Widget _section({
    required bool isDark,
    required String title,
    required IconData icon,
    required bool expanded,
    required ValueChanged<bool> onChanged,
    required Widget child,
  }) {
    final effective = _searching ? true : expanded;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: ExpansionTile(
        key: ValueKey('$title-$effective'),
        initiallyExpanded: effective,
        onExpansionChanged: (v) {
          AppHaptics.selection();
          onChanged(v);
          _saveFilters();
        },
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: AppColors.classicGold(isDark),
        collapsedIconColor: AppColors.classicHint(isDark),
        title: CrmSectionHeader(title: title, icon: icon, isDark: isDark),
        children: [child],
      ),
    );
  }

  Widget _buildAppBar(bool isDark) {
    return SliverAppBar(
      pinned: true,
      floating: true,
      backgroundColor: AppColors.navy,
      foregroundColor: const Color(0xFFF1EDE2),
      elevation: 0,
      flexibleSpace: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [AppColors.navyLight, AppColors.navy, AppColors.navyDark],
          ),
        ),
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(2),
        child: Container(height: 2, color: AppColors.gold),
      ),
      leading: const AppDrawerMenuButton(color: Color(0xFFF1EDE2)),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'لوحة CRM',
            style: TextStyle(
              color: Color(0xFFF1EDE2),
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            'آخر تحديث: ${_getLastUpdateText()}',
            style: const TextStyle(color: Color(0xFFB5C0D0), fontSize: 11),
          ),
        ],
      ),
      actions: [
        if (_data != null)
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, color: Color(0xFFF1EDE2)),
            tooltip: 'إجراءات اللوحة',
            color: AppColors.classicCard(isDark),
            onSelected: (value) {
              AppHaptics.tap();
              if (value == 'print') {
                _printPdfReport();
              } else if (value == 'share_pdf') {
                _sharePdfReport();
              } else if (value == 'whatsapp') {
                _shareTextSummary();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'whatsapp',
                child: Row(
                  children: [
                    FaIcon(
                      FontAwesomeIcons.whatsapp,
                      color: AppColors.classicSuccess(isDark),
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'ملخص واتساب',
                      style: TextStyle(color: AppColors.classicText(isDark)),
                    ),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'share_pdf',
                child: Row(
                  children: [
                    Icon(
                      Icons.share_rounded,
                      color: AppColors.classicGold(isDark),
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'مشاركة PDF',
                      style: TextStyle(color: AppColors.classicText(isDark)),
                    ),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'print',
                child: Row(
                  children: [
                    Icon(
                      Icons.print_rounded,
                      color: AppColors.classicGold(isDark),
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'طباعة / معاينة',
                      style: TextStyle(color: AppColors.classicText(isDark)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        Stack(
          alignment: Alignment.center,
          children: [
            IconButton(
              icon: Icon(
                Icons.tune_rounded,
                color: _activeFiltersCount > 0
                    ? AppColors.goldLight
                    : const Color(0xFFF1EDE2),
              ),
              tooltip: 'الفلاتر',
              onPressed: () {
                AppHaptics.tap();
                _showFilterSheet(isDark);
              },
            ),
            if (_activeFiltersCount > 0)
              PositionedDirectional(
                top: 6,
                end: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.gold,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$_activeFiltersCount',
                    style: const TextStyle(
                      color: AppColors.navy,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
          ],
        ),
        IconButton(
          icon: const Icon(Icons.refresh_rounded, color: Color(0xFFF1EDE2)),
          tooltip: 'تحديث',
          onPressed: () {
            AppHaptics.tap();
            _fetchData();
          },
        ),
      ],
    );
  }

  void _showFilterSheet(bool isDark) {
    if (_data == null) return;
    var tempEmployee = _selectedEmployeeId;
    var tempSource = _selectedSourceId;
    var tempStage = _selectedStageId;
    var tempAdType = _selectedAdTypeId;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.classicCard(isDark),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            String nameOf(Map<int, String> options, int? id) =>
                id == null ? 'الكل' : (options[id] ?? 'الكل');
            final employees = {
              for (final e in _data!.filterLists.employees)
                e.employeeId: e.fullName,
            };
            final sources = {
              for (final e in _data!.filterLists.sources) e.sourceId: e.name,
            };
            final stages = {
              for (final e in _data!.filterLists.stages) e.stageId: e.name,
            };
            final adTypes = {
              for (final e in _data!.filterLists.adTypes) e.adTypeId: e.name,
            };

            Widget selector({
              required String label,
              required IconData icon,
              required Map<int, String> options,
              required int? value,
              required ValueChanged<int?> onChanged,
            }) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () async {
                    AppHaptics.tap();
                    final picked = await _pickFromList(
                      isDark: isDark,
                      title: label,
                      options: options,
                      current: value,
                    );
                    if (picked != null) onChanged(picked == -1 ? null : picked);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.classicInner(isDark),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.classicBorder(isDark),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          icon,
                          color: AppColors.classicGold(isDark),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                label,
                                style: TextStyle(
                                  color: AppColors.classicHint(isDark),
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                nameOf(options, value),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.classicText(isDark),
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: AppColors.classicHint(isDark),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 14,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.classicHint(isDark),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Icon(
                          Icons.tune_rounded,
                          color: AppColors.classicGold(isDark),
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'الفلاتر',
                          style: TextStyle(
                            color: AppColors.classicText(isDark),
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            selector(
                              label: 'الموظف',
                              icon: Icons.person_rounded,
                              options: employees,
                              value: tempEmployee,
                              onChanged: (v) =>
                                  setSheetState(() => tempEmployee = v),
                            ),
                            selector(
                              label: 'المصدر',
                              icon: Icons.source_rounded,
                              options: sources,
                              value: tempSource,
                              onChanged: (v) =>
                                  setSheetState(() => tempSource = v),
                            ),
                            selector(
                              label: 'المرحلة',
                              icon: Icons.stairs_rounded,
                              options: stages,
                              value: tempStage,
                              onChanged: (v) =>
                                  setSheetState(() => tempStage = v),
                            ),
                            selector(
                              label: 'الحملة الإعلانية',
                              icon: Icons.campaign_rounded,
                              options: adTypes,
                              value: tempAdType,
                              onChanged: (v) =>
                                  setSheetState(() => tempAdType = v),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              AppHaptics.tap();
                              Navigator.pop(sheetContext);
                              _onFiltersChanged(clear: true);
                            },
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('إعادة تعيين'),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.classicText2(isDark),
                              side: BorderSide(
                                color: AppColors.classicBorder(isDark),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () {
                              AppHaptics.tap();
                              Navigator.pop(sheetContext);
                              _onFiltersChanged(
                                employeeId: tempEmployee,
                                sourceId: tempSource,
                                stageId: tempStage,
                                adTypeId: tempAdType,
                              );
                            },
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'تطبيق الفلاتر',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.navy,
                              foregroundColor: const Color(0xFFF1EDE2),
                              side: const BorderSide(color: AppColors.gold),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// قائمة اختيار ببحث؛ ترجع -1 لاختيار «الكل» وnull للإلغاء.
  Future<int?> _pickFromList({
    required bool isDark,
    required String title,
    required Map<int, String> options,
    required int? current,
  }) {
    var query = '';
    return showModalBottomSheet<int>(
      context: context,
      backgroundColor: AppColors.classicCard(isDark),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final entries = options.entries
                .where(
                  (e) =>
                      query.isEmpty ||
                      e.value.toLowerCase().contains(query.toLowerCase()),
                )
                .toList();
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 16,
                  right: 16,
                  top: 14,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 12,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: AppColors.classicText(isDark),
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      style: TextStyle(color: AppColors.classicText(isDark)),
                      decoration: InputDecoration(
                        hintText: 'ابحث في الخيارات...',
                        hintStyle: TextStyle(
                          color: AppColors.classicHint(isDark),
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: AppColors.classicGold(isDark),
                        ),
                        filled: true,
                        fillColor: AppColors.classicInner(isDark),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide(
                            color: AppColors.classicBorder(isDark),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999),
                          borderSide: BorderSide(
                            color: AppColors.classicBorder(isDark),
                          ),
                        ),
                      ),
                      onChanged: (v) => setSheetState(() => query = v),
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          ListTile(
                            title: Text(
                              'الكل',
                              style: TextStyle(
                                color: AppColors.classicText(isDark),
                              ),
                            ),
                            trailing: current == null
                                ? Icon(
                                    Icons.check_rounded,
                                    color: AppColors.classicGold(isDark),
                                  )
                                : null,
                            onTap: () {
                              AppHaptics.selection();
                              Navigator.pop(sheetContext, -1);
                            },
                          ),
                          if (entries.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                'لا توجد نتائج مطابقة',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.classicHint(isDark),
                                ),
                              ),
                            ),
                          for (final entry in entries)
                            ListTile(
                              title: Text(
                                entry.value,
                                style: TextStyle(
                                  color: AppColors.classicText(isDark),
                                ),
                              ),
                              trailing: current == entry.key
                                  ? Icon(
                                      Icons.check_rounded,
                                      color: AppColors.classicGold(isDark),
                                    )
                                  : null,
                              onTap: () {
                                AppHaptics.selection();
                                Navigator.pop(sheetContext, entry.key);
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _getLastUpdateText() {
    final diff = DateTime.now().difference(_lastUpdate);
    if (diff.inSeconds < 30) return 'الآن';
    if (diff.inMinutes < 1) return 'منذ ${diff.inSeconds} ثانية';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    return 'منذ ${diff.inDays} يوم';
  }

  String _getPeriodName() {
    switch (_selectedPeriod) {
      case 'today':
        return 'اليوم';
      case 'week':
        return 'هذا الأسبوع';
      case 'month':
        return 'هذا الشهر';
      case '3months':
        return 'آخر 3 شهور';
      case '6months':
        return 'آخر 6 شهور';
      case 'year':
        return 'هذا العام';
      case 'custom':
        if (_dateFrom != null && _dateTo != null) {
          return 'من ${_arabicDate(_dateFrom!)} إلى ${_arabicDate(_dateTo!)}';
        }
        return 'فترة مخصصة';
      default:
        return '';
    }
  }

  String _arabicDate(String iso) {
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
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return iso;
    return '${parsed.day} ${months[parsed.month - 1]} ${parsed.year}';
  }

  void _printPdfReport() => _createPdfGenerator().generateAndPrint();

  void _sharePdfReport() => _createPdfGenerator().generateAndShare();

  CrmPdfGenerator _createPdfGenerator() {
    String? employeeName;
    if (_selectedEmployeeId != null) {
      final emp = _data!.filterLists.employees.firstWhere(
        (e) => e.employeeId == _selectedEmployeeId,
        orElse: () => FilterEmployee(employeeId: 0, fullName: ''),
      );
      if (emp.fullName.isNotEmpty) employeeName = emp.fullName;
    }
    String? sourceName;
    if (_selectedSourceId != null) {
      final src = _data!.filterLists.sources.firstWhere(
        (e) => e.sourceId == _selectedSourceId,
        orElse: () => FilterSource(sourceId: 0, name: ''),
      );
      if (src.name.isNotEmpty) sourceName = src.name;
    }
    return CrmPdfGenerator(
      data: _data!,
      username: widget.username,
      periodName: _getPeriodName(),
      employeeName: employeeName,
      sourceName: sourceName,
    );
  }

  void _shareTextSummary() {
    if (_data == null) return;
    final kpi = _data!.kpi;
    var filtersText = '';
    if (_selectedEmployeeId != null) {
      final emp = _data!.filterLists.employees.firstWhere(
        (e) => e.employeeId == _selectedEmployeeId,
        orElse: () => FilterEmployee(employeeId: 0, fullName: ''),
      );
      if (emp.fullName.isNotEmpty) {
        filtersText += '\nالموظف: ${emp.fullName}';
      }
    }
    if (_selectedSourceId != null) {
      final src = _data!.filterLists.sources.firstWhere(
        (e) => e.sourceId == _selectedSourceId,
        orElse: () => FilterSource(sourceId: 0, name: ''),
      );
      if (src.name.isNotEmpty) filtersText += '\nالمصدر: ${src.name}';
    }

    final summary =
        '''
*ملخص مؤشرات CRM - COCOBOLO*
الفترة: ${_getPeriodName()}$filtersText

*الموقف المالي:*
• الإيراد الفعلي: ${_formatCurrency(kpi.currentActualRevenue)} ج.م
• الإيراد المتوقع: ${_formatCurrency(kpi.currentExpectedRevenue)} ج.م
• المحصل (كاش): ${_formatCurrency(kpi.currentCollected)} ج.م

*الأداء البيعي:*
• فرص جديدة: ${kpi.currentOpportunities}
• صفقات ناجحة: ${kpi.currentWon}
• نسبة التحويل: ${kpi.currentConversion}%

*تنبيهات هامة:*
• مهام متأخرة: ${kpi.overdueTasks}
• فرص راكدة: ${kpi.stagnantOpportunities}
• متابعات فائتة: ${kpi.overdueFollowUps}

_تم الاستخراج بواسطة: ${widget.username}_
''';
    Share.share(summary);
  }

  String _formatCurrency(double amount) {
    final rounded = amount.round();
    final sign = rounded < 0 ? '-' : '';
    final digits = rounded.abs().toString();
    final buffer = StringBuffer(sign);
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}
