import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_order_module_service.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';
import 'execution_order_detail_screen.dart';
import 'job_order_sheet_screen.dart';

/// مراجعة الجوب أوردر لكل فاتورة على حدة، أبدًا لملف العميل
/// كله: مهندس التنفيذ، ثم مدير المصنع ومدير الإنتاج كلٌّ يغلق
/// دوره (وطلب التعديل يغلب)، ثم متابعة المبيعات والتصميم مع
/// العميل، ولا يثبت المواصفات والتاريخ إلا الاعتماد الفعلي.
/// الأفعال من أعلام الخادم فقط، ولا مبالغ في أي مكان.
class JobOrderReviewScreen extends StatefulWidget {
  final int invoiceId;
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const JobOrderReviewScreen({
    super.key,
    required this.invoiceId,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<JobOrderReviewScreen> createState() => _JobOrderReviewScreenState();
}

class _JobOrderReviewScreenState extends State<JobOrderReviewScreen> {
  final JobOrderModuleService _service = JobOrderModuleService();
  final TextEditingController _bodyController = TextEditingController();

  late int _invoiceId;
  Map<String, dynamic> _data = {};
  bool _loading = true;
  String? _error;
  bool _busy = false;
  bool _affectsCost = false;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;
  Map<String, dynamic> get _invoice => mMap(_data['invoice']);
  Map<String, dynamic> get _people => mMap(_data['people']);
  Map<String, dynamic> get _actions => mMap(_data['actions']);
  bool get _closed => mBool(_data['closed']);

  @override
  void initState() {
    super.initState();
    _invoiceId = widget.invoiceId;
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _data = snapshot;
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getReview(_invoiceId);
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

  Future<void> _addEntry(
    String kind, {
    String? target,
    String? seat,
    bool bodyRequired = true,
  }) async {
    if (_busy) return;
    final body = _bodyController.text.trim();
    if (bodyRequired && body.isEmpty) {
      mSnack(context, 'اكتب النص.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await _service.addReviewEntry(
        _invoiceId,
        kind: kind,
        body: body.isEmpty ? null : body,
        target: target,
        seat: seat,
        affectsCost: _affectsCost,
      );
      if (!mounted) return;
      mSnack(context, mStr(res['message'], 'تم التسجيل.'));
      _bodyController.clear();
      setState(() => _affectsCost = false);
      await _load();
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reopen() async {
    if (_busy) return;
    String? reason;
    if (_closed) {
      final controller = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('إعادة المراجعة لمهندس التنفيذ'),
          content: TextField(
            controller: controller,
            maxLines: 3,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'سبب إعادة المراجعة بعد الإغلاق',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text.trim()),
              child: const Text('إعادة المراجعة'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (reason == null || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      final res = await _service.reopenReview(_invoiceId, reason: reason);
      if (!mounted) return;
      mSnack(context, mStr(res['message'], 'عادت المراجعة إلى مهندس التنفيذ.'));
      await _load();
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int get _stepIndex {
    if (_closed) return 4;
    switch (mStr(_data['phase'])) {
      case 'WaitingManagers':
        return 2;
      case 'FollowUp':
        return 3;
      default:
        return 1;
    }
  }

  Widget _steps(bool isDark) {
    const labels = [
      'مراجعة مهندس التنفيذ',
      'إغلاق المديرين',
      'متابعة العميل',
      'معتمد ومنتهى',
    ];
    final current = _stepIndex;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i + 1 < current || _closed
                        ? AppColors.classicSuccess(isDark)
                        : i + 1 == current
                            ? AppColors.navy
                            : AppColors.classicInner(isDark),
                    border: Border.all(
                      color: i + 1 == current && !_closed
                          ? AppColors.gold
                          : AppColors.classicBorder(isDark),
                      width: i + 1 == current ? 1.5 : 1,
                    ),
                  ),
                  child: Icon(
                    i + 1 < current || _closed
                        ? Icons.check_rounded
                        : Icons.circle,
                    size: i + 1 < current || _closed ? 17 : 8,
                    color: i + 1 <= current || _closed
                        ? AppColors.classicText(true)
                        : AppColors.classicHint(isDark),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: i + 1 == current
                            ? AppColors.classicText(isDark)
                            : AppColors.classicText2(isDark),
                        fontWeight: i + 1 == current
                            ? FontWeight.w900
                            : FontWeight.w600,
                        fontSize: 11,
                        height: 1.35,
                      ),
                ),
              ],
            ),
          ),
          if (i < labels.length - 1)
            Container(
              width: 18,
              height: 2,
              margin: const EdgeInsets.only(top: 14),
              color: i + 1 < current || _closed
                  ? AppColors.classicSuccess(isDark)
                  : AppColors.classicBorder(isDark),
            ),
        ],
      ],
    );
  }

  Widget _invoicePicker(bool isDark) {
    final invoices = mList(_data['invoices']);
    if (invoices.length <= 1) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'فاتورة المراجعة (كل فاتورة على حدة)',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText2(isDark),
                fontWeight: FontWeight.w800,
                fontSize: 13,
              ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final invoice in invoices) ...[
                MChip(
                  label:
                      '${mStr(invoice['invoiceNumber'])} · ${mInt(invoice['itemCount'])} منتج',
                  active: mInt(invoice['invoiceId']) == _invoiceId,
                  icon: Icons.receipt_long_rounded,
                  onTap: () {
                    final id = mInt(invoice['invoiceId']);
                    if (id <= 0 || id == _invoiceId) return;
                    setState(() => _invoiceId = id);
                    _load();
                  },
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _actionsCard(bool isDark) {
    final actions = _actions;
    final canClose = mBool(actions['canMarkCost']) ||
        mBool(actions['canCloseFactory']) ||
        mBool(actions['canCloseProduction']);
    final hasAny = actions.values.any((v) => v == true);
    if (_closed) {
      return AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.verified_rounded,
                  color: AppColors.classicSuccess(isDark),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'معتمد ومنتهى',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: AppColors.classicSuccess(isDark),
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                ),
                if (mStr(_data['approvedAt']).isNotEmpty)
                  Text(
                    mDate(_data['approvedAt']),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText2(isDark),
                          fontWeight: FontWeight.w700,
                        ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'المراجعة مغلقة. الاعتماد الفعلي ثبّت المواصفات وتاريخ التسليم.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText2(isDark),
                    height: 1.6,
                  ),
            ),
            if (mBool(_actions['canReopenClosed'])) ...[
              const SizedBox(height: 10),
              MActionButton(
                label: 'إعادة المراجعة لمهندس التنفيذ',
                icon: Icons.replay_circle_filled_rounded,
                color: AppColors.classicWarning(isDark),
                busy: _busy,
                onTap: _reopen,
              ),
            ],
          ],
        ),
      );
    }
    if (!hasAny) {
      return AppCard(
        child: Text(
          'لا إجراء مطلوبًا منك في هذه المرحلة. ${mStr(_data['phaseText'])}.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText2(isDark),
                height: 1.6,
              ),
        ),
      );
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: 'المطلوب الآن',
            subtitle: mStr(_data['phaseText']),
            icon: Icons.rate_review_rounded,
            accent: AppColors.classicGold(isDark),
          ),
          const SizedBox(height: 10),
          MTextField(
            label: 'النص',
            controller: _bodyController,
            hint: 'اكتب الاستفسار أو الملاحظة أو طلب التعديل…',
            maxLines: 3,
          ),
          if (canClose) ...[
            const SizedBox(height: 6),
            CheckboxListTile(
              value: _affectsCost,
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                'له أثر على التكلفة',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
              ),
              subtitle: const Text(
                'يصل تنبيه بلا مبلغ للمصنع ومديره ومهندس التنفيذ',
              ),
              onChanged: (value) =>
                  setState(() => _affectsCost = value ?? false),
            ),
          ],
          const SizedBox(height: 10),
          if (mBool(actions['canFinish'])) ...[
            GoldButton(
              label: 'إنهاء المراجعة',
              icon: Icons.task_alt_rounded,
              onPressed: _busy ||
                      mInt(mMap(_data['gallerySummary'])['missingCount']) > 0
                  ? null
                  : () => _addEntry('Finish', bodyRequired: false),
            ),
            if (mBool(mMap(_data['gallerySummary'])['frozen']))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'الصور مجمدة بعد موافقة العميل.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.classicWarning(isDark),
                        fontWeight: FontWeight.w700,
                        height: 1.6,
                      ),
                ),
              ),
            if (mInt(mMap(_data['gallerySummary'])['missingCount']) > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'إنهاء المراجعة بعد اكتمال الصور المطلوبة '
                  '(الجاهزة تكفي). الناقص: '
                  '${mStr(mMap(_data['gallerySummary'])['missingText'])}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.classicWarning(isDark),
                        fontWeight: FontWeight.w700,
                        height: 1.6,
                      ),
                ),
              ),
          ],
          if (mBool(actions['canInquire'])) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: MActionButton(
                    label: 'استفسار للتصميم',
                    icon: Icons.design_services_rounded,
                    color: AppColors.classicInfo(isDark),
                    busy: _busy,
                    onTap: () => _addEntry('Inquiry', target: 'Design'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MActionButton(
                    label: 'استفسار للمبيعات',
                    icon: Icons.storefront_rounded,
                    color: AppColors.classicInfo(isDark),
                    busy: _busy,
                    onTap: () => _addEntry('Inquiry', target: 'Sales'),
                  ),
                ),
              ],
            ),
          ],
          if (mBool(actions['canCloseFactory'])) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: MActionButton(
                    label: 'اعتماد مبدئي للمصنع',
                    icon: Icons.factory_rounded,
                    color: AppColors.classicSuccess(isDark),
                    busy: _busy,
                    onTap: () => _addEntry(
                      'Preliminary',
                      seat: 'Factory',
                      bodyRequired: false,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MActionButton(
                    label: 'طلب تعديل من المصنع',
                    icon: Icons.edit_note_rounded,
                    color: AppColors.classicWarning(isDark),
                    busy: _busy,
                    onTap: () => _addEntry('Change', seat: 'Factory'),
                  ),
                ),
              ],
            ),
          ],
          if (mBool(actions['canCloseProduction'])) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: MActionButton(
                    label: 'اعتماد مبدئي للإنتاج',
                    icon: Icons.precision_manufacturing_rounded,
                    color: AppColors.classicSuccess(isDark),
                    busy: _busy,
                    onTap: () => _addEntry(
                      'Preliminary',
                      seat: 'Production',
                      bodyRequired: false,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MActionButton(
                    label: 'طلب تعديل من الإنتاج',
                    icon: Icons.edit_note_rounded,
                    color: AppColors.classicWarning(isDark),
                    busy: _busy,
                    onTap: () => _addEntry('Change', seat: 'Production'),
                  ),
                ),
              ],
            ),
          ],
          if (mBool(actions['canClientApprove'])) ...[
            GoldButton(
              label: 'وافق العميل',
              icon: Icons.verified_rounded,
              onPressed: _busy
                  ? null
                  : () => _addEntry('ClientApproved', bodyRequired: false),
            ),
            const SizedBox(height: 8),
            MActionButton(
              label: 'طلب العميل تعديلًا',
              icon: Icons.replay_rounded,
              color: AppColors.classicWarning(isDark),
              busy: _busy,
              onTap: () => _addEntry('ClientChange'),
            ),
          ],
          if (mBool(actions['canNote']) || mBool(actions['canComment'])) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (mBool(actions['canNote']))
                  Expanded(
                    child: MActionButton(
                      label: 'ملاحظة',
                      icon: Icons.sticky_note_2_rounded,
                      color: AppColors.classicGold(isDark),
                      busy: _busy,
                      onTap: () => _addEntry('Note'),
                    ),
                  ),
                if (mBool(actions['canNote']) && mBool(actions['canComment']))
                  const SizedBox(width: 8),
                if (mBool(actions['canComment']))
                  Expanded(
                    child: MActionButton(
                      label: 'تعليق',
                      icon: Icons.comment_rounded,
                      color: AppColors.classicInfo(isDark),
                      busy: _busy,
                      onTap: () => _addEntry('Comment'),
                    ),
                  ),
              ],
            ),
          ],
          if (mBool(actions['canReopen'])) ...[
            const SizedBox(height: 8),
            MActionButton(
              label: 'إعادة المراجعة لمهندس التنفيذ',
              icon: Icons.replay_circle_filled_rounded,
              color: AppColors.classicWarning(isDark),
              busy: _busy,
              onTap: _reopen,
            ),
          ],
        ],
      ),
    );
  }

  Widget _entryCard(bool isDark, Map<String, dynamic> entry) {
    final textTheme = Theme.of(context).textTheme;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    mStatusBadge(isDark, entry['kindText']),
                    StatusBadge(
                      label: 'الجولة ${mInt(entry['roundNo'])}',
                      color: AppColors.classicText2(isDark),
                      small: true,
                    ),
                    if (mBool(entry['affectsCost']))
                      StatusBadge(
                        label: 'له أثر على التكلفة',
                        color: AppColors.classicWarning(isDark),
                        icon: Icons.warning_amber_rounded,
                        small: true,
                      ),
                  ],
                ),
              ),
              Text(
                mDateTimeText(entry['createdAt']),
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.classicHint(isDark),
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            mStr(entry['body']),
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.classicText(isDark),
              height: 1.6,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'بواسطة ${mStr(entry['createdBy'], 'غير مسجّل')}',
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.classicText2(isDark),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final entries = mList(_data['entries']);
    final products = mList(_data['products']);
    final ready = _data['ready'] != false;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'مراجعة الجوب أوردر',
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
                child: AppLoading(message: 'جارٍ تحميل المراجعة…'),
              )
            else if (_error != null)
              AppError(message: _error!, onRetry: _load)
            else ...[
              mAnchor(
                context,
                icon: Icons.rate_review_rounded,
                title:
                    'مراجعة ${mStr(_invoice['invoiceNumber'])} · الجولة ${mInt(_data['roundNo'])}',
                subtitle: mStr(_invoice['partyName']),
                trailing: mStatusBadge(true, _data['phaseText']),
              ),
              const SizedBox(height: 12),
              _invoicePicker(isDark),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _steps(isDark),
                    const SizedBox(height: 14),
                    Divider(
                        color: AppColors.classicBorder(isDark), height: 1),
                    const SizedBox(height: 10),
                    mInfoLine(context, isDark, 'مدير المصنع',
                        mStr(_data['factoryCloseText'], 'لم يُغلق')),
                    mInfoLine(context, isDark, 'مدير الإنتاج',
                        mStr(_data['productionCloseText'], 'لم يُغلق')),
                    mInfoLine(context, isDark, 'مهندس التصميم',
                        mStr(_people['designName'], 'لم يُستلم')),
                    mInfoLine(context, isDark, 'مهندس التنفيذ',
                        mStr(_people['executionName'], 'لم يُستلم')),
                    mInfoLine(context, isDark, 'موظف المبيعات',
                        mStr(_people['salesName'], 'غير مسجّل')),
                    mInfoLine(context, isDark, 'دورك',
                        mBool(_data['yourTurn'])
                            ? 'دورك الآن'
                            : 'ليس دورك الآن'),
                    mInfoLine(context, isDark, 'المطلوب الآن',
                        mStr(_data['requiredNow'])),
                    mInfoLine(context, isDark, 'المسؤول',
                        mStr(_data['responsible'])),
                    if (_data['lastEntry'] is Map)
                      mInfoLine(
                        context,
                        isDark,
                        'آخر حركة',
                        '${mStr(mMap(_data['lastEntry'])['kindText'])} · '
                        '${mStr(mMap(_data['lastEntry'])['createdBy'])} · '
                        '${mDateTimeText(mMap(_data['lastEntry'])['createdAt'])}',
                      ),
                    if (products.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final product in products)
                            StatusBadge(
                              label:
                                  '${mStr(product['productName'])} × ${mQty(product['quantity'])}',
                              color: AppColors.classicGold(isDark),
                              icon: Icons.chair_rounded,
                              small: true,
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: MActionButton(
                            label: 'ورقة الجوب أوردر',
                            icon: Icons.description_rounded,
                            color: AppColors.classicGold(isDark),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => JobOrderSheetScreen(
                                  invoiceId: _invoiceId,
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
                            label: 'أمر التنفيذ',
                            icon: Icons.assignment_turned_in_rounded,
                            color: AppColors.classicInfo(isDark),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ExecutionOrderDetailScreen(
                                  invoiceId: _invoiceId,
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
              ),
              const SizedBox(height: 12),
              if (!ready)
                AppCard(
                  child: Text(
                    mStr(_data['message'],
                        'مراجعة الجوب أوردر غير مهيأة بعد.'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicWarning(isDark),
                          fontWeight: FontWeight.w800,
                          height: 1.6,
                        ),
                  ),
                )
              else
                _actionsCard(isDark),
              const SizedBox(height: 16),
              AppSectionHeader(
                title: 'سجل المراجعة',
                subtitle: entries.isEmpty
                    ? 'لا حركات مسجلة بعد'
                    : 'آخر ${entries.length} حركة على هذه الفاتورة',
                icon: Icons.history_rounded,
                accent: AppColors.classicGold(isDark),
              ),
              const SizedBox(height: 10),
              if (entries.isEmpty)
                const AppEmpty(
                  message: 'سجل المراجعة فارغ',
                  hint: 'تظهر هنا الاستفسارات والإغلاقات ومتابعة العميل',
                  icon: Icons.history_rounded,
                )
              else
                for (final entry in entries.reversed) ...[
                  _entryCard(isDark, entry),
                  const SizedBox(height: 10),
                ],
            ],
          ],
        ),
      ),
    );
  }
}
