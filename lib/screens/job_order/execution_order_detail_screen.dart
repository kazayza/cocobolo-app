import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_order_module_service.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import '../manufacturing/manufacturing_common.dart';
import 'job_order_gallery_screen.dart';
import 'job_order_review_screen.dart';
import 'job_order_sheet_screen.dart';
import 'sample_section.dart';

/// تفاصيل أمر تنفيذ فاتورة — الناس والعينة الواحدة وبيانات
/// الأمر وطلب تعديل الأدمن وبنود المنتجات المثبتة، والاعتماد
/// من المبيعات بعد موافقة العميل (التسليم = الاعتماد + أطول
/// مدة، على الأمر والفاتورة). لا أسعار ولا تكاليف.
class ExecutionOrderDetailScreen extends StatefulWidget {
  final int invoiceId;
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const ExecutionOrderDetailScreen({
    super.key,
    required this.invoiceId,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<ExecutionOrderDetailScreen> createState() =>
      _ExecutionOrderDetailScreenState();
}

class _ExecutionOrderDetailScreenState
    extends State<ExecutionOrderDetailScreen> {
  final JobOrderModuleService _service = JobOrderModuleService();

  Map<String, dynamic> _data = {};
  bool _loading = true;
  String? _error;
  bool _busy = false;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;
  Map<String, dynamic> get _invoice => mMap(_data['invoice']);
  Map<String, dynamic> get _people => mMap(_data['people']);
  Map<String, dynamic>? get _order =>
      _data['order'] is Map ? mMap(_data['order']) : null;
  Map<String, dynamic> get _permissions => mMap(_data['permissions']);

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
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getExecutionOrder(widget.invoiceId);
      if (!mounted) return;
      setState(() {
        _data = data;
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

  Future<void> _run(Future<Map<String, dynamic>> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await action();
      if (!mounted) return;
      mSnack(context, mStr(res['message'], 'تم التسجيل.'));
      await _load();
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve() async {
    final result = await showDialog<_ApproveChoice>(
      context: context,
      builder: (_) => _ApproveDialog(
        invoiceNumber: mStr(_invoice['invoiceNumber']),
        partyName: mStr(_invoice['partyName']),
        longestPeriod: mInt(_invoice['longestPeriod']),
        reapprove: mBool(_data['changePending']),
        isDesignSeat: mBool(_permissions['isDesignSeat']),
        canAssignExecution: mBool(_permissions['canAssignExecution']),
        engineerOptions: mList(_data['engineerOptions']),
        executionAssigned: _people['executionEmployeeId'] != null,
        currentExecutionId: _people['executionEmployeeId'] == null
            ? null
            : mInt(_people['executionEmployeeId']),
        currentExecutionName: mStr(_people['executionName']),
      ),
    );
    if (result == null || !mounted) return;
    await _run(
      () => _service.approveExecution(
        widget.invoiceId,
        sampleRequired: result.sampleRequired,
        sampleNote: result.sampleNote,
        sampleImagePath: result.sampleImagePath,
        executionEmployeeId: result.executionEmployeeId,
        executionAssignReason: result.executionAssignReason,
      ),
    );
  }

  Future<void> _requestChange() async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => const _NoteDialog(
        title: 'طلب تعديل أمر التنفيذ',
        subtitle: 'للأدمن فقط، ثم تُعدَّل الفاتورة والمواصفات ويُعاد الاعتماد',
        label: 'سبب طلب التعديل',
        confirmLabel: 'تسجيل طلب التعديل',
      ),
    );
    if (note == null || note.trim().isEmpty || !mounted) return;
    await _run(() => _service.requestChange(widget.invoiceId, note.trim()));
  }

  Future<void> _assignExecution() async {
    final options = mList(_data['engineerOptions']);
    final choice = await showDialog<_AssignChoice>(
      context: context,
      builder: (_) => _AssignDialog(
        options: options,
        partyName: mStr(_invoice['partyName']),
        invoiceNumber: mStr(_invoice['invoiceNumber']),
        currentExecutionId: _people['executionEmployeeId'] == null
            ? null
            : mInt(_people['executionEmployeeId']),
        currentExecutionName: mStr(_people['executionName']),
        clientApproved: mBool(_data['clientApproved']),
      ),
    );
    if (choice == null || !mounted) return;
    await _run(() => _service.assignExecution(
          widget.invoiceId,
          choice.employeeId,
          reason: choice.reason,
        ));
  }

  Widget _peopleCard(bool isDark) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: 'المسؤولون',
            icon: Icons.groups_rounded,
            accent: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 8),
          mInfoLine(context, isDark, 'مهندس التصميم',
              mStr(_people['designName'], 'لم يُستلم')),
          mInfoLine(context, isDark, 'مهندس التنفيذ',
              mStr(_people['executionName'], 'لم يُستلم')),
          mInfoLine(context, isDark, 'موظف المبيعات',
              mStr(_people['salesName'], 'غير مسجّل')),
          if (mBool(_permissions['canAssignExecution'])) ...[
            const SizedBox(height: 10),
            MActionButton(
              label: _people['executionEmployeeId'] == null
                  ? 'تعيين مهندس التنفيذ'
                  : 'تغيير مهندس التنفيذ',
              icon: Icons.engineering_rounded,
              color: AppColors.classicGold(isDark),
              busy: _busy,
              onTap: _assignExecution,
            ),
          ],
          if (mStr(_permissions['assignExecutionNote']).isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              mStr(_permissions['assignExecutionNote']),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicWarning(isDark),
                    fontWeight: FontWeight.w700,
                    height: 1.6,
                  ),
            ),
          ],
          ..._assignHistoryWidgets(isDark),
        ],
      ),
    );
  }

  // سجل تعيين/تغيير مهندس التنفيذ من الخادم (Audit_Log): من/إلى
  // والسبب وبواسطة والتاريخ — كل الداتا ظاهرة ونصوصها تلتف.
  List<Widget> _assignHistoryWidgets(bool isDark) {
    final history = mList(_data['executionAssignHistory']);
    if (history.isEmpty) return const [];
    final textTheme = Theme.of(context).textTheme;
    return [
      const SizedBox(height: 14),
      Text(
        'سجل تعيين مهندس التنفيذ',
        style: textTheme.bodyMedium?.copyWith(
          color: AppColors.classicText2(isDark),
          fontWeight: FontWeight.w800,
          fontSize: 13,
        ),
      ),
      const SizedBox(height: 6),
      for (final entry in history) ...[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          decoration: BoxDecoration(
            color: AppColors.classicInner(isDark),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                mBool(entry['isChange'])
                    ? 'تغيير: ${mStr(entry['oldName'], 'غير مسجّل')} ← '
                        '${mStr(entry['newName'], 'غير مسجّل')}'
                    : 'تعيين: ${mStr(entry['newName'], 'غير مسجّل')}',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText(isDark),
                  fontWeight: FontWeight.w700,
                  height: 1.6,
                ),
              ),
              if (mStr(entry['reason']).isNotEmpty)
                Text(
                  'السبب: ${mStr(entry['reason'])}',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    height: 1.6,
                  ),
                ),
              Text(
                [
                  if (mStr(entry['partyName']).isNotEmpty)
                    'العميل: ${mStr(entry['partyName'])}',
                  if (mStr(entry['invoiceNumber']).isNotEmpty)
                    'فاتورة: ${mStr(entry['invoiceNumber'])}',
                  if (mStr(entry['assignedBy']).isNotEmpty)
                    'بواسطة: ${mStr(entry['assignedBy'])}',
                  mDateTimeText(entry['assignedAt']),
                ].join(' · '),
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.classicText2(isDark),
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
      ],
    ];
  }

  String _galleryButtonLabel() {
    final summary = mMap(_data['gallerySummary']);
    if (summary.isEmpty) return 'معرض صور الجوب أوردر — إضافة صور';
    // التجميد بعد موافقة العميل من ملخص الخادم نفسه.
    if (mBool(summary['frozen'])) {
      return 'معرض صور الجوب أوردر — الصور مجمدة بعد موافقة العميل';
    }
    final missing = mInt(summary['missingCount']);
    final required = mInt(summary['requiredCount']);
    return missing == 0
        ? 'معرض صور الجوب أوردر — المطلوب مكتمل'
        : 'معرض صور الجوب أوردر — ناقص $missing من $required';
  }

  Widget _orderCard(bool isDark) {
    final order = _order;
    final finished = mBool(_data['finished']);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: 'بيانات الأمر',
            icon: Icons.assignment_rounded,
            accent: AppColors.classicGold(isDark),
            trailing: mStatusBadge(isDark, _data['stateText']),
          ),
          const SizedBox(height: 8),
          mInfoLine(context, isDark, 'تاريخ الفاتورة',
              mDate(_invoice['invoiceDate'])),
          mInfoLine(
            context,
            isDark,
            'تاريخ التسليم في الفاتورة',
            mStr(_invoice['deliveryDate']).isEmpty
                ? 'غير مسجّل'
                : mDate(_invoice['deliveryDate']),
            strong: true,
          ),
          mInfoLine(context, isDark, 'عدد المنتجات',
              '${mInt(_invoice['itemCount'])}'),
          if (order == null)
            mInfoLine(context, isDark, 'أطول مدة تصنيع',
                '${mInt(_invoice['longestPeriod'])} يوم')
          else ...[
            mInfoLine(context, isDark, 'اعتمد في',
                mDateTimeText(order['createdAt'])),
            mInfoLine(context, isDark, 'اعتمد بواسطة',
                mStr(order['createdBy'], 'غير مسجّل')),
            mInfoLine(context, isDark, 'مدة التصنيع',
                '${mInt(order['periodDays'])} يوم'),
            mInfoLine(
              context,
              isDark,
              'تاريخ تسليم الأمر المعتمد',
              mStr(order['dueDate']).isEmpty
                  ? 'غير مسجّل'
                  : mDate(order['dueDate']),
              strong: true,
            ),
          ],
          if (finished) ...[
            const SizedBox(height: 8),
            Text(
              'الفاتورة تم تسليمها. أمر التنفيذ معتمد ومنتهٍ، ولا يجوز تعديله.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicSuccess(isDark),
                    fontWeight: FontWeight.w800,
                    height: 1.6,
                  ),
            ),
            if (mStr(_data['finishedOn']).isNotEmpty)
              mInfoLine(context, isDark, 'آخر تسليم فعلي',
                  mDate(_data['finishedOn'])),
          ],
          if (mBool(_data['changePending']) && order != null) ...[
            const SizedBox(height: 8),
            Text(
              'طلب تعديل: ${mStr(order['changeNote'])}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicWarning(isDark),
                    fontWeight: FontWeight.w800,
                    height: 1.6,
                  ),
            ),
            Text(
              'عدّل الفاتورة والمواصفات في شاشتيهما، ثم أعد الاعتماد هنا لتثبيت البيانات الحالية على الأمر نفسه.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    height: 1.6,
                  ),
            ),
          ],
          if (mBool(_permissions['canApprove'])) ...[
            const SizedBox(height: 12),
            GoldButton(
              label: mBool(_data['changePending'])
                  ? 'إعادة اعتماد أمر التنفيذ'
                  : 'اعتماد أمر التنفيذ',
              icon: Icons.verified_rounded,
              onPressed: _busy ? null : _approve,
            ),
          ],
          if (mBool(_permissions['canRequestChange'])) ...[
            const SizedBox(height: 10),
            MActionButton(
              label: 'طلب تعديل (الأدمن)',
              icon: Icons.edit_note_rounded,
              color: AppColors.classicWarning(isDark),
              busy: _busy,
              onTap: _requestChange,
            ),
          ],
          const SizedBox(height: 10),
          MActionButton(
            label: _galleryButtonLabel(),
            icon: Icons.photo_library_rounded,
            color: AppColors.classicGold(isDark),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => JobOrderGalleryScreen(
                  invoiceId: widget.invoiceId,
                  userId: widget.userId,
                  username: widget.username,
                ),
              ),
            ).then((_) {
              if (mounted && !_isDebug) _load();
            }),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: MActionButton(
                  label: 'مراجعة الجوب أوردر',
                  icon: Icons.rate_review_rounded,
                  color: AppColors.classicInfo(isDark),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => JobOrderReviewScreen(
                        invoiceId: widget.invoiceId,
                        userId: widget.userId,
                        username: widget.username,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: MActionButton(
                  label: 'ورقة الجوب أوردر',
                  icon: Icons.description_rounded,
                  color: AppColors.classicGold(isDark),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => JobOrderSheetScreen(
                        invoiceId: widget.invoiceId,
                        userId: widget.userId,
                        username: widget.username,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _lineCard(bool isDark, Map<String, dynamic> line) {
    final textTheme = Theme.of(context).textTheme;
    // صورة 3D الحية لهذا البند أولًا (جاهزة تكفي أو
    // معتمدة)، وصورة الكتالوج اقتراح معنون فقط حتى
    // تُتبنى على البند.
    final model3D = line['model3D'] ?? line['approvedThreeD'];
    final model3DUrl = JobOrderModuleService.model3DUrl(model3D);
    final model3DLabel =
        JobOrderModuleService.model3DStatusLabel(model3D);
    final heroUrl = model3DUrl.isNotEmpty
        ? model3DUrl
        : JobOrderModuleService.productImageUrl(line['heroImageId']);
    final specs = mStr(line['specSnapshot'])
        .split('|')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Container(
                  width: 72,
                  height: 72,
                  color: AppColors.classicInner(isDark),
                  child: heroUrl.isEmpty
                      ? Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.image_not_supported_rounded,
                              color: AppColors.classicHint(isDark),
                              size: 22,
                            ),
                            Text(
                              'لا توجد صورة 3D',
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.classicHint(isDark),
                                fontSize: 10,
                              ),
                            ),
                          ],
                        )
                      : Image.network(
                          heroUrl,
                          fit: BoxFit.cover,
                          headers: JobOrderModuleService.imageHeaders,
                          errorBuilder: (_, __, ___) => Icon(
                            Icons.broken_image_rounded,
                            color: AppColors.classicHint(isDark),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mStr(line['productName'], 'منتج'),
                      style: textTheme.titleMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      mStr(line['alternativeName'], 'المنتج الأصلي'),
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicGold(isDark),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        StatusBadge(
                          label: 'الكمية ${mQty(line['quantity'])}',
                          color: AppColors.classicInfo(isDark),
                          small: true,
                        ),
                        if (line['periodDays'] != null)
                          StatusBadge(
                            label: 'المدة ${mInt(line['periodDays'])} يوم',
                            color: AppColors.classicGold(isDark),
                            small: true,
                          ),
                        if (mStr(line['frozenText']).isNotEmpty)
                          StatusBadge(
                            label: mStr(line['frozenText']),
                            color: AppColors.classicSuccess(isDark),
                            icon: Icons.lock_rounded,
                            small: true,
                          ),
                        StatusBadge(
                          label: model3D != null
                              ? 'صورة 3D $model3DLabel'
                              : heroUrl.isNotEmpty
                                  ? 'اقتراح كتالوج — لم يُتبنَّ بعد'
                                  : 'صورة 3D ناقصة',
                          color: model3D != null
                              ? AppColors.classicSuccess(isDark)
                              : AppColors.classicWarning(isDark),
                          icon: model3D != null
                              ? Icons.check_circle_rounded
                              : Icons.warning_amber_rounded,
                          small: true,
                        ),
                        if (mBool(mMap(_data['gallerySummary'])['frozen']))
                          StatusBadge(
                            label: 'الصور مجمدة بعد موافقة العميل',
                            color: AppColors.classicWarning(isDark),
                            icon: Icons.lock_rounded,
                            small: true,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          mInfoLine(
            context,
            isDark,
            'تاريخ تسليم البند',
            mBool(line['deliveryDateIsCustom'])
                ? mDate(line['deliveryDate'])
                : 'يتبع الفاتورة',
          ),
          if (specs.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final spec in specs)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  spec,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ),
          ],
          if (mStr(line['componentSnapshot']).isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'المكونات: ${mStr(line['componentSnapshot'])}',
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.classicText2(isDark),
                height: 1.6,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final order = _order;
    final lines = mList(_data['lines']);
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'أمر التنفيذ',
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
                child: AppLoading(message: 'جارٍ تحميل أمر التنفيذ…'),
              )
            else if (_error != null)
              AppError(message: _error!, onRetry: _load)
            else ...[
              mAnchor(
                context,
                icon: Icons.assignment_turned_in_rounded,
                title:
                    'أمر التنفيذ — ${mStr(_invoice['invoiceNumber'])}',
                subtitle: [
                  mStr(_invoice['partyName']),
                  mStr(_invoice['partyPhone']),
                ].where((s) => s.isNotEmpty).join(' · '),
                trailing: mStatusBadge(true, _data['stateText']),
              ),
              const SizedBox(height: 12),
              _peopleCard(isDark),
              if (order != null) ...[
                const SizedBox(height: 12),
                SampleSection(
                  orderId: mInt(order['executionOrderId']),
                  initialSample: _data['sample'] is Map
                      ? mMap(_data['sample'])
                      : null,
                  debugOnly: _isDebug,
                ),
              ],
              const SizedBox(height: 12),
              _orderCard(isDark),
              const SizedBox(height: 16),
              AppSectionHeader(
                title: 'منتجات الفاتورة',
                subtitle: order == null
                    ? 'تُثبَّت مواصفاتها عند الاعتماد'
                    : 'المواصفات مثبتة عند الاعتماد',
                icon: Icons.chair_rounded,
                accent: AppColors.classicGold(isDark),
              ),
              const SizedBox(height: 10),
              if (lines.isEmpty)
                const AppEmpty(
                  message: 'الفاتورة لا تحتوي على منتجات',
                  icon: Icons.chair_rounded,
                )
              else
                for (final line in lines) ...[
                  _lineCard(isDark, line),
                  const SizedBox(height: 10),
                ],
            ],
          ],
        ),
      ),
    );
  }
}

