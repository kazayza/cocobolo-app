import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/maintenance_service.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';
import 'maintenance_common.dart';
import 'maintenance_plan_create_screen.dart';
import 'maintenance_plan_screen.dart';

/// تفاصيل أمر الصيانة — متحمّل التكلفة وبنودها، وعرض السعر
/// وفاتورة الصيانة (على العميل، ولا عرض سعر شرطًا لأي خطوة)،
/// وجزاء المتسبب أو الإعفاء (على الشركة، قبل الإغلاق)، وخطة
/// المراحل، وانتقالات الطابور والإغلاق. كل زر من علم خادم في
/// actions/capabilities، وكل مبلغ كما وصله محجوبًا بحسب
/// الدور — المبيعات لا ترى التكلفة الداخلية أبدًا.
class MaintenanceOrderDetailScreen extends StatefulWidget {
  final int maintenanceId;
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const MaintenanceOrderDetailScreen({
    super.key,
    required this.maintenanceId,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<MaintenanceOrderDetailScreen> createState() =>
      _MaintenanceOrderDetailScreenState();
}

class _MaintenanceOrderDetailScreenState
    extends State<MaintenanceOrderDetailScreen> {
  final MaintenanceService _service = MaintenanceService();

  Map<String, dynamic>? _order;
  Map<String, dynamic> _capabilities = {};
  bool _loading = true;
  String? _error;
  bool _busy = false;

  List<(int, String)> _employees = [];
  bool _employeesLoaded = false;

  // نماذج الأقسام
  String? _bearerChoice;
  int? _responsibleId;
  int? _handledById;
  String _costType = 'Materials';
  final TextEditingController _costAmount = TextEditingController();
  final TextEditingController _costDescription = TextEditingController();
  final TextEditingController _quoteAmount = TextEditingController();
  final TextEditingController _readyCost = TextEditingController();
  bool _penaltyWaive = false;
  final TextEditingController _penaltyAmount = TextEditingController();
  final TextEditingController _penaltyReason = TextEditingController();

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;
  Map<String, dynamic> get _actions => mMap(_order?['actions']);

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _order = mMap(snapshot['order']);
      _capabilities = mMap(snapshot['capabilities']);
      _syncForms();
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _costAmount.dispose();
    _costDescription.dispose();
    _quoteAmount.dispose();
    _readyCost.dispose();
    _penaltyAmount.dispose();
    _penaltyReason.dispose();
    super.dispose();
  }

  void _syncForms() {
    final order = _order;
    if (order == null) return;
    _bearerChoice = mStr(order['costBearer']).isEmpty
        ? _bearerChoice
        : mStr(order['costBearer']);
    _responsibleId = mInt(order['responsibleEmployeeId']) > 0
        ? mInt(order['responsibleEmployeeId'])
        : _responsibleId;
    _handledById = mInt(order['handledByEmployeeId']) > 0
        ? mInt(order['handledByEmployeeId'])
        : _handledById;
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getOrder(widget.maintenanceId);
      if (!mounted) return;
      setState(() {
        _order = mMap(data['order']);
        _capabilities = mMap(data['capabilities']);
        _syncForms();
        _loading = false;
      });
      _maybeLoadEmployees();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _maybeLoadEmployees() async {
    if (_employeesLoaded || _isDebug) return;
    final needs = mBool(_actions['canSetBearer']) ||
        mBool(_actions['canStart']) ||
        mBool(_actions['canReady']);
    if (!needs) return;
    try {
      final rows = await _service.getEmployees();
      if (!mounted) return;
      setState(() {
        _employees = [
          for (final row in rows)
            (mInt(row['employeeId']), mStr(row['fullName'], 'موظف')),
        ];
        _employeesLoaded = true;
      });
    } catch (_) {
      // فشل جلب الموظفين لا يحبس الشاشة؛ الخادم يتحقق عند الحفظ
    }
  }

  Future<void> _run(Future<Map<String, dynamic>> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await action();
      if (!mounted) return;
      mSnack(context, mStr(data['message'], 'تم'));
      await _load();
    } catch (e) {
      if (mounted) mSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  double? _amountOf(TextEditingController controller) {
    final text = controller.text.trim().replaceAll(',', '');
    if (text.isEmpty) return null;
    return double.tryParse(text);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final order = _order;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'أمر صيانة #${widget.maintenanceId}',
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
              icon: Icons.build_circle_rounded,
              title: order == null
                  ? 'أمر صيانة #${widget.maintenanceId}'
                  : '${mStr(order['partyName'], 'عميل')} — صيانة #${widget.maintenanceId}',
              subtitle: _loading
                  ? 'جارٍ تحميل أمر الصيانة…'
                  : order == null
                      ? ''
                      : '${mStr(order['statusName'], maintLabel(maintStatusLabels, order['status']))}'
                          ' — الموعد ${mDate(order['dueDate'])}',
              trailing: order == null
                  ? null
                  : Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.end,
                      children: [
                        maintStatusBadge(isDark, order),
                        if (maintDueBadge(isDark, order) != null)
                          maintDueBadge(isDark, order)!,
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل أمر الصيانة…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else if (order == null || order.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: AppEmpty(
                  message: 'أمر الصيانة غير موجود',
                  icon: Icons.build_circle_rounded,
                ),
              )
            else
              ..._sections(isDark, order),
          ],
        ),
      ),
    );
  }

