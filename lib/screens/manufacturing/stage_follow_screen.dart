import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/manufacturing_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import '../maintenance/maintenance_plan_screen.dart';
import 'manufacturing_common.dart';
import 'plan_detail_screen.dart';

/// متابعة المراحل عبر كل الخطط المحفوظة، وخطة الأقسام: كل قسم
/// (مرحلة واحدة) بصفوفه عبر العملاء داخل فترة، ومسؤول المرحلة
/// مُسمّى على القسم، وتداخل المواعيد ظاهر كما هو بشارة تنبيه.
/// أسماء المراحل في قائمة التصفية من صفوف الخادم نفسها — قائمة
/// الأسماء في بلازور تُدار من قاعدة البيانات ولا نقطة لها في
/// العقد، فلا أسماء مخترعة هنا.
class StageFollowScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const StageFollowScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<StageFollowScreen> createState() => _StageFollowScreenState();
}

class _StageFollowScreenState extends State<StageFollowScreen> {
  final ManufacturingService _service = ManufacturingService();
  final TextEditingController _search = TextEditingController();

  String _mode = 'follow'; // follow | department

  // مرشحات المتابعة
  String? _stageName;
  String? _status;
  DateTime? _from;
  DateTime? _to;
  bool _mineOnly = false;
  final Set<String> _knownStages = {};

  /// عدّادات المتابعة الموحدة من الخادم (قبل التصفية).
  Map<String, dynamic> _counters = {};

  List<Map<String, dynamic>> _stages = [];
  bool _loading = true;
  String? _error;
  final Set<int> _busyStageIds = {};

