import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../services/app_colors.dart';
import '../../services/crm_reports_service.dart';
import '../../services/design_tokens.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'crm_common.dart';

/// سجل التواصلات العام — مرآة /crm/interactions في الويب: مؤشرات
/// قابلة للنقر (الكل/اليوم/الأسبوع/تغيير مرحلة/بدون متابعة)،
/// وبحث موحّد الحروف العربية، وفلاتر موظف ومصدر وحالة ومرحلة
/// وفترة، وتصفح صفحات. التواصلات المستقبلية موسومة في آخر
/// الترتيب كما في الويب.
class CrmInteractionLogScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const CrmInteractionLogScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<CrmInteractionLogScreen> createState() =>
      _CrmInteractionLogScreenState();
}

class _CrmInteractionLogScreenState extends State<CrmInteractionLogScreen> {
  final CrmReportsService _service = CrmReportsService();
  final TextEditingController _search = TextEditingController();

  Map<String, dynamic>? _data;
  Map<String, dynamic> _options = {};
  bool _loading = true;
  String? _error;

  String _kpiFilter = 'all';
  int? _employeeId;
  int? _sourceId;
  int? _statusId;
  DateTime? _dateFrom;
  DateTime? _dateTo;
  int _page = 1;
  static const int _pageSize = 25;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _data = snapshot;
      _options = mMap(snapshot['options']);
      _loading = false;
    } else {
      _loadOptions();
      _load();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    try {
      final data = await _service.getInteractionOptions();
      if (!mounted) return;
      setState(() => _options = mMap(data['options']));
    } catch (_) {
      // قوائم الفلاتر اختيارية العرض؛ فشلها لا يخفي السجل نفسه
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime? from = _dateFrom;
    DateTime? to = _dateTo;
    if (_kpiFilter == 'today') {
      from = today;
      to = today;
    } else if (_kpiFilter == 'week') {
      from = today.subtract(const Duration(days: 7));
      to = today;
    }
    try {
      final data = await _service.getInteractionLog(
        search: _search.text.trim().isEmpty ? null : _search.text.trim(),
        employeeId: _employeeId,
        sourceId: _sourceId,
        statusId: _statusId,
        dateFrom: from == null ? null : mApiDate(from),
        dateTo: to == null ? null : mApiDate(to),
        stageChangesOnly: _kpiFilter == 'stagechange',
        noFollowUpOnly: _kpiFilter == 'nofollowup',
        page: _page,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل سجل التواصلات';
        _loading = false;
      });
    }
  }

  void _applyKpi(String filter) {
    setState(() {
      _kpiFilter = filter;
      _page = 1;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final stats = mMap(_data?['stats']);
    final items = mList(_data?['items']);
    final total = mInt(_data?['totalCount']);
    final pages = total == 0 ? 1 : (total / _pageSize).ceil();
    return Scaffold(
      drawer: AppDrawer(
        userId: widget.userId,
        username: widget.username,
        currentRoute: 'frmInteractionsLog',
      ),
      appBar: mAppBar(context, title: 'سجل التواصلات', drawer: true),
      backgroundColor: AppColors.classicBg(isDark),
      body: crmStateBody(
        loading: _loading,
        error: _error,
        onRetry: _load,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              mAnchor(
                context,
                icon: Icons.forum_rounded,
                title: 'سجل التواصلات',
                subtitle:
                    'كل تواصلات العملاء: ${mInt(stats['totalInteractions'])} تواصل '
                    'مع ${mInt(stats['uniqueClients'])} عميل',
              ),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _kpiTile(context, 'all', 'الكل',
                        mInt(stats['totalInteractions']), Icons.forum_rounded),
                    _kpiTile(context, 'today', 'اليوم',
                        mInt(stats['todayCount']), Icons.today_rounded),
                    _kpiTile(context, 'week', 'الأسبوع',
                        mInt(stats['weekCount']),
                        Icons.calendar_view_week_rounded),
                    _kpiTile(context, 'stagechange', 'تغيير مرحلة',
                        mInt(stats['stageChanges']), Icons.swap_horiz_rounded),
                    _kpiTile(context, 'nofollowup', 'بدون متابعة',
                        mInt(stats['noFollowUp']),
                        Icons.event_busy_rounded),
                  ],
                ),
              ),
              if (mInt(stats['futureCount']) > 0) ...[
                const SizedBox(height: 8),
                Text(
                  'تنبيه: ${mInt(stats['futureCount'])} تواصل مؤرخ في المستقبل '
                  'ويظهر موسومًا في آخر الترتيب لمراجعته وتصحيحه',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.classicWarning(isDark),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
              const SizedBox(height: 14),
              MSearchBar(
                controller: _search,
                hint: 'ابحث بالاسم أو الهاتف أو محتوى التواصل',
                onSearch: () {
                  _page = 1;
                  _load();
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _optionsDropdown(
                      label: 'الموظف',
                      options: mList(_options['employees']),
                      value: _employeeId,
                      onChanged: (id) {
                        setState(() {
                          _employeeId = id;
                          _page = 1;
                        });
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _optionsDropdown(
                      label: 'المصدر',
                      options: mList(_options['sources']),
                      value: _sourceId,
                      onChanged: (id) {
                        setState(() {
                          _sourceId = id;
                          _page = 1;
                        });
                        _load();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _optionsDropdown(
                      label: 'حالة التواصل',
                      options: mList(_options['statuses']),
                      value: _statusId,
                      onChanged: (id) {
                        setState(() {
                          _statusId = id;
                          _page = 1;
                        });
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: MDateField(
                      label: 'من تاريخ',
                      value: _dateFrom,
                      hint: 'البداية',
                      clearable: true,
                      onChanged: (value) {
                        setState(() {
                          _dateFrom = value;
                          _kpiFilter = 'all';
                          _page = 1;
                        });
                        _load();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (items.isEmpty)
                const AppEmpty(
                  message: 'لا توجد تواصلات مطابقة',
                  icon: Icons.forum_rounded,
                )
              else
                for (final item in items) _interactionTile(context, item),
              if (pages > 1) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'الصفحة السابقة',
                      onPressed: _page > 1
                          ? () {
                              setState(() => _page--);
                              _load();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                    Text(
                      'صفحة $_page من $pages',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.classicText(isDark),
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    IconButton(
                      tooltip: 'الصفحة التالية',
                      onPressed: _page < pages
                          ? () {
                              setState(() => _page++);
                              _load();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _kpiTile(
    BuildContext context,
    String filter,
    String label,
    int count,
    IconData icon,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: SizedBox(
        width: 104,
        child: MStatTile(
          label: label,
          count: count,
          icon: icon,
          color: AppColors.classicGold(isDark),
          selected: _kpiFilter == filter,
          onTap: () => _applyKpi(filter),
        ),
      ),
    );
  }

  Widget _optionsDropdown({
    required String label,
    required List<Map<String, dynamic>> options,
    required int? value,
    required ValueChanged<int?> onChanged,
  }) {
    final names = ['الكل', for (final o in options) mStr(o['name'])];
    final selected = value == null
        ? 'الكل'
        : mStr(
            options.firstWhere(
              (o) => mInt(o['id']) == value,
              orElse: () => const {},
            )['name'],
            'الكل',
          );
    return MDropdown(
      label: label,
      value: selected,
      options: names,
      hint: 'الكل',
      onChanged: (name) {
        if (name == null || name == 'الكل') {
          onChanged(null);
          return;
        }
        final match = options.firstWhere(
          (o) => mStr(o['name']) == name,
          orElse: () => const {},
        );
        onChanged(mInt(match['id']) > 0 ? mInt(match['id']) : null);
      },
    );
  }

  Widget _interactionTile(BuildContext context, Map<String, dynamic> item) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final stageBefore = mStr(item['stageBeforeNameAr'] ?? item['stageBeforeName']);
    final stageAfter = mStr(item['stageAfterNameAr'] ?? item['stageAfterName']);
    final stageChanged = stageBefore.isNotEmpty &&
        stageAfter.isNotEmpty &&
        stageBefore != stageAfter;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  mStr(item['clientName'], '—'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
              if (item['isFuture'] == true)
                StatusBadge(
                  label: 'مؤرخ في المستقبل',
                  color: AppColors.classicWarning(isDark),
                  icon: Icons.schedule_rounded,
                  small: true,
                ),
              const SizedBox(width: 6),
              Text(
                mDateTimeText(item['interactionDate']),
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 11,
                ),
              ),
            ],
          ),
          if (mStr(item['summary']).isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              mStr(item['summary']),
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText(isDark),
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
          ],
          if (mStr(item['notes']).isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              mStr(item['notes']),
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.classicText2(isDark),
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ],
          const SizedBox(height: 7),
          Wrap(
            spacing: 8,
            runSpacing: 5,
            children: [
              if (mStr(item['statusNameAr'] ?? item['statusName']).isNotEmpty)
                StatusBadge(
                  label: mStr(item['statusNameAr'] ?? item['statusName']),
                  color: AppColors.classicGold(isDark),
                  small: true,
                ),
              if (stageChanged)
                StatusBadge(
                  label: '$stageBefore ← $stageAfter',
                  color: crmHexColor(item['stageAfterColor']) ??
                      AppColors.classicInfo(isDark),
                  icon: Icons.swap_horiz_rounded,
                  small: true,
                )
              else if (stageAfter.isNotEmpty)
                StatusBadge(
                  label: stageAfter,
                  color: crmHexColor(item['stageAfterColor']) ??
                      AppColors.classicInfo(isDark),
                  small: true,
                ),
              if (mStr(item['sourceName']).isNotEmpty)
                Text(
                  mStr(item['sourceName']),
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 11.5,
                  ),
                ),
              if (mStr(item['employeeName']).isNotEmpty)
                Text(
                  mStr(item['employeeName']),
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 11.5,
                  ),
                ),
              if (item['nextFollowUpDate'] != null)
                Text(
                  'المتابعة القادمة: ${mDate(item['nextFollowUpDate'])}',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicWarning(isDark),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                )
              else
                Text(
                  'بدون متابعة قادمة',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 11.5,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
