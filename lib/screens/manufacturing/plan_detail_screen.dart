import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/manufacturing_service.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import 'manufacturing_common.dart';
import '../job_order/sample_section.dart';

/// تفاصيل خطة إنتاج أو صيانة — مرساة كحلية (العميل والأمر
/// والفاتورة للإنتاج، وأمر الصيانة وسببها ومتحمّل تكلفتها
/// للصيانة)، وعدّادات موحدة، وقسم العينة واجتماع الخطة ودفعات
/// التسليم للإنتاج وحده، وبطاقات المراحل بمسؤوليها ومواعيدها
/// واعتماداتها وإجراءاتها من أعلام الخادم: بدء وإنهاء وإبلاغ
/// بتعذر واعتمادات، وبوابة السابقات بسببها. لا أسعار هنا.
class PlanDetailScreen extends StatefulWidget {
  final int planId;
  final int userId;
  final String username;

  /// مرحلة تحذير اعتماد مهندس التنفيذ القادم من إشعار الويب.
  final int? focusStageId;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const PlanDetailScreen({
    super.key,
    required this.planId,
    required this.userId,
    required this.username,
    this.focusStageId,
    this.debugSnapshot,
  });

  @override
  State<PlanDetailScreen> createState() => _PlanDetailScreenState();
}

class _PlanDetailScreenState extends State<PlanDetailScreen> {
  final ManufacturingService _service = ManufacturingService();

  Map<String, dynamic> _plan = {};
  Map<String, dynamic> _counters = {};
  List<Map<String, dynamic>> _stages = [];
  Map<String, dynamic>? _meeting;
  Map<String, dynamic>? _sample;
  Map<String, dynamic>? _delivery;
  Map<String, dynamic> _permissions = {};
  bool _loading = true;
  String? _error;
  bool _responding = false;
  final Set<int> _busyStageIds = {};

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  bool get _isMaintenance => mIsMaintenance(_plan);

  // العدّادات الموحدة من الخادم؛ والاشتقاق المحلي احتياطي فقط
  // للقطات قديمة: المنجزة منتهية معتمدة بالكامل، والمنتظرة
  // منتهية لم تكتمل اعتماداتها.
  bool _fullyApproved(Map<String, dynamic> stage) {
    if (stage['fullyApproved'] != null) return mBool(stage['fullyApproved']);
    final approvals = mMap(stage['approvals']);
    final kinds = (mIsMaintenance(stage) || _isMaintenance)
        ? mApprovalKinds.where((kind) => kind.$1 != 'execution')
        : mApprovalKinds;
    return kinds.every((kind) => mBool(mMap(approvals[kind.$1])['done']));
  }

  int get _completedStages => _counters.isNotEmpty
      ? mInt(_counters['stagesCompleted'])
      : _stages.where(_fullyApproved).length;

