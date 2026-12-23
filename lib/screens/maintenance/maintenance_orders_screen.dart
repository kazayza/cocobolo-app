import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/maintenance_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';
import 'maintenance_common.dart';
import 'maintenance_create_screen.dart';
import 'maintenance_order_detail_screen.dart';

/// متابعة الصيانة — أوامر الصيانة بالنموذج الجديد (Module H)،
/// بديلة طابور «صيانة التسليمات» القديم لا مكررة له: القائمة
/// والعدّادات والمرشحات كما في بلازور، والموعد الإنشاء + 7
/// أيام بتذكير قبله بيومين وتصعيد عند التجاوز، وإنشاء الأمر
/// من بحث عميل أو شكوى — لا رقم فاتورة مكتوب أبدًا.
/// الأزرار والمبالغ من أعلام الخادم وحجبه فقط؛ صلاحية
/// frmDeliveryMaintenance للعرض فقط بذاتها.
class MaintenanceOrdersScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const MaintenanceOrdersScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<MaintenanceOrdersScreen> createState() =>
      _MaintenanceOrdersScreenState();
}

class _MaintenanceOrdersScreenState extends State<MaintenanceOrdersScreen> {
  final MaintenanceService _service = MaintenanceService();
  final TextEditingController _search = TextEditingController();

  bool _includeTerminal = false;
  String? _status;
  String? _source;
  String? _costBearer;
  String? _reasonClass;

  List<Map<String, dynamic>> _orders = [];
  Map<String, dynamic> _counters = {};
  Map<String, dynamic> _capabilities = {};
  bool _loading = true;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

  @override
  void initState() {
    super.initState();
    final snapshot = widget.debugSnapshot;
    if (snapshot != null) {
      _orders = mList(snapshot['rows']);
      _counters = mMap(snapshot['counters']);
      _capabilities = mMap(snapshot['capabilities']);
      _includeTerminal = mBool(snapshot['includeTerminal']);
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

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getOrders(
        status: _status,
        reasonClass: _reasonClass,
        source: _source,
        costBearer: _costBearer,
        search: _search.text.trim().isEmpty ? null : _search.text.trim(),
        includeTerminal: _includeTerminal,
      );
      if (!mounted) return;
      setState(() {
        _orders = mList(data['rows']);
        _counters = mMap(data['counters']);
        _capabilities = mMap(data['capabilities']);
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

  Future<void> _openCreate() async {
    final createdId = await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => MaintenanceCreateScreen(
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
    if (!mounted) return;
    await _load();
    if (createdId != null && createdId > 0 && mounted) {
      await _openOrder(createdId);
    }
  }

  Future<void> _openOrder(int maintenanceId) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MaintenanceOrderDetailScreen(
          maintenanceId: maintenanceId,
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final canCreate = mBool(_capabilities['canCreateMaintenanceOrder']);
    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.deliveryMaintenance),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'متابعة الصيانة',
        drawer: true,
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
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            mAnchor(
              context,
              icon: Icons.build_circle_rounded,
              title: 'متابعة الصيانة',
              subtitle: _loading
                  ? 'جارٍ تحميل أوامر الصيانة…'
                  : '${mInt(_counters['inLoop'])} أمر جارٍ'
                      '${mInt(_counters['overdue']) > 0 ? ' — ${mInt(_counters['overdue'])} تجاوز الموعد' : ''}'
                      ' — الموعد الإنشاء + 7 أيام',
            ),
            const SizedBox(height: 12),
            _countersRow(isDark),
            const SizedBox(height: 12),
            MSegmented(
              options: const [
                ('open', 'الجارية', Icons.build_rounded),
                ('all', 'مع المنتهية', Icons.archive_rounded),
              ],
              value: _includeTerminal ? 'all' : 'open',
              onChanged: (value) {
                setState(() => _includeTerminal = value == 'all');
                _load();
              },
            ),
            const SizedBox(height: 10),
            MSearchBar(
              controller: _search,
              hint: 'ابحث عن عميل أو منتج أو رقم أمر…',
              onChanged: (_) => setState(() {}),
              onSearch: _load,
            ),
            const SizedBox(height: 10),
            _filters(isDark),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: AppLoading(message: 'جارٍ تحميل أوامر الصيانة…'),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: AppError(message: _error!, onRetry: _load),
              )
            else if (_orders.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: AppEmpty(
                  message: 'لا توجد أوامر صيانة مطابقة',
                  hint: 'جرّب تغيير البحث أو المرشحات',
                  icon: Icons.build_circle_rounded,
                  onRefresh: _load,
                ),
              )
            else
              for (final order in _orders) ...[
                _orderCard(isDark, order),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
      // العنصر الذهبي الممتلئ الوحيد: إنشاء أمر صيانة
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
              icon: const Icon(Icons.add_rounded),
              label: Text(
                'أمر صيانة',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: AppColors.navy,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              onPressed: _openCreate,
            )
          : null,
    );
  }

  /// عدّادات الخادم بلاطاتٍ هي نفسها مرشحات سريعة.
  Widget _countersRow(bool isDark) {
    final tiles = <Widget>[
      MStatTile(
        label: 'جارية',
        count: mInt(_counters['inLoop']),
        icon: Icons.build_rounded,
        color: AppColors.classicInfo(isDark),
        selected: _status == null && !_includeTerminal,
        onTap: () {
          setState(() {
            _status = null;
            _includeTerminal = false;
          });
          _load();
        },
      ),
      MStatTile(
        label: 'جاهزة للتسليم',
        count: mInt(_counters['ready']),
        icon: Icons.inventory_2_rounded,
        color: AppColors.classicGold(isDark),
        selected: _status == 'ReadyForRedelivery',
        onTap: () {
          setState(() => _status = 'ReadyForRedelivery');
          _load();
        },
      ),
      MStatTile(
        label: 'تعذّر إصلاحها',
        count: mInt(_counters['blocked']),
        icon: Icons.block_rounded,
        color: AppColors.classicError(isDark),
        selected: _status == 'Unrepairable',
        onTap: () {
          setState(() => _status = 'Unrepairable');
          _load();
        },
      ),
      MStatTile(
        label: 'تجاوزت الموعد',
        count: mInt(_counters['overdue']),
        icon: Icons.warning_amber_rounded,
        color: AppColors.classicError(isDark),
        selected: false,
        onTap: null,
      ),
      MStatTile(
        label: 'بانتظار حسم الجزاء',
        count: mInt(_counters['pendingPenalty']),
        icon: Icons.gavel_rounded,
        color: AppColors.classicWarning(isDark),
        selected: _costBearer == 'Company',
        onTap: () {
          setState(() => _costBearer = 'Company');
          _load();
        },
      ),
      MStatTile(
        label: 'بانتظار موافقة العميل',
        count: mInt(_counters['pendingQuote']),
        icon: Icons.request_quote_rounded,
        color: AppColors.classicWarning(isDark),
        selected: _costBearer == 'Client',
        onTap: () {
          setState(() => _costBearer = 'Client');
          _load();
        },
      ),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            tiles[i],
          ],
        ],
      ),
    );
  }

