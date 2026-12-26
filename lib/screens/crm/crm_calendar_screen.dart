import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../core/network/api_client.dart';
import '../../services/app_colors.dart';
import '../../services/crm_reports_service.dart';
import '../../services/design_tokens.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'crm_common.dart';

/// تقويمي — مرآة /crm/my-calendar في الويب: مهام متابعة العملاء
/// والعملاء المحتملين في الشهر، بعدّاداتها ونسبة إنجازها،
/// وفلاتر الكل/عملاء/عملاء محتملون/اليوم. اختيار موظف آخر
/// لـ Admin ومدير المبيعات فقط كما في الويب.
class CrmCalendarScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const CrmCalendarScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<CrmCalendarScreen> createState() => _CrmCalendarScreenState();
}

class _CrmCalendarScreenState extends State<CrmCalendarScreen> {
  final CrmReportsService _service = CrmReportsService();

  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);
  String _filter = 'All';
  int? _employeeId;

  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _data = snapshot;
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getCalendar(
        month:
            '${_month.year.toString().padLeft(4, '0')}-${_month.month.toString().padLeft(2, '0')}',
        employeeId: _employeeId,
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
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _error = 'انتهت مهلة تحميل التقويم، جرّب إعادة المحاولة';
        _loading = false;
      });
    } on SocketException {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر الاتصال بالخادم لتحميل التقويم، تحقق من الإنترنت';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'تعذر تحميل التقويم';
        _loading = false;
      });
    }
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta, 1);
    });
    _load();
  }

  List<Map<String, dynamic>> get _filteredDays {
    final days = mList(_data?['days']);
    final today = mApiDate(DateTime.now());
    return [
      for (final day in days)
        if (_filter == 'All' ||
            (_filter == 'Today' && mStr(day['date']) == today) ||
            _filter == 'Client' ||
            _filter == 'Lead')
          {
            ...day,
            'events': mList(day['events']).where((event) {
              switch (_filter) {
                case 'Client':
                  return event['isLeadTask'] != true;
                case 'Lead':
                  return event['isLeadTask'] == true;
                case 'Today':
                  return mStr(day['date']) == today;
                default:
                  return true;
              }
            }).toList(),
          },
    ].where((day) => mList(day['events']).isNotEmpty).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final counters = mMap(_data?['counters']);
    final canPick = _data?['canPickEmployee'] == true;
    final employees = mList(_data?['employees']);
    return Scaffold(
      drawer: AppDrawer(
        userId: widget.userId,
        username: widget.username,
        currentRoute: 'crm/my-calendar',
      ),
      appBar: mAppBar(context, title: 'مهامي وجدولي اليومي', drawer: true),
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
                icon: Icons.calendar_month_rounded,
                title: DateFormat('MMMM yyyy', 'ar').format(_month),
                subtitle:
                    'مهام متابعة العملاء والعملاء المحتملين المستحقة في الشهر',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'الشهر السابق',
                      onPressed: () => _shiftMonth(-1),
                      icon: Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.classicText(true),
                      ),
                    ),
                    IconButton(
                      tooltip: 'الشهر التالي',
                      onPressed: () => _shiftMonth(1),
                      icon: Icon(
                        Icons.chevron_left_rounded,
                        color: AppColors.classicText(true),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: MStatTile(
                      label: 'عملاء',
                      count: mInt(counters['clientTasks']),
                      icon: Icons.person_rounded,
                      color: AppColors.classicGold(isDark),
                      selected: _filter == 'Client',
                      onTap: () => setState(
                        () => _filter = _filter == 'Client' ? 'All' : 'Client',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: MStatTile(
                      label: 'محتملون',
                      count: mInt(counters['leadTasks']),
                      icon: Icons.campaign_rounded,
                      color: AppColors.classicInfo(isDark),
                      selected: _filter == 'Lead',
                      onTap: () => setState(
                        () => _filter = _filter == 'Lead' ? 'All' : 'Lead',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: MStatTile(
                      label: 'اليوم',
                      count: mInt(counters['todayTasks']),
                      icon: Icons.today_rounded,
                      color: AppColors.classicWarning(isDark),
                      selected: _filter == 'Today',
                      onTap: () => setState(
                        () => _filter = _filter == 'Today' ? 'All' : 'Today',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: MStatTile(
                      label: 'إنجاز الشهر',
                      count: mInt(counters['progressPercent']),
                      icon: Icons.verified_rounded,
                      color: AppColors.classicSuccess(isDark),
                      selected: false,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'المكتملة ${mInt(counters['completedMonthTasks'])} من '
                '${mInt(counters['totalMonthTasks'])} مهمة في الشهر '
                '(${mInt(counters['progressPercent'])}٪)',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 12,
                ),
              ),
              if (canPick) ...[
                const SizedBox(height: 12),
                MDropdown(
                  label: 'الموظف',
                  value: _employeeId == null
                      ? 'كل الموظفين'
                      : mStr(
                          employees.firstWhere(
                            (e) => mInt(e['id']) == _employeeId,
                            orElse: () => const {},
                          )['name'],
                          'كل الموظفين',
                        ),
                  options: [
                    'كل الموظفين',
                    for (final e in employees) mStr(e['name']),
                  ],
                  hint: 'كل الموظفين',
                  onChanged: (value) {
                    setState(() {
                      if (value == null || value == 'كل الموظفين') {
                        _employeeId = null;
                      } else {
                        final match = employees.firstWhere(
                          (e) => mStr(e['name']) == value,
                          orElse: () => const {},
                        );
                        _employeeId = mInt(match['id']) > 0
                            ? mInt(match['id'])
                            : null;
                      }
                    });
                    _load();
                  },
                ),
              ],
              const SizedBox(height: 16),
              if (_filteredDays.isEmpty)
                const AppEmpty(
                  message: 'لا توجد مهام مستحقة في هذا الشهر',
                  icon: Icons.calendar_month_rounded,
                )
              else
                for (final day in _filteredDays) ...[
                  AppSectionHeader(
                    title: _dayTitle(mStr(day['date'])),
                    icon: Icons.event_rounded,
                  ),
                  const SizedBox(height: 8),
                  for (final event in mList(day['events']))
                    _eventTile(context, event),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        ),
      ),
    );
  }

  String _dayTitle(String date) {
    final parsed = DateTime.tryParse(date);
    if (parsed == null) return date;
    final today = DateTime.now();
    final isToday =
        parsed.year == today.year &&
        parsed.month == today.month &&
        parsed.day == today.day;
    final label = DateFormat('EEEE d MMMM', 'ar').format(parsed);
    return isToday ? 'اليوم — $label' : label;
  }

  Widget _eventTile(BuildContext context, Map<String, dynamic> event) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final isLead = event['isLeadTask'] == true;
    final accent = isLead
        ? AppColors.classicInfo(isDark)
        : AppColors.classicGold(isDark);
    final time = mStr(event['time']);
    final cells = <(String, String, bool)>[
      if (time.isNotEmpty)
        ('الوقت', time.length >= 5 ? time.substring(0, 5) : time, true),
      if (mStr(event['assignedToName']).isNotEmpty)
        ('المسؤول', mStr(event['assignedToName']), false),
      if (mStr(event['phone']).isNotEmpty)
        ('الهاتف', mStr(event['phone']), true),
      if (mStr(event['priority']).isNotEmpty)
        ('الأولوية', _priorityLabel(mStr(event['priority'])), false),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          PositionedDirectional(
            start: 0,
            top: 0,
            bottom: 0,
            child: Container(width: 4, color: accent),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 13, 14, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: AppColors.classicInner(isDark),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(
                        isLead ? Icons.campaign_rounded : Icons.person_rounded,
                        color: accent,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            mStr(
                              event['title'],
                              isLead ? 'متابعة عميل محتمل' : 'متابعة عميل',
                            ),
                            style: textTheme.titleSmall?.copyWith(
                              color: AppColors.classicText(isDark),
                              fontWeight: FontWeight.w800,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            mStr(
                              event['subtitle'],
                              mStr(event['clientName'], '—'),
                            ),
                            style: textTheme.bodySmall?.copyWith(
                              color: AppColors.classicText2(isDark),
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusBadge(
                      label: isLead ? 'عميل محتمل' : 'عميل',
                      color: accent,
                      small: true,
                    ),
                  ],
                ),
                if (cells.isNotEmpty) ...[
                  const SizedBox(height: 11),
                  Divider(height: 1, color: AppColors.classicBorder(isDark)),
                  const SizedBox(height: 10),
                  _infoGrid(context, cells),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// شبكة معلومات بعمودين: كل خلية عنوان صغير وقيمة، والفارغ مخفي.
  Widget _infoGrid(BuildContext context, List<(String, String, bool)> cells) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 2) {
      final pair = cells.skip(i).take(2).toList();
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = 0; j < 2; j++) ...[
              if (j > 0) const SizedBox(width: 14),
              Expanded(
                child: j < pair.length
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pair[j].$1,
                            style: textTheme.labelSmall?.copyWith(
                              color: AppColors.classicText2(isDark),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            pair[j].$2,
                            textDirection: pair[j].$3
                                ? TextDirection.ltr
                                : null,
                            style: textTheme.bodyMedium?.copyWith(
                              color: AppColors.classicText(isDark),
                              fontWeight: FontWeight.w700,
                              height: 1.35,
                            ),
                          ),
                        ],
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
      if (i + 2 < cells.length) rows.add(const SizedBox(height: 9));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }

  String _priorityLabel(String priority) {
    switch (priority.toLowerCase()) {
      case 'high':
        return 'عالية';
      case 'low':
        return 'منخفضة';
      case 'normal':
      case 'medium':
        return 'متوسطة';
      default:
        return priority;
    }
  }
}
