import 'package:flutter/material.dart';

import '../../core/network/api_client.dart';
import '../../services/app_colors.dart';
import '../../services/crm_reports_service.dart';
import '../../services/design_tokens.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'crm_common.dart';

/// ملف العميل الموحد — مرآة /crm/customers في الويب: بحث بالاسم
/// أو الهاتف ثم بطاقة العميل بإحصاءاتها وخطها الزمني وفرصها
/// وتواصلاتها ومهامها، وتبويبات الفواتير وعروض الأسعار والشكاوى
/// بصلاحياتها. التكلفة والربح داخل العروض لأصحاب التكلفة فقط
/// ولا يصلان غيرهم من الخادم أصلًا.
class CrmClientFileScreen extends StatefulWidget {
  final int userId;
  final String username;
  final int? initialPartyId;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const CrmClientFileScreen({
    super.key,
    required this.userId,
    required this.username,
    this.initialPartyId,
    this.debugSnapshot,
  });

  @override
  State<CrmClientFileScreen> createState() => _CrmClientFileScreenState();
}

class _CrmClientFileScreenState extends State<CrmClientFileScreen> {
  final CrmReportsService _service = CrmReportsService();
  final TextEditingController _search = TextEditingController();

  List<Map<String, dynamic>> _results = [];
  bool _searching = false;
  String? _searchError;