  // خطة الأقسام
  String? _deptStageName;
  DateTime? _deptFrom;
  DateTime? _deptTo;
  List<Map<String, dynamic>> _departments = [];
  bool _deptLoading = false;
  bool _deptLoaded = false;
  String? _deptError;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _mode = mStr(snapshot['mode'], 'follow');
      _stages = mList(snapshot['stages']);
      _departments = mList(snapshot['departments']);
      _deptLoaded = true;
      _counters = mMap(snapshot['counters']);
      _remember(_stages);
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _remember(List<Map<String, dynamic>> stages) {
    for (final stage in stages) {
      final name = mStr(stage['stageName']);
      if (name.isNotEmpty) _knownStages.add(name);
    }
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _service.getStageFollowPage(
        stageName: _stageName,
        status: _status,
        search: _search.text.trim().isEmpty ? null : _search.text.trim(),
        from: _from == null ? null : mApiDate(_from!),
        to: _to == null ? null : mApiDate(_to!),
        mineOnly: _mineOnly,
      );
      if (!mounted) return;
      setState(() {
        _stages = mList(page['stages']);
        _counters = mMap(page['counters']);
        _remember(_stages);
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

  Future<void> _loadDepartments() async {
    if (_isDebug) return;
    setState(() {
      _deptLoading = true;
      _deptError = null;
    });
    try {
      final departments = await _service.getDepartmentPlan(
        stageName: _deptStageName,
        from: _deptFrom == null ? null : mApiDate(_deptFrom!),
        to: _deptTo == null ? null : mApiDate(_deptTo!),
      );
      if (!mounted) return;
      setState(() {
        _departments = departments;
        for (final dept in departments) {
          final name = mStr(dept['stageName']);
          if (name.isNotEmpty) _knownStages.add(name);
        }
        _deptLoaded = true;
        _deptLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _deptError = e.toString();
        _deptLoaded = true;
        _deptLoading = false;
      });
    }
  }

  Future<void> _stageAction(
    Map<String, dynamic> stage,
    Future<bool> Function() action,
  ) async {
    final stageId = mInt(stage['stageId']);
    if (_busyStageIds.contains(stageId)) return;
    setState(() => _busyStageIds.add(stageId));
    try {
      final changed = await action();
      if (changed && mounted) await _load();
    } finally {
      if (mounted) setState(() => _busyStageIds.remove(stageId));
    }
  }

  Future<void> _openPlan(Map<String, dynamic> row) async {
    final planId = mInt(row['planId']);
    if (planId <= 0) return;
    // مرحلة الصيانة تُفتح خطتها في شاشة الصيانة حيث بدؤها
    // وإنهاؤها واعتماداتها الثلاثة، لا في تفاصيل خطة الإنتاج
    final isMaintenance = mIsMaintenance(row);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => isMaintenance
            ? MaintenancePlanScreen(
                planId: planId,
                userId: widget.userId,
                username: widget.username,
              )
            : PlanDetailScreen(
                planId: planId,
                userId: widget.userId,
                username: widget.username,
              ),
      ),
    );
    if (mounted) {
      _load();
      if (_mode == 'department') _loadDepartments();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.stageFollow),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'متابعة المراحل',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: () {
              _load();
              if (_mode == 'department') _loadDepartments();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.classicGold(isDark),
        onRefresh: () async {
          await _load();
          if (_mode == 'department') await _loadDepartments();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            mAnchor(
              context,
              icon: Icons.timeline_rounded,
              title: _mode == 'follow'
                  ? 'متابعة المراحل — لوحة انتباه'
                  : 'خطة الأقسام',
              subtitle: _mode == 'follow'
                  ? (_loading
                      ? 'جارٍ تحميل المراحل…'
                      : '${_stages.length} مرحلة عبر الخطط المحفوظة')
                  : (_deptLoading
                      ? 'جارٍ تحميل خطة الأقسام…'
                      : '${_departments.length} قسم في الفترة المختارة'),
            ),
            const SizedBox(height: 12),
            MSegmented(
              options: const [
                ('follow', 'متابعة المراحل', Icons.timeline_rounded),
                ('department', 'خطة الأقسام', Icons.view_column_rounded),
              ],
              value: _mode,
              onChanged: (value) {
                setState(() => _mode = value);
                if (value == 'department' && !_deptLoaded) {
                  _loadDepartments();
                }
              },
            ),
            const SizedBox(height: 12),
            if (_mode == 'follow') ..._followSection(isDark),
            if (_mode == 'department') ..._departmentSection(isDark),
          ],
        ),
      ),
    );
  }

  // ═══ متابعة المراحل ═══

  List<Widget> _followSection(bool isDark) {
    final stageNames = _knownStages.toList()..sort();
    // بلاطات العدّادات الموحدة هي المرشح، كما في بلازور: الكل
    // ومتأخرة وبانتظار الجودة وبانتظار المديرين وجارية وصيانة.
    final tiles = <(String?, String, IconData, Color)>[
      (null, 'الكل', Icons.timeline_rounded, AppColors.gold),
      ('late', 'متأخرة', Icons.warning_amber_rounded,
          AppColors.classicError(isDark)),
      ('quality', 'بانتظار الجودة', Icons.hourglass_top_rounded,
          AppColors.classicWarning(isDark)),
      ('managers', 'بانتظار المديرين', Icons.verified_rounded,
          AppColors.classicWarning(isDark)),
      ('running', 'جارية الآن', Icons.play_circle_rounded,
          AppColors.classicInfo(isDark)),
      ('maintenance', 'صيانة', Icons.build_circle_rounded,
          AppColors.classicWarning(isDark)),
    ];
    int countOf(String? status) => switch (status) {
          null => _counters.isEmpty
              ? _stages.length
              : mInt(_counters['everything']),
          'late' => mInt(_counters['late']),
          'quality' => mInt(_counters['quality']),
          'managers' => mInt(_counters['managers']),
          'running' => mInt(_counters['running']),
          'maintenance' => mInt(_counters['maintenance']),
          _ => 0,
        };
    return [
      // مرشحات مضغوطة: بحث سطر واحد، مرحلة وتواريخ، ثم بلاطات
      // حالة بعدّاداتها هي المرشح — لا بطاقة تأكل نصف الشاشة
      MSearchBar(
        controller: _search,
        hint: 'ابحث عن عميل أو أمر تنفيذ…',
        onChanged: (_) => setState(() {}),
        onSearch: _load,
      ),
      const SizedBox(height: 10),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: MDropdown(
              label: 'المرحلة',
              value: _stageName,
              options: stageNames,
              hint: 'كل المراحل',
              onChanged: (value) {
                setState(() => _stageName = value);
                _load();
              },
            ),
          ),
          const SizedBox(width: 10),
          Padding(
            padding: const EdgeInsets.only(top: 25),
            child: MChip(
              label: 'مراحلي فقط',
              icon: Icons.person_rounded,
              active: _mineOnly,
              onTap: () {
                setState(() => _mineOnly = !_mineOnly);
                _load();
              },
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: MDateField(
              label: 'من تاريخ',
              value: _from,
              hint: 'بداية الفترة',
              clearable: true,
              onChanged: (value) {
                setState(() => _from = value);
                _load();
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: MDateField(
              label: 'إلى تاريخ',
              value: _to,
              hint: 'نهاية الفترة',
              clearable: true,
              onChanged: (value) {
                setState(() => _to = value);
                _load();
              },
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              MStatTile(
                label: tiles[i].$2,
                count: countOf(tiles[i].$1),
                icon: tiles[i].$3,
                color: tiles[i].$4,
                selected: _status == tiles[i].$1,
                onTap: () {
                  setState(() => _status = tiles[i].$1);
                  _load();
                },
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (_loading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: AppLoading(message: 'جارٍ تحميل المراحل…'),
        )
      else if (_error != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: AppError(message: _error!, onRetry: _load),
        )
      else if (_stages.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: AppEmpty(
            message: 'لا مراحل مطابقة للتصفية',
            hint: 'غيّر المرحلة أو الحالة أو الفترة أو البحث',
            icon: Icons.timeline_rounded,
            onRefresh: _load,
          ),
        )
      else
        for (final stage in _stages) ...[
          MStageCard(
            stage: stage,
            contextLine: [
              if (mIsMaintenance(stage)) 'صيانة',
              mStr(stage['clientName'], 'عميل'),
              if (mIsMaintenance(stage))
                'أمر الصيانة ${mMaintenanceNumber(stage)}'
              else if (mStr(stage['orderCode']).isNotEmpty)
                'أمر التنفيذ ${mStr(stage['orderCode'])}',
              'التسليم ${mDate(stage['deliveryDate'])}',
            ].join(' — '),
            onTapContext: () => _openPlan(stage),
            busy: _busyStageIds.contains(mInt(stage['stageId'])),
            onStart: () => _stageAction(
              stage,
              () => MStageActions.start(context, _service, stage),
            ),
            onUnable: () => _stageAction(
              stage,
              () => MStageActions.reportUnable(context, _service, stage),
            ),
            onComplete: () => _stageAction(
              stage,
              () => MStageActions.complete(context, _service, stage),
            ),
            onApprove: (kind) => _stageAction(
              stage,
              () => MStageActions.approve(context, _service, stage, kind),
            ),
            onDateChange: () => _stageAction(
              stage,
              () => MStageActions.requestDateChange(context, _service, stage),
            ),
            onImages: () => _stageAction(
              stage,
              () => MStageActions.openImages(context, stage),
            ),
            onMaterials: () => _stageAction(
              stage,
              () => MStageActions.openMaterials(context, stage),
            ),
          ),
          const SizedBox(height: 10),
        ],
    ];
  }

  // ═══ خطة الأقسام ═══

  List<Widget> _departmentSection(bool isDark) {
    final stageNames = _knownStages.toList()..sort();
    return [
      MDropdown(
        label: 'القسم (المرحلة)',
        value: _deptStageName,
        options: stageNames,
        hint: 'كل الأقسام',
        onChanged: (value) {
          setState(() => _deptStageName = value);
          _loadDepartments();
        },
      ),
      const SizedBox(height: 10),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: MDateField(
              label: 'من تاريخ',
              value: _deptFrom,
              hint: 'بداية الفترة',
              clearable: true,
              onChanged: (value) {
                setState(() => _deptFrom = value);
                _loadDepartments();
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: MDateField(
              label: 'إلى تاريخ',
              value: _deptTo,
              hint: 'نهاية الفترة',
              clearable: true,
              onChanged: (value) {
                setState(() => _deptTo = value);
                _loadDepartments();
              },
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (_deptLoading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: AppLoading(message: 'جارٍ تحميل خطة الأقسام…'),
        )
      else if (_deptError != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: AppError(message: _deptError!, onRetry: _loadDepartments),
        )
      else if (_departments.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 32),
          child: AppEmpty(
            message: 'لا أقسام في الفترة المختارة',
            hint: 'غيّر القسم أو الفترة',
            icon: Icons.view_column_rounded,
            onRefresh: _loadDepartments,
          ),
        )
      else
        for (final dept in _departments) ...[
          _departmentCard(isDark, dept),
          const SizedBox(height: 12),
        ],
    ];
  }

  Widget _departmentCard(bool isDark, Map<String, dynamic> dept) {
    final rows = mList(dept['rows']);
    final counters = mMap(dept['counters']);
    final responsible = mStr(dept['responsibleName']);
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSectionHeader(
            title: 'خطة قسم ${mStr(dept['stageName'], '—')}',
            subtitle: [
              if (responsible.isNotEmpty) 'مسؤول المرحلة: $responsible',
              '${rows.length} أمر في الفترة',
            ].join(' — '),
            icon: Icons.view_column_rounded,
            accent: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StatusBadge(
                label: '${rows.length} أمر في القسم',
                color: AppColors.classicGold(isDark),
                icon: Icons.view_column_rounded,
                small: true,
              ),
              StatusBadge(
                label:
                    '${counters.isEmpty ? rows.where((r) => mBool(r['isRunning'])).length : mInt(counters['running'])} جارية',
                color: AppColors.classicInfo(isDark),
                icon: Icons.play_circle_rounded,
                small: true,
              ),
              StatusBadge(
                label:
                    '${counters.isEmpty ? rows.where((r) => mBool(r['isLate'])).length : mInt(counters['late'])} متأخرة',
                color: AppColors.classicError(isDark),
                icon: Icons.warning_amber_rounded,
                small: true,
              ),
              if (rows.any((r) => mIsMaintenance(r)))
                StatusBadge(
                  label:
                      '${counters.isEmpty ? rows.where((r) => mIsMaintenance(r)).length : mInt(counters['maintenance'])} صيانة',
                  color: AppColors.classicWarning(isDark),
                  icon: Icons.build_circle_rounded,
                  small: true,
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (rows.isEmpty)
            Text(
              'لا أعمال لهذا القسم في الفترة المختارة.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 12.5,
                  ),
            )
          else
            for (var i = 0; i < rows.length; i++) ...[
              _departmentRow(isDark, rows[i], _overlaps(rows, i)),
              if (i + 1 < rows.length) const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  /// تداخل مواعيد صف مع صف آخر في القسم نفسه — ازدحام ظاهر
  /// كما هو من التواريخ الحقيقية، بلا مؤشر مخترع.
  bool _overlaps(List<Map<String, dynamic>> rows, int index) {
    final start = mDateTime(rows[index]['plannedStart']);
    final end = mDateTime(rows[index]['plannedEnd']);
    if (start == null || end == null) return false;
    for (var i = 0; i < rows.length; i++) {
      if (i == index) continue;
      final otherStart = mDateTime(rows[i]['plannedStart']);
      final otherEnd = mDateTime(rows[i]['plannedEnd']);
      if (otherStart == null || otherEnd == null) continue;
      if (!start.isAfter(otherEnd) && !otherStart.isAfter(end)) return true;
    }
    return false;
  }

  Widget _departmentRow(
    bool isDark,
    Map<String, dynamic> row,
    bool overlapping,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final duration = mInt(row['durationDays']);
    final subStages = mList(row['subStages']);
    return Semantics(
      button: true,
      label: 'فتح خطة ${mStr(row['clientName'], 'العميل')}',
      child: GestureDetector(
      onTap: () => _openPlan(row),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.classicInner(isDark),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: overlapping
                ? AppColors.classicWarning(isDark).withValues(alpha: 0.55)
                : AppColors.classicBorder(isDark),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    [
                      mStr(row['clientName'], 'عميل'),
                      if (mIsMaintenance(row))
                        'أمر الصيانة ${mMaintenanceNumber(row)}'
                      else if (mStr(row['orderCode']).isNotEmpty)
                        'أمر التنفيذ ${mStr(row['orderCode'])}',
                    ].join(' — '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicText(isDark),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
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
                      if (mIsMaintenance(row)) mMaintenanceBadge(isDark),
                      mStatusBadge(isDark, row['status']),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              [
                '${mDate(row['plannedStart'])} إلى ${mDate(row['plannedEnd'])}',
                if (duration > 0)
                  '$duration ${duration == 1 ? 'يوم' : 'أيام'}',
                if (mStr(row['workerName']).isNotEmpty)
                  'المسؤول: ${mStr(row['workerName'])}',
              ].join(' — '),
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.classicText2(isDark),
                fontSize: 12.5,
              ),
            ),
            for (final sub in subStages) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.account_tree_rounded,
                    size: 14,
                    color: AppColors.classicGold(isDark),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${mStr(sub['typeName'], 'نوع نجارة')}: '
                      '${sub['plannedStart'] == null && sub['plannedEnd'] == null ? 'بلا مواعيد' : '${mDate(sub['plannedStart'])} إلى ${mDate(sub['plannedEnd'])}'}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (overlapping) ...[
              const SizedBox(height: 6),
              StatusBadge(
                label: 'تداخل مواعيد مع أمر آخر في القسم',
                color: AppColors.classicWarning(isDark),
                icon: Icons.warning_amber_rounded,
                small: true,
              ),
            ],
          ],
        ),
      ),
      ),
    );
  }
}
