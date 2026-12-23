import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/manufacturing_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'date_change_requests_screen.dart';
import '../maintenance/maintenance_plan_screen.dart';
import 'manufacturing_common.dart';
import 'plan_detail_screen.dart';
import 'stage_follow_screen.dart';

/// خطط الإنتاج والصيانة — مدخل التصنيع في التطبيق: قائمة الخطط
/// بنطاق «خططي/كل الخطط» لمن يسمح له دوره، وبحث وبلاطات عدّادات
/// موحدة من الخادم (جارية ومتأخرة واعتمادات منتظرة وصيانة)،
/// وتقدم المراحل بأعداد حقيقية، وشارة دعوة الاجتماع المعلّقة.
/// ومنها متابعة المراحل وطلبات تغيير التاريخ (تظهر لأصحاب
/// القرار فقط: تُخفى عند 403 أو فراغ القائمة).
class ManufacturingPlansScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const ManufacturingPlansScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<ManufacturingPlansScreen> createState() =>
      _ManufacturingPlansScreenState();
}

class _ManufacturingPlansScreenState extends State<ManufacturingPlansScreen> {
  final ManufacturingService _service = ManufacturingService();
  final PermissionService _perms = PermissionService();
  final TextEditingController _search = TextEditingController();

  String _scope = 'mine';
  String? _status;

  /// عدّادات القائمة الموحدة من الخادم (على المرئي كله قبل
  /// التصفية)، فلا تنكمش البلاطات عند اختيار مرشح.
  Map<String, dynamic> _counters = {};

  List<Map<String, dynamic>> _plans = [];
  bool _loading = true;
  String? _error;

  /// عدد طلبات تغيير التاريخ المعلّقة؛ null = المدخل مخفي
  /// (لا قرار للمستخدم أو لا طلبات).
  int? _pendingDateChanges;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;
  bool get _canScopeAll => _perms.canViewAllManufacturingPlans;

  int get _pendingInvitations => _plans.where((plan) {
        final s = mStatusLabel(plan['invitationStatus'], '');
        return s.contains('بانتظار') || s.contains('قيد الاعتماد');
      }).length;