class _ApproveChoice {
  final bool sampleRequired;
  final String? sampleNote;
  final String? sampleImagePath;
  final int? executionEmployeeId;
  final String? executionAssignReason;

  const _ApproveChoice({
    required this.sampleRequired,
    this.sampleNote,
    this.sampleImagePath,
    this.executionEmployeeId,
    this.executionAssignReason,
  });
}

/// حوار الاعتماد: اختيار العينة ووصفها وصورتها، وإسناد مهندس
/// التنفيذ إلزاميًا إن كان المعتمِد صاحب مقعد التصميم.
class _ApproveDialog extends StatefulWidget {
  final String invoiceNumber;
  final String partyName;
  final int longestPeriod;
  final bool reapprove;
  final bool isDesignSeat;
  final bool canAssignExecution;
  final List<Map<String, dynamic>> engineerOptions;
  final bool executionAssigned;
  final int? currentExecutionId;
  final String currentExecutionName;

  const _ApproveDialog({
    required this.invoiceNumber,
    required this.partyName,
    required this.longestPeriod,
    required this.reapprove,
    required this.isDesignSeat,
    required this.canAssignExecution,
    required this.engineerOptions,
    required this.executionAssigned,
    required this.currentExecutionId,
    required this.currentExecutionName,
  });

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _reasonController = TextEditingController();
  bool _sampleRequired = false;
  String? _imagePath;
  int? _employeeId;
  String? _error;