  Widget _filterRow(
    bool isDark, {
    required String? value,
    required Map<String, String> options,
    required String allLabel,
    required ValueChanged<String?> onChanged,
  }) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          MChip(
            label: allLabel,
            active: value == null,
            onTap: () => onChanged(null),
          ),
          for (final entry in options.entries) ...[
            const SizedBox(width: 8),
            MChip(
              label: entry.value,
              active: value == entry.key,
              onTap: () => onChanged(entry.key),
            ),
          ],
        ],
      ),
    );
  }

  Widget _filters(bool isDark) {
    final statuses = _includeTerminal
        ? maintStatusLabels
        : {
            for (final key in const [
              'Pending',
              'InProgress',
              'ReadyForRedelivery',
              'Unrepairable',
            ])
              key: maintStatusLabels[key]!,
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _filterRow(
          isDark,
          value: _status,
          options: statuses,
          allLabel: 'كل الحالات',
          onChanged: (value) {
            setState(() => _status = value);
            _load();
          },
        ),
        const SizedBox(height: 8),
        _filterRow(
          isDark,
          value: _source,
          options: maintSourceLabels,
          allLabel: 'كل المصادر',
          onChanged: (value) {
            setState(() => _source = value);
            _load();
          },
        ),
        const SizedBox(height: 8),
        _filterRow(
          isDark,
          value: _costBearer,
          options: maintBearerLabels,
          allLabel: 'كل المتحمّلين',
          onChanged: (value) {
            setState(() => _costBearer = value);
            _load();
          },
        ),
        const SizedBox(height: 8),
        _filterRow(
          isDark,
          value: _reasonClass,
          options: maintReasonLabels,
          allLabel: 'كل التصنيفات',
          onChanged: (value) {
            setState(() => _reasonClass = value);
            _load();
          },
        ),
      ],
    );
  }

  Widget _orderCard(bool isDark, Map<String, dynamic> order) {
    final textTheme = Theme.of(context).textTheme;
    final dueBadge = maintDueBadge(isDark, order);
    final bearerBadge = maintBearerBadge(isDark, order);
    final issue = mStr(order['issueDescription']);
    final product = mStr(order['productName']);
    final quantity = mNum(order['quantity']);
    return AppCard(
      color: AppColors.classicCard(isDark),
      padding: const EdgeInsets.all(14),
      onTap: () => _openOrder(mInt(order['maintenanceId'])),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  mStr(order['partyName'], 'عميل'),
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
                    maintStatusBadge(isDark, order),
                    if (dueBadge != null) dueBadge,
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              'أمر صيانة #${mInt(order['maintenanceId'])}',
              if (mStr(order['transactionRef']).isNotEmpty)
                'فاتورة ${mStr(order['transactionRef'])}',
              if (product.isNotEmpty) product,
              if (quantity > 1) 'الكمية ${mQty(quantity)}',
            ].join(' — '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.classicText2(isDark),
              fontSize: 12.5,
            ),
          ),
          if (issue.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              issue,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText(isDark),
                fontSize: 13,
                height: 1.5,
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
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    maintSourceBadge(isDark, order),
                    if (bearerBadge != null) bearerBadge,
                    if (mInt(order['planId']) > 0)
                      StatusBadge(
                        label: 'له خطة مراحل',
                        color: AppColors.classicGold(isDark),
                        icon: Icons.account_tree_rounded,
                        small: true,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  [
                    'الموعد ${mDate(order['dueDate'])}',
                    'منذ ${mInt(order['ageDays'])} يوم',
                    if (mStr(order['handledByEmployeeName']).isNotEmpty)
                      'العامل: ${mStr(order['handledByEmployeeName'])}',
                  ].join(' — '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 12.5,
                  ),
                ),
                // المبالغ كما وصلت من الخادم فقط — المحجوب لا يظهر
                if (maintHasAmount(order['repairCost']) ||
                    maintHasAmount(order['quoteAmount'])) ...[
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (maintHasAmount(order['repairCost']))
                        'تكلفة الإصلاح ${maintMoney(order['repairCost'])}',
                      if (maintHasAmount(order['quoteAmount']))
                        'عرض السعر ${maintMoney(order['quoteAmount'])}',
                    ].join(' — '),
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.classicGold(isDark),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
