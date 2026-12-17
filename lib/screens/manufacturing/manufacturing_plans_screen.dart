import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/manufacturing_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'date_change_requests_screen.dart';
import 'manufacturing_common.dart';
import 'plan_detail_screen.dart';
import 'stage_follow_screen.dart';

/// خطط الإنتاج — مدخل التصنيع في التطبيق: قائمة الخطط بنطاق
/// «خططي/كل الخطط» لمن يسمح له دوره، وبحث وحالة، وتقدم المراحل
/// بأعداد حقيقية من الخادم، وشارة دعوة الاجتماع المعلّقة.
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
  final Set<String> _knownStatuses = {};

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
      _rememberStatuses(_plans);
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

  void _rememberStatuses(List<Map<String, dynamic>> plans) {
    for (final plan in plans) {
      final status = mStr(plan['status']);
      if (status.isNotEmpty) _knownStatuses.add(status);
    }
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final plans = await _service.getPlans(
        scope: _scope,
        search: _search.text.trim().isEmpty ? null : _search.text.trim(),
        status: _status,
      );
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _rememberStatuses(plans);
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
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlanDetailScreen(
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
      drawer: buildAppDrawer(currentRoute: FormNames.manufacturingPlans),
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
                      '${_pendingInvitations > 0 ? ' — $_pendingInvitations دعوة اجتماع بانتظار ردك' : ''}',
            ),
            const SizedBox(height: 12),
            if (_pendingDateChanges != null) ...[
              MActionButton(
                label:
                    'طلبات تغيير التاريخ المعلّقة ($_pendingDateChanges)',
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

  Widget _filtersCard(bool isDark) {
    final statuses = _knownStatuses.toList()..sort();
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(12),
      child: Column(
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
            const SizedBox(height: 12),
          ],
          MTextField(
            label: 'البحث',
            controller: _search,
            hint: 'ابحث عن عميل أو أمر تنفيذ…',
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          MActionButton(
            label: 'بحث',
            icon: Icons.search_rounded,
            color: AppColors.classicGold(isDark),
            onTap: _load,
          ),
          if (statuses.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                MChip(
                  label: 'الكل',
                  active: _status == null,
                  onTap: () {
                    setState(() => _status = null);
                    _load();
                  },
                ),
                for (final status in statuses)
                  MChip(
                    label: mStatusLabel(status),
                    active: _status == status,
                    onTap: () {
                      setState(() => _status = status);
                      _load();
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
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
              mStatusBadge(isDark, plan['status']),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              if (mStr(plan['orderCode']).isNotEmpty)
                'أمر ${mStr(plan['orderCode'])}',
              if (mStr(plan['invoiceNumber']).isNotEmpty)
                'فاتورة ${mStr(plan['invoiceNumber'])}',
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
            Row(
              children: [
                Icon(
                  Icons.mark_email_unread_rounded,
                  size: 16,
                  color: invitationPending
                      ? AppColors.classicWarning(isDark)
                      : AppColors.classicText2(isDark),
                ),
                const SizedBox(width: 6),
                Text(
                  invitationPending
                      ? 'دعوة اجتماع الخطة بانتظار ردك — افتح الخطة للموافقة أو الرفض'
                      : 'دعوة الاجتماع: ${mStatusLabel(invitation)}',
                  style: textTheme.bodySmall?.copyWith(
                    color: invitationPending
                        ? AppColors.classicWarning(isDark)
                        : AppColors.classicText2(isDark),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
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
                    if (currentStage.isNotEmpty)
                      Text(
                        'الجارية: $currentStage',
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.classicGold(isDark),
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
                if (total > 0) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: LinearProgressIndicator(
                      value: (completed / total).clamp(0.0, 1.0),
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
