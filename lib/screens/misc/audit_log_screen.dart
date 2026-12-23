import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/misc_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'misc_common.dart';

/// عارض سجل التدقيق — مرآة لوحة/تفاصيل التدقيق في بلازور.
/// التطهير Purge غير موجود في الموبايل عمدًا.
class AuditLogScreen extends StatefulWidget {
  final int userId;
  final String username;

  const AuditLogScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  final MiscService _service = MiscService.instance;
  final PermissionService _permissions = PermissionService();
  final TextEditingController _search = TextEditingController();

  bool _loading = true;
  String? _error;
  bool _loadingMore = false;
  bool _exporting = false;

  Map<String, dynamic> _dashboard = {};
  Map<String, dynamic> _lookups = {};
  List<Map<String, dynamic>> _logs = [];
  int _totalCount = 0;
  int _page = 1;
  static const int _pageSize = 30;

  String? _tableName;
  String? _actionType;
  String? _userName;
  DateTime? _dateFrom;
  DateTime? _dateTo;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _canExport => _permissions.canExportAudit;
  bool get _hasMore => _logs.length < _totalCount;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Map<String, String> _query() {
    return {
      if (_tableName != null && _tableName!.isNotEmpty)
        'tableName': _tableName!,
      if (_actionType != null && _actionType!.isNotEmpty)
        'actionType': _actionType!,
      if (_userName != null && _userName!.isNotEmpty)
        'userName': _userName!,
      if (_search.text.trim().isNotEmpty)
        'searchText': _search.text.trim(),
      if (_dateFrom != null) 'dateFrom': xApiDate(_dateFrom!),
      if (_dateTo != null) 'dateTo': xApiDate(_dateTo!),
    };
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
    });
    try {
      final results = await Future.wait([
        _service.auditDashboard(),
        _service.auditLookups(),
        _service.auditLogs(
          {..._query(), 'page': '1', 'pageSize': '$_pageSize'},
        ),
      ]);
      if (!mounted) return;
      final pageData = results[2] as Map<String, dynamic>;
      setState(() {
        _dashboard = results[0] as Map<String, dynamic>;
        _lookups = results[1] as Map<String, dynamic>;
        _logs = xList(pageData['items']);
        _totalCount = xInt(pageData['totalCount']);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final pageData = await _service.auditLogs(
        {..._query(), 'page': '$nextPage', 'pageSize': '$_pageSize'},
      );
      if (!mounted) return;
      setState(() {
        _page = nextPage;
        _logs = [..._logs, ...xList(pageData['items'])];
        _totalCount = xInt(pageData['totalCount']);
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      xSnack(context, e.toString(), error: true);
    }
  }

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final bytes = await _service.getCsvBytes(
        '/api/audit/export',
        query: _query(),
      );
      if (!mounted) return;
      final now = DateTime.now();
      String two(int value) => value.toString().padLeft(2, '0');
      await xShareCsv(
        context,
        bytes: bytes,
        fileName:
            'audit_${now.year}${two(now.month)}${two(now.day)}'
            '_${two(now.hour)}${two(now.minute)}${two(now.second)}.csv',
        text: 'تصدير سجل التدقيق',
      );
    } catch (e) {
      if (mounted) xSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Color _actionColor(String action) {
    final isDark = _isDark;
    final normalized = action.toLowerCase();
    if (normalized.contains('insert') || normalized.contains('add')) {
      return AppColors.classicSuccess(isDark);
    }
    if (normalized.contains('delete') || normalized.contains('remove')) {
      return AppColors.classicError(isDark);
    }
    if (normalized.contains('update') || normalized.contains('edit')) {
      return AppColors.classicWarning(isDark);
    }
    return AppColors.classicInfo(isDark);
  }

  String _actionText(String action) {
    final normalized = action.toLowerCase();
    if (normalized.contains('insert') || normalized.contains('add')) {
      return 'إضافة';
    }
    if (normalized.contains('delete') || normalized.contains('remove')) {
      return 'حذف';
    }
    if (normalized.contains('update') || normalized.contains('edit')) {
      return 'تعديل';
    }
    return action.isEmpty ? 'عملية' : action;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.auditViewer),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: xAppBar(
        context,
        title: 'سجل التدقيق',
        drawer: true,
        actions: [
          if (_canExport)
            IconButton(
              icon: _exporting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.gold,
                      ),
                    )
                  : const Icon(Icons.file_download_rounded),
              tooltip: 'تصدير CSV',
              onPressed: _exporting ? null : _export,
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _load,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.classicGold(isDark),
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            xAnchor(
              icon: Icons.fact_check_rounded,
              title: 'متابعة النظام',
              subtitle: _loading
                  ? 'جارٍ تحميل سجل التدقيق…'
                  : '${xInt(_dashboard['TodayLogs'])} عملية اليوم — '
                      '${xInt(_dashboard['TotalLogs'])} عملية إجمالًا',
            ),
            const SizedBox(height: 12),
            if (!_loading && _error == null) ...[
              _stats(isDark),
              const SizedBox(height: 12),
              _activityCard(isDark),
              const SizedBox(height: 12),
              _topCard(isDark),
              const SizedBox(height: 12),
            ],
            _filtersCard(isDark),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل سجل التدقيق…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else ...[
              Text(
                'النتائج: $_totalCount عملية'
                '${_hasMore ? ' — المعروض ${_logs.length}' : ''}',
                style: xStyle(
                  size: 13,
                  weight: FontWeight.w800,
                  color: AppColors.classicText(isDark),
                ),
              ),
              const SizedBox(height: 10),
              if (_logs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: AppEmpty(
                    message: 'لا توجد عمليات مطابقة',
                    hint: 'جرّب توسيع الفترة أو تغيير الفلاتر',
                    icon: Icons.fact_check_rounded,
                    onRefresh: _load,
                  ),
                )
              else ...[
                for (final log in _logs) ...[
                  _logCard(log, isDark),
                  const SizedBox(height: 10),
                ],
                if (_hasMore)
                  XActionButton(
                    label: _loadingMore
                        ? 'جارٍ تحميل المزيد…'
                        : 'تحميل المزيد',
                    icon: Icons.expand_more_rounded,
                    color: AppColors.classicGold(isDark),
                    busy: _loadingMore,
                    onTap: _loadMore,
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _stats(bool isDark) {
    final tiles = <(String, String, IconData, Color)>[
      (
        'اليوم',
        '${xInt(_dashboard['TodayLogs'])}',
        Icons.today_rounded,
        AppColors.classicGold(isDark),
      ),
      (
        'آخر 7 أيام',
        '${xInt(_dashboard['Last7DaysLogs'])}',
        Icons.date_range_rounded,
        AppColors.classicInfo(isDark),
      ),
      (
        'آخر 30 يومًا',
        '${xInt(_dashboard['Last30DaysLogs'])}',
        Icons.calendar_month_rounded,
        AppColors.classicInfo(isDark),
      ),
      (
        'إضافة / تعديل / حذف',
        '${xInt(_dashboard['InsertCount'])} / '
            '${xInt(_dashboard['UpdateCount'])} / '
            '${xInt(_dashboard['DeleteCount'])}',
        Icons.swap_vert_rounded,
        AppColors.classicWarning(isDark),
      ),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 2.35,
      children: [
        for (final tile in tiles)
          XStatTile(
            label: tile.$1,
            value: tile.$2,
            icon: tile.$3,
            color: tile.$4,
          ),
      ],
    );
  }

  Widget _activityCard(bool isDark) {
    final days = xList(_dashboard['DailyActivity']);
    if (days.isEmpty) return const SizedBox.shrink();
    final maxTotal = days
        .map((d) => xInt(d['Total']))
        .fold<int>(1, (a, b) => a > b ? a : b);
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          xSectionTitle(
            context,
            title: 'نشاط آخر 14 يومًا',
            icon: Icons.bar_chart_rounded,
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 92,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final day in days)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          '${xInt(day['Total'])}',
                          style: xStyle(
                            size: 9.5,
                            weight: FontWeight.w700,
                            color: AppColors.classicText2(isDark),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          height:
                              8 + 44 * (xInt(day['Total']) / maxTotal),
                          decoration: BoxDecoration(
                            color: AppColors.classicGold(isDark),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          xStr(day['Label']),
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: xStyle(
                            size: 9,
                            color: AppColors.classicHint(isDark),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _topCard(bool isDark) {
    final users = xList(_dashboard['TopUsers']);
    final tables = xList(_dashboard['TopTables']);
    if (users.isEmpty && tables.isEmpty) return const SizedBox.shrink();
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          xSectionTitle(
            context,
            title: 'الأكثر نشاطًا',
            icon: Icons.leaderboard_rounded,
          ),
          const SizedBox(height: 8),
          for (final user in users.take(5))
            xInfoLine(
              context,
              icon: Icons.person_rounded,
              label: xStr(user['UserName'], 'مستخدم'),
              value: '${xInt(user['Count'])} عملية',
            ),
          if (tables.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final table in tables.take(8))
                  StatusBadge(
                    label:
                        '${xStr(table['TableName'])} (${xInt(table['Count'])})',
                    color: AppColors.classicInfo(isDark),
                    small: true,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _filtersCard(bool isDark) {
    List<(String, String)> options(String key) {
      final raw = _lookups[key];
      if (raw is! List) return const [];
      return [
        for (final value in raw)
          if (xStr(value).isNotEmpty) (xStr(value), xStr(value)),
      ];
    }

    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          xSectionTitle(
            context,
            title: 'فلاتر السجل',
            icon: Icons.filter_alt_rounded,
          ),
          const SizedBox(height: 12),
          AppSearchField(
            controller: _search,
            hint: 'ابحث في المعرّف أو البيانات أو اسم المستخدم',
            onSubmitted: (_) => _load(),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: XDropdown(
                  label: 'الجدول',
                  value: _tableName,
                  hint: 'كل الجداول',
                  options: options('Tables'),
                  onChanged: (value) =>
                      setState(() => _tableName = value),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: XDropdown(
                  label: 'العملية',
                  value: _actionType,
                  hint: 'كل العمليات',
                  options: options('Actions'),
                  onChanged: (value) =>
                      setState(() => _actionType = value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          XDropdown(
            label: 'المستخدم',
            value: _userName,
            hint: 'كل المستخدمين',
            options: options('UserNames'),
            onChanged: (value) => setState(() => _userName = value),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: XDateField(
                  label: 'من تاريخ',
                  value: _dateFrom,
                  clearable: true,
                  onChanged: (value) =>
                      setState(() => _dateFrom = value),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: XDateField(
                  label: 'إلى تاريخ',
                  value: _dateTo,
                  clearable: true,
                  onChanged: (value) => setState(() => _dateTo = value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: GoldButton(
                  label: 'تطبيق الفلاتر',
                  icon: Icons.search_rounded,
                  onPressed: _load,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: XActionButton(
                  label: 'مسح الفلاتر',
                  icon: Icons.clear_rounded,
                  color: AppColors.classicText2(isDark),
                  onTap: () {
                    setState(() {
                      _search.clear();
                      _tableName = null;
                      _actionType = null;
                      _userName = null;
                      _dateFrom = null;
                      _dateTo = null;
                    });
                    _load();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _logCard(Map<String, dynamic> log, bool isDark) {
    final action = xStr(log['ActionType']);
    return xCard(
      context,
      onTap: () => _openDetail(xInt(log['AuditId'])),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  xStr(log['TableName'], 'جدول'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: xStyle(
                    size: 14.5,
                    weight: FontWeight.w800,
                    color: AppColors.classicText(isDark),
                  ),
                ),
              ),
              StatusBadge(
                label: _actionText(action),
                color: _actionColor(action),
                small: true,
              ),
            ],
          ),
          const SizedBox(height: 6),
          xInfoLine(
            context,
            icon: Icons.schedule_rounded,
            label: 'التاريخ',
            value: xDateTimeText(log['ActionDate']),
          ),
          xInfoLine(
            context,
            icon: Icons.person_rounded,
            label: 'المستخدم',
            value: xStr(log['LoginName'], '—'),
          ),
          if (xStr(log['PrimaryKeyValue']).isNotEmpty)
            xInfoLine(
              context,
              icon: Icons.key_rounded,
              label: 'المعرّف',
              value: xStr(log['PrimaryKeyValue']),
            ),
          if (xStr(log['HostName']).isNotEmpty ||
              xStr(log['AppName']).isNotEmpty)
            xInfoLine(
              context,
              icon: Icons.devices_rounded,
              label: 'الجهاز / التطبيق',
              value:
                  '${xStr(log['HostName'])} ${xStr(log['AppName'])}'.trim(),
            ),
        ],
      ),
    );
  }

  Future<void> _openDetail(int id) async {
    if (id <= 0) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _AuditDetailScreen(auditId: id),
      ),
    );
  }
}

/// تفاصيل عملية تدقيق مع البيانات قبل التعديل وبعده.
class _AuditDetailScreen extends StatefulWidget {
  final int auditId;

  const _AuditDetailScreen({required this.auditId});

  @override
  State<_AuditDetailScreen> createState() => _AuditDetailScreenState();
}

class _AuditDetailScreenState extends State<_AuditDetailScreen> {
  final MiscService _service = MiscService.instance;
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _log = {};

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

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
      final data = await _service.auditLog(widget.auditId);
      if (!mounted) return;
      setState(() {
        _log = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final log = _log;
    final oldData = tryDecodeJson(log['OldData']);
    final newData = tryDecodeJson(log['NewData']);
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: xAppBar(context, title: 'تفاصيل العملية #${widget.auditId}'),
      body: RefreshIndicator(
        color: AppColors.classicGold(isDark),
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل التفاصيل…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else ...[
              xAnchor(
                icon: Icons.fact_check_rounded,
                title: xStr(log['TableName'], 'عملية تدقيق'),
                subtitle:
                    '${xStr(log['ActionType'])} — ${xDateTimeText(log['ActionDate'])}',
              ),
              const SizedBox(height: 12),
              xCard(
                context,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    xSectionTitle(
                      context,
                      title: 'بيانات العملية',
                      icon: Icons.info_rounded,
                    ),
                    const SizedBox(height: 8),
                    xInfoLine(
                      context,
                      icon: Icons.person_rounded,
                      label: 'المستخدم',
                      value: xStr(log['LoginName'], '—'),
                    ),
                    if (xStr(log['PrimaryKeyValue']).isNotEmpty)
                      xInfoLine(
                        context,
                        icon: Icons.key_rounded,
                        label: 'المعرّف',
                        value: xStr(log['PrimaryKeyValue']),
                      ),
                    if (xStr(log['AppName']).isNotEmpty)
                      xInfoLine(
                        context,
                        icon: Icons.apps_rounded,
                        label: 'التطبيق',
                        value: xStr(log['AppName']),
                      ),
                    if (xStr(log['HostName']).isNotEmpty)
                      xInfoLine(
                        context,
                        icon: Icons.devices_rounded,
                        label: 'الجهاز',
                        value: xStr(log['HostName']),
                      ),
                    if (xStr(log['AccessUserName']).isNotEmpty)
                      xInfoLine(
                        context,
                        icon: Icons.badge_rounded,
                        label: 'مستخدم الوصول',
                        value: xStr(log['AccessUserName']),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _dataCard(
                title: 'البيانات قبل التعديل',
                icon: Icons.history_rounded,
                data: oldData,
                raw: log['OldData'],
                compareWith: newData,
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              _dataCard(
                title: 'البيانات بعد التعديل',
                icon: Icons.update_rounded,
                data: newData,
                raw: log['NewData'],
                compareWith: oldData,
                isDark: isDark,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dataCard({
    required String title,
    required IconData icon,
    required Map<String, dynamic>? data,
    required dynamic raw,
    required Map<String, dynamic>? compareWith,
    required bool isDark,
  }) {
    return xCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          xSectionTitle(context, title: title, icon: icon),
          const SizedBox(height: 8),
          if (data == null || data.isEmpty)
            Text(
              xStr(raw).isEmpty
                  ? 'لا توجد بيانات مسجلة في هذا الجانب.'
                  : xStr(raw),
              style: xStyle(
                size: 12.5,
                color: AppColors.classicText2(isDark),
                height: 1.6,
              ),
            )
          else
            for (final entry in data.entries)
              _fieldRow(entry.key, entry.value, compareWith, isDark),
        ],
      ),
    );
  }

  Widget _fieldRow(
    String key,
    dynamic value,
    Map<String, dynamic>? compareWith,
    bool isDark,
  ) {
    final changed = compareWith != null &&
        compareWith.containsKey(key) &&
        '${compareWith[key]}' != '$value';
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: changed
            ? AppColors.classicWarning(isDark).withValues(alpha: 0.12)
            : AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: changed
              ? AppColors.classicWarning(isDark).withValues(alpha: 0.45)
              : AppColors.classicBorder(isDark),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              key,
              style: xStyle(
                size: 12,
                weight: FontWeight.w800,
                color: AppColors.classicText2(isDark),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              value == null ? '—' : '$value',
              style: xStyle(
                size: 12.5,
                weight: changed ? FontWeight.w800 : FontWeight.w500,
                color: AppColors.classicText(isDark),
                height: 1.5,
              ),
            ),
          ),
          if (changed)
            Icon(
              Icons.change_circle_rounded,
              size: 16,
              color: AppColors.classicWarning(isDark),
            ),
        ],
      ),
    );
  }
}
