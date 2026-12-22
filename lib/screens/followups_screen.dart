import 'package:flutter/material.dart';

import '../widgets/app_snackbar.dart';

import 'dart:ui' as ui;

import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../services/followups_service.dart';
import '../services/icon_utils.dart';
import '../services/leads_service.dart';
import '../services/permission_service.dart';
import '../services/theme_service.dart';
import 'add_opportunity_screen.dart';
import 'lead_detail_screen.dart';
import 'opportunity_details_screen.dart';

import '../widgets/app_drawer.dart';
import '../widgets/design_kit.dart';

/// متابعاتي — احترافي مطابق بلازور MyCalendar.razor + TaskService
/// يدمج: متابعات الليدز + مهام العملاء/الفرص بدون تكرار
/// تصميم: Premium header + Achievement tracker + Smart toggle + Agenda grouped by date
class FollowUpsScreen extends StatefulWidget {
  final int userId;
  final String username;
  final int? employeeId;

  const FollowUpsScreen({
    super.key,
    required this.userId,
    required this.username,
    this.employeeId,
  });

  @override
  State<FollowUpsScreen> createState() => _FollowUpsScreenState();
}

class _FollowUpsScreenState extends State<FollowUpsScreen> {
  static const _prefsKey = 'followups_filters_v1';

  bool _loading = true;
  bool _firstLoad = true;
  bool _busy = false;
  String? _loadError;
  bool _showSearch = false;

  /// overdue | today | tomorrow | upcoming | all | completed
  /// 'completed' نطاق محلي: endpoint المتابعات لا يوثّق في الكود
  /// قيمة scope للمكتملة، فيُجلب scope=all وتُفلتر المكتملة محليًا.
  String _scope = 'all';

  /// فلتر أولوية محلي فوق البيانات المرجعة: all | high | medium | low
  /// يظهر فقط إن حملت عناصر مرجعة أولوية فعلًا (بلا API جديد).
  String _priority = 'all';

  /// عدّاد المكتملة من آخر جلب بنطاق all (الملخص بلا مفتاح مكتملة).
  int _completedCountCache = 0;

  /// all | lead | client
  String _source = 'all';

  int? _employeeId;
  List<dynamic> _employees = [];
  List<dynamic> _items = [];
  Map<String, dynamic> _summary = {};
  final _searchCtrl = TextEditingController();
  final _perms = PermissionService();

  bool get _isDark => ThemeService().isDarkMode;
  bool get _canFilterAllEmployees =>
      _perms.isAdmin || _perms.isSalesManager || _perms.isGeneralManager;

  final _scopes = const [
    ('overdue', 'متأخر', AppColors.error, Icons.warning_amber_rounded),
    ('today', 'اليوم', AppColors.warning, Icons.today_rounded),
    ('tomorrow', 'غداً', AppColors.info, Icons.event_rounded),
    ('upcoming', 'قادم', AppColors.success, Icons.upcoming_rounded),
    ('all', 'الكل', AppColors.neutral, Icons.select_all_rounded),
    ('completed', 'مكتملة', AppColors.success, Icons.check_circle_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _employeeId = widget.employeeId;
    _bootstrap();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    await Future.wait([_loadEmployees(), _restorePrefs()]);
    if (!_canFilterAllEmployees) {
      // فلتر موظف محفوظ من جلسة/دور سابق لا يجوز أن يخفي بيانات المستخدم
      // الحالي؛ غير المديرين يرون متابعاتهم هم فقط كما في مدخل الدرج.
      _employeeId = widget.employeeId ?? _perms.employeeId;
    } else if (_employeeId != null &&
        _employees.isNotEmpty &&
        !_employees.any((e) {
          if (e is! Map) return false;
          final raw = e['EmployeeId'] ?? e['EmployeeID'];
          final id = raw is int ? raw : int.tryParse('$raw');
          return id == _employeeId;
        })) {
      // موظف محفوظ لم يعد موجودًا في القائمة: رجوع لكل الموظفين بدل فراغ صامت.
      _employeeId = null;
    }
    await _load();
  }

  Future<void> _loadEmployees() async {
    final list = await LeadsService.getEmployees();
    if (mounted) setState(() => _employees = list);
  }

  Future<void> _restorePrefs() async {
    // مقارنة بالأصل: النطاق/المصدر/الموظف المحفوظة من جلسات سابقة كانت
    // تفتح الشاشة على فلتر فارغ رغم أرقام الملخص. الفتح دائمًا على
    // «الكل» وبموظف مدخل الدرج، واختيارات المستخدم داخل الجلسة فقط.
    return;
    // ignore: dead_code
    try {
      final p = await SharedPreferences.getInstance();
      final scope = p.getString('${_prefsKey}_scope');
      final source = p.getString('${_prefsKey}_source');
      final emp = p.getInt('${_prefsKey}_emp');
      const scopes = {'overdue', 'today', 'tomorrow', 'upcoming', 'all'};
      const sources = {'all', 'lead', 'client'};
      if (scope != null && scopes.contains(scope)) _scope = scope;
      if (source != null && sources.contains(source)) _source = source;
      if (_canFilterAllEmployees && emp != null && emp > 0) {
        _employeeId = emp;
      }
      if (_canFilterAllEmployees &&
          p.containsKey('${_prefsKey}_emp') &&
          emp == -1) {
        _employeeId = null;
      }
    } catch (_) {}
  }

  Future<void> _savePrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('${_prefsKey}_scope', _scope);
      await p.setString('${_prefsKey}_source', _source);
      await p.setInt('${_prefsKey}_emp', _employeeId ?? -1);
    } catch (_) {}
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    await _savePrefs();
    final results = await Future.wait([
      FollowUpsService.getFollowUps(
        // المكتملة فلتر محلي؛ الخادم يُسأل دائمًا بنطاق موثّق.
        scope: _scope == 'completed' ? 'all' : _scope,
        source: _source,
        employeeId: _employeeId,
        search: _searchCtrl.text.trim(),
        limit: 200,
      ),
      FollowUpsService.getSummary(
        employeeId: _employeeId,
        source: _source,
        search: _searchCtrl.text.trim(),
      ),
    ]);
    if (!mounted) return;
    final data = results[0];
    final sum = results[1];

