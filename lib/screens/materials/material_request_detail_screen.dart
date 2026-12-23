import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/materials_service.dart';
import '../../widgets/design_kit.dart';
import '../../widgets/identity_dialog.dart';
import 'material_invoice_form_screen.dart';
import 'material_request_form_screen.dart';
import 'materials_common.dart';

/// تفاصيل طلب شراء الخامات ومراحله: مسودة الطالب ثم مراجعة
/// صلاحية المصنع ثم اعتماد الكميات تفصيليًا عند مدير الحسابات
/// أو الأدمن، ثم فاتورة شراء بسقف المعتمد. كميات فقط بلا أسعار.
class MaterialRequestDetailScreen extends StatefulWidget {
  final int requestId;
  final int userId;
  final String username;
  final Map<String, dynamic>? debugSnapshot;

  const MaterialRequestDetailScreen({
    super.key,
    required this.requestId,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<MaterialRequestDetailScreen> createState() =>
      _MaterialRequestDetailScreenState();
}

class _MaterialRequestDetailScreenState
    extends State<MaterialRequestDetailScreen> {
  final MaterialsService _service = MaterialsService();

  Map<String, dynamic> _data = {};
  bool _loading = true;
  bool _busy = false;
  String? _error;

  /// كميات الاعتماد القابلة للتحرير لكل توزيع، وسبب رفض البند.
  final Map<int, TextEditingController> _approved = {};
  final Map<int, TextEditingController> _lineReasons = {};

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Map<String, dynamic> get _request => mMap(_data['request']);
  List<Map<String, dynamic>> get _lines => mList(_request['lines']);
  String get _status => mStr(_request['status']);
  bool get _isOwner =>
      mStr(_request['requestedBy']).toLowerCase() ==
      widget.username.toLowerCase();
  bool get _canCreate => matPerm(_data, 'canCreatePurchaseRequest');
  bool get _canReview => matPerm(_data, 'canReviewPurchaseRequest');
  bool get _canApprove => matPerm(_data, 'canApprovePurchaseRequest');
  bool get _canWriteInvoice => matPerm(_data, 'canWritePurchaseInvoices');
  bool get _editable =>
      (_status == 'Draft' && _isOwner && _canCreate) ||
      (_status == 'PendingFactoryReview' && _canReview);
  double get _remainingCap => _lines.fold(
        0,
        (sum, line) =>
            sum + (mNum(line['remainingApproved']) > 0
                ? mNum(line['remainingApproved'])
                : 0),
      );
  bool get _canInvoice =>
      _canWriteInvoice &&
      _remainingCap > 0 &&
      (_status == 'Approved' || _status == 'PartiallyApproved');

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _data = snapshot;
      _seedApprovalControllers();
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    for (final controller in _approved.values) {
      controller.dispose();
    }
    for (final controller in _lineReasons.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _seedApprovalControllers() {
    for (final controller in _approved.values) {
      controller.dispose();
    }
    for (final controller in _lineReasons.values) {
      controller.dispose();
    }
    _approved.clear();
    _lineReasons.clear();
    for (final line in _lines) {
      _lineReasons[mInt(line['requestLineId'])] = TextEditingController(
        text: mStr(line['rejectionReason']),
      );
      for (final alloc in mList(line['allocations'])) {
        _approved[mInt(alloc['allocationId'])] = TextEditingController(
          text: mQty(alloc['approvedQuantity'] ?? alloc['requestedQuantity']),
        );
      }
    }
  }

  Future<void> _load() async {
    if (widget.debugSnapshot != null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getRequest(widget.requestId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _seedApprovalControllers();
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
    setState(() => _busy = true);
    try {
      final result = await action();
      if (!mounted) return;
      matSnack(context, mStr(result['message'], 'تمت العملية بنجاح'));
      _load();
    } catch (e) {
      if (mounted) matSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askText({
    required String title,
    required String label,
    required String hint,
    bool required = false,
  }) async {
    final controller = TextEditingController();
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final isDark = Theme.of(sheetContext).brightness == Brightness.dark;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.lg,
              right: AppSpacing.lg,
              bottom:
                  MediaQuery.of(sheetContext).viewInsets.bottom + AppSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                matSectionTitle(
                  sheetContext,
                  icon: Icons.edit_note_rounded,
                  title: title,
                ),
                const SizedBox(height: AppSpacing.md),
                MTextField(
                  label: label,
                  controller: controller,
                  hint: hint,
                  maxLines: 3,
                  requiredMark: required,
                ),
                const SizedBox(height: AppSpacing.md),
                MActionButton(
                  label: 'تأكيد',
                  icon: Icons.check_rounded,
                  color: AppColors.classicGold(isDark),
                  onTap: () =>
                      Navigator.pop(sheetContext, controller.text.trim()),
                ),
              ],
            ),
          ),
        );
      },
    );
    controller.dispose();
    return result;
  }

  Future<void> _factoryReview(bool pass) async {
    final note = await _askText(
      title: pass ? 'تمرير لاعتماد مدير الحسابات' : 'رفض بسبب',
      label: 'ملاحظة المراجعة أو سبب الرفض',
      hint: pass ? 'ملاحظة اختيارية' : 'اكتب سبب رفض المصنع للطلب',
      required: !pass,
    );
    if (note == null || !mounted) return;
    if (!pass && note.isEmpty) {
      matSnack(context, 'اكتب سبب رفض المصنع للطلب.', error: true);
      return;
    }
    await _run(
      () => _service.factoryReviewRequest(
        widget.requestId,
        pass: pass,
        note: note,
      ),
    );
  }

  Future<void> _approve() async {
    final lines = <Map<String, dynamic>>[
      for (final line in _lines)
        {
          'requestLineId': mInt(line['requestLineId']),
          'rejectionReason':
              _lineReasons[mInt(line['requestLineId'])]?.text.trim() ?? '',
          'allocations': [
            for (final alloc in mList(line['allocations']))
              {
                'allocationId': mInt(alloc['allocationId']),
                'approvedQuantity': double.tryParse(
                  _approved[mInt(alloc['allocationId'])]?.text.trim() ?? '',
                ),
              },
          ],
        },
    ];
    await _run(() => _service.approveRequest(widget.requestId, lines));
  }

  Future<void> _rejectWhole() async {
    final reason = await _askText(
      title: 'رفض الطلب كله',
      label: 'سبب رفض الطلب كله',
      hint: 'اكتب سبب رفض الطلب',
      required: true,
    );
    if (reason == null || !mounted) return;
    if (reason.isEmpty) {
      matSnack(context, 'اكتب سبب رفض الطلب.', error: true);
      return;
    }
    await _run(() => _service.rejectRequest(widget.requestId, reason: reason));
  }

  Future<void> _cancel() async {
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.cancel_rounded,
      title: 'إلغاء الطلب',
      message: 'سيُلغى طلب شراء الخامات ${mStr(_request['requestNumber'])}.',
      confirmLabel: 'إلغاء الطلب',
      danger: true,
    );
    if (!confirmed || !mounted) return;
    await _run(() => _service.cancelRequest(widget.requestId));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final request = _request;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'طلب شراء الخامات ${mStr(request['requestNumber'])}',
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'تحديث',
            onPressed: _load,
          ),
        ],
      ),
      body: MatListBody(
        loading: _loading,
        error: _error,
        isEmpty: false,
        emptyMessage: '',
        emptyIcon: Icons.assignment_rounded,
        onRefresh: _load,
        children: [
          mAnchor(
            context,
            icon: Icons.assignment_rounded,
            title: 'طلب شراء الخامات: ${mStr(request['requestNumber'])}',
            subtitle: '${mStr(request['requestingDepartment'])} — '
                '${matRequestStatusLabel(_status)}',
            trailing: matRequestStatusBadge(isDark, _status),
          ),
          const SizedBox(height: AppSpacing.md),
          _stepsCard(),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                matSectionTitle(
                  context,
                  icon: Icons.info_rounded,
                  title: 'بيانات الطلب',
                ),
                const SizedBox(height: AppSpacing.sm),
                mInfoLine(
                  context,
                  isDark,
                  'الجهة الطالبة',
                  mStr(request['requestingDepartment']),
                ),
                mInfoLine(
                  context,
                  isDark,
                  'الطالب',
                  mStr(request['requestedBy']),
                ),
                if (mStr(request['reason']).isNotEmpty)
                  mInfoLine(context, isDark, 'السبب', mStr(request['reason'])),
                if (mStr(request['warehouseName']).isNotEmpty)
                  mInfoLine(
                    context,
                    isDark,
                    'مخزن الوجهة',
                    mStr(request['warehouseName']),
                  ),
                mInfoLine(
                  context,
                  isDark,
                  'تاريخ الإنشاء',
                  mDateTimeText(request['createdAt']),
                ),
                if (request['submittedAt'] != null)
                  mInfoLine(
                    context,
                    isDark,
                    'تاريخ الإرسال',
                    mDateTimeText(request['submittedAt']),
                  ),
                if (mStr(request['factoryReviewedBy']).isNotEmpty)
                  mInfoLine(
                    context,
                    isDark,
                    'مراجعة المصنع',
                    '${mStr(request['factoryReviewedBy'])} — '
                        '${mDateTimeText(request['factoryReviewedAt'])}',
                  ),
                if (mStr(request['factoryReviewNote']).isNotEmpty)
                  mInfoLine(
                    context,
                    isDark,
                    'ملاحظة المراجعة',
                    mStr(request['factoryReviewNote']),
                  ),
                if (mStr(request['approvedBy']).isNotEmpty)
                  mInfoLine(
                    context,
                    isDark,
                    'اعتماد الكميات',
                    '${mStr(request['approvedBy'])} — '
                        '${mDateTimeText(request['approvedAt'])}',
                  ),
                if (mStr(request['rejectionReason']).isNotEmpty)
                  mInfoLine(
                    context,
                    isDark,
                    'سبب الرفض',
                    mStr(request['rejectionReason']),
                    strong: true,
                  ),
                if (mList(request['linkedInvoices']).isNotEmpty)
                  mInfoLine(
                    context,
                    isDark,
                    'فواتير مرتبطة',
                    mList(request['linkedInvoices'])
                        .map((i) => mStr(i['invoiceNumber']))
                        .join('، '),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          matSectionTitle(
            context,
            icon: Icons.list_alt_rounded,
            title: 'بنود الطلب وتوزيعها',
            subtitle: _status == 'PendingApproval' && _canApprove
                ? 'المعتمد تفصيليًا لكل توزيع: قد يقل عن المطلوب'
                : 'المطلوب والمعتمد والمشترى والمتبقي لكل بند وتوزيع',
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final line in _lines) ...[
            _lineCard(line),
            const SizedBox(height: AppSpacing.sm),
          ],
          const SizedBox(height: AppSpacing.sm),
          ..._actions(),
        ],
      ),
    );
  }

  Widget _stepsCard() {
    final isDark = _isDark;
    final stage = switch (_status) {
      'Draft' => 1,
      'PendingFactoryReview' => 2,
      'PendingApproval' => 3,
      'Approved' || 'PartiallyApproved' =>
        mList(_request['linkedInvoices']).isNotEmpty ? 5 : 4,
      _ => 0,
    };
    final steps = <(String, String)>[
      ('إنشاء الطلب', 'بنود موزعة على جوب أوردرات ومخزون عام'),
      ('مراجعة المصنع', 'صلاحية المصنع فقط تراجع وتمرر'),
      ('اعتماد مدير الحسابات', 'اعتماد الكميات تفصيليًا'),
      ('فاتورة شراء الخامات', 'تُنشأ من الطلب المعتمد ولا تتجاوز كمياته'),
      ('الاستلام بالمخزن', 'مخزن خامات المصنع والمتبقي من المعتمد متابع'),
    ];
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    i + 1 < stage
                        ? Icons.check_circle_rounded
                        : i + 1 == stage
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_unchecked_rounded,
                    size: 19,
                    color: i + 1 <= stage
                        ? AppColors.classicGold(isDark)
                        : AppColors.classicText2(isDark),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          steps[i].$1,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: AppColors.classicText(isDark),
                                    fontWeight: i + 1 == stage
                                        ? FontWeight.w900
                                        : FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                        ),
                        Text(
                          steps[i].$2,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: AppColors.classicText2(isDark),
                                    fontSize: 11.5,
                                  ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _lineStateLabel(Map<String, dynamic> line) {
    if (line['approvedQuantity'] == null) return 'بانتظار الاعتماد';
    if (mNum(line['approvedQuantity']) == 0) return 'مرفوض';
    if (mNum(line['approvedQuantity']) < mNum(line['requestedQuantity'])) {
      return 'اعتماد جزئي';
    }
    return 'معتمد كاملًا';
  }

  Widget _lineCard(Map<String, dynamic> line) {
    final isDark = _isDark;
    final approving = _status == 'PendingApproval' && _canApprove;
    return MatCard(
      icon: Icons.category_rounded,
      title:
          '${mStr(line['materialCode'])} — ${mStr(line['materialName'])}',
      badge: StatusBadge(
        label: _lineStateLabel(line),
        color: switch (_lineStateLabel(line)) {
          'معتمد كاملًا' => AppColors.classicSuccess(isDark),
          'مرفوض' => AppColors.classicError(isDark),
          _ => AppColors.classicWarning(isDark),
        },
        icon: Icons.fact_check_rounded,
        small: true,
      ),
      lines: [
        mInfoLine(
          context,
          isDark,
          'المطلوب',
          '${mQty(line['requestedQuantity'])} ${mStr(line['unit'])}',
          strong: true,
        ),
        if (line['approvedQuantity'] != null)
          mInfoLine(
            context,
            isDark,
            'المعتمد',
            '${mQty(line['approvedQuantity'])} ${mStr(line['unit'])}',
            strong: true,
          ),
        if (mNum(line['invoicedQuantity']) > 0)
          mInfoLine(
            context,
            isDark,
            'المشترى فعليًا',
            '${mQty(line['invoicedQuantity'])} ${mStr(line['unit'])}',
          ),
        if (line['approvedQuantity'] != null)
          mInfoLine(
            context,
            isDark,
            'سقف المتبقي المعتمد للفاتورة',
            '${mQty(line['remainingApproved'])} ${mStr(line['unit'])}',
          ),
        if (mStr(line['notes']).isNotEmpty)
          mInfoLine(context, isDark, 'ملاحظات', mStr(line['notes'])),
        if (mStr(line['rejectionReason']).isNotEmpty)
          mInfoLine(
            context,
            isDark,
            'سبب رفض البند',
            mStr(line['rejectionReason']),
          ),
        const SizedBox(height: AppSpacing.xs),
        matSectionTitle(
          context,
          icon: Icons.account_tree_rounded,
          title: 'التوزيع المعتمد',
        ),
        for (final alloc in mList(line['allocations']))
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: approving
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 24),
                          child: Text(
                            '${mStr(alloc['label'])} — المطلوب '
                            '${mQty(alloc['requestedQuantity'])}',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: AppColors.classicText(isDark),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        flex: 2,
                        child: MTextField(
                          label: 'المعتمد تفصيليًا',
                          controller:
                              _approved[mInt(alloc['allocationId'])] ??
                                  TextEditingController(),
                          keyboardType:
                              const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                        ),
                      ),
                    ],
                  )
                : mInfoLine(
                    context,
                    isDark,
                    mStr(alloc['label']),
                    'المطلوب ${mQty(alloc['requestedQuantity'])}'
                    '${alloc['approvedQuantity'] == null ? '' : ' — المعتمد ${mQty(alloc['approvedQuantity'])}'}'
                    '${mNum(alloc['invoicedQuantity']) > 0 ? ' — المشترى ${mQty(alloc['invoicedQuantity'])}' : ''}',
                  ),
          ),
        if (approving) ...[
          const SizedBox(height: AppSpacing.md),
          MTextField(
            label: 'سبب رفض البند إن كان المعتمد صفرًا',
            controller: _lineReasons[mInt(line['requestLineId'])] ??
                TextEditingController(),
          ),
        ],
      ],
    );
  }

  List<Widget> _actions() {
    final isDark = _isDark;
    final buttons = <Widget>[];
    void add(Widget button) {
      if (buttons.isNotEmpty) buttons.add(const SizedBox(height: AppSpacing.sm));
      buttons.add(button);
    }

    if (_editable) {
      add(
        MActionButton(
          label: 'تعديل الطلب',
          icon: Icons.edit_rounded,
          color: AppColors.classicGold(isDark),
          busy: _busy,
          onTap: () async {
            final saved = await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (_) => MaterialRequestFormScreen(
                  userId: widget.userId,
                  username: widget.username,
                  requestId: widget.requestId,
                ),
              ),
            );
            if (saved == true && mounted) _load();
          },
        ),
      );
    }
    if (_status == 'Draft' && _isOwner && _canCreate) {
      add(
        MActionButton(
          label: 'إرسال لصلاحية المصنع',
          icon: Icons.send_rounded,
          color: AppColors.classicInfo(isDark),
          busy: _busy,
          onTap: () => _run(() => _service.submitRequest(widget.requestId)),
        ),
      );
    }
    if (_status == 'PendingFactoryReview' && _canReview) {
      add(
        MActionButton(
          label: 'تمرير لاعتماد مدير الحسابات',
          icon: Icons.fact_check_rounded,
          color: AppColors.classicSuccess(isDark),
          busy: _busy,
          onTap: () => _factoryReview(true),
        ),
      );
      add(
        MActionButton(
          label: 'رفض بسبب',
          icon: Icons.cancel_rounded,
          color: AppColors.classicError(isDark),
          busy: _busy,
          onTap: () => _factoryReview(false),
        ),
      );
    }
    if (_status == 'PendingApproval' && _canApprove) {
      add(
        MActionButton(
          label: 'اعتماد الكميات',
          icon: Icons.approval_rounded,
          color: AppColors.classicSuccess(isDark),
          busy: _busy,
          onTap: _approve,
        ),
      );
      add(
        MActionButton(
          label: 'رفض الطلب بسبب',
          icon: Icons.cancel_rounded,
          color: AppColors.classicError(isDark),
          busy: _busy,
          onTap: _rejectWhole,
        ),
      );
    }
    if (_canInvoice) {
      add(
        MActionButton(
          label: 'إنشاء فاتورة شراء من المعتمد',
          icon: Icons.receipt_long_rounded,
          color: AppColors.classicGold(isDark),
          busy: _busy,
          onTap: () async {
            final saved = await Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (_) => MaterialInvoiceFormScreen(
                  userId: widget.userId,
                  username: widget.username,
                  purchaseRequestId: widget.requestId,
                ),
              ),
            );
            if (saved == true && mounted) _load();
          },
        ),
      );
    }
    if (_isOwner &&
        (_status == 'Draft' ||
            _status == 'PendingFactoryReview' ||
            _status == 'PendingApproval')) {
      add(
        MActionButton(
          label: 'إلغاء الطلب',
          icon: Icons.cancel_rounded,
          color: AppColors.classicError(isDark),
          busy: _busy,
          onTap: _cancel,
        ),
      );
    }
    return buttons;
  }
}