  List<Widget> _sections(bool isDark, Map<String, dynamic> order) {
    return [
      _summarySection(isDark, order),
      const SizedBox(height: 12),
      _bearerSection(isDark, order),
      if (_showCostSection(order)) ...[
        const SizedBox(height: 12),
        _costSection(isDark, order),
      ],
      if (_showQuoteSection(order)) ...[
        const SizedBox(height: 12),
        _quoteSection(isDark, order),
      ],
      if (_showPenaltySection(order)) ...[
        const SizedBox(height: 12),
        _penaltySection(isDark, order),
      ],
      const SizedBox(height: 12),
      _planSection(isDark, order),
      if (_transitionButtons(isDark, order).isNotEmpty) ...[
        const SizedBox(height: 12),
        _actionsSection(isDark, order),
      ],
    ];
  }

  // ═══ الملخص ═══

  Widget _summarySection(bool isDark, Map<String, dynamic> order) {
    final dueBadge = maintDueBadge(isDark, order);
    final bearerBadge = maintBearerBadge(isDark, order);
    return MaintSection(
      title: 'بيانات الأمر',
      icon: Icons.assignment_rounded,
      trailing: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          maintSourceBadge(isDark, order),
          if (bearerBadge != null) bearerBadge,
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          mInfoLine(context, isDark, 'العميل',
              mStr(order['partyName'], 'عميل'),
              strong: true),
          if (mStr(order['productName']).isNotEmpty)
            mInfoLine(context, isDark, 'المنتج', mStr(order['productName'])),
          mInfoLine(context, isDark, 'وصف العيب',
              mStr(order['issueDescription'], '—')),
          mInfoLine(
            context,
            isDark,
            'تصنيف العيب',
            mStr(order['reasonClassName'],
                maintLabel(maintReasonLabels, order['reasonClass'])),
          ),
          mInfoLine(context, isDark, 'فاتورة البيع',
              mStr(order['transactionRef'], '—')),
          if (mNum(order['quantity']) > 1)
            mInfoLine(context, isDark, 'الكمية', mQty(order['quantity'])),
          mInfoLine(context, isDark, 'تاريخ الإنشاء',
              mDateTimeText(order['createdAt'])),
          mInfoLine(context, isDark, 'موعد الحل', mDate(order['dueDate']),
              strong: true),
          if (dueBadge != null) ...[
            const SizedBox(height: 6),
            dueBadge,
          ],
          mInfoLine(context, isDark, 'العمر', '${mInt(order['ageDays'])} يوم'),
          if (mStr(order['handledByEmployeeName']).isNotEmpty)
            mInfoLine(context, isDark, 'العامل',
                mStr(order['handledByEmployeeName'])),
          if (mStr(order['responsibleEmployeeName']).isNotEmpty)
            mInfoLine(context, isDark, 'المتسبب',
                mStr(order['responsibleEmployeeName'])),
          if (mStr(order['createdBy']).isNotEmpty)
            mInfoLine(context, isDark, 'أنشأه', mStr(order['createdBy'])),
          if (order['startedAt'] != null)
            mInfoLine(context, isDark, 'بدأت الصيانة',
                mDateTimeText(order['startedAt'])),
          if (order['readyAt'] != null)
            mInfoLine(context, isDark, 'جاهز منذ',
                mDateTimeText(order['readyAt'])),
          if (order['clientDeliveredAt'] != null)
            mInfoLine(context, isDark, 'سُلّم للعميل',
                mDateTimeText(order['clientDeliveredAt'])),
          if (order['closedAt'] != null)
            mInfoLine(
                context, isDark, 'أُغلق', mDateTimeText(order['closedAt'])),
          if (mStr(order['resolutionNotes']).isNotEmpty)
            mInfoLine(context, isDark, 'ملحوظات الإغلاق',
                mStr(order['resolutionNotes'])),
          if (mStr(order['deliveryOverrideBy']).isNotEmpty)
            mInfoLine(context, isDark, 'تجاوز شرط السداد بموافقة',
                mStr(order['deliveryOverrideBy'])),
          if (maintHasAmount(order['chargeAmount']))
            mInfoLine(
              context,
              isDark,
              'رسم إضافي',
              '${maintMoney(order['chargeAmount'])}'
                  '${mStr(order['chargeStatus']).isNotEmpty ? ' — ${mStr(order['chargeStatus'])}' : ''}',
            ),
        ],
      ),
    );
  }

  // ═══ متحمّل التكلفة ═══

  Widget _bearerSection(bool isDark, Map<String, dynamic> order) {
    final bearer = mStr(order['costBearer']);
    final canSet = mBool(_actions['canSetBearer']);
    return MaintSection(
      title: 'متحمّل التكلفة',
      icon: Icons.account_balance_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            bearer == 'Company'
                ? 'على الشركة — مستند داخلي «أمر صيانة على الشركة» يُحمَّل على فاتورة البيع، ولا فاتورة صفرية للعميل.'
                : bearer == 'Client'
                    ? 'على العميل — فاتورة بيع صيانة مستقلة عند موافقته على عرض السعر، ولا عرض سعر شرطًا لبدء الإصلاح.'
                    : 'لم يُحدَّد بعد — التكلفة موجودة دائمًا: على الشركة أو على العميل، ولا جاهزية قبل تحديدها.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText(isDark),
                  fontSize: 13,
                  height: 1.6,
                ),
          ),
          if (canSet) ...[
            const SizedBox(height: 12),
            MSegmented(
              options: const [
                ('Company', 'على الشركة', Icons.business_rounded),
                ('Client', 'على العميل', Icons.person_rounded),
              ],
              value: _bearerChoice ?? '',
              onChanged: (value) => setState(() => _bearerChoice = value),
            ),
            if (_bearerChoice == 'Company') ...[
              const SizedBox(height: 12),
              MaintIdDropdown(
                label: 'المتسبب (لجزاء الصيانة على الشركة)',
                value: _responsibleId,
                options: _employees,
                hint: 'اختر المتسبب',
                onChanged: (value) => setState(() => _responsibleId = value),
              ),
            ],
            const SizedBox(height: 12),
            MActionButton(
              label: 'حفظ متحمّل التكلفة',
              icon: Icons.save_rounded,
              color: AppColors.classicGold(isDark),
              busy: _busy,
              onTap: _bearerChoice == null
                  ? null
                  : () => _run(
                        () => _service.setBearer(
                          widget.maintenanceId,
                          bearer: _bearerChoice!,
                          responsibleEmployeeId:
                              _bearerChoice == 'Company' ? _responsibleId : null,
                        ),
                      ),
            ),
          ],
        ],
      ),
    );
  }

  // ═══ بنود التكلفة الداخلية ═══

  bool _showCostSection(Map<String, dynamic> order) =>
      mBool(_capabilities['canSeeRepairCost']) ||
      maintHasAmount(order['repairCost']);

  Widget _costSection(bool isDark, Map<String, dynamic> order) {
    final lines = mList(order['costLines']);
    final canEdit = mBool(_actions['canEditCost']);
    return MaintSection(
      title: 'تكلفة الإصلاح الداخلية',
      icon: Icons.receipt_long_rounded,
      trailing: maintHasAmount(order['repairCost'])
          ? StatusBadge(
              label: maintMoney(order['repairCost']),
              color: AppColors.classicGold(isDark),
              icon: Icons.payments_rounded,
              small: true,
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (lines.isEmpty)
            Text(
              'لا بنود تكلفة مسجلة بعد — خامات ومصنعية ونقل وغيرها.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 13,
                    height: 1.6,
                  ),
            )
          else
            for (final line in lines) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          [
                            mStr(line['lineTypeName'],
                                maintLabel(maintCostLineLabels, line['lineType'])),
                            if (mStr(line['description']).isNotEmpty)
                              mStr(line['description']),
                          ].join(' — '),
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: AppColors.classicText(isDark),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                        if (mStr(line['createdBy']).isNotEmpty)
                          Text(
                            '${mStr(line['createdBy'])} — ${mDate(line['createdAt'])}',
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: AppColors.classicText2(isDark),
                                      fontSize: 11.5,
                                    ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    maintMoney(line['amount']),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicGold(isDark),
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                  if (canEdit)
                    IconButton(
                      tooltip: 'حذف البند',
                      constraints:
                          const BoxConstraints(minWidth: 44, minHeight: 44),
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 19,
                        color: AppColors.classicError(isDark),
                      ),
                      onPressed: _busy
                          ? null
                          : () async {
                              final ok = await maintConfirm(
                                context,
                                icon: Icons.delete_outline_rounded,
                                title: 'حذف بند التكلفة',
                                body:
                                    'سيُحذف البند وتُعاد حساب تكلفة الإصلاح من باقي البنود.',
                                confirmLabel: 'حذف',
                                danger: true,
                              );
                              if (ok && mounted) {
                                await _run(() =>
                                    _service.deleteCostLine(mInt(line['id'])));
                              }
                            },
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          if (maintHasAmount(order['costLinesTotal']) && lines.isNotEmpty)
            mInfoLine(context, isDark, 'إجمالي البنود',
                maintMoney(order['costLinesTotal']),
                strong: true),
          if (mStr(order['repairCostNotes']).isNotEmpty)
            mInfoLine(context, isDark, 'ملحوظات التكلفة',
                mStr(order['repairCostNotes'])),
          if (canEdit) ...[
            const SizedBox(height: 12),
            MDropdown(
              label: 'نوع البند',
              value: maintCostLineLabels[_costType],
              options: maintCostLineLabels.values.toList(),
              hint: 'اختر النوع',
              onChanged: (label) {
                if (label == null) return;
                setState(() {
                  _costType = maintCostLineLabels.entries
                      .firstWhere((e) => e.value == label)
                      .key;
                });
              },
            ),
            const SizedBox(height: 12),
            MTextField(
              label: 'المبلغ',
              controller: _costAmount,
              hint: '0.00',
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              requiredMark: true,
            ),
            const SizedBox(height: 12),
            MTextField(
              label: 'الوصف',
              controller: _costDescription,
              hint: 'وصف اختياري للبند',
            ),
            const SizedBox(height: 12),
            MActionButton(
              label: 'إضافة بند تكلفة',
              icon: Icons.add_rounded,
              color: AppColors.classicGold(isDark),
              busy: _busy,
              onTap: () {
                final amount = _amountOf(_costAmount);
                if (amount == null || amount <= 0) {
                  mSnack(context, 'اكتب مبلغ بند التكلفة', error: true);
                  return;
                }
                _run(() async {
                  final data = await _service.addCostLine(
                    widget.maintenanceId,
                    lineType: _costType,
                    amount: amount,
                    description: _costDescription.text,
                  );
                  _costAmount.clear();
                  _costDescription.clear();
                  return data;
                });
              },
            ),
          ],
        ],
      ),
    );
  }

  // ═══ عرض السعر وفاتورة الصيانة ═══

  bool _showQuoteSection(Map<String, dynamic> order) =>
      mStr(order['costBearer']) == 'Client' ||
      mBool(_actions['canQuote']) ||
      mBool(_actions['canRecordQuoteDecision']);

  Widget _quoteSection(bool isDark, Map<String, dynamic> order) {
    final quoteStatus = mStr(order['quoteStatus']);
    return MaintSection(
      title: 'عرض السعر وفاتورة الصيانة',
      icon: Icons.request_quote_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'عرض السعر اختياري — لا شرطًا لخطة المراحل ولا لبدء الإصلاح ولا للإغلاق. '
            'موافقة العميل تصدر فاتورة بيع صيانة مستقلة.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 12.5,
                  height: 1.6,
                ),
          ),
          const SizedBox(height: 8),
          if (maintHasAmount(order['quoteAmount']))
            mInfoLine(context, isDark, 'مبلغ عرض السعر',
                maintMoney(order['quoteAmount']),
                strong: true),
          mInfoLine(
            context,
            isDark,
            'حالة عرض السعر',
            mStr(order['quoteStatusName'],
                quoteStatus.isEmpty ? 'لا عرض سعر بعد' : quoteStatus),
          ),
          if (mStr(order['quoteDecidedBy']).isNotEmpty)
            mInfoLine(context, isDark, 'سجّل القرار',
                '${mStr(order['quoteDecidedBy'])} — ${mDateTimeText(order['quoteDecidedAt'])}'),
          if (mStr(order['maintenanceInvoiceRef']).isNotEmpty)
            mInfoLine(context, isDark, 'فاتورة الصيانة',
                mStr(order['maintenanceInvoiceRef']),
                strong: true),
          if (maintHasAmount(order['maintenanceInvoiceRemaining']))
            mInfoLine(context, isDark, 'متبقي فاتورة الصيانة',
                maintMoney(order['maintenanceInvoiceRemaining'])),
          if (mBool(_actions['canQuote'])) ...[
            const SizedBox(height: 12),
            MTextField(
              label: 'مبلغ عرض السعر للعميل',
              controller: _quoteAmount,
              hint: '0.00',
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              requiredMark: true,
            ),
            const SizedBox(height: 12),
            MActionButton(
              label: 'تسجيل عرض السعر',
              icon: Icons.request_quote_rounded,
              color: AppColors.classicGold(isDark),
              busy: _busy,
              onTap: () {
                final amount = _amountOf(_quoteAmount);
                if (amount == null || amount <= 0) {
                  mSnack(context, 'اكتب مبلغ عرض السعر', error: true);
                  return;
                }
                _run(() async {
                  final data = await _service.setQuote(
                    widget.maintenanceId,
                    amount: amount,
                  );
                  _quoteAmount.clear();
                  return data;
                });
              },
            ),
          ],
          if (mBool(_actions['canLinkPaidInvoice'])) ...[
            const SizedBox(height: 10),
            MActionButton(
              label: 'ربط الفاتورة الموجودة المدفوعة بالكامل',
              icon: Icons.link_rounded,
              color: AppColors.classicSuccess(isDark),
              busy: _busy,
              onTap: () async {
                final ok = await maintConfirm(
                  context,
                  icon: Icons.link_rounded,
                  title: 'ربط فاتورة موجودة',
                  body:
                      'الفاتورة المرتبطة بالأمر مدفوعة بالكامل — ستُربط فاتورةَ صيانة ويُعتمد عرض السعر بإجماليها بلا فاتورة مكررة.',
                  confirmLabel: 'ربط الفاتورة',
                );
                if (ok && mounted) {
                  await _run(() => _service.linkPaidInvoice(widget.maintenanceId));
                }
              },
            ),
          ],
          if (mBool(_actions['canRecordQuoteDecision'])) ...[
            const SizedBox(height: 10),
            MaintActionGrid(
              buttons: [
                MActionButton(
                  label: 'وافق العميل',
                  icon: Icons.check_circle_rounded,
                  color: AppColors.classicSuccess(isDark),
                  busy: _busy,
                  onTap: () async {
                    final ok = await maintConfirm(
                      context,
                      icon: Icons.check_circle_rounded,
                      title: 'موافقة العميل',
                      body:
                          'ستصدر فاتورة بيع صيانة مستقلة بمبلغ عرض السعر ويمكن بدء الإصلاح.',
                      confirmLabel: 'تسجيل الموافقة',
                    );
                    if (ok && mounted) {
                      await _run(() => _service.decideQuote(
                            widget.maintenanceId,
                            approved: true,
                          ));
                    }
                  },
                ),
                MActionButton(
                  label: 'رفض العميل',
                  icon: Icons.cancel_rounded,
                  color: AppColors.classicError(isDark),
                  busy: _busy,
                  onTap: () async {
                    final ok = await maintConfirm(
                      context,
                      icon: Icons.cancel_rounded,
                      title: 'رفض العميل',
                      body: 'سيُغلق أمر الصيانة بلا إصلاح.',
                      confirmLabel: 'تسجيل الرفض',
                      danger: true,
                    );
                    if (ok && mounted) {
                      await _run(() => _service.decideQuote(
                            widget.maintenanceId,
                            approved: false,
                          ));
                    }
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ═══ جزاء المتسبب ═══

  bool _showPenaltySection(Map<String, dynamic> order) =>
      mStr(order['costBearer']) == 'Company' ||
      mBool(_actions['canDecidePenalty']);

  Widget _penaltySection(bool isDark, Map<String, dynamic> order) {
    final decision = mStr(order['penaltyDecision']);
    return MaintSection(
      title: 'جزاء المتسبب',
      icon: Icons.gavel_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            decision.isEmpty
                ? 'الصيانة على الشركة لا تُغلق قبل حسم الجزاء على المتسبب أو الإعفاء منه بسبب مكتوب.'
                : 'حُسم جزاء هذا الأمر.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 12.5,
                  height: 1.6,
                ),
          ),
          const SizedBox(height: 8),
          mInfoLine(context, isDark, 'المتسبب',
              mStr(order['responsibleEmployeeName'], 'غير محدد بعد')),
          mInfoLine(
            context,
            isDark,
            'القرار',
            mStr(order['penaltyDecisionName'],
                decision.isEmpty ? 'بانتظار الحسم' : decision),
            strong: decision.isNotEmpty,
          ),
          if (mStr(order['penaltyWaiveReason']).isNotEmpty)
            mInfoLine(context, isDark, 'سبب الإعفاء',
                mStr(order['penaltyWaiveReason'])),
          if (mStr(order['penaltyDecidedBy']).isNotEmpty)
            mInfoLine(context, isDark, 'حسمه',
                '${mStr(order['penaltyDecidedBy'])} — ${mDateTimeText(order['penaltyDecidedAt'])}'),
          if (mBool(_actions['canDecidePenalty'])) ...[
            const SizedBox(height: 12),
            MSegmented(
              options: const [
                ('penalty', 'جزاء على المتسبب', Icons.gavel_rounded),
                ('waived', 'إعفاء', Icons.handshake_rounded),
              ],
              value: _penaltyWaive ? 'waived' : 'penalty',
              onChanged: (value) =>
                  setState(() => _penaltyWaive = value == 'waived'),
            ),
            const SizedBox(height: 12),
            if (!_penaltyWaive) ...[
              MTextField(
                label: 'مبلغ الجزاء',
                controller: _penaltyAmount,
                hint: '0.00',
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                requiredMark: true,
              ),
              const SizedBox(height: 12),
            ],
            MTextField(
              label: _penaltyWaive ? 'سبب الإعفاء' : 'سبب الجزاء (اختياري)',
              controller: _penaltyReason,
              hint: _penaltyWaive ? 'سبب مكتوب للإعفاء' : 'ملحوظة اختيارية',
              maxLines: 2,
              requiredMark: _penaltyWaive,
            ),
            const SizedBox(height: 12),
            MActionButton(
              label: _penaltyWaive ? 'تسجيل الإعفاء' : 'تسجيل الجزاء',
              icon: Icons.gavel_rounded,
              color: _penaltyWaive
                  ? AppColors.classicSuccess(isDark)
                  : AppColors.classicWarning(isDark),
              busy: _busy,
              onTap: () {
                if (_penaltyWaive) {
                  if (_penaltyReason.text.trim().isEmpty) {
                    mSnack(context, 'سبب الإعفاء إلزامي', error: true);
                    return;
                  }
                  _run(() => _service.decidePenalty(
                        widget.maintenanceId,
                        waive: true,
                        reason: _penaltyReason.text,
                      ));
                } else {
                  final amount = _amountOf(_penaltyAmount);
                  if (amount == null || amount <= 0) {
                    mSnack(context, 'اكتب مبلغ الجزاء', error: true);
                    return;
                  }
                  _run(() => _service.decidePenalty(
                        widget.maintenanceId,
                        waive: false,
                        amount: amount,
                        reason: _penaltyReason.text,
                      ));
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  // ═══ خطة المراحل ═══

  Widget _planSection(bool isDark, Map<String, dynamic> order) {
    final planId = mInt(order['planId']);
    return MaintSection(
      title: 'خطة مراحل الصيانة',
      icon: Icons.account_tree_rounded,
      trailing: planId > 0 ? mMaintenanceBadge(isDark) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            planId > 0
                ? 'لهذا الأمر خطة مراحل موسومة «صيانة» في متابعة المراحل — لا إغلاق قبل انتهاء مراحلها.'
                : 'لا خطة مراحل بعد — تُنشأ بالمراحل اللازمة فقط من العشر الثابتة، ولا عرض سعر شرطًا لها.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.classicText2(isDark),
                  fontSize: 12.5,
                  height: 1.6,
                ),
          ),
          if (planId > 0 && mBool(_actions['canViewPlan'])) ...[
            const SizedBox(height: 12),
            MActionButton(
              label: 'فتح خطة المراحل',
              icon: Icons.account_tree_rounded,
              color: AppColors.classicGold(isDark),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MaintenancePlanScreen(
                      planId: planId,
                      userId: widget.userId,
                      username: widget.username,
                    ),
                  ),
                );
                if (mounted) _load();
              },
            ),
          ],
          if (planId == 0 && mBool(_actions['canCreatePlan'])) ...[
            const SizedBox(height: 12),
            MActionButton(
              label: 'إنشاء خطة مراحل',
              icon: Icons.add_rounded,
              color: AppColors.classicGold(isDark),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MaintenancePlanCreateScreen(
                      maintenanceId: widget.maintenanceId,
                      userId: widget.userId,
                      username: widget.username,
                      clientName: mStr(order['partyName']),
                    ),
                  ),
                );
                if (mounted) _load();
              },
            ),
          ],
        ],
      ),
    );
  }

  // ═══ انتقالات الطابور والإغلاق ═══

  Widget _actionsSection(bool isDark, Map<String, dynamic> order) {
    final needsWorker =
        mBool(_actions['canStart']) || mBool(_actions['canReady']);
    return MaintSection(
      title: 'إجراءات الأمر',
      icon: Icons.playlist_add_check_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (needsWorker) ...[
            MaintIdDropdown(
              label: 'العامل القائم بالإصلاح',
              value: _handledById,
              options: _employees,
              hint: 'اختر العامل (اختياري)',
              onChanged: (value) => setState(() => _handledById = value),
            ),
            const SizedBox(height: 12),
          ],
          if (mBool(_actions['canReady']) &&
              mBool(_capabilities['canSeeRepairCost'])) ...[
            MTextField(
              label: 'تكلفة الإصلاح عند الجاهزية (اختياري)',
              controller: _readyCost,
              hint: 'تُترك فارغة إن سُجّلت بنودها',
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 12),
          ],
          MaintActionGrid(buttons: _transitionButtons(isDark, order)),
        ],
      ),
    );
  }

  List<Widget> _transitionButtons(bool isDark, Map<String, dynamic> order) {
    return [
      if (mBool(_actions['canStart']))
        MActionButton(
          label: 'بدء الصيانة',
          icon: Icons.play_circle_rounded,
          color: AppColors.classicInfo(isDark),
          busy: _busy,
          onTap: () => _run(
            () => _service.transition(
              widget.maintenanceId,
              'start',
              body: {
                if (_handledById != null)
                  'handledByEmployeeId': _handledById,
              },
            ),
          ),
        ),
      if (mBool(_actions['canReady']))
        MActionButton(
          label: 'جاهز لإعادة التسليم',
          icon: Icons.inventory_2_rounded,
          color: AppColors.classicGold(isDark),
          busy: _busy,
          onTap: () async {
            final ok = await maintConfirm(
              context,
              icon: Icons.inventory_2_rounded,
              title: 'جاهز لإعادة التسليم',
              body:
                  'سيُعلَّم الأمر جاهزًا ويُشعر البائع ومسؤول التسليمات. لا جاهزية قبل تحديد متحمّل التكلفة وانتهاء مراحل الخطة إن وُجدت.',
              confirmLabel: 'تعليم الجاهزية',
            );
            if (!ok || !mounted) return;
            final cost = _amountOf(_readyCost);
            await _run(
              () => _service.transition(
                widget.maintenanceId,
                'ready',
                body: {
                  if (_handledById != null)
                    'handledByEmployeeId': _handledById,
                  if (cost != null) 'repairCost': cost,
                },
              ),
            );
          },
        ),
      if (mBool(_actions['canCloseOrder']))
        MActionButton(
          label: 'تسليم للعميل وإغلاق',
          icon: Icons.verified_rounded,
          color: AppColors.classicSuccess(isDark),
          busy: _busy,
          onTap: () => _closeOrderFlow(order),
        ),
      if (mBool(_actions['canUnrepairable']))
        MActionButton(
          label: 'تعذّر إصلاحه',
          icon: Icons.block_rounded,
          color: AppColors.classicError(isDark),
          busy: _busy,
          onTap: () async {
            final notes = await maintTextPrompt(
              context,
              icon: Icons.block_rounded,
              title: 'تعذّر إصلاحه',
              label: 'ملحوظات التعذّر (اختياري)',
              confirmLabel: 'تعليم التعذّر',
              required: false,
              danger: true,
            );
            if (notes == null || !mounted) return;
            await _run(
              () => _service.transition(
                widget.maintenanceId,
                'unrepairable',
                body: {if (notes.isNotEmpty) 'notes': notes},
              ),
            );
          },
        ),
      if (mBool(_actions['canCloseByReplacement']))
        MActionButton(
          label: 'إغلاق باستبدال',
          icon: Icons.swap_horiz_rounded,
          color: AppColors.classicInfo(isDark),
          busy: _busy,
          onTap: () async {
            final notes = await maintTextPrompt(
              context,
              icon: Icons.swap_horiz_rounded,
              title: 'إغلاق باستبدال',
              label: 'ملحوظات الاستبدال (اختياري)',
              confirmLabel: 'الإغلاق باستبدال',
              required: false,
            );
            if (notes == null || !mounted) return;
            await _run(
              () => _service.transition(
                widget.maintenanceId,
                'close-replacement',
                body: {if (notes.isNotEmpty) 'notes': notes},
              ),
            );
          },
        ),
      if (mBool(_actions['canCloseByCredit']))
        MActionButton(
          label: 'إغلاق بردّ نهائي',
          icon: Icons.account_balance_wallet_rounded,
          color: AppColors.classicInfo(isDark),
          busy: _busy,
          onTap: () async {
            final notes = await maintTextPrompt(
              context,
              icon: Icons.account_balance_wallet_rounded,
              title: 'إغلاق بردّ نهائي/رصيد',
              label: 'ملحوظات التسوية (اختياري)',
              confirmLabel: 'الإغلاق بردّ نهائي',
              required: false,
            );
            if (notes == null || !mounted) return;
            await _run(
              () => _service.transition(
                widget.maintenanceId,
                'close-credit',
                body: {if (notes.isNotEmpty) 'notes': notes},
              ),
            );
          },
        ),
      if (mBool(_actions['canReclassify']))
        MActionButton(
          label: 'إعادة تصنيف العيب',
          icon: Icons.category_rounded,
          color: AppColors.classicWarning(isDark),
          busy: _busy,
          onTap: () => _reclassifyFlow(order),
        ),
      if (mBool(_actions['canCancel']))
        MActionButton(
          label: 'إلغاء الطلب',
          icon: Icons.cancel_rounded,
          color: AppColors.classicError(isDark),
          busy: _busy,
          onTap: () async {
            final reason = await maintTextPrompt(
              context,
              icon: Icons.cancel_rounded,
              title: 'إلغاء طلب الصيانة',
              label: 'سبب الإلغاء',
              confirmLabel: 'إلغاء الطلب',
              danger: true,
            );
            if (reason == null || reason.isEmpty || !mounted) return;
            await _run(
              () => _service.transition(
                widget.maintenanceId,
                'cancel',
                body: {'reason': reason},
              ),
            );
          },
        ),
    ];
  }

  Future<void> _closeOrderFlow(Map<String, dynamic> order) async {
    final remaining = maintHasAmount(order['maintenanceInvoiceRemaining'])
        ? mNum(order['maintenanceInvoiceRemaining'])
        : 0;
    final needsOverride = mStr(order['costBearer']) == 'Client' &&
        mInt(order['maintenanceInvoiceId']) > 0 &&
        remaining > 0;
    final canOverride = mBool(_actions['canOverridePayment']);
    final ok = await maintConfirm(
      context,
      icon: Icons.verified_rounded,
      title: 'تسليم للعميل وإغلاق',
      body: needsOverride
          ? 'فاتورة الصيانة عليها متبقٍّ ${maintMoney(remaining)} — التسليم بعد السداد'
              '${canOverride ? ' أو بتجاوز بموافقتك كمدير حسابات/مدير، وسيُوثَّق اسمك.' : ' أو بموافقة مدير الحسابات.'}'
          : 'سيُسلَّم الإصلاح للعميل ويُغلق الأمر. الصيانة على الشركة لا تُغلق قبل حسم الجزاء أو الإعفاء.',
      confirmLabel: needsOverride && canOverride
          ? 'التسليم مع التجاوز'
          : 'التسليم والإغلاق',
    );
    if (!ok || !mounted) return;
    await _run(
      () => _service.closeOrder(
        widget.maintenanceId,
        paymentOverride: needsOverride && canOverride,
      ),
    );
  }

  Future<void> _reclassifyFlow(Map<String, dynamic> order) async {
    final current = mStr(order['reasonClass']);
    final options = maintReasonLabels.entries
        .where((e) => e.key != current)
        .toList();
    String? chosen = options.isEmpty ? null : options.first.key;
    final reasonController = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
          return AlertDialog(
            backgroundColor: AppColors.classicCard(isDark),
            title: Text(
              'إعادة تصنيف العيب',
              style: Theme.of(dialogContext).textTheme.titleMedium?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontWeight: FontWeight.w800,
                  ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'التصنيف الحالي: ${maintLabel(maintReasonLabels, current)} — '
                    'إعادة التصنيف توزّع المسؤولية وتُوثَّق بسببها في التدقيق.',
                    style: Theme.of(dialogContext)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(
                          color: AppColors.classicText2(isDark),
                          fontSize: 13,
                          height: 1.6,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final option in options)
                        MChip(
                          label: option.value,
                          active: chosen == option.key,
                          onTap: () =>
                              setDialogState(() => chosen = option.key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  MTextField(
                    label: 'سبب إعادة التصنيف',
                    controller: reasonController,
                    maxLines: 2,
                    requiredMark: true,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('تراجع'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.gold,
                  foregroundColor: AppColors.navy,
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('إعادة التصنيف'),
              ),
            ],
          );
        },
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (result != true || chosen == null || !mounted) return;
    if (reason.isEmpty) {
      mSnack(context, 'سبب إعادة التصنيف إلزامي', error: true);
      return;
    }
    await _run(
      () => _service.transition(
        widget.maintenanceId,
        'reclassify',
        body: {'newClass': chosen, 'reason': reason},
      ),
    );
  }
}