    // كل عنصر يرجع من الخادم يُعرض كما هو: لا حذف بتكرار محلي
    // (relatedId+تاريخ كان قد يبتلع عناصر حقيقية، خصوصًا عند
    // relatedId صفري أو مكرر بين مهمة وفرصة وليد).
    List<dynamic> rawItems = (data['items'] as List?) ?? [];
    final List<dynamic> deduped = [
      for (final raw in rawItems)
        raw is Map ? Map<String, dynamic>.from(raw) : raw,
    ];

    final total = sum.isNotEmpty
        ? sum
        : ((data['summary'] as Map?)?.cast<String, dynamic>() ?? {});

    if (_scope == 'all' || _scope == 'completed') {
      _completedCountCache = deduped
          .where((raw) => raw is Map && FollowUpsService.isCompletedItem(raw))
          .length;
    }
    // فلتر أولوية بلا بيانات أولوية في النطاق الحالي يخفي بصمت؛ يتصفّر.
    if (!deduped.any(
      (raw) => raw is Map && FollowUpsService.priorityOf(raw) != null,
    )) {
      _priority = 'all';
    }
    setState(() {
      _items = deduped;
      _summary = total;
      _loadError = data['error']?.toString();
      _loading = false;
    });

    // اتساق القائمة مع الملخص: الملخص بلا نطاق ويعرض أعداد كل
    // الفئات، بينما القائمة مقيدة بنطاق (افتراضي/محفوظ مثل «اليوم»).
    // إن كانت القائمة فارغة بلا خطأ وبلا بحث والملخص يقول إن هناك
    // بيانات، فالنطاق الحالي يخفيها: نعيد الجلب بنطاق «الكل» مرة
    // واحدة حتى تظهر البيانات تحت الهيدر بدل فراغ مضلل.
    final summaryTotal = total['total'] is int
        ? total['total'] as int
        : int.tryParse('${total['total']}') ?? 0;
    final wasFirstLoad = _firstLoad;
    _firstLoad = false;
    if (wasFirstLoad &&
        deduped.isEmpty &&
        data['error'] == null &&
        _searchCtrl.text.trim().isEmpty &&
        (_scope != 'all' || _source != 'all') &&
        summaryTotal > 0) {
      setState(() {
        _scope = 'all';
        _source = 'all';
      });
      await _load();
    }
  }

  int _kpi(String key) {
    final v = _summary[key];
    if (v is int) return v;
    return int.tryParse('$v') ?? 0;
  }

  Future<void> _call(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    final u = Uri.parse('tel:$phone');
    if (await canLaunchUrl(u)) await launchUrl(u);
  }

  Future<void> _wa(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    var p = phone.replaceAll(RegExp(r'[^\d+]'), '');
    if (p.startsWith('00')) p = p.substring(2);
    if (p.startsWith('0')) p = '20${p.substring(1)}';
    final u = Uri.parse('https://wa.me/$p');
    if (await canLaunchUrl(u)) {
      await launchUrl(u, mode: LaunchMode.externalApplication);
    }
  }

  void _open(Map item) {
    final type = '${item['itemType'] ?? item['ItemType'] ?? ''}';
    final isLead = item['isLeadTask'] == true || type == 'lead';
    final relatedId = item['relatedId'] ?? item['RelatedId'];
    final id = relatedId is int ? relatedId : int.tryParse('$relatedId') ?? 0;

    if (isLead && id > 0) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LeadDetailScreen(
            leadId: id,
            userId: widget.userId,
            username: widget.username,
          ),
        ),
      ).then((_) => _load());
      return;
    }
    if ((type == 'opportunity' || type == 'task') && id > 0) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OpportunityDetailsScreen(
            opportunityId: id,
            userId: widget.userId,
            username: widget.username,
          ),
        ),
      ).then((_) => _load());
    }
  }

  Future<void> _completeLead(Map item) async {
    final itemId = item['itemId'] ?? item['ItemId'];
    final id = itemId is int ? itemId : int.tryParse('$itemId');
    if (id == null) return;
    AppHaptics.tap();
    setState(() => _busy = true);
    final ok = await FollowUpsService.completeLeadFollowUp(id, widget.username);
    setState(() => _busy = false);
    if (!mounted) return;
    AppSnackbar.show(
      context,
      ok ? 'تم إنهاء متابعة الـ Lead' : 'تعذّر الإنهاء',
      type: AppSnackbar.typeFor(ok ? AppColors.success : AppColors.error),
      backgroundColor: ok ? AppColors.success : AppColors.error,
    );
    if (ok) _load();
  }

  /// تسجيل تواصل مباشر من كارت العميل/الفرصة (منقول من مركز
  /// المهام) عبر الشاشة الموحدة AddOpportunityScreen بتحديد
  /// مسبق مقفل: partyId إن حمله العنصر، وrelatedId كفرصة
  /// لعناصر الفرصة/المهمة كما يفتحها _open في تفاصيل الفرصة.
  Future<void> _openAddInteraction(Map item) async {
    int? readId(Object? v) {
      final id = v is int ? v : int.tryParse('$v');
      return (id != null && id > 0) ? id : null;
    }

    final type = '${item['itemType'] ?? item['ItemType'] ?? ''}';
    final partyId = readId(
      item['partyId'] ?? item['PartyID'] ?? item['PartyId'],
    );
    final opportunityId =
        readId(item['opportunityId'] ?? item['OpportunityID']) ??
        ((type == 'opportunity' || type == 'task')
            ? readId(item['relatedId'] ?? item['RelatedId'])
            : null);
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddOpportunityScreen(
          userId: widget.userId,
          username: widget.username,
          preSelectedPartyId: partyId,
          preSelectedOpportunityId: opportunityId,
          lockPreSelection: true,
        ),
      ),
    );
    if (result == true && mounted) _load();
  }

  String _empLabel() {
    if (_employeeId == null) return 'كل الموظفين';
    for (final e in _employees) {
      final m = e as Map;
      final id = m['EmployeeId'] ?? m['EmployeeID'];
      final idInt = id is int ? id : int.tryParse('$id');
      if (idInt == _employeeId) return '${m['FullName']}';
    }
    return 'موظف';
  }

  /// العناصر المعروضة بعد الفلاتر المحلية (مكتملة/أولوية) فوق
  /// ما رجع من الخادم كما هو؛ بلا حذف لأي عنصر من البيانات.
  List<dynamic> get _displayItems => _items.where((raw) {
    if (raw is! Map) return _scope != 'completed' && _priority == 'all';
    if (_scope == 'completed' && !FollowUpsService.isCompletedItem(raw)) {
      return false;
    }
    if (_priority != 'all' &&
        FollowUpsService.priorityOf(raw) != _priority) {
      return false;
    }
    return true;
  }).toList();

  bool get _hasPriorityData => _items.any(
    (raw) => raw is Map && FollowUpsService.priorityOf(raw) != null,
  );

  int get _completedCount => _completedCountCache;

  // Group items by date - مطابق بلازور mobile-agenda
  Map<String, List<Map<String, dynamic>>> _groupedByDate() {
    final Map<String, List<Map<String, dynamic>>> groups = {};
    for (final raw in _displayItems) {
      final item = raw is Map
          ? Map<String, dynamic>.from(raw)
          : <String, dynamic>{};
      final followUpDate = item['followUpDate'] ?? item['FollowUpDate'];
      String dateKey = 'بدون تاريخ';
      try {
        final dt = followUpDate != null
            ? DateTime.tryParse(followUpDate.toString())
            : null;
        if (dt != null) dateKey = DateFormat('yyyy-MM-dd').format(dt);
      } catch (_) {}
      groups.putIfAbsent(dateKey, () => []).add(item);
    }
    // Sort keys: overdue first, then today, then future
    final sortedKeys = groups.keys.toList()
      ..sort((a, b) {
        if (a == 'بدون تاريخ') return 1;
        if (b == 'بدون تاريخ') return -1;
        try {
          final da = DateTime.parse(a);
          final db = DateTime.parse(b);
          return da.compareTo(db);
        } catch (_) {
          return a.compareTo(b);
        }
      });
    final Map<String, List<Map<String, dynamic>>> sorted = {};
    for (final k in sortedKeys) {
      sorted[k] = groups[k]!;
    }
    return sorted;
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frmDailyTasks'),
        backgroundColor: _isDark
            ? AppColors.navyDark
            : AppColors.lightBackground,
        body: Stack(
          children: [
            // بنية تمرير واحدة بسيطة: الهيدر والفلاتر والقائمة في
            // CustomScrollView واحد، بلا NestedScrollView قد يدفع
            // جسم القائمة أسفل الشاشة خلف هيدر غير مثبت.
            RefreshIndicator(
              color: AppColors.gold,
              onRefresh: _load,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(child: _buildHeaderWithSummary()),
                  SliverToBoxAdapter(child: _buildSourceToggle()),
                  SliverToBoxAdapter(child: _buildScopePills()),
                  if (_hasPriorityData)
                    SliverToBoxAdapter(child: _buildPriorityChips()),
                  if (_showSearch) SliverToBoxAdapter(child: _buildSearchBar()),
                  if (_loading)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: AppLoading(),
                      ),
                    )
                  else if (_loadError != null && _items.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: AppError(
                          message: _loadError!,
                          onRetry: _load,
                          retryLabel: 'إعادة المحاولة',
                        ),
                      ),
                    )
                  else if (_displayItems.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: _emptyState(),
                      ),
                    )
                  else
                    SliverToBoxAdapter(child: _buildAgendaGrouped()),
                ],
              ),
            ),
            if (_busy)
              Container(
                color: Colors.black38,
                child: Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 24),
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.card(_isDark),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(color: AppColors.gold),
                        const SizedBox(height: 12),
                        Text(
                          'جاري التنفيذ...',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.classicText(_isDark),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ═══════════════════════════════════
  //  Header (navy gradient) + overlapping summary card
  // ═══════════════════════════════════
  Widget _buildHeaderWithSummary() {
    return Stack(
      children: [
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppColors.navyLight, AppColors.navy],
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 18, 64),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const AppDrawerMenuButton(),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'متابعاتي',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            height: 1.15,
                          ),
                        ),
                      ),
                      _headerCircleBtn(
                        Icons.search_rounded,
                        () => setState(() => _showSearch = !_showSearch),
                      ),
                      const SizedBox(width: 8),
                      if (_canFilterAllEmployees)
                        _headerCircleBtn(Icons.badge_outlined, _pickEmployee)
                      else
                        _headerCircleBtn(
                          Icons.refresh_rounded,
                          _loading ? null : _load,
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: 44,
                    height: 3,
                    decoration: BoxDecoration(
                      color: AppColors.gold,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'إدارة المهام ومتابعات العملاء والليدز في واجهة تقويم تفاعلية',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                  if (_canFilterAllEmployees) ...[
                    const SizedBox(height: 6),
                    Text(
                      _empLabel(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.65),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 4),
          child: Column(
            children: [
              // spacer matching header height minus overlap
              SizedBox(height: _headerSpacerHeight(context)),
              _buildSummaryCard(),
            ],
          ),
        ),
      ],
    );
  }

  double _headerSpacerHeight(BuildContext context) {
    // Header content ≈ safe-area top + title row + subtitle; summary
    // overlaps its bottom edge by ~44dp like the mockup.
    final top = MediaQuery.of(context).padding.top;
    final scale = MediaQuery.of(context).textScaler.scale(1);
    // Worst case: subtitle wraps to 2 lines; header has 64dp bottom
    // padding, so the card overlaps only empty gradient, never text.
    final empLine = _canFilterAllEmployees ? 22 * scale : 0.0;
    return top + 14 + 44 + 6 + 3 + 8 + (2 * 12.5 * 1.35 * scale) + empLine + 30;
  }

  Widget _headerCircleBtn(IconData icon, VoidCallback? onTap) {
    return Material(
      color: Colors.white.withValues(alpha: 0.14),
      shape: CircleBorder(
        side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: Colors.white, size: 21),
        ),
      ),
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      decoration: BoxDecoration(
        color: _isDark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: _isDark ? 0.35 : 0.10),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
      child: IntrinsicHeight(
        child: Row(
          children: [
            _summaryStat(
              'متأخرة',
              _kpi('overdue'),
              AppColors.error,
              Icons.schedule_rounded,
              'overdue',
            ),
            _summaryDivider(),
            _summaryStat(
              'اليوم',
              _kpi('today'),
              AppColors.navy,
              Icons.calendar_month_rounded,
              'today',
            ),
            _summaryDivider(),
            _summaryStat(
              'قادمة',
              _kpi('upcoming'),
              AppColors.success,
              Icons.event_available_rounded,
              'upcoming',
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryDivider() => Container(
    width: 1,
    margin: const EdgeInsets.symmetric(vertical: 6),
    color: _isDark ? AppColors.darkDivider : AppColors.lightDivider,
  );

  Widget _summaryStat(
    String label,
    int n,
    Color color,
    IconData icon,
    String scopeKey,
  ) {
    final c = color == AppColors.navy
        ? (_isDark ? Colors.white : color)
        : color == AppColors.error
        ? AppColors.classicError(_isDark)
        : color == AppColors.success
        ? AppColors.classicSuccess(_isDark)
        : color;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          setState(() => _scope = scopeKey);
          _load();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: c, size: 26),
              const SizedBox(height: 6),
              Text(
                '$n',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _isDark ? Colors.white70 : AppColors.navy,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════
  //  Source toggle: الكل / ليدز / عملاء (existing logic + persistence)
  // ═══════════════════════════════════
  Widget _buildSourceToggle() {
    return Container(
      margin: const EdgeInsetsDirectional.fromSTEB(18, 14, 18, 0),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: _isDark ? AppColors.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(999),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: _isDark ? 0.3 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          _sourceBtn('all', 'الكل', null),
          _sourceBtn('lead', 'ليدز', _kpi('leads')),
          _sourceBtn('client', 'عملاء', _kpi('clients')),
        ],
      ),
    );
  }

  Widget _sourceBtn(String key, String label, int? count) {
    final sel = _source == key;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          setState(() => _source = key);
          _load();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
          decoration: BoxDecoration(
            color: sel
                ? (_isDark
                      ? AppColors.gold.withValues(alpha: 0.22)
                      : AppColors.navy)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: sel ? FontWeight.w900 : FontWeight.w700,
                    color: sel
                        ? (_isDark ? AppColors.goldLight : Colors.white)
                        : (_isDark ? Colors.white70 : AppColors.navy),
                  ),
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 6),
                Text(
                  '$count',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: sel
                        ? (_isDark
                              ? AppColors.goldLight.withValues(alpha: 0.85)
                              : Colors.white70)
                        : AppColors.textSecondary(_isDark),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ═══════════════════════════════════
  //  Scope pills (existing 5 scopes, restyled with count badges)
  // ═══════════════════════════════════
  Widget _buildScopePills() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 18, 6),
      child: Row(
        children: _scopes.map((s) {
          final key = s.$1;
          final label = s.$2;
          final rawColor = s.$3;
          final color = rawColor == AppColors.error
              ? AppColors.classicError(_isDark)
              : rawColor == AppColors.warning
              ? AppColors.classicWarning(_isDark)
              : rawColor == AppColors.info
              ? AppColors.classicInfo(_isDark)
              : rawColor == AppColors.success
              ? AppColors.classicSuccess(_isDark)
              : AppColors.classicText2(_isDark);
          // عدّاد المكتملة محلي من العناصر المرجعة؛ الملخص لا يحمل
          // مفتاح مكتملة في الكود الحالي.
          final count = key == 'all'
              ? _kpi('total')
              : key == 'completed'
              ? _completedCount
              : _kpi(key);
          final sel = _scope == key;
          return Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () {
                setState(() => _scope = key);
                _load();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: sel
                      ? color.withValues(alpha: _isDark ? 0.25 : 0.12)
                      : (_isDark ? AppColors.darkCard : Colors.white),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: sel
                        ? color
                        : (_isDark
                              ? AppColors.darkDivider
                              : AppColors.lightDivider),
                    width: sel ? 1.4 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: sel ? FontWeight.w900 : FontWeight.w700,
                        color: sel
                            ? color
                            : (_isDark ? Colors.white70 : AppColors.navy),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: sel
                            ? color
                            : (_isDark
                                  ? AppColors.darkSurface
                                  : AppColors.lightInputFill),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$count',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: sel
                              ? (color.computeLuminance() > 0.30
                                    ? AppColors.navy
                                    : Colors.white)
                              : AppColors.textSecondary(_isDark),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // فلتر أولوية محلي (منقول من مركز المهام) — يظهر فقط إن حملت
  // البيانات المرجعة أولوية، وشيبس كبيرة مقروءة عند خط كبير:
  // تمرير أفقي وارتفاع لمس لا يقل عن 44.
  Widget _buildPriorityChips() {
    const options = [
      ('all', 'كل الأولويات'),
      ('high', 'عاجل'),
      ('medium', 'متوسطة'),
      ('low', 'منخفضة'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsetsDirectional.fromSTEB(18, 2, 18, 6),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.priority_high_rounded,
                  size: 16,
                  color: AppColors.classicGold(_isDark),
                ),
                const SizedBox(width: 4),
                Text(
                  'الأولوية',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: _isDark ? Colors.white70 : AppColors.navy,
                  ),
                ),
              ],
            ),
          ),
          for (final o in options)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() => _priority = o.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _priority == o.$1
                        ? (_isDark
                              ? AppColors.gold.withValues(alpha: 0.22)
                              : AppColors.navy)
                        : (_isDark ? AppColors.darkCard : Colors.white),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _priority == o.$1
                          ? (_isDark ? AppColors.gold : AppColors.navy)
                          : (_isDark
                                ? AppColors.darkDivider
                                : AppColors.lightDivider),
                      width: _priority == o.$1 ? 1.4 : 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    o.$2,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: _priority == o.$1
                          ? FontWeight.w900
                          : FontWeight.w700,
                      color: _priority == o.$1
                          ? (_isDark ? AppColors.goldLight : Colors.white)
                          : (_isDark ? Colors.white70 : AppColors.navy),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      margin: const EdgeInsetsDirectional.fromSTEB(18, 8, 18, 4),
      child: TextField(
        controller: _searchCtrl,
        autofocus: true,
        onSubmitted: (_) => _load(),
        style: TextStyle(fontSize: 14, color: AppColors.classicText(_isDark)),
        decoration: InputDecoration(
          hintText: 'بحث: اسم، موبايل، حملة...',
          hintStyle: TextStyle(
            fontSize: 13,
            color: AppColors.classicHint(_isDark),
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 20,
            color: AppColors.classicGold(_isDark),
          ),
          suffixIcon: _searchCtrl.text.isNotEmpty
              ? IconButton(
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: AppColors.classicText2(_isDark),
                  ),
                  onPressed: () {
                    _searchCtrl.clear();
                    _load();
                  },
                )
              : null,
          isDense: true,
          filled: true,
          fillColor: _isDark ? AppColors.darkCard : Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(999),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 13,
          ),
        ),
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  Future<void> _pickEmployee() async {
    if (_employees.isEmpty) await _loadEmployees();
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      backgroundColor: _isDark ? AppColors.darkSurface : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.neutralLight,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'تقويم / فلتر الموظف',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
            ListTile(
              title: const Text('كل الموظفين'),
              leading: Icon(
                _employeeId == null
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: _employeeId == null
                    ? AppColors.classicGold(_isDark)
                    : AppColors.textSecondary(_isDark),
              ),
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _employeeId = null);
                _load();
              },
            ),
            SizedBox(
              height: (MediaQuery.sizeOf(context).height * 0.45).clamp(
                0.0,
                320.0,
              ),
              child: ListView.builder(
                itemCount: _employees.length,
                itemBuilder: (_, i) {
                  final e = _employees[i] as Map;
                  final id = e['EmployeeId'] ?? e['EmployeeID'];
                  final idInt = id is int ? id : int.tryParse('$id');
                  final sel = idInt == _employeeId;
                  return ListTile(
                    title: Text(
                      '${e['FullName']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                    subtitle: e['Department'] != null
                        ? Text(
                            '${e['Department']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11),
                          )
                        : null,
                    leading: Icon(
                      sel
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: sel
                          ? AppColors.classicGold(_isDark)
                          : AppColors.textSecondary(_isDark),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _employeeId = idInt);
                      _load();
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Agenda grouped by date — slim group headers, light two-line cards
  Widget _buildAgendaGrouped() {
    final grouped = _groupedByDate();
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(18, 8, 18, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var gi = 0; gi < grouped.keys.length; gi++) ...[
            Builder(
              builder: (_) {
                final dateKey = grouped.keys.elementAt(gi);
                final items = grouped[dateKey]!;
                DateTime? date;
                try {
                  if (dateKey != 'بدون تاريخ') date = DateTime.parse(dateKey);
                } catch (_) {}
                final now = DateTime.now();
                final isToday =
                    date != null &&
                    date.year == now.year &&
                    date.month == now.month &&
                    date.day == now.day;
                final headerLabel = date == null
                    ? dateKey
                    : isToday
                    ? 'اليوم'
                    : DateFormat('EEEE d MMMM', 'ar').format(date);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        2,
                        10,
                        2,
                        10,
                      ),
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              headerLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: _isDark ? Colors.white : AppColors.navy,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _isDark
                                  ? AppColors.darkCard
                                  : AppColors.lightInputFill,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${items.length}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textSecondary(_isDark),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (var ci = 0; ci < items.length; ci++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _FollowUpCardPro(
                          item: items[ci],
                          isDark: _isDark,
                          onOpen: () => _open(items[ci]),
                          onCall: () => _call(
                            '${items[ci]['phone'] ?? items[ci]['Phone'] ?? ''}',
                          ),
                          onWa: () => _wa(
                            '${items[ci]['phone'] ?? items[ci]['Phone'] ?? ''}',
                          ),
                          onCompleteLead:
                              (items[ci]['isLeadTask'] == true ||
                                  '${items[ci]['itemType']}' == 'lead')
                              ? () => _completeLead(items[ci])
                              : null,
                          // تسجيل التواصل للعميل/الفرصة فقط؛ الليد له
                          // إنهاء المتابعة أعلاه.
                          onAddInteraction:
                              (items[ci]['isLeadTask'] == true ||
                                  '${items[ci]['itemType']}' == 'lead')
                              ? null
                              : () => _openAddInteraction(items[ci]),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _emptyState() {
    final msg = switch (_scope) {
      'overdue' => 'لا توجد متابعات متأخرة',
      'today' => 'لا توجد متابعات اليوم',
      'tomorrow' => 'لا توجد متابعات غداً',
      'upcoming' => 'لا توجد متابعات قادمة',
      'completed' => 'لا توجد متابعات مكتملة ضمن البيانات المرجعة',
      _ => 'لا توجد متابعات',
    };
    final hasFilters =
        _scope != 'all' ||
        _source != 'all' ||
        _priority != 'all' ||
        _searchCtrl.text.trim().isNotEmpty ||
        (_canFilterAllEmployees && _employeeId != null);
    final scopeLabel = _scopes
        .firstWhere((s) => s.$1 == _scope, orElse: () => _scopes.last)
        .$2;
    final sourceLabel = switch (_source) {
      'lead' => 'ليدز',
      'client' => 'عملاء',
      _ => 'الكل',
    };
    final filterDesc =
        'النطاق: $scopeLabel • المصدر: $sourceLabel'
        '${_priority != 'all' ? ' • الأولوية: ${switch (_priority) { 'high' => 'عاجل', 'medium' => 'متوسطة', _ => 'منخفضة' }}' : ''}'
        '${_canFilterAllEmployees ? ' • ${_empLabel()}' : ''}'
        '${_searchCtrl.text.trim().isNotEmpty ? ' • بحث: ${_searchCtrl.text.trim()}' : ''}';
    return AppEmpty(
      icon: Icons.event_available_rounded,
      message: msg,
      hint: hasFilters
          ? 'الفلتر الحالي: $filterDesc\nقد تكون البيانات موجودة خارج هذا الفلتر'
          : 'الفلتر الحالي: $filterDesc',
      onRefresh: hasFilters
          ? () {
              setState(() {
                _scope = 'all';
                _source = 'all';
                _priority = 'all';
                _searchCtrl.clear();
                if (_canFilterAllEmployees) _employeeId = null;
              });
              _load();
            }
          : _load,
      refreshLabel: hasFilters ? 'عرض كل المتابعات' : 'تحديث',
    );
  }
}

// ═══════════════════════════════════════════════════════════
// Organized data-rich card — approved mockup, real fields only.
// Zones separated by hairlines: identity / description / meta
// grid (2 columns, empty fields hidden) / action row.
// Meta fields verified against the original card (cced3fa):
// phone, statusLabel, city, bestTimeToReach, campaignName,
// platform, employeeName. No font family is set anywhere: family and
// scale come from the settings theme.
// ═══════════════════════════════════════════════════════════
class _FollowUpCardPro extends StatelessWidget {
  final Map<String, dynamic> item;
  final bool isDark;
  final VoidCallback onOpen;
  final VoidCallback onCall;
  final VoidCallback onWa;
  final VoidCallback? onCompleteLead;
  final VoidCallback? onAddInteraction;

  const _FollowUpCardPro({
    required this.item,
    required this.isDark,
    required this.onOpen,
    required this.onCall,
    required this.onWa,
    this.onCompleteLead,
    this.onAddInteraction,
  });

  bool get _isLead =>
      item['isLeadTask'] == true || '${item['itemType']}' == 'lead';

  bool get _completed => FollowUpsService.isCompletedItem(item);

  Color get _stripColor {
    if (_completed) return AppColors.classicSuccess(isDark);
    switch ('${item['bucket']}') {
      case 'overdue':
        return AppColors.classicError(isDark);
      case 'today':
        return AppColors.classicGold(isDark);
      case 'tomorrow':
        return AppColors.classicInfo(isDark);
      default:
        return AppColors.classicSuccess(isDark);
    }
  }

  String get _overdueLabel {
    final d = item['daysOverdue'];
    final days = d is int ? d : int.tryParse('$d') ?? 0;
    if (days <= 0) return 'متأخرة';
    if (days == 1) return 'متأخرة من يوم';
    if (days == 2) return 'متأخرة من يومين';
    if (days <= 10) return 'متأخرة من $days أيام';
    return 'متأخرة من $days يوماً';
  }

  String _field(Object? v) {
    final s = '${v ?? ''}'.trim();
    return (s.isEmpty || s == 'null') ? '' : s;
  }

  Color get _ink => isDark ? Colors.white : AppColors.navy;
  Color get _hairline =>
      isDark ? AppColors.darkDivider : AppColors.lightDivider;

  @override
  Widget build(BuildContext context) {
    final phone = _field(item['phone'] ?? item['Phone']);
    final client = _field(item['clientName'] ?? item['ClientName']);
    final name = client.isEmpty ? '—' : client;
    final title = _field(item['title']);
    final subType = _field(item['subType'] ?? item['TaskDescription']);
    final desc = subType.isNotEmpty
        ? subType
        : (title.isNotEmpty && title != client ? title : 'متابعة');
    final overdue = '${item['bucket']}' == 'overdue' && !_completed;
    final initials = name.trim().isEmpty ? '?' : name.trim().substring(0, 1);
    final followUpDate = item['followUpDate'] ?? item['FollowUpDate'];
    String timeText = '';
    try {
      final dt = followUpDate != null
          ? DateTime.tryParse(followUpDate.toString())
          : null;
      if (dt != null) {
        timeText = DateFormat('h:mm a', 'ar').format(dt.toLocal());
      }
    } catch (_) {}

    final typeColor = _isLead
        ? (isDark ? AppPalette.pink300 : AppPalette.pinkV)
        : AppColors.classicInfo(isDark);

    // Meta grid — only real fields from the original card face,
    // in mockup order; empty values are hidden, never invented.
    final meta = <(String, String, IconData)>[
      ('الهاتف', phone, Icons.smartphone_rounded),
      ('الحالة', _field(item['statusLabel']), Icons.flag_rounded),
      ('المدينة', _field(item['city']), Icons.location_on_rounded),
      (
        'أفضل وقت للاتصال',
        _field(item['bestTimeToReach']),
        Icons.schedule_rounded,
      ),
      ('الحملة', _field(item['campaignName']), Icons.campaign_rounded),
      ('المنصة', _field(item['platform']), Icons.share_rounded),
      (
        'المسؤول',
        _field(item['employeeName'] ?? item['AssignedToName']),
        Icons.person_rounded,
      ),
    ].where((m) => m.$2.isNotEmpty).toList();

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: isDark ? 0.35 : 0.07),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        // بلا IntrinsicHeight: شبكة البيانات LayoutBuilder، وLayoutBuilder
        // لا يدعم الأبعاد الجوهرية فينهار تخطيط الكارت كليًا (بيانات
        // موجودة ولا كروت). الشريط Positioned بارتفاع الكارت نفسه.
        child: Stack(
          children: [
            PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              width: 5,
              child: Container(color: _stripColor),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 5),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onOpen,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      16,
                      16,
                      16,
                      16,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Zone 1: identity ──────────────────────
                        Row(
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: _isLead
                                    ? (isDark
                                          ? AppColors.darkCard
                                          : AppColors.navy)
                                    : AppColors.gold,
                                shape: BoxShape.circle,
                                border: _isLead && isDark
                                    ? Border.all(
                                        color: AppColors.gold.withValues(
                                          alpha: 0.45,
                                        ),
                                      )
                                    : null,
                              ),
                              child: Center(
                                child: Text(
                                  initials,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                    color: _isLead
                                        ? Colors.white
                                        : AppColors.navy,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w900,
                                      height: 1.2,
                                      color: _completed
                                          ? AppColors.textSecondary(isDark)
                                          : _ink,
                                      decoration: _completed
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                  if (timeText.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.schedule_rounded,
                                          size: 14,
                                          color: AppColors.textSecondary(
                                            isDark,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            timeText,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.textSecondary(
                                                isDark,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (_completed) ...[
                              const SizedBox(width: 8),
                              Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.classicSuccess(isDark),
                                size: 24,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _typeChip(typeColor),
                            if (overdue) _overduePill(),
                          ],
                        ),

                        // ── Zone 2: description ───────────────────
                        const SizedBox(height: 12),
                        Divider(height: 1, thickness: 1, color: _hairline),
                        const SizedBox(height: 12),
                        Text(
                          desc,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            height: 1.45,
                            color: isDark
                                ? Colors.white70
                                : AppColors.lightText,
                          ),
                        ),

                        // ── Zone 3: meta grid ─────────────────────
                        if (meta.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Divider(height: 1, thickness: 1, color: _hairline),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, constraints) => _metaGrid(
                              meta,
                              single:
                                  constraints.maxWidth < 260 ||
                                  MediaQuery.textScalerOf(context).scale(1) >
                                      1.3,
                            ),
                          ),
                        ],

                        // ── Zone 4: actions ───────────────────────
                        const SizedBox(height: 14),
                        Divider(height: 1, thickness: 1, color: _hairline),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _actionBtn(
                                label: 'اتصال',
                                icon: Icons.call_rounded,
                                bg: AppColors.navy,
                                fg: Colors.white,
                                border: isDark
                                    ? AppColors.gold.withValues(alpha: 0.45)
                                    : null,
                                onTap: phone.isEmpty ? null : onCall,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _actionBtn(
                                label: 'واتساب',
                                icon: FontAwesomeIcons.whatsapp,
                                bg: AppColors.whatsapp,
                                fg: AppColors.navyDark,
                                onTap: phone.isEmpty ? null : onWa,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              // Third action is always a real one: leads
                              // get the existing lead-complete action,
                              // clients get «فتح» (the original card's
                              // open button). No log-contact action
                              // exists on this screen.
                              child:
                                  (_isLead &&
                                      onCompleteLead != null &&
                                      !_completed)
                                  ? _actionBtn(
                                      label: 'إنهاء المتابعة',
                                      icon: Icons.done_all_rounded,
                                      bg: isDark
                                          ? AppColors.darkCard
                                          : Colors.white,
                                      fg: AppColors.classicGold(isDark),
                                      border: AppColors.gold,
                                      onTap: onCompleteLead,
                                    )
                                  : _actionBtn(
                                      label: 'فتح',
                                      icon: Icons.open_in_new_rounded,
                                      bg: isDark
                                          ? AppColors.darkCard
                                          : Colors.white,
                                      fg: AppColors.classicGold(isDark),
                                      border: AppColors.gold,
                                      onTap: onOpen,
                                    ),
                            ),
                          ],
                        ),
                        // تسجيل تواصل مباشر (منقول من مركز المهام):
                        // صف كامل للعميل/الفرصة فقط، بلا حذف أي زر
                        // قائم وبلا تزاحم أربعة أزرار عند خط كبير.
                        if (!_isLead && onAddInteraction != null) ...[
                          const SizedBox(height: 8),
                          _actionBtn(
                            label: 'تسجيل تواصل',
                            icon: Icons.add_comment_rounded,
                            bg: AppColors.gold,
                            fg: AppColors.navy,
                            onTap: onAddInteraction,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metaGrid(
    List<(String, String, IconData)> meta, {
    bool single = false,
  }) {
    final rows = <Widget>[];
    final step = single ? 1 : 2;
    for (var i = 0; i < meta.length; i += step) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 8));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _metaCell(meta[i])),
            if (!single) ...[
              const SizedBox(width: 8),
              Expanded(
                child: i + 1 < meta.length
                    ? _metaCell(meta[i + 1])
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(children: rows);
  }

  Widget _metaCell((String, String, IconData) m) {
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 9, 10, 9),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightInputFill,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(m.$3, size: 16, color: AppColors.textSecondary(isDark)),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.$1,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: AppColors.textSecondary(isDark),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  m.$2,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                    color: _ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionBtn({
    required String label,
    required dynamic icon,
    required Color bg,
    required Color fg,
    Color? border,
    VoidCallback? onTap,
  }) {
    final enabled = onTap != null;
    final effBg = enabled ? bg : bg.withValues(alpha: 0.35);
    final effFg = enabled ? fg : fg.withValues(alpha: 0.6);
    return Material(
      color: effBg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap == null
            ? null
            : () {
                AppHaptics.tap();
                onTap!();
              },
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: border == null
                ? null
                : Border.all(
                    color: enabled ? border : border.withValues(alpha: 0.4),
                    width: 1.4,
                  ),
          ),
          // FittedBox يصغّر محتوى الزر تلقائيًا بدل قصّ الاسم بـ«…»
          // (إنهاء المتابعة عند خط كبير).
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                compatIcon(icon, size: 17, color: effFg),
                const SizedBox(width: 5),
                Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: effFg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _typeChip(Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _isLead ? Icons.person_rounded : Icons.people_rounded,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            _isLead ? 'ليد' : 'عميل',
            maxLines: 1,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _overduePill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.classicError(isDark)
            .withValues(alpha: isDark ? 0.22 : 0.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.schedule_rounded,
            size: 12,
            color: AppColors.classicError(isDark),
          ),
          const SizedBox(width: 4),
          Text(
            _overdueLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: AppColors.classicError(isDark),
            ),
          ),
        ],
      ),
    );
  }
}