  @override
  void initState() {
    super.initState();
    _scope = _canScopeAll ? 'all' : 'mine';
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _scope = mStr(snapshot['scope'], _scope);
      _plans = mList(snapshot['plans']);
      _counters = mMap(snapshot['counters']);
      _pendingDateChanges = snapshot['pendingDateChanges'] == null
          ? null
          : mInt(snapshot['pendingDateChanges']);
      _loading = false;
    } else {
      _load();
      _probeDateChanges();
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _service.getPlansPage(
        scope: _scope,
        search: _search.text.trim().isEmpty ? null : _search.text.trim(),
        status: _status,
      );
      if (!mounted) return;
      final plans = mList(page['plans']);
      // صاحب النطاق الكلي (الأدمن ومديرو الإنتاج والمصنع) قد يفتح
      // على «خططي» قبل تحميل دوره فلا يرى شيئًا وهو غير مشارك في
      // أي خطة: وسّع تلقائيًا مرة واحدة إلى «كل الخطط».
      if (plans.isEmpty &&
          _scope == 'mine' &&
          _canScopeAll &&
          _status == null &&
          _search.text.trim().isEmpty) {
        _scope = 'all';
        await _load();
        return;
      }
      setState(() {
        _plans = plans;
        _counters = mMap(page['counters']);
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

  /// فحص مدخل طلبات تغيير التاريخ: يظهر بعددها لأصحاب القرار،
  /// ويختفي عند الرفض (403) أو الفراغ — بلا رسالة خطأ للمستخدم.
  Future<void> _probeDateChanges() async {
    try {
      final requests = await _service.getDateChangeRequests();
      if (!mounted) return;
      setState(() {
        _pendingDateChanges = requests.isEmpty ? null : requests.length;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 403 || e.statusCode == 401) {
        setState(() => _pendingDateChanges = null);
      }
    } catch (_) {
      // فشل الفحص يبقي المدخل مخفيًا؛ القائمة نفسها هي الأساس
    }
  }

  Future<void> _openPlan(Map<String, dynamic> plan) async {
    // خطة الصيانة تُفتح في شاشتها هي (بلا أمر تنفيذ أو اعتماد
    // مهندس تنفيذ) لا في تفاصيل خطة الإنتاج
    final isMaintenance = mIsMaintenance(plan);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => isMaintenance
            ? MaintenancePlanScreen(
                planId: mInt(plan['planId']),
                userId: widget.userId,
                username: widget.username,
              )
            : PlanDetailScreen(
                planId: mInt(plan['planId']),
                userId: widget.userId,
                username: widget.username,
              ),
      ),
    );
    if (mounted) {
      _load();
      _probeDateChanges();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.productionPlans),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'خطط الإنتاج',
        drawer: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: () {
              _load();
              _probeDateChanges();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.classicGold(isDark),
        onRefresh: () async {
          await _load();
          await _probeDateChanges();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            mAnchor(
              context,
              icon: Icons.factory_rounded,
              title: 'خطط الإنتاج والتصنيع',
              subtitle: _loading
                  ? 'جارٍ تحميل خطط الإنتاج…'
                  : '${_plans.length} خطة'
                      '${mInt(_counters['maintenance']) > 0 ? ' منها ${mInt(_counters['maintenance'])} صيانة' : ''}'
                      '${_pendingInvitations > 0 ? ' — $_pendingInvitations دعوة اجتماع بانتظار ردك' : ''}',
            ),
            const SizedBox(height: 12),
            if (_pendingDateChanges != null) ...[
              MActionButton(
                label:
                    'طلبات تغيير التاريخ المعلّقة: $_pendingDateChanges بانتظار القرار',
                icon: Icons.event_repeat_rounded,
                color: AppColors.classicWarning(isDark),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const DateChangeRequestsScreen(),
                    ),
                  );
                  if (mounted) _probeDateChanges();
                },
              ),
              const SizedBox(height: 12),
            ],
            _filtersCard(isDark),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل خطط الإنتاج…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else if (_plans.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: AppEmpty(
                  message: 'لا توجد خطط مطابقة للبحث أو التصفية',
                  hint: _scope == 'mine'
                      ? 'جرّب تغيير البحث أو الحالة، أو بدّل النطاق إن ظهر لك'
                      : 'جرّب تغيير البحث أو الحالة',
                  icon: Icons.factory_rounded,
                  onRefresh: _load,
                ),
              )
            else
              for (final plan in _plans) ...[
                _planCard(isDark, plan),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
      // العنصر الذهبي الممتلئ الوحيد: الانتقال لمتابعة المراحل
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.navy,
        icon: const Icon(Icons.timeline_rounded),
        label: Text(
          'متابعة المراحل',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: AppColors.navy,
                fontWeight: FontWeight.w800,
              ),
        ),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => StageFollowScreen(
              userId: widget.userId,
              username: widget.username,
            ),
          ),
        ),
      ),
    );
  }

  /// مرشحات مضغوطة بلغة الفرع: نطاق، ثم بحث في سطر واحد، ثم
  /// بلاطات حالة بعدّاداتها هي نفسها المرشح — لا بطاقة نصف شاشة.
  Widget _filtersCard(bool isDark) {
    // بلاطات العدّادات الموحدة هي المرشح نفسه، كما في بلازور:
    // الكل وخطط جارية ومتأخرة واعتمادات منتظرة وصيانة.
    final tiles = <(String?, String, IconData, Color)>[
      (null, 'الكل', Icons.factory_rounded, AppColors.gold),
      ('running', 'خطط جارية', Icons.play_circle_rounded,
          AppColors.classicInfo(isDark)),
      ('late', 'متأخرة', Icons.warning_amber_rounded,
          AppColors.classicError(isDark)),
      ('approval', 'اعتمادات منتظرة', Icons.hourglass_top_rounded,
          AppColors.classicWarning(isDark)),
      ('maintenance', 'صيانة', Icons.build_circle_rounded,
          AppColors.classicWarning(isDark)),
    ];
    int countOf(String? status) => switch (status) {
          null => _counters.isEmpty ? _plans.length : mInt(_counters['total']),
          'running' => mInt(_counters['running']),
          'late' => mInt(_counters['late']),
          'approval' => mInt(_counters['awaitingApproval']),
          'maintenance' => mInt(_counters['maintenance']),
          _ => 0,
        };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_canScopeAll) ...[
          MSegmented(
            options: const [
              ('mine', 'خططي', Icons.person_rounded),
              ('all', 'كل الخطط', Icons.factory_rounded),
            ],
            value: _scope,
            onChanged: (value) {
              setState(() => _scope = value);
              _load();
            },
          ),
          const SizedBox(height: 10),
        ],
        MSearchBar(
          controller: _search,
          hint: 'ابحث عن عميل أو أمر تنفيذ أو صيانة…',
          onChanged: (_) => setState(() {}),
          onSearch: _load,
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
      ],
    );
  }

  Widget _planCard(bool isDark, Map<String, dynamic> plan) {
    final textTheme = Theme.of(context).textTheme;
    final total = mInt(plan['stagesTotal']);
    final completed = mInt(plan['stagesCompleted']);
    final invitation = mStr(plan['invitationStatus']);
    final invitationPending = mStatusLabel(invitation, '').contains('بانتظار') ||
        mStatusLabel(invitation, '').contains('قيد الاعتماد');
    final currentStage = mStr(plan['currentStageName']);
    final isMaintenance = mIsMaintenance(plan);
    final percent = plan['progressPercent'] != null
        ? mInt(plan['progressPercent'])
        : (total > 0 ? ((completed / total) * 100).round() : 0);
    final awaiting = mInt(plan['stagesAwaitingApproval']);
    final isLate = mBool(plan['isLate']);
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      onTap: () => _openPlan(plan),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  mStr(plan['clientName'], 'عميل'),
                  maxLines: 1,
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
                    if (isMaintenance) mMaintenanceBadge(isDark),
                    if (isLate)
                      StatusBadge(
                        label: 'متأخرة',
                        color: AppColors.classicError(isDark),
                        icon: Icons.warning_amber_rounded,
                        small: true,
                      ),
                    if (awaiting > 0)
                      StatusBadge(
                        label: 'بانتظار الاعتماد',
                        color: AppColors.classicWarning(isDark),
                        icon: Icons.hourglass_top_rounded,
                        small: true,
                      ),
                    mStatusBadge(isDark, plan['status']),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              if (isMaintenance)
                'أمر الصيانة ${mMaintenanceNumber(plan)}'
              else if (mStr(plan['orderCode']).isNotEmpty)
                'أمر التنفيذ ${mStr(plan['orderCode'])}',
              if (!isMaintenance && mStr(plan['invoiceNumber']).isNotEmpty)
                'فاتورة ${mStr(plan['invoiceNumber'])}',
              if (isMaintenance && mStr(plan['issueDescription']).isNotEmpty)
                mStr(plan['issueDescription']),
              if (isMaintenance && mStr(plan['costBearerName']).isNotEmpty)
                'التكلفة ${mStr(plan['costBearerName'])}',
              'التسليم ${mDate(plan['deliveryDate'])}',
            ].join(' — '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.classicText2(isDark),
              fontSize: 12.5,
            ),
          ),
          if (invitation.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: (invitationPending
                        ? AppColors.classicWarning(isDark)
                        : AppColors.classicText2(isDark))
                    .withValues(alpha: isDark ? 0.16 : 0.10),
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(
                  color: (invitationPending
                          ? AppColors.classicWarning(isDark)
                          : AppColors.classicText2(isDark))
                      .withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.mark_email_unread_rounded,
                    size: 17,
                    color: invitationPending
                        ? AppColors.classicWarning(isDark)
                        : AppColors.classicText2(isDark),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      invitationPending
                          ? 'دعوة اجتماع الخطة بانتظار ردك — افتح الخطة للموافقة أو الرفض'
                          : 'دعوة الاجتماع: ${mStatusLabel(invitation)}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.classicInner(isDark),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        total > 0
                            ? 'أُنجز $completed من $total مراحل'
                            : 'المراحل لم تنزّل بعد',
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (total > 0)
                      Text(
                        '$percent%',
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicGold(isDark),
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                  ],
                ),
                if (currentStage.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.play_circle_rounded,
                        size: 15,
                        color: AppColors.classicGold(isDark),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          'المرحلة الجارية: $currentStage',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.classicGold(isDark),
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (total > 0) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: LinearProgressIndicator(
                      value: (percent / 100).clamp(0.0, 1.0),
                      minHeight: 7,
                      backgroundColor: AppColors.classicBorder(isDark),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColors.classicGold(isDark),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (mStr(plan['savedBy']).isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'حفظها ${mStr(plan['savedBy'])}'
              '${plan['savedAt'] != null ? ' بتاريخ ${mDate(plan['savedAt'])}' : ''}'
              '${mStr(plan['createdBy']).isNotEmpty ? ' — أنشأها ${mStr(plan['createdBy'])}' : ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.classicText2(isDark),
                fontSize: 11.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
