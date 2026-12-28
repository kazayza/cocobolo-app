import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../constants.dart';
import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../services/my_profile_service.dart';
import '../services/permission_service.dart';
import '../services/theme_service.dart';
import '../widgets/app_drawer.dart';
import '../widgets/design_kit.dart';
import 'hr/attendance_status.dart';
import 'hr/loan_status.dart';
import 'hr/payroll_status.dart';

/// «ملفي» — الملف الشخصي للموظف نفسه فقط (قائمة بيومى المعتمدة):
/// تبويبات نظرة عامة/الحضور/الطلبات/المهام/الراتب/السلف/الجزاءات،
/// الرقم القومي مقنّع، لا تعديل لبيانات حساسة، والرواتب المعتمدة أو
/// المدفوعة فقط. البيانات من `GET /api/employees/me/profile` والهوية
/// من التوكن على الخادم؛ لا معرّف موظف يخرج من هذه الشاشة إطلاقًا.
///
/// التصميم بلغة «طلب إذن» المرجع المعتمد 2026-12-28 بالضبط: شريط
/// نافي بأيقونة ذهبية في مربع شفاف وعنوان/وصف وكبسولة ذهبية، هيرو
/// متدرج بقيمة ذهبية كبيرة وصندوق زجاجي وحبوب زجاجية، كروت بيضاء
/// بأقسام، وبلاطات تبويب مختارها نافي بحد ذهبي وعلامة ذهبية.
/// خط الإعدادات دائمًا بلا عائلة خط مفروضة، ونص لا يقل عن 11،
/// وكروت تعرض كل البيانات منظمة بلا قص.
class MyProfileScreen extends StatefulWidget {
  final int userId;
  final String username;

  const MyProfileScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<MyProfileScreen> createState() => _MyProfileScreenState();
}

enum _ProfileTab { overview, attendance, requests, tasks, salary, advances, penalties }

enum _FieldKind { text, ltr, money, integer, decimal, minutes, hours, date, dateTime, time, boolean, status }

class _FieldSpec {
  final String label;
  final List<String> keys;
  final _FieldKind kind;
  const _FieldSpec(this.label, this.keys, [this.kind = _FieldKind.text]);
}

class _InfoCell {
  final String label;
  final String value;
  final IconData? icon;
  final bool ltr;
  const _InfoCell(this.label, this.value, {this.icon, this.ltr = false});
}

class _MyProfileScreenState extends State<MyProfileScreen> {
  final MyProfileService _service = MyProfileService();

  MyProfileData? _data;
  bool _loading = true;
  String? _error;
  _ProfileTab _tab = _ProfileTab.overview;

  bool get _isDark => ThemeService().isDarkMode;
  bool get _largeFont => MediaQuery.textScalerOf(context).scale(10) > 12;

