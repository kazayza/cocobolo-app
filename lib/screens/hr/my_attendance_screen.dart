import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/hr_parity_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'hr_common.dart';

/// «حضوري» — سجلات شهر الموظف المرتبط بالحساب وإحصاءاته،
/// بمرآة صفحة الويب. الهوية من التوكن على الخادم فقط.
class MyAttendanceScreen extends StatefulWidget {
  final int userId;
  final String username;
  final Map<String, dynamic>? previewData;

  const MyAttendanceScreen({
    super.key,
    required this.userId,
    required this.username,
    this.previewData,
  });

  @override
  State<MyAttendanceScreen> createState() => _MyAttendanceScreenState();
}

class _MyAttendanceScreenState extends State<MyAttendanceScreen> {
  final HrParityService _service = HrParityService();
  String _month = hrMonthKey(DateTime.now());
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  bool get _isDark => hrIsDark();

  @override
  void initState() {
    super.initState();
    if (widget.previewData != null) {
      _data = widget.previewData;
      _month = hrStr(_data!['month'], _month);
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
      final data = await _service.getMyAttendance(_month);
      if (!mounted) return;
      setState(() {
        _data = data;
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

  String _time(dynamic value) {
    final text = hrStr(value);
    if (text.isEmpty) return '—';
    return text.length >= 5 ? text.substring(0, 5) : text;
  }

  String _dateLabel(dynamic value) {
    final date = DateTime.tryParse(hrStr(value));
    if (date == null) return hrStr(value, '—');
    return DateFormat('EEEE yyyy/MM/dd', 'ar').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final data = _data ?? const <String, dynamic>{};
    final employee = data['employee'] is Map
        ? Map<String, dynamic>.from(data['employee'] as Map)
        : <String, dynamic>{};
    final stats = data['statistics'] is Map
        ? Map<String, dynamic>.from(data['statistics'] as Map)
        : <String, dynamic>{};
    final rows = hrRows(data['rows']);
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.myAttendance),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: hrAppBar(
        context,
        title: 'حضوري',
        route: FormNames.myAttendance,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const AppLoading()
          : _error != null
              ? AppError(message: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.page,
                      AppSpacing.lg,
                      AppSpacing.page,
                      AppSpacing.xxl,
                    ),
                    children: [
                      hrAnchor(
                        isDark,
                        title: hrStr(employee['FullName'], 'حضوري'),
                        subtitle: [
                          hrStr(employee['Department']),
                          hrMonthLabel(_month),
                        ].where((s) => s.isNotEmpty).join(' • '),
                        icon: Icons.fact_check_rounded,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      hrCard(
                        isDark,
                        child: hrMonthPicker(
                          isDark,
                          month: _month,
                          onChanged: (month) {
                            setState(() => _month = month);
                            _load();
                          },
                        ),
                      ),
                      if (hrStr(data['message']).isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.lg),
                        hrNotice(
                          isDark,
                          warning: true,
                          text: hrStr(data['message']),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        childAspectRatio: 2.35,
                        mainAxisSpacing: AppSpacing.sm,
                        crossAxisSpacing: AppSpacing.sm,
                        children: [
                          hrStatTile(isDark,
                              label: 'أيام الحضور',
                              value: '${hrInt(stats['presentCount'])}',
                              icon: Icons.check_circle_rounded,
                              color: AppColors.classicSuccess(isDark)),
                          hrStatTile(isDark,
                              label: 'أيام الغياب',
                              value: '${hrInt(stats['absentCount'])}',
                              icon: Icons.cancel_rounded,
                              color: AppColors.classicError(isDark)),
                          hrStatTile(isDark,
                              label: 'مرات التأخير',
                              value: '${hrInt(stats['lateCount'])}',
                              icon: Icons.schedule_rounded,
                              color: AppColors.classicWarning(isDark)),
                          hrStatTile(isDark,
                              label: 'خروج مبكر',
                              value: '${hrInt(stats['earlyLeaveCount'])}',
                              icon: Icons.exit_to_app_rounded),
                          hrStatTile(isDark,
                              label: 'إجمالي الساعات',
                              value: hrMoney(stats['totalHours']),
                              icon: Icons.timer_rounded),
                          hrStatTile(isDark,
                              label: 'متوسط ساعات اليوم',
                              value: hrMoney(stats['averageHours']),
                              icon: Icons.av_timer_rounded),
                          hrStatTile(isDark,
                              label: 'دقائق التأخير',
                              value: '${hrInt(stats['totalLateMinutes'])}',
                              icon: Icons.hourglass_bottom_rounded),
                          hrStatTile(isDark,
                              label: 'ساعات الجزاءات',
                              value: hrMoney(stats['totalPenaltyHours']),
                              icon: Icons.gavel_rounded),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      if (rows.isEmpty)
                        const AppEmpty(
                          icon: Icons.fact_check_outlined,
                          message: 'لا توجد سجلات حضور في هذا الشهر',
                        )
                      else
                        for (var i = 0; i < rows.length; i++) ...[
                          if (i > 0) const SizedBox(height: AppSpacing.sm),
                          _rowCard(isDark, rows[i]),
                        ],
                    ],
                  ),
                ),
    );
  }

  Widget _rowCard(bool isDark, Map<String, dynamic> row) {
    return hrCard(
      isDark,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _dateLabel(row['LogDate']),
                  style: hrText(isDark, weight: FontWeight.w800),
                ),
              ),
              hrStatusBadge(isDark, hrStr(row['Status'], '—')),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              Text('الدخول: ${_time(row['TimeIn'])}',
                  style: hrCaption(isDark)),
              Text('الخروج: ${_time(row['TimeOut'])}',
                  style: hrCaption(isDark)),
              Text('الساعات: ${hrMoney(row['TotalHours'])}',
                  style: hrCaption(isDark)),
              if (hrInt(row['LateMinutes']) > 0)
                Text(
                  'تأخير: ${hrInt(row['LateMinutes'])} دقيقة',
                  style: hrCaption(isDark,
                      color: AppColors.classicWarning(isDark)),
                ),
              if (hrInt(row['EarlyLeaveMinutes']) > 0)
                Text(
                  'خروج مبكر: ${hrInt(row['EarlyLeaveMinutes'])} دقيقة',
                  style: hrCaption(isDark),
                ),
              if (hrNum(row['PenaltyHours']) > 0)
                Text(
                  'جزاء: ${hrMoney(row['PenaltyHours'])} ساعة',
                  style: hrCaption(isDark,
                      color: AppColors.classicError(isDark)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
