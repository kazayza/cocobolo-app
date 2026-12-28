import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/manufacturing_service.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import 'manufacturing_common.dart';

/// طلبات تغيير تاريخ المراحل المعلّقة — صندوق قرار أصحاب القرار
/// (الأدمن ومدير الإنتاج ومدير المصنع بحسب الخادم). من لا يملك
/// القرار يردّ عليه الخادم بـ403 فلا يظهر له مدخل الشاشة أصلًا،
/// وإن وصلها مباشرة رأى رسالة الخادم كما هي.
class DateChangeRequestsScreen extends StatefulWidget {
  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const DateChangeRequestsScreen({super.key, this.debugSnapshot});

  @override
  State<DateChangeRequestsScreen> createState() =>
      _DateChangeRequestsScreenState();
}

class _DateChangeRequestsScreenState extends State<DateChangeRequestsScreen> {
  final ManufacturingService _service = ManufacturingService();

  List<Map<String, dynamic>> _requests = [];
  bool _loading = true;
  String? _error;
  final Set<int> _busyIds = {};

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _requests = mList(snapshot['requests']);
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
      final rows = await _service.getDateChangeRequests();
      if (!mounted) return;
      setState(() {
        _requests = rows;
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

  Future<void> _decide(Map<String, dynamic> request, bool approve) async {
    final requestId = mInt(request['requestId']);
    if (requestId <= 0 || _busyIds.contains(requestId)) return;
    // لا ترحيل صامتًا: الاعتماد يمر باختيار صريح واحد من ثلاثة.
    _ShiftChoice? choice;
    if (approve) {
      choice = await showModalBottomSheet<_ShiftChoice>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _ShiftChoiceSheet(request: request),
      );
      if (choice == null || !mounted) return;
    } else {
      final confirmed = await showIdentityConfirmDialog(
        context: context,
        icon: Icons.event_busy_rounded,
        title: 'رفض تغيير التاريخ',
        subtitle:
            '${mStr(request['stageName'])} — ${mStr(request['clientName'])}',
        message:
            'سيبقى التاريخ الحالي لمرحلة ${mStr(request['stageName'])} ساريًا كما هو. متابعة؟',
        confirmLabel: 'رفض الطلب',
        danger: true,
      );
      if (!confirmed || !mounted) return;
    }
    setState(() => _busyIds.add(requestId));
    try {
      final res = await _service.decideDateChange(
        requestId,
        approve: approve,
        shiftMode: choice?.mode,
        selectedStageIds: choice?.selectedStageIds ?? const [],
      );
      if (mounted) {
        mSnack(
          context,
          mStr(
            res['message'],
            approve
                ? 'تمت الموافقة وتحدّث تاريخ المرحلة'
                : 'رُفض الطلب. التاريخ القديم ما زال ساريًا',
          ),
        );
      }
      await _load();
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busyIds.remove(requestId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'طلبات تغيير التاريخ',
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
              icon: Icons.event_repeat_rounded,
              title: 'طلبات تغيير تاريخ المراحل',
              subtitle: _loading
                  ? 'جارٍ تحميل الطلبات المعلّقة…'
                  : _requests.isEmpty
                      ? 'لا طلبات معلّقة الآن'
                      : '${_requests.length} طلب بانتظار القرار',
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل الطلبات…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else if (_requests.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: AppEmpty(
                  message: 'لا طلبات تغيير تاريخ معلّقة',
                  hint: 'طلبات مسؤولي المراحل ستظهر هنا للقرار',
                  icon: Icons.event_repeat_rounded,
                  onRefresh: _load,
                ),
              )
            else
              for (final request in _requests) ...[
                _requestCard(isDark, request),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }

  Widget _requestCard(bool isDark, Map<String, dynamic> request) {
    final textTheme = Theme.of(context).textTheme;
    final requestId = mInt(request['requestId']);
    final busy = _busyIds.contains(requestId);
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مرحلة ${mStr(request['stageName'], '—')}',
                      style: textTheme.titleMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${mStr(request['clientName'], '—')}'
                      '${mIsMaintenance(request) ? ' — أمر الصيانة ${mMaintenanceNumber(request)}' : mStr(request['orderCode']).isNotEmpty ? ' — أمر التنفيذ ${mStr(request['orderCode'])}' : ''}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.end,
                  children: [
                    if (mIsMaintenance(request)) mMaintenanceBadge(isDark),
                    mStatusBadge(isDark, request['status']),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _datePanel(
                  isDark,
                  label: 'التاريخ الحالي',
                  value:
                      '${mDate(request['oldStart'])} إلى ${mDate(request['oldEnd'])}',
                  color: AppColors.classicText2(isDark),
                  icon: Icons.event_rounded,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Center(
                  child: Icon(
                    Icons.arrow_back_rounded,
                    size: 18,
                    color: AppColors.classicGold(isDark),
                  ),
                ),
              ),
              Expanded(
                child: _datePanel(
                  isDark,
                  label: 'التاريخ المطلوب',
                  value:
                      '${mDate(request['newStart'])} إلى ${mDate(request['newEnd'])}',
                  color: AppColors.classicGold(isDark),
                  icon: Icons.event_available_rounded,
                  strong: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          mInfoLine(
            context,
            isDark,
            'طلبها',
            '${mStr(request['requestedBy'], '—')}'
                '${request['requestedAt'] != null ? ' بتاريخ ${mDateTimeText(request['requestedAt'])}' : ''}',
          ),
          if (mStr(request['reason']).isNotEmpty) ...[
            const SizedBox(height: 8),
            mInfoLine(context, isDark, 'السبب', mStr(request['reason'])),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: MActionButton(
                  label: 'موافقة',
                  icon: Icons.event_available_rounded,
                  color: AppColors.classicSuccess(isDark),
                  busy: busy,
                  onTap: () => _decide(request, true),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MActionButton(
                  label: 'رفض',
                  icon: Icons.event_busy_rounded,
                  color: AppColors.classicError(isDark),
                  busy: busy,
                  onTap: () => _decide(request, false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
  Widget _datePanel(
    bool isDark, {
    required String label,
    required String value,
    required Color color,
    required IconData icon,
    bool strong = false,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: color,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.classicText(isDark),
              fontSize: 12.5,
              fontWeight: strong ? FontWeight.w900 : FontWeight.w600,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// اختيار الترحيل الصريح عند اعتماد تغيير موعد مرحلة.
class _ShiftChoice {
  final String mode;
  final List<int> selectedStageIds;

  const _ShiftChoice(this.mode, [this.selectedStageIds = const []]);
}

/// ورقة اختيار الترحيل بلغة «طلب إذن»: بلاطات مختارها نافي بحد
/// ذهبي وعلامة ذهبية، وتحديد المراحل اللاحقة غير البادئة بمواعيدها
/// قبل وبعد عند اختيار «مراحل محددة». لا اعتماد بلا اختيار.
class _ShiftChoiceSheet extends StatefulWidget {
  final Map<String, dynamic> request;

  const _ShiftChoiceSheet({required this.request});

  @override
  State<_ShiftChoiceSheet> createState() => _ShiftChoiceSheetState();
}

class _ShiftChoiceSheetState extends State<_ShiftChoiceSheet> {
  String? _mode;
  final Set<int> _selected = {};

  List<Map<String, dynamic>> get _subsequent =>
      mList(widget.request['subsequentStages']);

  bool get _canConfirm =>
      _mode != null && (_mode != 'selected' || _selected.isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gold = AppColors.classicGold(isDark);
    final textTheme = Theme.of(context).textTheme;
    final request = widget.request;
    return SafeArea(
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        decoration: BoxDecoration(
          color: AppColors.classicBg(isDark),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: const BoxDecoration(
                color: AppColors.navy,
                borderRadius:
                    BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.event_repeat_rounded,
                      color: gold,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'الموافقة على تغيير التاريخ',
                          style: textTheme.titleMedium?.copyWith(
                            color: AppColors.classicText(true),
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          'مرحلة ${mStr(request['stageName'])} — '
                          '${mDate(request['newStart'])} إلى '
                          '${mDate(request['newEnd'])}',
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.classicText(true)
                                .withValues(alpha: 0.75),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                children: [
                  Text(
                    'اختر صراحة ما يحدث للمراحل اللاحقة غير البادئة '
                    '(${_subsequent.length}):',
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.classicText(isDark),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _modeTile(
                    isDark,
                    mode: 'all',
                    icon: Icons.fast_forward_rounded,
                    title: 'ترحيل كل المراحل اللاحقة',
                    subtitle:
                        'كل اللاحقة غير البادئة بنفس الفرق، ويُشعَر مسؤول كل مرحلة ومسؤول جودتها.',
                  ),
                  const SizedBox(height: 8),
                  _modeTile(
                    isDark,
                    mode: 'selected',
                    icon: Icons.checklist_rounded,
                    title: 'ترحيل مراحل محددة',
                    subtitle: 'اختر بنفسك المراحل التي تُرحَّل بنفس الفرق.',
                  ),
                  if (_mode == 'selected') ...[
                    const SizedBox(height: 8),
                    if (_subsequent.isEmpty)
                      Text(
                        'لا مراحل لاحقة غير بادئة لها مواعيد للاختيار منها.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText2(isDark),
                          fontSize: 12.5,
                        ),
                      )
                    else
                      for (final stage in _subsequent) ...[
                        _stageTile(isDark, stage),
                        const SizedBox(height: 6),
                      ],
                  ],
                  const SizedBox(height: 8),
                  _modeTile(
                    isDark,
                    mode: 'none',
                    icon: Icons.block_rounded,
                    title: 'عدم ترحيل أي مرحلة لاحقة',
                    subtitle: 'يتغير موعد هذه المرحلة فقط وتبقى اللاحقة كما هي.',
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: BoxDecoration(
                color: AppColors.classicCard(isDark),
                border: Border(
                  top: BorderSide(
                    color: AppColors.classicText2(isDark)
                        .withValues(alpha: 0.2),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _mode == null
                          ? 'لا اعتماد بلا اختيار'
                          : _mode == 'selected'
                              ? 'المحددة: ${_selected.length}'
                              : _mode == 'all'
                                  ? 'الكل: ${_subsequent.length}'
                                  : 'بلا ترحيل',
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Material(
                      color: _canConfirm
                          ? gold
                          : gold.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: _canConfirm
                            ? () => Navigator.of(context).pop(
                                  _ShiftChoice(
                                    _mode!,
                                    _selected.toList()..sort(),
                                  ),
                                )
                            : null,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          constraints:
                              const BoxConstraints(minHeight: 50),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          child: Text(
                            'اعتماد بالاختيار ده',
                            style: textTheme.labelLarge?.copyWith(
                              color: AppColors.navy,
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeTile(
    bool isDark, {
    required String mode,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final selected = _mode == mode;
    final gold = AppColors.classicGold(isDark);
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: selected ? AppColors.navy : AppColors.classicCard(isDark),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () => setState(() => _mode = mode),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected
                  ? gold
                  : AppColors.classicText2(isDark).withValues(alpha: 0.25),
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 22,
                color: selected ? gold : AppColors.classicText2(isDark),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: textTheme.bodyMedium?.copyWith(
                        color: selected
                            ? AppColors.classicText(true)
                            : AppColors.classicText(isDark),
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: textTheme.bodySmall?.copyWith(
                        color: selected
                            ? AppColors.classicText(true)
                                .withValues(alpha: 0.75)
                            : AppColors.classicText2(isDark),
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_circle_rounded, color: gold, size: 22),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _stageTile(bool isDark, Map<String, dynamic> stage) {
    final stageId = mInt(stage['stageId']);
    final selected = _selected.contains(stageId);
    final gold = AppColors.classicGold(isDark);
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: AppColors.classicCard(isDark),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () => setState(() {
          if (selected) {
            _selected.remove(stageId);
          } else {
            _selected.add(stageId);
          }
        }),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? gold
                  : AppColors.classicText2(isDark).withValues(alpha: 0.25),
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
                color: selected ? gold : AppColors.classicText2(isDark),
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mStr(stage['stageName'], '—'),
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${mDate(stage['oldStart'])}–${mDate(stage['oldEnd'])}'
                      ' ← ${mDate(stage['newStart'])}–${mDate(stage['newEnd'])}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                    if (mStr(stage['workerName']).isNotEmpty ||
                        mStr(stage['qualityUserName']).isNotEmpty)
                      Text(
                        'المسؤول: ${mStr(stage['workerName'], '—')} • '
                        'الجودة: ${mStr(stage['qualityUserName'], '—')}',
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.classicText2(isDark),
                          fontSize: 11.5,
                          height: 1.45,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