  static const List<(_ProfileTab, String, IconData)> _tabs = [
    (_ProfileTab.overview, 'نظرة عامة', Icons.badge_rounded),
    (_ProfileTab.attendance, 'الحضور', Icons.fact_check_rounded),
    (_ProfileTab.requests, 'الطلبات', Icons.event_note_rounded),
    (_ProfileTab.tasks, 'المهام', Icons.task_alt_rounded),
    (_ProfileTab.salary, 'الراتب', Icons.payments_rounded),
    (_ProfileTab.advances, 'السلف', Icons.account_balance_wallet_rounded),
    (_ProfileTab.penalties, 'الجزاءات', Icons.gavel_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.fetchMyProfile();
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  // ───────────────────────────────────────────────────────────────
  // تنسيق القيم: تواريخ عربية مقروءة وأرقام بلا قص
  // ───────────────────────────────────────────────────────────────

  String _money(double? value) {
    if (value == null) return '—';
    return '${NumberFormat('#,##0.00').format(value)} جـ';
  }

  String _dateLabel(DateTime? date) {
    if (date == null) return '—';
    return DateFormat('EEEE، d MMMM yyyy', 'ar').format(date);
  }

  String _dateTimeLabel(DateTime? date) {
    if (date == null) return '—';
    final hasTime = date.hour != 0 || date.minute != 0;
    final day = DateFormat('EEEE، d MMMM yyyy', 'ar').format(date);
    if (!hasTime) return day;
    return '$day • ${DateFormat('h:mm a', 'ar').format(date)}';
  }

  String _timeLabel(dynamic raw) {
    final text = profileAsText(raw);
    if (text == null) return '—';
    final asDate = profileAsDate(text);
    if (asDate != null && text.contains('T')) {
      return DateFormat('h:mm a', 'ar').format(asDate);
    }
    final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(text);
    if (match == null) return text;
    var hour = int.parse(match.group(1)!);
    final minute = match.group(2)!;
    final isPm = text.contains('PM') || text.contains('م');
    final isAm = text.contains('AM') || text.contains('ص');
    if (isPm && hour < 12) hour += 12;
    if (isAm && hour == 12) hour = 0;
    final period = hour < 12 ? 'ص' : 'م';
    var hour12 = hour % 12;
    if (hour12 == 0) hour12 = 12;
    return '$hour12:$minute $period';
  }

  String _periodLabel(dynamic raw) {
    final text = profileAsText(raw);
    if (text == null) return '—';
    final monthMatch = RegExp(r'^(\d{4})-(\d{1,2})').firstMatch(text);
    if (monthMatch != null) {
      final date = DateTime(
        int.parse(monthMatch.group(1)!),
        int.parse(monthMatch.group(2)!),
      );
      return DateFormat('MMMM yyyy', 'ar').format(date);
    }
    final date = profileAsDate(text);
    if (date != null) return DateFormat('MMMM yyyy', 'ar').format(date);
    return text;
  }

  String _statusLabel(String? raw) {
    final text = profileAsText(raw);
    if (text == null) return '—';
    switch (text.trim().toLowerCase()) {
      case 'active':
        return 'نشط';
      case 'inactive':
        return 'غير نشط';
      case 'pending':
        return 'قيد الاعتماد';
      case 'approved':
        return 'معتمد';
      case 'rejected':
        return 'مرفوض';
      case 'paid':
        return 'مدفوع';
      case 'unpaid':
        return 'غير مدفوع';
      case 'completed':
      case 'complete':
      case 'done':
        return 'مكتملة';
      case 'cancelled':
      case 'canceled':
        return 'ملغاة';
      case 'open':
        return 'مفتوحة';
      case 'closed':
        return 'مغلقة';
      case 'inprogress':
      case 'in_progress':
      case 'in progress':
        return 'قيد التنفيذ';
      case 'present':
        return 'حاضر';
      case 'absent':
        return 'غائب';
      case 'late':
        return 'متأخر';
      case 'high':
        return 'عالية';
      case 'medium':
      case 'normal':
        return 'متوسطة';
      case 'low':
        return 'منخفضة';
      case 'urgent':
        return 'عاجلة';
      default:
        return text;
    }
  }

  Color _statusColor(String? raw) {
    final s = (raw ?? '').trim().toLowerCase();
    bool has(List<String> words) => words.any(s.contains);
    if (has(['مدفوع', 'معتمد', 'حاضر', 'مكتمل', 'نشط', 'paid', 'approved', 'present', 'completed', 'done', 'active'])) {
      return _isDark ? AppColors.successLight : AppColors.success;
    }
    if (has(['مرفوض', 'ملغ', 'غائب', 'rejected', 'cancel', 'absent'])) {
      return _isDark ? AppColors.errorLight : AppColors.error;
    }
    if (has(['قيد', 'انتظار', 'متأخر', 'غير مدفوع', 'pending', 'late', 'unpaid', 'progress'])) {
      return _isDark ? AppColors.warningLight : AppColors.warning;
    }
    if (has(['إجازة', 'مأمورية', 'إذن'])) {
      return _isDark ? AppColors.infoLight : AppColors.info;
    }
    return _isDark ? AppColors.neutralLight : AppColors.neutral;
  }

  String? _formatValue(dynamic raw, _FieldKind kind) {
    if (raw == null) return null;
    switch (kind) {
      case _FieldKind.money:
        final value = profileAsDouble(raw);
        return value == null ? profileAsText(raw) : _money(value);
      case _FieldKind.integer:
        final value = profileAsInt(raw);
        return value == null
            ? profileAsText(raw)
            : NumberFormat('#,##0').format(value);
      case _FieldKind.decimal:
        final value = profileAsDouble(raw);
        return value == null
            ? profileAsText(raw)
            : NumberFormat('#,##0.##').format(value);
      case _FieldKind.minutes:
        final value = profileAsInt(raw);
        return value == null ? profileAsText(raw) : '$value دقيقة';
      case _FieldKind.hours:
        final value = profileAsDouble(raw);
        return value == null
            ? profileAsText(raw)
            : '${NumberFormat('#,##0.##').format(value)} ساعة';
      case _FieldKind.date:
        final date = profileAsDate(raw);
        return date == null ? profileAsText(raw) : _dateLabel(date);
      case _FieldKind.dateTime:
        final date = profileAsDate(raw);
        return date == null ? profileAsText(raw) : _dateTimeLabel(date);
      case _FieldKind.time:
        return _timeLabel(raw);
      case _FieldKind.boolean:
        final value = profileAsBool(raw);
        if (value == null) return profileAsText(raw);
        return value ? 'نعم' : 'لا';
      case _FieldKind.status:
        return _statusLabel(profileAsText(raw));
      case _FieldKind.text:
      case _FieldKind.ltr:
        return profileAsText(raw);
    }
  }

  // ───────────────────────────────────────────────────────────────
  // البناء الرئيسي
  // ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final employee = _data?.employee;
    final capsule = profileAsText(employee?.employmentStatus) ??
        profileAsText(employee?.employeeCode) ??
        'بياناتي';
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: FormNames.myProfile),
        backgroundColor: _isDark ? AppPalette.navyInk : AppPalette.slate100,
        appBar: AppBar(
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          leading: const AppDrawerMenuButton(),
          title: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.2),
                  borderRadius: AppRadius.all(AppRadius.xs),
                ),
                child: const Icon(
                  Icons.badge_rounded,
                  color: AppColors.gold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'ملفي',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      'بياناتي الشخصية',
                      style: TextStyle(fontSize: 11, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: <Widget>[
            Container(
              margin: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm + 2,
                horizontal: AppSpacing.md,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: AppColors.gold,
                borderRadius: AppRadius.all(AppRadius.pill),
              ),
              alignment: Alignment.center,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 130),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _statusLabel(capsule),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: AppColors.navy,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: _loading
            ? const AppLoading(message: 'جارٍ تحميل ملفك الشخصي...')
            : _error != null
                ? AppError(message: _error!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _load,
                    color: AppColors.goldDark,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.xxl,
                      ),
                      children: <Widget>[
                        _buildHero(),
                        const SizedBox(height: AppSpacing.lg),
                        _buildTabsCard(),
                        const SizedBox(height: AppSpacing.lg),
                        _buildTabContent(),
                      ],
                    ),
                  ),
      ),
    );
  }

  Widget _card({required Widget child}) {
    return AppCard(
      color: _isDark ? AppPalette.slate800 : Colors.white,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: child,
    );
  }

  // ───────────────────────────────────────────────────────────────
  // الهيرو: هوية الموظف + قيمة ذهبية كبيرة + صندوق وحبوب زجاجية
  // ───────────────────────────────────────────────────────────────

  String? _photoUrl(String? raw) {
    final text = profileAsText(raw);
    if (text == null) return null;
    if (text.startsWith('http://') || text.startsWith('https://')) {
      return text;
    }
    if (text.startsWith('/')) return '$baseUrl$text';
    return '$baseUrl/$text';
  }

  Widget _buildAvatar(MyProfileEmployee employee) {
    final name = profileAsText(employee.fullName) ?? widget.username;
    final initial = name.trim().isEmpty ? 'م' : name.trim().characters.first;
    final url = _photoUrl(employee.photoUrl);
    final fallback = Center(
      child: Text(
        initial,
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w900,
          color: AppColors.gold,
        ),
      ),
    );
    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.18),
        borderRadius: AppRadius.all(AppRadius.lg),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.55)),
      ),
      clipBehavior: Clip.antiAlias,
      child: url == null
          ? fallback
          : Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => fallback,
            ),
    );
  }

  Widget _buildHero() {
    final data = _data!;
    final employee = data.employee;
    final summary = data.summary;
    final name = profileAsText(employee.fullName) ?? widget.username;
    final subtitleParts = <String>[
      if (profileAsText(employee.jobTitle) != null) employee.jobTitle!,
      if (profileAsText(employee.department) != null) employee.department!,
    ];
    final pills = <Widget>[
      if (profileAsText(employee.branchName) != null)
        _buildGlassPill(
          icon: Icons.business_rounded,
          label: 'الفرع',
          value: employee.branchName!,
        ),
      if (profileAsText(employee.shiftName) != null)
        _buildGlassPill(
          icon: Icons.schedule_rounded,
          label: 'الشيفت',
          value: employee.shiftName!,
        ),
      if (profileAsText(employee.employeeCode) != null)
        _buildGlassPill(
          icon: Icons.badge_rounded,
          label: 'كود الموظف',
          value: employee.employeeCode!,
          ltr: true,
        ),
      if (profileAsText(employee.managerName) != null)
        _buildGlassPill(
          icon: Icons.supervisor_account_rounded,
          label: 'المدير المباشر',
          value: employee.managerName!,
        ),
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppGradients.identityCard,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              _buildAvatar(employee),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.2,
                      ),
                    ),
                    if (subtitleParts.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        subtitleParts.join(' • '),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'آخر راتب صافي (معتمد أو مدفوع)',
                      style: TextStyle(fontSize: 11.5, color: Colors.white70),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _money(summary.latestNetSalary),
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: AppColors.gold,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: AppRadius.all(AppRadius.lg),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: Column(
                  children: <Widget>[
                    Text(
                      summary.attendanceDays?.toString() ?? '—',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                    const Text(
                      'يوم حضور',
                      style: TextStyle(fontSize: 11, color: AppColors.gold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (pills.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.lg),
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final pillWidth = _largeFont
                    ? constraints.maxWidth
                    : (constraints.maxWidth - 10) / 2;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: <Widget>[
                    for (final pill in pills)
                      SizedBox(width: pillWidth, child: pill),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGlassPill({
    required IconData icon,
    required String label,
    required String value,
    bool ltr = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: AppColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                ),
                Directionality(
                  textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
                  child: Text(
                    value,
                    textAlign: ltr ? TextAlign.right : TextAlign.start,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────
  // بلاطات التبويب: مختارها نافي بحد ذهبي وعلامة ذهبية
  // ───────────────────────────────────────────────────────────────

  Widget _buildTabsCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'أقسام ملفي',
            icon: Icons.dashboard_customize_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final columns = constraints.maxWidth >= 640 ? 4 : 2;
              final tileWidth =
                  (constraints.maxWidth - AppSpacing.sm * (columns - 1)) /
                      columns;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  for (final tab in _tabs)
                    SizedBox(width: tileWidth, child: _buildTabTile(tab)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTabTile((_ProfileTab, String, IconData) tab) {
    final selected = _tab == tab.$1;
    final count = _tabCount(tab.$1);
    return Semantics(
      button: true,
      selected: selected,
      label: tab.$2,
      child: InkWell(
        onTap: () => setState(() => _tab = tab.$1),
        borderRadius: AppRadius.all(AppRadius.md),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.navy
                : (_isDark
                    ? Colors.white.withValues(alpha: 0.03)
                    : AppPalette.slate50),
            borderRadius: AppRadius.all(AppRadius.md),
            border: Border.all(
              color: selected ? AppColors.gold : AppColors.divider(_isDark),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(tab.$3, size: 20, color: AppColors.gold),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      tab.$2,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                        color: selected
                            ? Colors.white
                            : AppColors.text(_isDark),
                      ),
                    ),
                    if (count != null)
                      Text(
                        count,
                        style: TextStyle(
                          fontSize: 11,
                          color: selected
                              ? Colors.white70
                              : AppColors.textSecondary(_isDark),
                        ),
                      ),
                  ],
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: AppColors.gold,
                ),
            ],
          ),
        ),
      ),
    );
  }

  String? _tabCount(_ProfileTab tab) {
    final data = _data;
    if (data == null) return null;
    switch (tab) {
      case _ProfileTab.overview:
        return null;
      case _ProfileTab.attendance:
        return '${data.attendance.length} سجل';
      case _ProfileTab.requests:
        return '${data.requests.length} طلب';
      case _ProfileTab.tasks:
        return '${data.tasks.length} مهمة';
      case _ProfileTab.salary:
        return '${data.salaries.length} راتب';
      case _ProfileTab.advances:
        return '${data.advances.length} سلفة';
      case _ProfileTab.penalties:
        return '${data.penalties.length} جزاء';
    }
  }

  Widget _buildTabContent() {
    switch (_tab) {
      case _ProfileTab.overview:
        return _buildOverview();
      case _ProfileTab.attendance:
        return _buildRowsSection(
          title: 'الحضور',
          icon: Icons.fact_check_rounded,
          rows: _data!.attendance,
          emptyMessage: 'لا توجد سجلات حضور في ملفك بعد.',
          titleKeys: const ['date', 'logDate', 'attendanceDate', 'day'],
          titleIsDate: true,
          statusKeys: const ['status', 'attendanceStatus', 'state'],
          fields: const [
            _FieldSpec('الدخول', ['checkIn', 'timeIn', 'inTime', 'clockIn'], _FieldKind.time),
            _FieldSpec('الخروج', ['checkOut', 'timeOut', 'outTime', 'clockOut'], _FieldKind.time),
            _FieldSpec('ساعات العمل', ['workedHours', 'totalHours', 'hours'], _FieldKind.hours),
            _FieldSpec('التأخير', ['lateMinutes', 'delayMinutes'], _FieldKind.minutes),
            _FieldSpec('الخروج المبكر', ['earlyLeaveMinutes'], _FieldKind.minutes),
            _FieldSpec('العمل الإضافي', ['overtimeHours', 'overtime'], _FieldKind.hours),
            _FieldSpec('الشيفت', ['shiftName', 'shift']),
            _FieldSpec('ملاحظات', ['notes', 'note', 'remarks']),
          ],
        );
      case _ProfileTab.requests:
        return _buildRowsSection(
          title: 'الطلبات',
          icon: Icons.event_note_rounded,
          rows: _data!.requests,
          emptyMessage: 'لا توجد طلبات في ملفك بعد.',
          titleKeys: const ['type', 'requestType', 'reasonCode', 'title', 'reason'],
          statusKeys: const ['status', 'requestStatus', 'state'],
          fields: const [
            _FieldSpec('التاريخ', ['date', 'exemptionDate', 'requestDate'], _FieldKind.date),
            _FieldSpec('من تاريخ', ['fromDate', 'startDate'], _FieldKind.date),
            _FieldSpec('إلى تاريخ', ['toDate', 'endDate'], _FieldKind.date),
            _FieldSpec('من الساعة', ['fromTime', 'startTime'], _FieldKind.time),
            _FieldSpec('إلى الساعة', ['toTime', 'endTime'], _FieldKind.time),
            _FieldSpec('المدة', ['hours', 'durationHours'], _FieldKind.hours),
            _FieldSpec('يوم كامل', ['isFullDay', 'fullDay'], _FieldKind.boolean),
            _FieldSpec('يُخصم من الراتب', ['isDeducted', 'deducted'], _FieldKind.boolean),
            _FieldSpec('السبب / الوصف', ['description', 'details']),
            _FieldSpec('أنشأه', ['createdBy', 'createdByName']),
            _FieldSpec('اعتمده', ['approvedBy', 'approvedByName', 'approverName']),
            _FieldSpec('تاريخ الإنشاء', ['createdAt', 'createdDate'], _FieldKind.dateTime),
            _FieldSpec('ملاحظات', ['notes', 'note']),
          ],
        );
      case _ProfileTab.tasks:
        return _buildRowsSection(
          title: 'المهام',
          icon: Icons.task_alt_rounded,
          rows: _data!.tasks,
          emptyMessage: 'لا توجد مهام في ملفك بعد.',
          titleKeys: const ['title', 'name', 'taskTitle', 'subject'],
          statusKeys: const ['status', 'taskStatus', 'state'],
          fields: const [
            _FieldSpec('الأولوية', ['priority'], _FieldKind.status),
            _FieldSpec('تاريخ الاستحقاق', ['dueDate', 'deadline'], _FieldKind.date),
            _FieldSpec('وقت الاستحقاق', ['dueTime'], _FieldKind.time),
            _FieldSpec('تاريخ الإنشاء', ['createdAt', 'createdDate'], _FieldKind.dateTime),
            _FieldSpec('الوصف', ['description', 'details']),
            _FieldSpec('المصدر', ['source', 'sourceType']),
            _FieldSpec('العميل المرتبط', ['clientName', 'linkedEntityTitle']),
            _FieldSpec('الفرع', ['branchName', 'documentBranchName']),
            _FieldSpec('نسبة الإنجاز', ['progress', 'progressPercent'], _FieldKind.decimal),
          ],
        );
      case _ProfileTab.salary:
        return _buildRowsSection(
          title: 'الراتب',
          icon: Icons.payments_rounded,
          rows: _data!.salaries,
          emptyMessage: 'لا توجد رواتب معتمدة أو مدفوعة في ملفك بعد.',
          titleKeys: const ['period', 'payrollMonth', 'month', 'salaryMonth'],
          titleIsPeriod: true,
          statusKeys: const ['status', 'paymentStatus', 'payrollStatus'],
          fields: const [
            _FieldSpec('الصافي', ['netSalary', 'net', 'netAmount'], _FieldKind.money),
            _FieldSpec('الأساسي', ['basicSalary', 'basic'], _FieldKind.money),
            _FieldSpec('البدلات', ['allowances', 'totalAllowances'], _FieldKind.money),
            _FieldSpec('المكافآت', ['bonuses', 'bonus'], _FieldKind.money),
            _FieldSpec('العمولات', ['commissions', 'commission'], _FieldKind.money),
            _FieldSpec('العمل الإضافي', ['overtimeAmount', 'overtime'], _FieldKind.money),
            _FieldSpec('الخصومات', ['deductions', 'totalDeductions'], _FieldKind.money),
            _FieldSpec('خصم السلف', ['advancesDeduction', 'loanDeduction'], _FieldKind.money),
            _FieldSpec('خصم الجزاءات', ['penaltiesDeduction', 'penaltyDeduction'], _FieldKind.money),
            _FieldSpec('الإجمالي', ['grossSalary', 'gross', 'totalSalary'], _FieldKind.money),
            _FieldSpec('تاريخ الدفع', ['paymentDate', 'paidAt', 'paidDate'], _FieldKind.date),
          ],
        );
      case _ProfileTab.advances:
        return _buildRowsSection(
          title: 'السلف',
          icon: Icons.account_balance_wallet_rounded,
          rows: _data!.advances,
          emptyMessage: 'لا توجد سلف في ملفك بعد.',
          titleKeys: const ['title', 'type', 'advanceType'],
          titleFallback: 'سلفة',
          statusKeys: const ['status', 'advanceStatus', 'state'],
          fields: const [
            _FieldSpec('المبلغ', ['amount', 'loanAmount', 'advanceAmount', 'totalAmount'], _FieldKind.money),
            _FieldSpec('المتبقي', ['remainingAmount', 'remaining', 'balance'], _FieldKind.money),
            _FieldSpec('المسدد', ['paidAmount', 'paid'], _FieldKind.money),
            _FieldSpec('القسط الشهري', ['monthlyInstallment', 'installmentAmount'], _FieldKind.money),
            _FieldSpec('عدد الأقساط', ['totalInstallments', 'installmentsCount'], _FieldKind.integer),
            _FieldSpec('أقساط مسددة', ['paidInstallments'], _FieldKind.integer),
            _FieldSpec('تاريخ السلفة', ['date', 'advanceDate', 'createdAt', 'loanDate'], _FieldKind.date),
            _FieldSpec('بدء الخصم', ['startDeductionMonth', 'deductionMonth', 'startMonth']),
            _FieldSpec('السبب', ['reason', 'description', 'notes']),
          ],
        );
      case _ProfileTab.penalties:
        return _buildRowsSection(
          title: 'الجزاءات',
          icon: Icons.gavel_rounded,
          rows: _data!.penalties,
          emptyMessage: 'لا توجد جزاءات في ملفك بعد.',
          titleKeys: const ['type', 'penaltyType', 'title'],
          titleFallback: 'جزاء',
          statusKeys: const ['status', 'penaltyStatus', 'state'],
          fields: const [
            _FieldSpec('المبلغ', ['amount', 'computedAmount', 'fixedAmount'], _FieldKind.money),
            _FieldSpec('عدد الأيام', ['daysCount', 'days'], _FieldKind.decimal),
            _FieldSpec('شهر الخصم', ['targetMonth', 'deductionMonth', 'month']),
            _FieldSpec('التاريخ', ['date', 'penaltyDate', 'createdAt'], _FieldKind.date),
            _FieldSpec('السبب', ['reason', 'description', 'notes']),
            _FieldSpec('أنشأه', ['createdByName', 'createdBy']),
            _FieldSpec('اعتمده', ['approvedByName', 'approvedBy']),
          ],
        );
    }
  }

  // ───────────────────────────────────────────────────────────────
  // نظرة عامة: ملخص + بيانات الموظف منظمة بلا أي زر تعديل
  // ───────────────────────────────────────────────────────────────

  Widget _buildOverview() {
    final data = _data!;
    final employee = data.employee;
    final summary = data.summary;

    final stats = <_InfoCell>[
      if (summary.attendanceDays != null)
        _InfoCell('أيام الحضور', '${summary.attendanceDays}',
            icon: Icons.fact_check_rounded),
      if (summary.absentDays != null)
        _InfoCell('أيام الغياب', '${summary.absentDays}',
            icon: Icons.person_off_rounded),
      if (summary.lateMinutes != null)
        _InfoCell('دقائق التأخير', '${summary.lateMinutes} دقيقة',
            icon: Icons.schedule_rounded),
      if (summary.pendingRequests != null)
        _InfoCell('طلبات قيد الاعتماد', '${summary.pendingRequests}',
            icon: Icons.hourglass_top_rounded),
      if (summary.openTasks != null)
        _InfoCell('مهام مفتوحة', '${summary.openTasks}',
            icon: Icons.task_alt_rounded),
      if (summary.latestNetSalary != null)
        _InfoCell('آخر راتب صافي', _money(summary.latestNetSalary),
            icon: Icons.payments_rounded),
      if (summary.activeAdvancesTotal != null)
        _InfoCell('إجمالي السلف النشطة', _money(summary.activeAdvancesTotal),
            icon: Icons.account_balance_wallet_rounded),
      if (summary.penaltiesCount != null)
        _InfoCell('عدد الجزاءات', '${summary.penaltiesCount}',
            icon: Icons.gavel_rounded),
    ];

    final details = <_InfoCell>[
      if (profileAsText(employee.fullName) != null)
        _InfoCell('الاسم', employee.fullName!, icon: Icons.person_rounded),
      if (profileAsText(employee.employeeCode) != null)
        _InfoCell('كود الموظف', employee.employeeCode!,
            icon: Icons.badge_rounded, ltr: true),
      if (employee.employeeId != null)
        _InfoCell('الرقم الوظيفي', '${employee.employeeId}',
            icon: Icons.assignment_ind_rounded, ltr: true),
      if (profileAsText(employee.jobTitle) != null)
        _InfoCell('المسمى الوظيفي', employee.jobTitle!,
            icon: Icons.work_rounded),
      if (profileAsText(employee.department) != null)
        _InfoCell('القسم', employee.department!,
            icon: Icons.apartment_rounded),
      if (profileAsText(employee.branchName) != null)
        _InfoCell('الفرع', employee.branchName!,
            icon: Icons.business_rounded),
      if (profileAsText(employee.managerName) != null)
        _InfoCell('المدير المباشر', employee.managerName!,
            icon: Icons.supervisor_account_rounded),
      if (profileAsText(employee.shiftName) != null)
        _InfoCell('الشيفت', employee.shiftName!,
            icon: Icons.schedule_rounded),
      if (employee.hireDate != null)
        _InfoCell('تاريخ التعيين', _dateLabel(employee.hireDate),
            icon: Icons.calendar_month_rounded),
      if (profileAsText(employee.employmentStatus) != null)
        _InfoCell('حالة العمل', _statusLabel(employee.employmentStatus),
            icon: Icons.verified_rounded),
      if (profileAsText(employee.phone) != null)
        _InfoCell('الهاتف', employee.phone!,
            icon: Icons.phone_rounded, ltr: true),
      if (profileAsText(employee.email) != null)
        _InfoCell('البريد الإلكتروني', employee.email!,
            icon: Icons.email_rounded, ltr: true),
      if (profileAsText(employee.nationalIdMasked) != null)
        _InfoCell('الرقم القومي', employee.nationalIdMasked!,
            icon: Icons.credit_card_rounded, ltr: true),
    ];

    return Column(
      children: <Widget>[
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const AppSectionHeader(
                title: 'ملخصي',
                icon: Icons.dashboard_customize_rounded,
              ),
              const SizedBox(height: AppSpacing.md),
              if (stats.isEmpty)
                Text(
                  'لا توجد أرقام ملخص متاحة بعد.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary(_isDark),
                  ),
                )
              else
                _buildInfoGrid(stats),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const AppSectionHeader(
                title: 'بياناتي الوظيفية',
                icon: Icons.badge_rounded,
              ),
              const SizedBox(height: AppSpacing.md),
              if (details.isEmpty)
                Text(
                  'لا توجد بيانات وظيفية متاحة بعد.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary(_isDark),
                  ),
                )
              else
                _buildInfoGrid(details),
              const SizedBox(height: AppSpacing.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.lock_rounded,
                    size: 16,
                    color: _isDark ? AppColors.gold : AppColors.goldDark,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'هذه بياناتك أنت فقط، والرقم القومي يظهر مقنّعًا. '
                      'لتصحيح أي بيان تواصل مع إدارة الموارد البشرية.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary(_isDark),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ───────────────────────────────────────────────────────────────
  // أقسام القوائم: كارت لكل صف يعرض كل بياناته منظمة
  // ───────────────────────────────────────────────────────────────

  Widget _buildRowsSection({
    required String title,
    required IconData icon,
    required List<Map<String, dynamic>> rows,
    required String emptyMessage,
    required List<String> titleKeys,
    required List<String> statusKeys,
    required List<_FieldSpec> fields,
    bool titleIsDate = false,
    bool titleIsPeriod = false,
    String? titleFallback,
  }) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppSectionHeader(
            title: title,
            icon: icon,
            trailing: _buildBadge('${rows.length}', AppColors.gold),
          ),
          const SizedBox(height: AppSpacing.md),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Column(
                children: <Widget>[
                  Icon(
                    icon,
                    size: 36,
                    color: _isDark ? AppColors.gold : AppColors.goldDark,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    emptyMessage,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary(_isDark),
                    ),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < rows.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: AppSpacing.md),
              _buildRowCard(
                rows[i],
                titleKeys: titleKeys,
                statusKeys: statusKeys,
                fields: fields,
                titleIsDate: titleIsDate,
                titleIsPeriod: titleIsPeriod,
                titleFallback: titleFallback ?? title,
              ),
            ],
        ],
      ),
    );
  }

  Widget _buildRowCard(
    Map<String, dynamic> row, {
    required List<String> titleKeys,
    required List<String> statusKeys,
    required List<_FieldSpec> fields,
    required bool titleIsDate,
    required bool titleIsPeriod,
    required String titleFallback,
  }) {
    final rawTitle = profilePick(row, titleKeys);
    final String title;
    if (rawTitle == null) {
      title = titleFallback;
    } else if (titleIsDate) {
      final date = profileAsDate(rawTitle);
      title = date == null ? rawTitle.toString() : _dateLabel(date);
    } else if (titleIsPeriod) {
      title = _periodLabel(rawTitle);
    } else {
      title = _statusLabel(profileAsText(rawTitle));
    }

    final rawStatus = profileAsText(profilePick(row, statusKeys));
    final statusText = _rowStatusText(row, rawStatus);

    final cells = <_InfoCell>[];
    final consumed = <String>{
      for (final key in titleKeys) _norm(key),
      for (final key in statusKeys) _norm(key),
    };
    for (final field in fields) {
      consumed.addAll(field.keys.map(_norm));
      final raw = profilePick(row, field.keys);
      if (raw == null) continue;
      // أصفار التأخير/الخروج المبكر لا تُعرض كبيان (نفس شاشة حضوري).
      if (field.kind == _FieldKind.minutes && (profileAsInt(raw) ?? 0) <= 0) {
        continue;
      }
      final value = _formatValue(raw, field.kind);
      if (value == null || value.isEmpty) continue;
      cells.add(
        _InfoCell(field.label, value, ltr: field.kind == _FieldKind.ltr),
      );
    }
    cells.addAll(_extraCells(row, consumed));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: _isDark
            ? Colors.white.withValues(alpha: 0.03)
            : AppPalette.slate50,
        borderRadius: AppRadius.all(AppRadius.lg),
        border: Border.all(color: AppColors.divider(_isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: AppColors.text(_isDark),
                  ),
                ),
              ),
              if (statusText != null) ...<Widget>[
                const SizedBox(width: AppSpacing.sm),
                _buildBadge(statusText, _statusColor(rawStatus ?? statusText)),
              ],
            ],
          ),
          if (cells.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _buildInfoGrid(cells),
          ],
        ],
      ),
    );
  }

  /// نص شارة الحالة: تعريفات الوحدة القائمة أولًا (حضور/راتب/سلفة)
  /// ثم الترجمة العامة، فلا تختلف التسمية عن بقية الشاشات.
  String? _rowStatusText(Map<String, dynamic> row, String? rawStatus) {
    if (rawStatus == null) return null;
    if (_tab == _ProfileTab.attendance) {
      return attendanceStatusLabel(rawStatus);
    }
    if (_tab == _ProfileTab.salary) {
      return payrollStatusLabel(
        payrollStatusKey(row),
        raw: rawStatus,
      );
    }
    if (_tab == _ProfileTab.advances) {
      return loanStatusLabel(rawStatus) == rawStatus
          ? _statusLabel(rawStatus)
          : loanStatusLabel(rawStatus);
    }
    return _statusLabel(rawStatus);
  }

  Widget _buildBadge(String label, Color color) {
    final ink = color == AppColors.gold && !_isDark
        ? AppColors.goldDark
        : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.12),
        borderRadius: AppRadius.all(AppRadius.pill),
        border: Border.all(color: ink.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: ink,
        ),
      ),
    );
  }

  Widget _buildInfoGrid(List<_InfoCell> cells) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final columns =
            constraints.maxWidth >= 640 ? 3 : (_largeFont ? 1 : 2);
        final cellWidth =
            (constraints.maxWidth - AppSpacing.sm * (columns - 1)) / columns;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final cell in cells)
              SizedBox(width: cellWidth, child: _buildInfoCell(cell)),
          ],
        );
      },
    );
  }

  Widget _buildInfoCell(_InfoCell cell) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: _isDark
            ? Colors.white.withValues(alpha: 0.03)
            : AppPalette.slate50,
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(color: AppColors.divider(_isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (cell.icon != null) ...<Widget>[
                Icon(
                  cell.icon,
                  size: 15,
                  color: _isDark ? AppColors.gold : AppColors.goldDark,
                ),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(
                  cell.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary(_isDark),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Directionality(
            textDirection: cell.ltr ? TextDirection.ltr : TextDirection.rtl,
            child: Text(
              cell.value,
              textAlign: cell.ltr ? TextAlign.right : TextAlign.start,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.text(_isDark),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────
  // حقول إضافية وصلت من الخادم ولم تكن في المواصفة: تُعرض منظمة
  // بدل إخفائها، عدا الحساس منها (قومي/كلمات سر/توكنات/صور).
  // ───────────────────────────────────────────────────────────────

  static String _norm(String key) =>
      key.toLowerCase().replaceAll(RegExp(r'[_\s-]'), '');

  static const Set<String> _hiddenKeys = {
    'employeeid',
    'employeename',
    'fullname',
    'userid',
    'username',
    'nationalid',
    'nationalidmasked',
    'maskednationalid',
    'password',
    'token',
    'accesstoken',
    'secret',
    'photourl',
    'photo',
    'imageurl',
    'avatar',
  };

  static const Map<String, String> _extraLabels = {
    'id': 'المرجع',
    'code': 'الكود',
    'branchname': 'الفرع',
    'department': 'القسم',
    'jobtitle': 'المسمى الوظيفي',
    'shiftname': 'الشيفت',
    'notes': 'ملاحظات',
    'note': 'ملاحظة',
    'description': 'الوصف',
    'reason': 'السبب',
    'amount': 'المبلغ',
    'createdat': 'تاريخ الإنشاء',
    'updatedat': 'آخر تحديث',
    'approvedat': 'تاريخ الاعتماد',
    'approvedby': 'اعتمده',
    'approvedbyname': 'اعتمده',
    'createdby': 'أنشأه',
    'createdbyname': 'أنشأه',
    'priority': 'الأولوية',
    'duedate': 'تاريخ الاستحقاق',
  };

  List<_InfoCell> _extraCells(
    Map<String, dynamic> row,
    Set<String> consumed,
  ) {
    final cells = <_InfoCell>[];
    row.forEach((key, value) {
      final norm = _norm(key);
      if (consumed.contains(norm) || _hiddenKeys.contains(norm)) return;
      if (value == null || value is Map || value is List) return;
      final text = profileAsText(value);
      if (text == null) return;

      final label = _extraLabels[norm] ?? _humanizeKey(key);
      final String formatted;
      if (value is bool) {
        formatted = value ? 'نعم' : 'لا';
      } else if (norm.contains('date') || norm.endsWith('at')) {
        final date = profileAsDate(value);
        formatted = date == null ? text : _dateTimeLabel(date);
      } else if (norm.contains('amount') ||
          norm.contains('salary') ||
          norm.contains('deduction') ||
          norm.contains('allowance') ||
          norm.contains('bonus') ||
          norm.contains('commission')) {
        formatted = _formatValue(value, _FieldKind.money) ?? text;
      } else if (norm.contains('minutes')) {
        formatted = _formatValue(value, _FieldKind.minutes) ?? text;
      } else if (norm.contains('hours')) {
        formatted = _formatValue(value, _FieldKind.hours) ?? text;
      } else if (norm.contains('status') || norm == 'priority') {
        formatted = _statusLabel(text);
      } else {
        formatted = text;
      }
      cells.add(_InfoCell(label, formatted));
    });
    return cells;
  }

  String _humanizeKey(String key) {
    final spaced = key
        .replaceAll('_', ' ')
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (match) => '${match.group(1)} ${match.group(2)}',
        )
        .trim();
    if (spaced.isEmpty) return key;
    return spaced[0].toUpperCase() + spaced.substring(1);
  }
}