  @override
  void dispose() {
    _noteController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2000,
      imageQuality: 88,
    );
    if (picked == null || !mounted) return;
    setState(() => _imagePath = picked.path);
  }

  void _confirm() {
    if (!widget.reapprove && _sampleRequired) {
      if (_noteController.text.trim().isEmpty) {
        setState(() => _error = 'اكتب وصف العينة المطلوبة.');
        return;
      }
      if (_imagePath == null) {
        setState(() => _error = 'أرفق صورة العينة.');
        return;
      }
      if (!widget.executionAssigned && _employeeId == null) {
        setState(() => _error =
            'العينة مطلوبة. عيّن مهندس التنفيذ قبل اعتماد أمر التنفيذ.');
        return;
      }
    }
    if (widget.isDesignSeat &&
        !widget.executionAssigned &&
        _employeeId == null) {
      setState(() => _error = 'اختر مهندس التنفيذ. التعيين إلزامي مع اعتمادك.');
      return;
    }
    final execChange = _employeeId != null &&
        _employeeId != widget.currentExecutionId;
    if (execChange && _reasonController.text.trim().isEmpty) {
      setState(() => _error = 'اكتب سبب تعيين مهندس التنفيذ.');
      return;
    }
    Navigator.pop(
      context,
      _ApproveChoice(
        sampleRequired: !widget.reapprove && _sampleRequired,
        sampleNote: _noteController.text.trim(),
        sampleImagePath: _imagePath,
        executionEmployeeId: _employeeId,
        executionAssignReason:
            execChange ? _reasonController.text.trim() : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final due = DateTime.now().add(Duration(days: widget.longestPeriod));
    return IdentityDialog(
      icon: Icons.verified_rounded,
      title: widget.reapprove ? 'إعادة اعتماد أمر التنفيذ' : 'اعتماد أمر التنفيذ',
      subtitle: '${widget.invoiceNumber} · ${widget.partyName}',
      errorText: _error,
      actions: [
        IdentityDialogAction(
          label: 'إلغاء',
          onPressed: () => Navigator.pop(context),
        ),
        IdentityDialogAction(
          label: widget.reapprove ? 'إعادة الاعتماد' : 'اعتماد',
          filled: true,
          onPressed: _confirm,
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.reapprove
                  ? 'تُعاد قراءة بيانات الفاتورة والمواصفات الحالية وتثبيتها على الأمر نفسه، ويصل إشعار إلى طالب التعديل.'
                  : 'الاعتماد يثبت المواصفات والعينة، ويكتب تاريخ التسليم على الأمر والفاتورة معًا.',
              style: textTheme.bodyMedium?.copyWith(height: 1.6),
            ),
            const SizedBox(height: 8),
            mInfoLine(context, isDark, 'أطول مدة تصنيع',
                '${widget.longestPeriod} يوم'),
            mInfoLine(
              context,
              isDark,
              'تاريخ التسليم المحسوب',
              mDate(due.toIso8601String()),
              strong: true,
            ),
            Text(
              'دفعات التاريخ الخاص تُزاح بالفرق نفسه، والدفعة المسلّمة كاملة لا تتحرك. تاريخ البيع لا يتغير.',
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.classicText2(isDark),
                height: 1.6,
              ),
            ),
            if (!widget.reapprove) ...[
              const SizedBox(height: 12),
              MSegmented(
                options: const [
                  ('no', 'العينة غير مطلوبة', Icons.block_rounded),
                  ('yes', 'العينة مطلوبة', Icons.inventory_2_rounded),
                ],
                value: _sampleRequired ? 'yes' : 'no',
                onChanged: (value) =>
                    setState(() => _sampleRequired = value == 'yes'),
              ),
              if (_sampleRequired) ...[
                const SizedBox(height: 12),
                MTextField(
                  label: 'وصف العينة المطلوبة',
                  controller: _noteController,
                  hint: 'اكتب وصف العينة',
                  maxLines: 2,
                  requiredMark: true,
                ),
                const SizedBox(height: 10),
                if (_imagePath != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: Image.file(
                      File(_imagePath!),
                      height: 130,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                MActionButton(
                  label: _imagePath == null
                      ? 'إرفاق صورة العينة'
                      : 'تغيير صورة العينة',
                  icon: Icons.photo_library_rounded,
                  color: AppColors.classicGold(isDark),
                  onTap: _pickImage,
                ),
                const SizedBox(height: 8),
                Text(
                  'موعد تسليم العينة بعد الاعتماد بخمسة أيام، ومسؤولها مهندس التنفيذ.',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    height: 1.6,
                  ),
                ),
              ],
            ],
            if (widget.isDesignSeat || widget.canAssignExecution) ...[
              const SizedBox(height: 14),
              Text(
                widget.executionAssigned
                    ? 'مهندس التنفيذ الحالي: '
                        '${widget.currentExecutionName.isEmpty ? 'غير مسجّل' : widget.currentExecutionName}'
                    : 'مهندس التنفيذ (إلزامي مع اعتمادك)',
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 8),
              if (!widget.canAssignExecution)
                Text(
                  'بعد اعتماد العميل، تغيير مهندس التنفيذ لمدير المصنع '
                  'أو الأدمن فقط. الاعتماد هنا يبقي المهندس الحالي.',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicWarning(isDark),
                    height: 1.6,
                  ),
                )
              else if (widget.engineerOptions.isEmpty)
                Text(
                  'لا يوجد مهندسو تنفيذ مربوطون بموظفين.',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicError(isDark),
                  ),
                )
              else ...[
                if (widget.executionAssigned)
                  Text(
                    'اترك الاختيار فارغًا لإبقاء المهندس الحالي، أو اختر '
                    'مهندسًا آخر للتغيير بسبب إلزامي.',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.classicText2(isDark),
                      height: 1.6,
                    ),
                  ),
                for (final option in widget.engineerOptions)
                  RadioListTile<int>(
                    value: mInt(option['employeeId']),
                    groupValue: _employeeId,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      mInt(option['employeeId']) ==
                              widget.currentExecutionId
                          ? '${mStr(option['name'])} (الحالي)'
                          : mStr(option['name']),
                    ),
                    onChanged: (value) =>
                        setState(() => _employeeId = value),
                  ),
                if (_employeeId != null &&
                    _employeeId != widget.currentExecutionId) ...[
                  const SizedBox(height: 10),
                  MTextField(
                    label: 'سبب تعيين مهندس التنفيذ',
                    controller: _reasonController,
                    hint: 'اكتب سبب التعيين أو التغيير',
                    maxLines: 2,
                    requiredMark: true,
                  ),
                ],
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _AssignChoice {
  final int employeeId;
  final String reason;

  const _AssignChoice({required this.employeeId, required this.reason});
}

/// حوار تعيين/تغيير مهندس التنفيذ: اختيار المهندس وسبب إلزامي،
/// مع اسم العميل ورقم الفاتورة والمهندس الحالي ظاهرين. الخادم
/// يفرض من يحق له التعيين قبل اعتماد العميل وبعده.
class _AssignDialog extends StatefulWidget {
  final List<Map<String, dynamic>> options;
  final String partyName;
  final String invoiceNumber;
  final int? currentExecutionId;
  final String currentExecutionName;
  final bool clientApproved;

  const _AssignDialog({
    required this.options,
    required this.partyName,
    required this.invoiceNumber,
    required this.currentExecutionId,
    required this.currentExecutionName,
    required this.clientApproved,
  });

  @override
  State<_AssignDialog> createState() => _AssignDialogState();
}

class _AssignDialogState extends State<_AssignDialog> {
  final TextEditingController _reasonController = TextEditingController();
  int? _employeeId;
  String? _error;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  bool get _isChange => widget.currentExecutionId != null;

  void _confirm() {
    if (_employeeId == null) {
      setState(() => _error = 'اختر مهندس التنفيذ.');
      return;
    }
    if (_employeeId == widget.currentExecutionId) {
      setState(() => _error =
          'مهندس التنفيذ المختار هو المعيّن أصلًا. اختر مهندسًا آخر للتغيير.');
      return;
    }
    if (_reasonController.text.trim().isEmpty) {
      setState(() => _error = 'اكتب سبب تعيين مهندس التنفيذ.');
      return;
    }
    Navigator.pop(
      context,
      _AssignChoice(
        employeeId: _employeeId!,
        reason: _reasonController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    return IdentityDialog(
      icon: Icons.engineering_rounded,
      title: _isChange ? 'تغيير مهندس التنفيذ' : 'تعيين مهندس التنفيذ',
      subtitle: '${widget.invoiceNumber} · ${widget.partyName}',
      errorText: _error,
      actions: [
        IdentityDialogAction(
          label: 'إلغاء',
          onPressed: () => Navigator.pop(context),
        ),
        IdentityDialogAction(
          label: _isChange ? 'حفظ التغيير' : 'حفظ التعيين',
          filled: true,
          onPressed: _confirm,
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isChange
                  ? 'المهندس الحالي: '
                      '${widget.currentExecutionName.isEmpty ? 'غير مسجّل' : widget.currentExecutionName}'
                  : 'لا يوجد مهندس تنفيذ معيّن لهذا العميل بعد.',
              style: textTheme.bodyMedium?.copyWith(height: 1.6),
            ),
            const SizedBox(height: 6),
            Text(
              widget.clientApproved
                  ? 'العميل اعتمد أمر التشغيل. التعيين الأول ممكن، '
                      'والتغيير بعد الاعتماد لمدير المصنع أو الأدمن فقط.'
                  : 'قبل اعتماد العميل يختار مهندس التصميم صاحب المقعد '
                      'مهندس التنفيذ أو يغيّره.',
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.classicText2(isDark),
                height: 1.6,
              ),
            ),
            const SizedBox(height: 10),
            if (widget.options.isEmpty)
              const Text('لا يوجد مهندسو تنفيذ مربوطون بموظفين.')
            else
              for (final option in widget.options)
                RadioListTile<int>(
                  value: mInt(option['employeeId']),
                  groupValue: _employeeId,
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    mInt(option['employeeId']) == widget.currentExecutionId
                        ? '${mStr(option['name'])} (الحالي)'
                        : mStr(option['name']),
                  ),
                  onChanged: (value) =>
                      setState(() => _employeeId = value),
                ),
            const SizedBox(height: 12),
            MTextField(
              label: 'سبب تعيين مهندس التنفيذ',
              controller: _reasonController,
              hint: 'اكتب سبب التعيين أو التغيير',
              maxLines: 3,
              requiredMark: true,
            ),
            const SizedBox(height: 8),
            Text(
              'يُحفظ السبب في سجل التعيين، ويصل إشعار باسم العميل '
              'إلى مهندس التنفيذ ومدير المصنع والأدمن.',
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.classicText2(isDark),
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteDialog extends StatefulWidget {
  final String title;
  final String subtitle;
  final String label;
  final String confirmLabel;

  const _NoteDialog({
    required this.title,
    required this.subtitle,
    required this.label,
    required this.confirmLabel,
  });

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IdentityDialog(
      icon: Icons.edit_note_rounded,
      title: widget.title,
      subtitle: widget.subtitle,
      errorText: _error,
      actions: [
        IdentityDialogAction(
          label: 'إلغاء',
          onPressed: () => Navigator.pop(context),
        ),
        IdentityDialogAction(
          label: widget.confirmLabel,
          filled: true,
          onPressed: () {
            if (_controller.text.trim().isEmpty) {
              setState(() => _error = 'اكتب النص.');
              return;
            }
            Navigator.pop(context, _controller.text.trim());
          },
        ),
      ],
      child: MTextField(
        label: widget.label,
        controller: _controller,
        maxLines: 3,
        requiredMark: true,
      ),
    );
  }
}