  int get _awaitingStages => _counters.isNotEmpty
      ? mInt(_counters['stagesAwaitingApproval'])
      : _stages
          .where((stage) =>
              mStr(stage['status']) == 'Done' && !_fullyApproved(stage))
          .length;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _apply(snapshot);
      _loading = false;
    } else {
      _load();
    }
  }

  void _apply(Map<String, dynamic> data) {
    _plan = mMap(data['plan']);
    _counters = mMap(data['counters'] ?? _plan['counters']);
    _stages = mList(data['stages']);
    _meeting = data['meeting'] is Map ? mMap(data['meeting']) : null;
    _sample = data['sample'] is Map ? mMap(data['sample']) : null;
    _delivery = data['delivery'] is Map ? mMap(data['delivery']) : null;
    _permissions = mMap(data['permissions']);
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getPlanDetail(widget.planId);
      if (!mounted) return;
      setState(() {
        _apply(data);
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

  Future<void> _respondMeeting(bool approve) async {
    final meeting = _meeting;
    if (meeting == null || _responding) return;
    final meetingId = mInt(meeting['meetingId']);
    if (meetingId <= 0) return;
    final note = await showDialog<String?>(
      context: context,
      builder: (_) => _MeetingRespondDialog(
        approve: approve,
        clientName: mStr(_plan['clientName']),
      ),
    );
    if (note == null || !mounted) return;
    setState(() => _responding = true);
    try {
      final res = await _service.respondMeeting(
        meetingId,
        approve: approve,
        note: note,
      );
      if (mounted) {
        mSnack(
          context,
          mStr(res['message'],
              approve ? 'تم تسجيل موافقتك' : 'تم تسجيل الرفض'),
        );
      }
      await _load();
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _responding = false);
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

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final canRespond = mBool(_permissions['canRespondMeeting']);
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: _isMaintenance ? 'خطة مراحل الصيانة' : 'خطة الإنتاج',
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
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 64),
                child: AppLoading(message: 'جارٍ تحميل خطة الإنتاج…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else ...[
              _anchor(isDark),
              const SizedBox(height: 12),
              _summaryTiles(isDark),
              if (_focusStage != null) ...[
                const SizedBox(height: 12),
                _executionWarningBanner(isDark, _focusStage!),
              ],
              // العينة الواحدة أعلى الخطة كما في بلازور: قسم واحد
              // بأفعاله من الخادم، لا بطاقة عامة بعد الاجتماع.
              if (!_isMaintenance &&
                  (mInt(_plan['executionOrderId']) > 0 ||
                      _sample != null)) ...[
                const SizedBox(height: 12),
                if (mInt(_plan['executionOrderId']) > 0)
                  SampleSection(
                    orderId: mInt(_plan['executionOrderId']),
                    initialSample: _sample,
                    debugOnly: _isDebug,
                  )
                else
                  _sampleCard(isDark, _sample!),
              ],
              // الدعوة المعلّقة بعد العينة: هي الإجراء المطلوب
              if (_meeting != null && canRespond) ...[
                const SizedBox(height: 12),
                _meetingCard(isDark, _meeting!, canRespond),
              ],
              if (_meeting != null && !canRespond) ...[
                const SizedBox(height: 12),
                _meetingCard(isDark, _meeting!, canRespond),
              ],
              const SizedBox(height: 16),
              AppSectionHeader(
                title: 'مراحل الخطة',
                subtitle: _stages.isEmpty
                    ? 'المراحل لم تنزّل بعد'
                    : 'أُنجز $_completedStages من ${_stages.length} مراحل باعتماداتها كاملة',
                icon: Icons.timeline_rounded,
                accent: AppColors.classicGold(isDark),
              ),
              const SizedBox(height: 10),
              if (_stages.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: AppEmpty(
                    message: 'جدول المراحل فارغ',
                    hint: _isMaintenance
                        ? 'لا مراحل مختارة على خطة الصيانة بعد'
                        : 'تُفتح المراحل بعد موافقة كل مدعوي الاجتماع',
                    icon: Icons.timeline_rounded,
                    onRefresh: _load,
                  ),
                )
              else
                for (final stage in _stages) ...[
                  MStageCard(
                    stage: stage,
                    busy: _busyStageIds.contains(mInt(stage['stageId'])),
                    onStart: () => _stageAction(
                      stage,
                      () => MStageActions.start(context, _service, stage),
                    ),
                    onUnable: () => _stageAction(
                      stage,
                      () =>
                          MStageActions.reportUnable(context, _service, stage),
                    ),
                    onComplete: () => _stageAction(
                      stage,
                      () => MStageActions.complete(context, _service, stage),
                    ),
                    onApprove: (kind) => _stageAction(
                      stage,
                      () => MStageActions.approve(
                          context, _service, stage, kind),
                    ),
                    onDateChange: () => _stageAction(
                      stage,
                      () => MStageActions.requestDateChange(
                          context, _service, stage),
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
              if (_delivery != null) ...[
                const SizedBox(height: 6),
                _deliveryCard(isDark, _delivery!),
              ],
            ],
          ],
        ),
      ),
    );
  }


  Map<String, dynamic>? get _focusStage {
    final id = widget.focusStageId;
    if (id == null || id <= 0) return null;
    for (final stage in _stages) {
      if (mInt(stage['stageId']) == id) return stage;
    }
    return null;
  }

  Widget _executionWarningBanner(bool isDark, Map<String, dynamic> stage) {
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            color: AppColors.classicWarning(isDark),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مرحلة بانتظار اعتمادك: ${mStr(stage['stageName'])}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'اكتملت اعتمادات الجودة ومدير الإنتاج ومدير المصنع، '
                  'وبقي اعتماد مهندس التنفيذ. اعتمد المرحلة من بطاقتها أسفله.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontSize: 12.5,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// عدّادات الخطة الموحدة كما في بلازور: مراحل ومنجزة ومنتظرة.
  Widget _summaryTiles(bool isDark) {
    return Row(
      children: [
        Expanded(
          child: MStatTile(
            label: 'مراحل الخطة',
            count: _stages.length,
            icon: Icons.timeline_rounded,
            color: AppColors.gold,
            selected: false,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: MStatTile(
            label: 'منجزة باعتماداتها',
            count: _completedStages,
            icon: Icons.verified_rounded,
            color: AppColors.classicSuccess(isDark),
            selected: false,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: MStatTile(
            label: 'بانتظار الاعتماد',
            count: _awaitingStages,
            icon: Icons.hourglass_top_rounded,
            color: AppColors.classicWarning(isDark),
            selected: false,
          ),
        ),
      ],
    );
  }

  Widget _anchor(bool isDark) {
    return mAnchor(
      context,
      icon: _isMaintenance
          ? Icons.build_circle_rounded
          : Icons.factory_rounded,
      title: _isMaintenance
          ? 'صيانة — ${mStr(_plan['clientName'], 'عميل')}'
          : mStr(_plan['clientName'], 'خطة إنتاج'),
      subtitle: [
        if (_isMaintenance)
          'أمر الصيانة ${mMaintenanceNumber(_plan)}'
        else if (mStr(_plan['orderCode']).isNotEmpty)
          'أمر التنفيذ ${mStr(_plan['orderCode'])}',
        if (!_isMaintenance && mStr(_plan['invoiceNumber']).isNotEmpty)
          'فاتورة ${mStr(_plan['invoiceNumber'])}',
        if (_isMaintenance && mStr(_plan['issueDescription']).isNotEmpty)
          mStr(_plan['issueDescription']),
        if (_isMaintenance && mStr(_plan['costBearerName']).isNotEmpty)
          'التكلفة ${mStr(_plan['costBearerName'])}',
        'التسليم ${mDate(_plan['deliveryDate'])}',
        if (mStr(_plan['savedBy']).isNotEmpty)
          'حفظها ${mStr(_plan['savedBy'])}${_plan['savedAt'] != null ? ' بتاريخ ${mDate(_plan['savedAt'])}' : ''}',
        if (mStr(_plan['createdBy']).isNotEmpty)
          'أنشأها ${mStr(_plan['createdBy'])}',
      ].join(' — '),
      trailing: Wrap(
        spacing: 6,
        runSpacing: 6,
        alignment: WrapAlignment.end,
        children: [
          if (_isMaintenance) mMaintenanceBadge(isDark),
          mStatusBadge(isDark, _plan['status'], small: false),
        ],
      ),
    );
  }

  /// قسم العينة الواحدة (قشرة ودهان) — شكلها في العقد مفتوح،
  /// فتُعرض حقولها المعروفة بتسميات عربية وقيمها كما أرسلها
  /// الخادم، دون اختراع حالة أو موعد غير موجود.
  Widget _sampleCard(bool isDark, Map<String, dynamic> sample) {
    final lines = _scalarLines(sample, _sampleLabels);
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSectionHeader(
            title: 'عينة العميل (قشرة ودهان)',
            icon: Icons.palette_rounded,
            accent: AppColors.classicGold(isDark),
            trailing: sample['status'] != null || sample['decision'] != null
                ? mStatusBadge(isDark, sample['decision'] ?? sample['status'])
                : null,
          ),
          const SizedBox(height: 8),
          if (lines.isEmpty)
            Text(
              'العينة مسجلة على أمر التنفيذ، وتفاصيلها في ملف العميل.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 12.5,
                  ),
            )
          else
            for (final line in lines)
              mInfoLine(context, isDark, line.$1, line.$2),
        ],
      ),
    );
  }

  Widget _meetingCard(
    bool isDark,
    Map<String, dynamic> meeting,
    bool canRespond,
  ) {
    final attendees = mList(meeting['attendees']);
    final myStatus = mStr(meeting['myStatus']);
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSectionHeader(
            title: 'اجتماع خطة الإنتاج',
            subtitle: [
              if (meeting['meetingAt'] != null)
                'الموعد ${mDateTimeText(meeting['meetingAt'])}',
              if (mStr(meeting['createdBy']).isNotEmpty)
                'أرسل الدعوة ${mStr(meeting['createdBy'])}',
            ].join(' — '),
            icon: Icons.groups_rounded,
            accent: AppColors.classicGold(isDark),
            trailing:
                myStatus.isEmpty ? null : mStatusBadge(isDark, myStatus),
          ),
          const SizedBox(height: 10),
          if (attendees.isEmpty)
            Text(
              'لم تُرسل دعوة بعد.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 12.5,
                  ),
            )
          else
            for (final attendee in attendees) ...[
              _attendeeRow(isDark, attendee),
              const SizedBox(height: 8),
            ],
          if (canRespond) ...[
            const SizedBox(height: 4),
            Text(
              'يُرجى الموافقة على خطة العميل ${mStr(_plan['clientName'])} أو رفضها.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    height: 1.6,
                  ),
            ),
            const SizedBox(height: 10),
            // الموافقة والرفض معًا في موضع واحد: الموافقة هي العنصر
            // الذهبي الممتلئ الوحيد في الشاشة، والرفض ناعم بجواره
            Row(
              children: [
                Expanded(
                  child: _responding
                      ? MActionButton(
                          label: 'جارٍ التسجيل…',
                          icon: Icons.hourglass_top_rounded,
                          color: AppColors.classicGold(isDark),
                          busy: true,
                          onTap: null,
                        )
                      : GoldButton(
                          label: 'الموافقة على الدعوة',
                          icon: Icons.how_to_reg_rounded,
                          onPressed: () => _respondMeeting(true),
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MActionButton(
                    label: 'رفض الدعوة',
                    icon: Icons.person_off_rounded,
                    color: AppColors.classicError(isDark),
                    busy: _responding,
                    onTap: () => _respondMeeting(false),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _attendeeRow(bool isDark, Map<String, dynamic> attendee) {
    final textTheme = Theme.of(context).textTheme;
    final name = mStr(attendee['employeeName'], 'مدعو');
    final roleLine = [
      if (mStr(attendee['jobTitle']).isNotEmpty) mStr(attendee['jobTitle']),
      if (mStr(attendee['department']).isNotEmpty)
        mStr(attendee['department']),
    ].join(' — ');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.gold.withValues(alpha: isDark ? 0.18 : 0.15),
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.gold.withValues(alpha: 0.35),
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              name.isEmpty ? '؟' : name.substring(0, 1),
              style: textTheme.titleMedium?.copyWith(
                color: AppColors.classicGold(isDark),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (roleLine.isNotEmpty ||
                    attendee['decidedAt'] != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (roleLine.isNotEmpty) roleLine,
                      if (attendee['decidedAt'] != null)
                        'قرر بتاريخ ${mDate(attendee['decidedAt'])}',
                    ].join(' — '),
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
          ),
          const SizedBox(width: 8),
          mStatusBadge(isDark, attendee['status']),
        ],
      ),
    );
  }

  /// دفعات التسليم كما أرسلها الخادم — حقول معروفة بتسميات
  /// عربية، ولا موعد مخترع لأي دفعة.
  Widget _deliveryCard(bool isDark, Map<String, dynamic> delivery) {
    final batches = mList(delivery['batches']);
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSectionHeader(
            title: 'تسليم العميل',
            subtitle: delivery['deliveryDate'] != null
                ? 'تاريخ التنفيذ ${mDate(delivery['deliveryDate'])}'
                : null,
            icon: Icons.local_shipping_rounded,
            accent: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 8),
          if (batches.isEmpty)
            Text(
              'لا دفعات تسليم مسجلة بعد.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 12.5,
                  ),
            )
          else
            for (var i = 0; i < batches.length; i++) ...[
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                            mStr(
                              batches[i]['name'] ??
                                  batches[i]['label'] ??
                                  batches[i]['batchName'],
                              'دفعة ${i + 1}',
                            ),
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: AppColors.classicText(isDark),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                        if (batches[i]['status'] != null)
                          mStatusBadge(isDark, batches[i]['status']),
                      ],
                    ),
                    for (final line
                        in _scalarLines(batches[i], _batchLabels))
                      mInfoLine(context, isDark, line.$1, line.$2),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  static const Map<String, String> _sampleLabels = {
    'status': 'حالة العينة',
    'decision': 'قرار العميل',
    'sentAt': 'أُرسلت بتاريخ',
    'approvedAt': 'اعتمدها العميل بتاريخ',
    'decidedAt': 'تقررت بتاريخ',
    'deadline': 'مهلة الرد حتى',
    'dueAt': 'مهلة الرد حتى',
    'deadlineAt': 'مهلة الرد حتى',
    'responsibleName': 'المسؤول',
    'note': 'ملاحظة',
  };

  static const Map<String, String> _batchLabels = {
    'quantity': 'الكمية',
    'qty': 'الكمية',
    'deliveryDate': 'موعد التسليم',
    'plannedDate': 'موعد التسليم',
    'deliveredAt': 'سُلّمت بتاريخ',
    'note': 'ملاحظة',
  };

  /// أسطر الحقول القياسية المعروفة فقط، بقيم منسقة دفاعيًا.
  List<(String, String)> _scalarLines(
    Map<String, dynamic> source,
    Map<String, String> labels,
  ) {
    final lines = <(String, String)>[];
    final seen = <String>{};
    labels.forEach((key, label) {
      final value = source[key];
      if (value == null || value is Map || value is List) return;
      final text = mStr(value);
      if (text.isEmpty || !seen.add(label)) return;
      final isDate = key.toLowerCase().contains('at') ||
          key.toLowerCase().contains('date') ||
          key.toLowerCase().contains('deadline');
      lines.add((label, isDate ? mDate(value) : mStatusLabel(value)));
    });
    return lines;
  }
}

