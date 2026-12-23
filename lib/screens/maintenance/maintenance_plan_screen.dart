import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/maintenance_service.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';
import 'maintenance_common.dart';
import 'maintenance_order_detail_screen.dart';

/// خطة مراحل الصيانة — المراحل اللازمة فقط من العشر الثابتة،
/// موسومة «صيانة»، بلا فاتورة أو أمر تنفيذ وهمي، وبلا اعتماد
/// مهندس تنفيذ. مسؤول المرحلة يبدأ وينهي مرحلته هو، والجودة
/// للمعيّن وبديله مسؤول الإنتاج أو مدير المصنع، واعتمادا مدير
/// الإنتاج ومدير المصنع لصاحبيهما أو الأدمن. الأزرار من أعلام
/// الخادم لكل مرحلة فقط.
class MaintenancePlanScreen extends StatefulWidget {
  final int planId;
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const MaintenancePlanScreen({
    super.key,
    required this.planId,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<MaintenancePlanScreen> createState() => _MaintenancePlanScreenState();
}

class _MaintenancePlanScreenState extends State<MaintenancePlanScreen> {
  final MaintenanceService _service = MaintenanceService();

  Map<String, dynamic>? _plan;
  bool _loading = true;
  String? _error;
  final Set<int> _busyStageIds = {};

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _plan = mMap(snapshot['plan']);
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getPlan(widget.planId);
      if (!mounted) return;
      setState(() {
        _plan = mMap(data['plan']);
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

  Future<void> _stageAction(
    Map<String, dynamic> stage,
    Future<Map<String, dynamic>> Function() action,
  ) async {
    final stageId = mInt(stage['stageId']);
    if (_busyStageIds.contains(stageId)) return;
    setState(() => _busyStageIds.add(stageId));
    try {
      final data = await action();
      if (!mounted) return;
      mSnack(context, mStr(data['message'], 'تم'));
      await _load();
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyStageIds.remove(stageId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final plan = _plan;
    final stages = plan == null ? <Map<String, dynamic>>[] : mList(plan['stages']);
    final doneCount = stages.where((s) => mStr(s['status']) == 'Done').length;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'خطة مراحل الصيانة',
        actions: [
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
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            mAnchor(
              context,
              icon: Icons.account_tree_rounded,
              title: plan == null
                  ? 'خطة مراحل الصيانة'
                  : '${mStr(plan['clientName'], 'عميل')} — صيانة #${mInt(plan['maintenanceId'])}',
              subtitle: _loading
                  ? 'جارٍ تحميل الخطة…'
                  : stages.isEmpty
                      ? 'خطة صيانة بالمراحل اللازمة فقط من العشر الثابتة'
                      : 'أُنجز $doneCount من ${stages.length} مراحل'
                          '${plan != null && plan['dueDate'] != null ? ' — موعد الحل ${mDate(plan['dueDate'])}' : ''}',
              trailing: mMaintenanceBadge(isDark),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل خطة الصيانة…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else if (plan == null || plan.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: AppEmpty(
                  message: 'خطة الصيانة غير موجودة',
                  icon: Icons.account_tree_rounded,
                ),
              )
            else ...[
              _summaryCard(isDark, plan, stages.length, doneCount),
              const SizedBox(height: 12),
              for (final stage in stages) ...[
                _stageCard(isDark, stage),
                const SizedBox(height: 10),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _summaryCard(
    bool isDark,
    Map<String, dynamic> plan,
    int total,
    int done,
  ) {
    final percent = total > 0 ? ((done / total) * 100).round() : 0;
    return MaintSection(
      title: 'أمر الصيانة',
      icon: Icons.build_circle_rounded,
      trailing: mMaintenanceBadge(isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          mInfoLine(context, isDark, 'العميل',
              mStr(plan['clientName'], 'عميل'),
              strong: true),
          mInfoLine(context, isDark, 'أمر الصيانة',
              '#${mInt(plan['maintenanceId'])}'),
          if (mStr(plan['issue']).isNotEmpty)
            mInfoLine(context, isDark, 'العيب', mStr(plan['issue'])),
          mInfoLine(
            context,
            isDark,
            'متحمّل التكلفة',
            mStr(plan['costBearerName'], 'غير محدد بعد'),
          ),
          mInfoLine(context, isDark, 'موعد الحل', mDate(plan['dueDate'])),
          if (mStr(plan['orderStatus']).isNotEmpty)
            mInfoLine(
              context,
              isDark,
              'حالة الأمر',
              maintLabel(maintStatusLabels, plan['orderStatus']),
            ),
          if (total > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'أُنجز $done من $total مراحل',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
                Text(
                  '$percent%',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.classicGold(isDark),
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: LinearProgressIndicator(
                value: (done / total).clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: AppColors.classicBorder(isDark),
                valueColor:
                    AlwaysStoppedAnimation<Color>(AppColors.classicGold(isDark)),
              ),
            ),
          ],
          if (mInt(plan['maintenanceId']) > 0) ...[
            const SizedBox(height: 12),
            MActionButton(
              label: 'فتح أمر الصيانة',
              icon: Icons.build_circle_rounded,
              color: AppColors.classicGold(isDark),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MaintenanceOrderDetailScreen(
                    maintenanceId: mInt(plan['maintenanceId']),
                    userId: widget.userId,
                    username: widget.username,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _stageCard(bool isDark, Map<String, dynamic> stage) {
    final textTheme = Theme.of(context).textTheme;
    final actions = mMap(stage['actions']);
    final status = mStr(stage['status']);
    final busy = _busyStageIds.contains(mInt(stage['stageId']));
    final buttons = <Widget>[
      if (mBool(actions['canStart']))
        MActionButton(
          label: 'بدء المرحلة',
          icon: Icons.play_circle_rounded,
          color: AppColors.classicInfo(isDark),
          busy: busy,
          onTap: () => _stageAction(
            stage,
            () => _service.startStage(mInt(stage['stageId'])),
          ),
        ),
      if (mBool(actions['canFinish']))
        MActionButton(
          label: 'إنهاء المرحلة',
          icon: Icons.task_alt_rounded,
          color: AppColors.classicSuccess(isDark),
          busy: busy,
          onTap: () => _stageAction(
            stage,
            () => _service.finishStage(mInt(stage['stageId'])),
          ),
        ),
      if (mBool(actions['canApproveQuality']))
        MActionButton(
          label: 'اعتماد الجودة',
          icon: Icons.verified_rounded,
          color: AppColors.classicSuccess(isDark),
          busy: busy,
          onTap: () => _stageAction(
            stage,
            () => _service.approveStage(mInt(stage['stageId']), kind: 'quality'),
          ),
        ),
      if (mBool(actions['canApproveProduction']))
        MActionButton(
          label: 'اعتماد مدير الإنتاج',
          icon: Icons.verified_rounded,
          color: AppColors.classicSuccess(isDark),
          busy: busy,
          onTap: () => _stageAction(
            stage,
            () => _service.approveStage(mInt(stage['stageId']),
                kind: 'production'),
          ),
        ),
      if (mBool(actions['canApproveFactory']))
        MActionButton(
          label: 'اعتماد مدير المصنع',
          icon: Icons.verified_rounded,
          color: AppColors.classicSuccess(isDark),
          busy: busy,
          onTap: () => _stageAction(
            stage,
            () => _service.approveStage(mInt(stage['stageId']), kind: 'factory'),
          ),
        ),
    ];

    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.gold
                      .withValues(alpha: isDark ? 0.18 : 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(
                  Icons.precision_manufacturing_rounded,
                  size: 19,
                  color: AppColors.classicGold(isDark),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  mStr(stage['stageName'], 'مرحلة'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.end,
                  children: [
                    mMaintenanceBadge(isDark),
                    _stageStatusBadge(isDark, status),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          mInfoLine(context, isDark, 'مسؤول المرحلة',
              mStr(stage['workerName'], 'غير محدد')),
          mInfoLine(context, isDark, 'مسؤول الجودة',
              mStr(stage['qualityUserName'], 'غير محدد')),
          mInfoLine(
            context,
            isDark,
            'المواعيد المخططة',
            stage['plannedStart'] == null && stage['plannedEnd'] == null
                ? 'بلا مواعيد'
                : '${mDate(stage['plannedStart'])} إلى ${mDate(stage['plannedEnd'])}'
                    '${mInt(stage['durationDays']) > 0 ? ' — ${mInt(stage['durationDays'])} ${mInt(stage['durationDays']) == 1 ? 'يوم' : 'أيام'}' : ''}',
          ),
          if (stage['actualStart'] != null || stage['actualEnd'] != null)
            mInfoLine(
              context,
              isDark,
              'المواعيد الفعلية',
              [
                if (stage['actualStart'] != null)
                  'بدأت ${mDateTimeText(stage['actualStart'])}',
                if (stage['actualEnd'] != null)
                  'انتهت ${mDateTimeText(stage['actualEnd'])}',
              ].join(' — '),
            ),
          const SizedBox(height: 6),
          _approvalsLine(isDark, stage),
          if (mBool(actions['previousOpen']) && status == 'Pending') ...[
            const SizedBox(height: 8),
            StatusBadge(
              label: 'لا تبدأ قبل انتهاء المرحلة التي قبلها',
              color: AppColors.classicWarning(isDark),
              icon: Icons.lock_clock_rounded,
              small: true,
            ),
          ],
          if (buttons.isNotEmpty) ...[
            const SizedBox(height: 12),
            MaintActionGrid(buttons: buttons),
          ],
        ],
      ),
    );
  }

  Widget _stageStatusBadge(bool isDark, String status) {
    final (label, color, icon) = switch (status) {
      'Done' => (
          'منتهية',
          AppColors.classicSuccess(isDark),
          Icons.verified_rounded
        ),
      'Started' => (
          'جارية',
          AppColors.classicInfo(isDark),
          Icons.play_circle_rounded
        ),
      _ => (
          'لم تبدأ',
          AppColors.classicWarning(isDark),
          Icons.hourglass_top_rounded
        ),
    };
    return StatusBadge(label: label, color: color, icon: icon, small: true);
  }

  /// سلسلة الاعتمادات الثلاثة — لا مهندس تنفيذ في الصيانة.
  Widget _approvalsLine(bool isDark, Map<String, dynamic> stage) {
    final entries = <(String, bool, String)>[
      (
        'الجودة',
        mStr(stage['qualityStatus']) == 'Approved',
        mStr(stage['qualityBy']),
      ),
      (
        'مدير الإنتاج',
        stage['productionApprovedAt'] != null,
        mStr(stage['productionApprovedBy']),
      ),
      (
        'مدير المصنع',
        stage['factoryApprovedAt'] != null,
        mStr(stage['factoryApprovedBy']),
      ),
    ];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final entry in entries)
          StatusBadge(
            label: entry.$2
                ? '${entry.$1}: معتمد${entry.$3.isNotEmpty ? ' — ${entry.$3}' : ''}'
                : '${entry.$1}: بانتظار الاعتماد',
            color: entry.$2
                ? AppColors.classicSuccess(isDark)
                : AppColors.classicText2(isDark),
            icon: entry.$2
                ? Icons.verified_rounded
                : Icons.hourglass_top_rounded,
            small: true,
          ),
      ],
    );
  }
}