  Map<String, dynamic>? _file;
  bool _loadingFile = false;
  String? _fileError;
  String _tab = 'overview';

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _file = snapshot;
    } else if (widget.initialPartyId != null) {
      _openFile(widget.initialPartyId!);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _runSearch() async {
    final query = _search.text.trim();
    if (query.length < 2) {
      setState(() => _results = []);
      return;
    }
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final results = await _service.searchCustomers(query);
      if (!mounted) return;
      setState(() {
        _results = results;
        _searching = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _searchError = e.message;
        _searching = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searchError = 'تعذر البحث عن العملاء';
        _searching = false;
      });
    }
  }

  Future<void> _openFile(int partyId) async {
    setState(() {
      _loadingFile = true;
      _fileError = null;
      _tab = 'overview';
    });
    try {
      final file = await _service.getClientFile(partyId);
      if (!mounted) return;
      setState(() {
        _file = file;
        _loadingFile = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _fileError = e.message;
        _loadingFile = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _fileError = 'تعذر تحميل ملف العميل';
        _loadingFile = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final party = mMap(_file?['party']);
    return Scaffold(
      drawer: AppDrawer(
        userId: widget.userId,
        username: widget.username,
        currentRoute: 'frmClientCard',
      ),
      appBar: mAppBar(
        context,
        title: _file == null ? 'مركز بحث ومتابعة العملاء' : 'بطاقة العميل',
        drawer: _file == null,
      ),
      backgroundColor: AppColors.classicBg(isDark),
      body: _loadingFile
          ? const AppLoading()
          : _fileError != null
              ? AppError(
                  message: _fileError!,
                  onRetry: () => setState(() => _fileError = null),
                )
              : _file == null
                  ? _searchBody(context)
                  : _fileBody(context, party),
    );
  }

  Widget _searchBody(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        mAnchor(
          context,
          icon: Icons.contact_page_rounded,
          title: 'مركز بحث ومتابعة العملاء',
          subtitle:
              'ابحث بالاسم أو رقم الهاتف لفتح ملف العميل الموحد: '
              'فرصه وتواصلاته ومهامه وفواتيره وعروضه وشكاواه',
        ),
        const SizedBox(height: 14),
        MSearchBar(
          controller: _search,
          hint: 'اسم العميل أو رقم الهاتف',
          onSearch: _runSearch,
          onChanged: (_) => _runSearch(),
        ),
        const SizedBox(height: 14),
        if (_searching)
          const AppLoading()
        else if (_searchError != null)
          AppError(message: _searchError!, onRetry: _runSearch)
        else if (_search.text.trim().length >= 2 && _results.isEmpty)
          const AppEmpty(
            message: 'لا يوجد عميل مطابق لبحثك',
            icon: Icons.person_search_rounded,
          )
        else
          for (final customer in _results)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: AppColors.classicCard(isDark),
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.classicBorder(isDark)),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.md),
                onTap: () => _openFile(mInt(customer['partyId'])),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              mStr(customer['partyName'], '—'),
                              style: textTheme.bodyMedium?.copyWith(
                                color: AppColors.classicText(isDark),
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Wrap(
                              spacing: 10,
                              children: [
                                if (mStr(customer['phone']).isNotEmpty)
                                  Text(
                                    mStr(customer['phone']),
                                    style: textTheme.bodySmall?.copyWith(
                                      color: AppColors.classicText2(isDark),
                                      fontSize: 12,
                                    ),
                                  ),
                                if (mStr(customer['city']).isNotEmpty)
                                  Text(
                                    mStr(customer['city']),
                                    style: textTheme.bodySmall?.copyWith(
                                      color: AppColors.classicText2(isDark),
                                      fontSize: 12,
                                    ),
                                  ),
                                if (mStr(customer['customerStage']).isNotEmpty)
                                  Text(
                                    mStr(customer['customerStage']),
                                    style: textTheme.bodySmall?.copyWith(
                                      color: AppColors.classicText2(isDark),
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (customer['isB2b'] == true)
                        StatusBadge(
                          label: 'شركة B2B',
                          color: AppColors.classicInfo(isDark),
                          small: true,
                        ),
                      Icon(
                        Icons.chevron_left_rounded,
                        color: AppColors.classicText2(isDark),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }

  List<(String, String, IconData)> get _tabs {
    final permissions = mMap(_file?['permissions']);
    return [
      ('overview', 'نظرة عامة', Icons.dashboard_rounded),
      ('timeline', 'الخط الزمني', Icons.timeline_rounded),
      ('opportunities', 'الفرص', Icons.trending_up_rounded),
      ('interactions', 'التواصلات', Icons.forum_rounded),
      ('tasks', 'المهام', Icons.task_alt_rounded),
      if (permissions['canViewInvoices'] == true)
        ('invoices', 'الفواتير', Icons.receipt_long_rounded),
      if (permissions['canViewQuotations'] == true)
        ('quotations', 'عروض الأسعار', Icons.request_quote_rounded),
      if (permissions['canViewComplaints'] == true)
        ('complaints', 'الشكاوى', Icons.report_problem_rounded),
    ];
  }

  Widget _fileBody(BuildContext context, Map<String, dynamic> party) {
    final stats = mMap(_file?['stats']);
    return RefreshIndicator(
      onRefresh: () => _openFile(mInt(party['partyId'])),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          mAnchor(
            context,
            icon: Icons.contact_page_rounded,
            title: mStr(party['partyName'], '—'),
            subtitle: [
              if (mStr(party['phone']).isNotEmpty) mStr(party['phone']),
              if (mStr(party['city']).isNotEmpty) mStr(party['city']),
              if (mStr(party['customerStage']).isNotEmpty)
                mStr(party['customerStage']),
              if (party['isB2b'] == true) 'شركة B2B',
            ].join(' — '),
            trailing: IconButton(
              tooltip: 'بحث عن عميل آخر',
              onPressed: () => setState(() => _file = null),
              icon: Icon(
                Icons.search_rounded,
                color: AppColors.classicText(true),
              ),
            ),
          ),
          const SizedBox(height: 14),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final tab in _tabs)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: MChip(
                      label: tab.$2,
                      icon: tab.$3,
                      active: _tab == tab.$1,
                      onTap: () => setState(() => _tab = tab.$1),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          switch (_tab) {
            'timeline' => _timelineTab(context),
            'opportunities' => _opportunitiesTab(context),
            'interactions' => _interactionsTab(context),
            'tasks' => _tasksTab(context),
            'invoices' => _invoicesTab(context),
            'quotations' => _quotationsTab(context),
            'complaints' => _complaintsTab(context),
            _ => _overviewTab(context, stats),
          },
        ],
      ),
    );
  }

  Widget _overviewTab(BuildContext context, Map<String, dynamic> stats) {
    final permissions = mMap(_file?['permissions']);
    final kpis = <Map<String, dynamic>>[
      {
        'label': 'فرص العميل',
        'value': mInt(stats['opportunitiesCount']),
        'format': 'count',
      },
      {
        'label': 'صفقات ناجحة',
        'value': mInt(stats['wonCount']),
        'format': 'count',
      },
      {
        'label': 'نسبة النجاح',
        'value': mNum(stats['winRate']),
        'format': 'percent',
      },
      {
        'label': 'قيمة الفرص المفتوحة',
        'value': mNum(stats['pipelineValue']),
        'format': 'money',
      },
      {
        'label': 'تواصلات مسجلة',
        'value': mInt(stats['interactionsCount']),
        'format': 'count',
      },
      {
        'label': 'مهام نشطة',
        'value': mInt(stats['activeTaskCount']),
        'format': 'count',
      },
      if (permissions['canViewInvoices'] == true) ...[
        {
          'label': 'إجمالي المبيعات',
          'value': mNum(stats['totalSales']),
          'format': 'money',
        },
        {
          'label': 'المسدد',
          'value': mNum(stats['totalPaid']),
          'format': 'money',
        },
        {
          'label': 'المتبقي',
          'value': mNum(stats['totalRemaining']),
          'format': 'money',
        },
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CrmKpiGrid(kpis: kpis),
        const SizedBox(height: 14),
        AppSectionCard(
          title: 'حالة المتابعة',
          icon: Icons.event_available_rounded,
          color: AppColors.classicGold(
            Theme.of(context).brightness == Brightness.dark,
          ),
          child: Column(
            children: [
              mInfoLine(
                context,
                Theme.of(context).brightness == Brightness.dark,
                'آخر تواصل',
                stats['lastContactDate'] == null
                    ? 'لا يوجد'
                    : mDateTimeText(stats['lastContactDate']),
              ),
              mInfoLine(
                context,
                Theme.of(context).brightness == Brightness.dark,
                'المتابعة القادمة',
                stats['nextFollowUpDate'] == null
                    ? 'لا توجد'
                    : mDate(stats['nextFollowUpDate']),
              ),
            ],
          ),
        ),
        if (mList(stats['stageGroups']).isNotEmpty) ...[
          const SizedBox(height: 14),
          CrmSectionCard(
            title: 'الفرص حسب المرحلة',
            rows: [
              for (final group in mList(stats['stageGroups']))
                {
                  'label': mStr(group['name']),
                  'count': mInt(group['count']),
                  'color': group['color'],
                },
            ],
          ),
        ],
      ],
    );
  }

  Widget _timelineTab(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final activities = mList(_file?['timeline']);
    if (activities.isEmpty) {
      return const AppEmpty(
        message: 'لا توجد أنشطة مسجلة لهذا العميل',
        icon: Icons.timeline_rounded,
      );
    }
    return Column(
      children: [
        for (final activity in activities)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        mStr(activity['title']),
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    StatusBadge(
                      label: mStr(activity['badge']),
                      color: crmHexColor(activity['color']) ??
                          AppColors.classicGold(isDark),
                      small: true,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  mStr(activity['description']),
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  mDateTimeText(activity['date']),
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _opportunitiesTab(BuildContext context) {
    final rows = mList(_file?['opportunities']);
    if (rows.isEmpty) {
      return const AppEmpty(
        message: 'لا توجد فرص لهذا العميل',
        icon: Icons.trending_up_rounded,
      );
    }
    return Column(
      children: [
        for (final row in rows)
          CrmDetailTile(
            row: {
              ...row,
              'clientName':
                  mStr(row['interestedProduct'], mStr(row['clientName'])),
              'stageName': row['stageNameAr'] ?? row['stageName'],
              'sublabel': mStr(row['sourceName']),
            },
          ),
      ],
    );
  }

  Widget _interactionsTab(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final rows = mList(_file?['interactions']);
    if (rows.isEmpty) {
      return const AppEmpty(
        message: 'لا توجد تواصلات مسجلة لهذا العميل',
        icon: Icons.forum_rounded,
      );
    }
    return Column(
      children: [
        for (final row in rows)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        mStr(row['employeeName'], mStr(row['createdBy'], '—')),
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Text(
                      mDateTimeText(row['interactionDate']),
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                if (mStr(row['summary']).isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    mStr(row['summary']),
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.classicText(isDark),
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    if (mStr(row['statusName']).isNotEmpty)
                      StatusBadge(
                        label: mStr(row['statusName']),
                        color: AppColors.classicGold(isDark),
                        small: true,
                      ),
                    if (row['nextFollowUpDate'] != null)
                      Text(
                        'المتابعة القادمة: ${mDate(row['nextFollowUpDate'])}',
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.classicWarning(isDark),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _tasksTab(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final rows = mList(_file?['tasks']);
    if (rows.isEmpty) {
      return const AppEmpty(
        message: 'لا توجد مهام لهذا العميل',
        icon: Icons.task_alt_rounded,
      );
    }
    return Column(
      children: [
        for (final row in rows)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        mStr(row['taskDescription'], '—'),
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    StatusBadge(
                      label: mStr(row['status']) == 'Completed'
                          ? 'مكتملة'
                          : mStr(row['status']) == 'Cancelled'
                              ? 'ملغاة'
                              : 'نشطة',
                      color: mStr(row['status']) == 'Completed'
                          ? AppColors.classicSuccess(isDark)
                          : AppColors.classicWarning(isDark),
                      small: true,
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 10,
                  children: [
                    Text(
                      'الاستحقاق: ${mDate(row['dueDate'])}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontSize: 11.5,
                      ),
                    ),
                    if (mStr(row['assignedToName']).isNotEmpty)
                      Text(
                        mStr(row['assignedToName']),
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.classicText2(isDark),
                          fontSize: 11.5,
                        ),
                      ),
                    if (mStr(row['taskTypeName']).isNotEmpty)
                      Text(
                        mStr(row['taskTypeName']),
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.classicText2(isDark),
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _invoicesTab(BuildContext context) {
    final rows = mList(_file?['invoices']);
    if (rows.isEmpty) {
      return const AppEmpty(
        message: 'لا توجد فواتير مبيعات لهذا العميل',
        icon: Icons.receipt_long_rounded,
      );
    }
    return Column(
      children: [
        for (final row in rows)
          CrmDetailTile(
            row: {
              'clientName':
                  'فاتورة ${mStr(row['referenceNumber'], '${mInt(row['transactionId'])}')}',
              'stageName': _invoiceStatusLabel(mStr(row['invoiceStatus'])),
              'employeeName':
                  'المسدد ${crmMoney(row['paidAmount'])} — المتبقي ${crmMoney(mNum(row['grandTotal']) - mNum(row['paidAmount']))}',
              'expectedValue': row['grandTotal'],
              'createdAt': row['transactionDate'],
            },
          ),
      ],
    );
  }

  String _invoiceStatusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'paid':
        return 'مدفوعة بالكامل';
      case 'partiallypaid':
        return 'مدفوعة جزئيًا';
      case 'cancelled':
        return 'ملغاة';
      default:
        return 'غير مدفوعة';
    }
  }

  Widget _quotationsTab(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final rows = mList(_file?['quotations']);
    if (rows.isEmpty) {
      return const AppEmpty(
        message: 'لا توجد عروض أسعار لهذا العميل',
        icon: Icons.request_quote_rounded,
      );
    }
    return Column(
      children: [
        for (final row in rows)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.classicCard(isDark),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: AppColors.classicBorder(isDark)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'عرض سعر ${mStr(row['referenceNumber'], '${mInt(row['quotationId'])}')}',
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    StatusBadge(
                      label: _quotationStatusLabel(mStr(row['status'])),
                      color: AppColors.classicGold(isDark),
                      small: true,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${mDate(row['quotationDate'])}'
                  '${row['validUntil'] != null ? ' — صالح حتى ${mDate(row['validUntil'])}' : ''}',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 11.5,
                  ),
                ),
                for (final line in mList(row['lines'])) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${mStr(line['productName'], 'منتج')} × ${mQty(line['quantity'])}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.classicText(isDark),
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Text(
                        crmMoney(line['lineTotal'] ??
                            mNum(line['unitPrice']) * mNum(line['quantity'])),
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  // سعر الشراء والربح يصلان أصحاب التكلفة فقط من الخادم
                  if (line['purchasePrice'] != null)
                    Text(
                      'سعر الشراء: ${crmMoney(line['purchasePrice'])}'
                      '${line['profit'] != null ? ' — الربح: ${crmMoney(line['profit'])}' : ''}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicText2(isDark),
                        fontSize: 11.5,
                      ),
                    ),
                ],
                const Divider(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'الإجمالي',
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      crmMoney(row['grandTotal'] ?? row['totalAmount']),
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                if (row['profit'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'الربح: ${crmMoney(row['profit'])} '
                      '(${crmNumber(row['profitPercent'])}٪)',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicSuccess(isDark),
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  String _quotationStatusLabel(String status) {
    switch (status) {
      case 'Draft':
        return 'مسودة';
      case 'Sent':
        return 'تم الإرسال';
      case 'Accepted':
        return 'مقبول';
      case 'Rejected':
        return 'مرفوض';
      case 'Converted':
        return 'تم تحويله لفاتورة';
      case 'Expired':
        return 'منتهي الصلاحية';
      default:
        return status.isEmpty ? '—' : status;
    }
  }

  Widget _complaintsTab(BuildContext context) {
    final rows = mList(_file?['complaints']);
    if (rows.isEmpty) {
      return const AppEmpty(
        message: 'لا توجد شكاوى لهذا العميل',
        icon: Icons.report_problem_rounded,
      );
    }
    return Column(
      children: [
        for (final row in rows)
          CrmDetailTile(
            row: {
              'clientName': mStr(row['subject'], 'شكوى'),
              'stageName': mStr(row['complaintType']),
              'employeeName': mStr(row['employeeName']),
              'sublabel': mStr(row['details']),
              'createdAt': row['complaintDate'] ?? row['createdAt'],
            },
          ),
      ],
    );
  }
}