/// حوار الرد على دعوة الاجتماع بملاحظة اختيارية.
class _MeetingRespondDialog extends StatefulWidget {
  final bool approve;
  final String clientName;

  const _MeetingRespondDialog({
    required this.approve,
    required this.clientName,
  });

  @override
  State<_MeetingRespondDialog> createState() => _MeetingRespondDialogState();
}

class _MeetingRespondDialogState extends State<_MeetingRespondDialog> {
  final TextEditingController _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final approve = widget.approve;
    return IdentityDialog(
      icon: approve ? Icons.how_to_reg_rounded : Icons.person_off_rounded,
      title: approve ? 'الموافقة على الدعوة' : 'رفض الدعوة',
      subtitle: 'اجتماع خطة العميل ${widget.clientName}',
      actions: [
        IdentityDialogAction(
          label: 'تراجع',
          onPressed: () => Navigator.pop(context),
        ),
        IdentityDialogAction(
          label: approve ? 'موافقة' : 'رفض الدعوة',
          icon: approve ? Icons.check_rounded : Icons.close_rounded,
          filled: approve,
          danger: !approve,
          onPressed: () => Navigator.pop(context, _note.text.trim()),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            approve
                ? 'سيتم تسجيل موافقتك على دعوة اجتماع خطة العميل ${widget.clientName}.'
                : 'سيتم تسجيل رفضك لدعوة اجتماع خطة العميل ${widget.clientName}، ولن تُطلب مدد المراحل قبل الموافقة.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText2(
                      Theme.of(context).brightness == Brightness.dark),
                  fontSize: 13.5,
                  height: 1.6,
                ),
          ),
          const SizedBox(height: 14),
          MTextField(
            label: 'ملاحظة (اختيارية)',
            controller: _note,
            hint: 'ملاحظة تصل إلى مرسل الدعوة',
            maxLines: 2,
          ),
        ],
      ),
    );
  }
}
