import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/notifications/blazor_form_routes.dart';
import '../../core/notifications/notification_navigator.dart';
import '../../services/app_colors.dart';
import '../../services/app_haptics.dart';
import '../../services/design_tokens.dart';
import '../../services/my_tasks_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import '../general_tasks_screen.dart';
import 'crm_common.dart';

/// مهامي الموحدة — مهام النظام والتكليفات العامة في شاشة واحدة
/// بتبويبات: الكل، مهام النظام، التكليفات العامة، فريقي، فرعي.
///
/// مهمة النظام تفتح شاشة مستندها الحقيقية بعقد الخادم الحالي
/// (`refType`/`route`: فرصة ثم عميل محتمل ثم عميل، وبلا مستند
/// ورقة التفاصيل)، وبنفس بوابة صلاحيات راوتر الإشعارات الحالي؛
/// والصيغ القديمة/مسارات بلازور تمر على الراوتر نفسه كما كانت.
/// ونوع غير معروف يعرض تفاصيله في ورقة بدل اختراع وجهة.
/// التكليف العام يفتح شاشة التكليفات العامة الحالية على التكليف
/// نفسه، فتبقى تفاصيله ومناقشته وبدؤه وإنهاؤه كما هي، والإنشاء
/// منها بنفس صلاحيته الحالية.
///
/// تبويبا «فريقي/فرعي» وفلتر الفرع يظهرون فقط ببوابات الخادم
/// (`canTeam`/`canBranch`) وبفروع الفلتر الراجعة (كل الفروع
/// للأدمن/المدير العام، والمدارة لمدير الفرع)؛ والعزل من الخادم.
class MyTasksScreen extends StatefulWidget {
  final int userId;
  final String username;

  const MyTasksScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends State<MyTasksScreen> {
  static const List<(String, String, IconData)> _tabs = [
    ('all', 'الكل', Icons.list_alt_rounded),
    ('system', 'مهام النظام', Icons.computer_rounded),
    ('general', 'التكليفات العامة', Icons.assignment_ind_rounded),
    ('team', 'فريقي', Icons.groups_rounded),
    ('branch', 'فرعي', Icons.storefront_rounded),
  ];

  final MyTasksService _service = const MyTasksService();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  String _tab = 'all';
  int? _branchId;
  MyTasksResult? _result;
  bool _loading = true;
  bool _refreshing = false;
  String? _error;

  /// ترقيم الطلبات: رد قديم يصل بعد تبديل تبويب/فرع لا يطغى على
  /// نتيجة الطلب الأحدث.
  int _requestSeq = 0;

  bool get _canCreateGeneralTasks => PermissionService().canCreateGeneralTasks;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool keepVisible = false}) async {
    final seq = ++_requestSeq;
    setState(() {
      if (keepVisible && _result != null) {
        _refreshing = true;
      } else {
        _loading = true;
      }
      _error = null;
    });
    try {
      final result = await _service.fetch(
        tab: _tab,
        branchId: _branchId,
        search: _searchCtrl.text,
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _result = result;
        _loading = false;
        _refreshing = false;
        // فلتر فرع مختار لم يعد ضمن فروع الخادم الراجعة (أو سقطت
        // صلاحية كل الفروع): يُلغى حتى لا يبقى فلتر خفي يفرّغ القائمة.
        if (!(result.canBranch ?? result.scope.canBranch ?? false) ||
            (_branchId != null &&
                !result.branches.any((b) => b.id == _branchId))) {
          _branchId = null;
        }
        if ((_tab == 'team' &&
                !(result.canTeam ?? result.scope.canTeam ?? false)) ||
            (_tab == 'branch' &&
                !(result.canBranch ?? result.scope.canBranch ?? false))) {
          _tab = 'all';
        }
      });
    } on MyTasksException catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _error = e.message;
        _loading = false;
        _refreshing = false;
      });
    }
  }

  void _selectTab(String tab) {
    if (tab == _tab) return;
    AppHaptics.selection();
    setState(() => _tab = tab);
    _load(keepVisible: true);
  }

  void _selectBranch(int? branchId) {
    if (branchId == _branchId) return;
    AppHaptics.selection();
    setState(() => _branchId = branchId);
    _load(keepVisible: true);
  }

  void _onSearchChanged(String _) {
    // إعادة بناء فورية لزر مسح البحث، والجلب بعد سكون الكتابة.
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(
      const Duration(milliseconds: 450),
      () => _load(keepVisible: true),
    );
  }

  void _onSearchSubmitted() {
    _searchDebounce?.cancel();
    _load(keepVisible: true);
  }

  Future<void> _openCreateGeneralTask() async {
    AppHaptics.tap();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GeneralTasksScreen(
          userId: widget.userId,
          username: widget.username,
          autoOpenCreate: true,
        ),
      ),
    );
    if (mounted) _load(keepVisible: true);
  }

  Future<void> _openItem(MyTaskItem item) async {
    AppHaptics.tap();
    if (_isGeneralItem(item)) {
      // التكليف العام: شاشته الحالية بتفاصيله ومناقشته وبدئه
      // وإنهائه، مفتوحة على التكليف نفسه برقم مرجعه أو رقمه.
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => GeneralTasksScreen(
            userId: widget.userId,
            username: widget.username,
            initialTaskId: _contractRef(item).$2 ?? item.id,
          ),
        ),
      );
      if (mounted) _load(keepVisible: true);
      return;
    }
    final page = _systemPage(item);
    if (page == null) {
      // نوع/مسار لا تعرفه شاشات الموبايل: التفاصيل في ورقة،
      // بلا وجهة مخترعة.
      _showDetails(item);
      return;
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) _load(keepVisible: true);
  }

  /// شاشة مهمة النظام الأصلية. عقد الخادم الحالي أولًا:
  /// `opportunity` تفاصيل الفرصة الحقيقية، `lead` تفاصيل العميل
  /// المحتمل، `client` كارت العميل — وكلها عبر
  /// `NotificationNavigator.buildPage` فتبقى بوابة صلاحياته كما
  /// هي — و`task` بلا مستند ترجع `null` فتفتح ورقة التفاصيل.
  /// رقم غائب أو غير صالح لا يفتح قائمة بدل التفاصيل: ورقة.
  ///
  /// ما ليس من العقد (أنواع قديمة مثل `Lead`/`Invoice`/
  /// `Complaint` أو مسار بلازور) يمر على راوتر الإشعارات الحالي
  /// كما كان، مع مطابقة نوع المستند بجدوله المعروف عند الحاجة.
  Widget? _systemPage(MyTaskItem item) {
    // مسار بلازور صريح من المصدر الأصلي يمر على راوتر الإشعارات
    // الحالي ببوابات صلاحياته (Job Order/مراحل/خامات/صيانة...).
    if ((item.route ?? '').contains('/')) {
      final decision = BlazorNotificationRouter.resolve(
        formName: item.route,
        relatedTable: _tableForRefType(item.refType ?? item.linkedEntityType) ??
            item.refType ??
            item.linkedEntityType,
        relatedId: item.refId ?? item.linkedEntityId,
      );
      if (!_isUnknown(decision)) {
        return NotificationNavigator.buildPage(
          decision,
          userId: widget.userId,
          username: widget.username,
        );
      }
    }
    final (contractType, contractId) = _contractRef(item);
    if (contractType != null) {
      if (contractType == 'task') return null;
      if (contractId == null || contractId <= 0) return null;
      final target = switch (contractType) {
        'opportunity' => MobileNotifTarget.opportunityDetail,
        'lead' => MobileNotifTarget.leadDetail,
        'client' => MobileNotifTarget.clientCard,
        _ => null,
      };
      if (target == null) return null;
      return NotificationNavigator.buildPage(
        NotifRouteDecision(
          target: target,
          relatedId: contractId,
          relatedTable: item.refType ?? item.linkedEntityType,
          rawFormName: item.route,
        ),
        userId: widget.userId,
        username: widget.username,
      );
    }
    var decision = BlazorNotificationRouter.resolve(
      formName: item.route,
      relatedTable: item.refType ?? item.linkedEntityType,
      relatedId: item.refId ?? item.linkedEntityId,
    );
    if (_isUnknown(decision)) {
      final table = _tableForRefType(item.refType ?? item.linkedEntityType);
      if (table != null) {
        decision = BlazorNotificationRouter.resolve(
          formName: null,
          relatedTable: table,
          relatedId: item.refId ?? item.linkedEntityId,
        );
      }
    }
    if (_isUnknown(decision)) return null;
    return NotificationNavigator.buildPage(
      decision,
      userId: widget.userId,
      username: widget.username,
    );
  }

  bool _isUnknown(NotifRouteDecision decision) =>
      decision.target == MobileNotifTarget.notifications ||
      decision.target == MobileNotifTarget.home;

  /// مطابقة أسماء أنواع المستندات الشائعة بجداول راوتر الإشعارات —
  /// ترجمة تسمية فقط، والوجهة نفسها شاشة حقيقية في الراوتر.
  String? _tableForRefType(String? refType) {
    final key = (refType ?? '').toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    return switch (key) {
      'lead' || 'leads' || 'leadscrm' => 'LeadsCRM',
      'opportunity' ||
      'opportunities' ||
      'salesopportunity' ||
      'salesopportunities' => 'SalesOpportunities',
      'customer' || 'client' || 'party' || 'parties' => 'Parties',
      'invoice' || 'transaction' || 'transactions' => 'Transactions',
      'complaint' || 'complaints' => 'Complaints',
      'quotation' || 'quotations' => 'Quotations',
      'joborder' || 'joborders' => 'JobOrders',
      'product' || 'products' => 'Products',
      'expense' || 'expenses' => 'Expenses',
      'additionalcharge' || 'additionalcharges' => 'AdditionalCharges',
      'productionstage' || 'stageimages' => 'ProductionStages',
      'maintenance' => 'DeliveryMaintenanceItems',
      'materialpurchase' => 'MaterialPurchaseRequests',
      'sample' || 'planinvitation' => 'ExecutionOrders',
      _ => null,
    };
  }

  void _showDetails(MyTaskItem item) {
    AppHaptics.tap();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _MyTaskDetailsSheet(
        item: item,
        onOpen: () {
          Navigator.pop(sheetContext);
          _openItem(item);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final result = _result;
    return Scaffold(
      drawer: AppDrawer(
        userId: widget.userId,
        username: widget.username,
        currentRoute: 'crm/my-tasks',
      ),
      appBar: mAppBar(
        context,
        title: 'مهامي',
        drawer: true,
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loading || _refreshing
                ? null
                : () {
                    AppHaptics.tap();
                    _load(keepVisible: true);
                  },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      backgroundColor: AppColors.classicBg(isDark),
      floatingActionButton: _canCreateGeneralTasks
          ? FloatingActionButton.extended(
              onPressed: _openCreateGeneralTask,
              backgroundColor: AppColors.gold,
              foregroundColor: AppColors.navy,
              icon: const Icon(Icons.add_task_rounded),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'تكليف عام جديد',
                  maxLines: 1,
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            )
          : null,
      body: _buildBody(isDark, result),
    );
  }

  Widget _buildBody(bool isDark, MyTasksResult? result) {
    if (_loading && result == null) {
      return const AppLoading(message: 'جارٍ تحميل مهامي');
    }
    if (_error != null && result == null) {
      return AppError(message: _error!, onRetry: () => _load());
    }
    final items = result?.items ?? const <MyTaskItem>[];
    return RefreshIndicator(
      onRefresh: () => _load(keepVisible: true),
      color: AppColors.classicGold(isDark),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          mAnchor(
            context,
            icon: Icons.task_alt_rounded,
            title: 'مهامي الموحدة',
            subtitle:
                'مهام النظام والتكليفات العامة معًا، وكل مهمة تفتح '
                'شاشتها الأصلية',
            trailing: _openCountBadge(result),
          ),
          const SizedBox(height: 14),
          _buildTabs(isDark, result),
          const SizedBox(height: 12),
          MSearchBar(
            controller: _searchCtrl,
            hint: 'ابحث في مهامي',
            onSearch: _onSearchSubmitted,
            onChanged: _onSearchChanged,
          ),
          if (result != null &&
              (result.canBranch ?? result.scope.canBranch ?? false) &&
              result.branches.isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildBranchFilter(isDark, result),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            _buildErrorBanner(isDark),
          ],
          if (_refreshing) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(
              minHeight: 3,
              color: AppColors.classicGold(isDark),
              backgroundColor: AppColors.classicInner(isDark),
            ),
          ],
          const SizedBox(height: 14),
          if (items.isEmpty)
            _buildEmpty(isDark)
          else
            for (final item in items) ...[
              _MyTaskCard(
                item: item,
                onOpen: () => _openItem(item),
                onDetails: () => _showDetails(item),
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }

  /// عدّاد المفتوحة في التبويب الحالي إن أرسله الخادم، وإلا لا شيء.
  Widget? _openCountBadge(MyTasksResult? result) {
    final count = result?.countOf(_tab);
    if (count == null) return null;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$count',
            maxLines: 1,
            style: textTheme.headlineMedium?.copyWith(
              color: AppColors.goldLight,
              fontWeight: FontWeight.w900,
              height: 1.1,
            ),
          ),
        ),
        Text(
          'مفتوحة',
          maxLines: 1,
          style: textTheme.bodySmall?.copyWith(
            color: AppColors.classicText(true).withValues(alpha: 0.85),
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _buildTabs(bool isDark, MyTasksResult? result) {
    final canTeam = result?.canTeam ?? result?.scope.canTeam;
    final canBranch = result?.canBranch ?? result?.scope.canBranch;
    final visibleTabs = _tabs.where((tab) {
      if (tab.$1 == 'team') return canTeam ?? true;
      if (tab.$1 == 'branch') return canBranch ?? true;
      return true;
    });
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final tab in visibleTabs) ...[
            _tabChip(isDark, tab, result?.countOf(tab.$1)),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _tabChip(bool isDark, (String, String, IconData) tab, int? count) {
    final selected = _tab == tab.$1;
    final gold = AppColors.classicGold(isDark);
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: selected,
      label: count == null ? tab.$2 : '${tab.$2}، $count مفتوحة',
      child: Material(
        color: selected
            ? (isDark ? AppColors.darkCard : AppColors.navy)
            : AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: InkWell(
          onTap: () => _selectTab(tab.$1),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: selected
                    ? AppColors.gold.withValues(alpha: 0.65)
                    : AppColors.classicBorder(isDark),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  tab.$3,
                  size: 17,
                  color: selected ? AppColors.goldLight : gold,
                ),
                const SizedBox(width: 6),
                Text(
                  tab.$2,
                  maxLines: 1,
                  style: textTheme.labelLarge?.copyWith(
                    color: selected
                        ? AppColors.classicText(true)
                        : AppColors.classicText(isDark),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 7),
                  Container(
                    constraints: const BoxConstraints(minWidth: 24),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.gold
                          : AppColors.classicInner(isDark),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: selected
                          ? null
                          : Border.all(color: AppColors.classicBorder(isDark)),
                    ),
                    child: Text(
                      '$count',
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: textTheme.labelMedium?.copyWith(
                        color: selected
                            ? AppColors.navy
                            : AppColors.classicText(isDark),
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// فلتر الفرع — لمن يرى كل الفروع فقط، وبفروع الخادم الراجعة.
  Widget _buildBranchFilter(bool isDark, MyTasksResult result) {
    final textTheme = Theme.of(context).textTheme;
    if (result.branches.isEmpty) {
      return Text(
        'فلتر الفرع غير متاح: الخادم لم يرجع قائمة فروع',
        style: textTheme.bodySmall?.copyWith(
          color: AppColors.classicText2(isDark),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.storefront_rounded,
              size: 17,
              color: AppColors.classicGold(isDark),
            ),
            const SizedBox(width: 6),
            Text(
              'الفرع',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.classicText(isDark),
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _branchChip(isDark, label: 'كل الفروع', branchId: null),
              for (final branch in result.branches) ...[
                const SizedBox(width: 8),
                _branchChip(
                  isDark,
                  label:
                      branch.name ??
                      (branch.id == null ? 'فرع' : 'فرع رقم ${branch.id}'),
                  branchId: branch.id,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _branchChip(
    bool isDark, {
    required String label,
    required int? branchId,
  }) {
    final selected = _branchId == branchId;
    final gold = AppColors.classicGold(isDark);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected
            ? AppColors.gold.withValues(alpha: isDark ? 0.22 : 0.16)
            : AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: InkWell(
          onTap: branchId == null && label != 'كل الفروع'
              ? null
              : () => _selectBranch(branchId),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Container(
            constraints: const BoxConstraints(minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: selected
                    ? gold.withValues(alpha: 0.7)
                    : AppColors.classicBorder(isDark),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  Icon(Icons.check_rounded, size: 16, color: gold),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  maxLines: 1,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: selected ? gold : AppColors.classicText(isDark),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(bool isDark) {
    final errorColor = AppColors.classicError(isDark);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: errorColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: errorColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 20, color: errorColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _error!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.classicText(isDark),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                height: 1.45,
              ),
            ),
          ),
          TextButton(
            onPressed: () => _load(keepVisible: true),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('إعادة المحاولة', maxLines: 1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty(bool isDark) {
    final searching = _searchCtrl.text.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: AppEmpty(
        message: searching
            ? 'لا نتائج مطابقة لبحثك في هذا التبويب'
            : 'لا مهام في هذا التبويب',
        hint: searching
            ? 'جرّب كلمة أخرى أو امسح البحث'
            : 'عند وصول مهام جديدة ستظهر هنا',
        icon: Icons.task_alt_rounded,
        onRefresh: () => _load(keepVisible: true),
        refreshLabel: 'تحديث',
      ),
    );
  }
}

// ── تسميات وألوان الحالات والأولويات ──
// المعروف يُترجم، وغير المعروف يظهر بنص الخادم كما هو بلا إخفاء.

String _statusLabel(String? status) {
  final raw = status?.trim();
  if (raw == null || raw.isEmpty) return '';
  return switch (raw.toLowerCase()) {
    'new' || 'pending' || 'open' || 'notstarted' || 'not_started' => 'جديدة',
    'inprogress' ||
    'in_progress' ||
    'in progress' ||
    'started' => 'قيد التنفيذ',
    'completed' || 'complete' || 'done' || 'closed' => 'مكتملة',
    'cancelled' || 'canceled' => 'ملغاة',
    'overdue' => 'متأخرة',
    'onhold' || 'on_hold' || 'paused' => 'موقوفة مؤقتًا',
    'waiting' || 'waitingapproval' || 'pendingapproval' => 'بانتظار الاعتماد',
    _ => raw,
  };
}

Color _statusColor(bool isDark, MyTaskItem item) {
  if (item.isOverdue) return AppColors.classicError(isDark);
  final key = item.status?.trim().toLowerCase() ?? '';
  return switch (key) {
    'completed' ||
    'complete' ||
    'done' ||
    'closed' ||
    'مكتملة' ||
    'مكتمل' => AppColors.classicSuccess(isDark),
    'cancelled' ||
    'canceled' ||
    'ملغاة' ||
    'ملغي' => AppColors.classicError(isDark),
    'inprogress' ||
    'in_progress' ||
    'in progress' ||
    'started' => AppColors.classicInfo(isDark),
    'overdue' || 'متأخرة' => AppColors.classicError(isDark),
    _ => AppColors.classicWarning(isDark),
  };
}

String _priorityLabel(String? priority) {
  final raw = priority?.trim();
  if (raw == null || raw.isEmpty) return '';
  return switch (raw.toLowerCase()) {
    'urgent' || 'critical' => 'عاجلة',
    'high' => 'عالية',
    'medium' || 'normal' => 'متوسطة',
    'low' => 'منخفضة',
    _ => raw,
  };
}

Color _priorityColor(bool isDark, String? priority) {
  return switch (priority?.trim().toLowerCase() ?? '') {
    'urgent' ||
    'critical' ||
    'high' ||
    'عاجلة' ||
    'عالية' => AppColors.classicError(isDark),
    'medium' || 'normal' || 'متوسطة' => AppColors.classicWarning(isDark),
    'low' || 'منخفضة' => AppColors.classicInfo(isDark),
    _ => AppColors.classicGold(isDark),
  };
}

String _sourceLabel(MyTaskItem item) {
  if (_isGeneralItem(item)) return 'تكليف عام';
  final byType = switch (_refKey(item.sourceType)) {
    'joborder' => 'Job Order',
    'productionstage' => 'مرحلة إنتاج',
    'jobordergallery' => 'معرض صور Job Order',
    'stageimages' => 'صور مرحلة',
    'sample' => 'عينة',
    'planinvitation' => 'دعوة خطة',
    'complaint' => 'شكوى',
    'maintenance' => 'صيانة',
    'delivery' => 'تسليم',
    'materialpurchase' => 'شراء خامات',
    'materialissue' => 'صرف خامات',
    'leadinteraction' => 'متابعة عميل محتمل',
    'opportunity' => 'فرصة',
    'closureapproval' => 'اعتماد إغلاق',
    _ => null,
  };
  if (byType != null) return byType;
  if (item.isSystem || _contractRef(item).$1 != null) return 'مهمة نظام';
  return item.source?.trim() ?? '';
}

String _relationLabel(MyTaskItem item) {
  const labels = {
    'assigned': 'مسند إليّ',
    'created': 'أنشأته',
    'mentioned': 'ذُكرت فيه',
  };
  return item.relation
      .map((r) => labels[r] ?? r)
      .where((r) => r.isNotEmpty)
      .join('، ');
}

IconData _sourceIcon(MyTaskItem item) => _isGeneralItem(item)
    ? Icons.assignment_ind_rounded
    : Icons.computer_rounded;

/// مفتاح نوع/مسار بلا فواصل: `generalTask` و`general-task-details`
/// و`General Task` كلها مفتاح واحد للمقارنة.
String _refKey(String? value) =>
    (value ?? '').toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');

/// مرجع العقد الحالي (النوع، الرقم) إن كان العنصر منه، وإلا
/// `(null, null)` فيمر على راوتر بلازور القديم. النوع من
/// `refType` أولًا ثم `route`، والرقم من `refId` ثم ربط
/// المستند المخزن؛ وربط المستند نفسه مرجع احتياطي إن غاب
/// `refType` و`route` معًا.
(String?, int?) _contractRef(MyTaskItem item) {
  const byType = {
    'generaltask': 'generalTask',
    'opportunity': 'opportunity',
    'lead': 'lead',
    'client': 'client',
    'task': 'task',
  };
  const byRoute = {
    'generaltaskdetails': 'generalTask',
    'opportunitydetails': 'opportunity',
    'leaddetails': 'lead',
    'clientcard': 'client',
    'taskdetails': 'task',
  };
  final type =
      byType[_refKey(item.refType)] ??
      byRoute[_refKey(item.route)] ??
      (item.refType == null && item.route == null
          ? byType[_refKey(item.linkedEntityType)]
          : null);
  if (type == null) return (null, null);
  return (type, item.refId ?? item.linkedEntityId);
}

/// تكليف عام بمصدره أو بمرجع عقده، حتى لو غاب `source`.
bool _isGeneralItem(MyTaskItem item) =>
    item.isGeneral || _contractRef(item).$1 == 'generalTask';

/// نوع المستند المرتبط بتسمية عربية إن عُرف، وإلا بنص الخادم.
String _refTypeLabel(String? refType) {
  final raw = refType?.trim();
  if (raw == null || raw.isEmpty) return '';
  final key = raw.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  return switch (key) {
    'lead' || 'leads' || 'leadscrm' => 'عميل محتمل',
    'opportunity' || 'opportunities' || 'salesopportunities' => 'فرصة بيع',
    'customer' || 'client' || 'party' || 'parties' => 'عميل',
    'invoice' || 'transaction' || 'transactions' => 'فاتورة',
    'complaint' || 'complaints' => 'شكوى',
    'quotation' || 'quotations' => 'عرض سعر',
    'joborder' || 'joborders' => 'أمر تشغيل',
    'delivery' => 'تسليم',
    'maintenance' => 'صيانة',
    'product' || 'products' => 'منتج',
    'expense' || 'expenses' => 'مصروف',
    'generaltask' => 'تكليف عام',
    'task' => 'مهمة نظام',
    _ => raw,
  };
}

const List<String> _months = [
  'يناير',
  'فبراير',
  'مارس',
  'أبريل',
  'مايو',
  'يونيو',
  'يوليو',
  'أغسطس',
  'سبتمبر',
  'أكتوبر',
  'نوفمبر',
  'ديسمبر',
];

/// تاريخ عربي في سطر واحد: «21 ديسمبر 2026 • 1:49 ص»، وبلا وقت
/// إن كان منتصف الليل (تاريخ فقط من الخادم).
String _arabicDate(DateTime? date) {
  if (date == null) return '';
  final base = '${date.day} ${_months[date.month - 1]} ${date.year}';
  if (date.hour == 0 && date.minute == 0) return base;
  final hour12 = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  final period = date.hour < 12 ? 'ص' : 'م';
  return '$base • $hour12:$minute $period';
}

/// وقت الاستحقاق بصيغة عربية مقروءة («2:30 م») من `HH:mm:ss`
/// أو تاريخ كامل؛ صيغة غير مفهومة تظهر كما أرسلها الخادم.
String _arabicTime(String? dueTime) {
  final raw = dueTime?.trim();
  if (raw == null || raw.isEmpty) return '';
  final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(raw);
  if (match == null) return raw;
  final hour = int.parse(match.group(1)!);
  final minute = match.group(2)!;
  if (hour > 23) return raw;
  final hour12 = hour % 12 == 0 ? 12 : hour % 12;
  return '$hour12:$minute ${hour < 12 ? 'ص' : 'م'}';
}

/// خلية معلومة مسماة في شبكة الكارت.
class _InfoCell {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  const _InfoCell(this.icon, this.label, this.value, {this.valueColor});
}

/// كل بيانات المهمة الراجعة كخلايا مسماة — الفارغ يُخفى،
/// و«فرع المسؤول» و«فرع المستند» خليتان منفصلتان دائمًا.
List<_InfoCell> _infoCells(bool isDark, MyTaskItem item) {
  final assignees = item.assigneeNames;
  final assigneeBranches = item.assigneeBranches;
  final documentBranch =
      item.documentBranchName ??
      (item.documentBranchId == null
          ? null
          : 'فرع رقم ${item.documentBranchId}');
  final refType = _refTypeLabel(item.refType);
  final linkedType = _refTypeLabel(item.linkedEntityType);
  final dueTime = _arabicTime(item.dueTime);
  return [
    if (_relationLabel(item).isNotEmpty)
      _InfoCell(Icons.link_rounded, 'علاقتي بالتكليف', _relationLabel(item)),
    if (item.roleMine)
      const _InfoCell(Icons.badge_rounded, 'نوع المهمة', 'مهمة دور/اعتماد'),
    if (item.clientName != null)
      _InfoCell(Icons.person_outline_rounded, 'العميل', item.clientName!),
    if (item.linkedEntityTitle != null &&
        item.linkedEntityTitle != item.clientName)
      _InfoCell(Icons.link_rounded, 'المستند المرتبط', item.linkedEntityTitle!),
    if (assignees.isNotEmpty)
      _InfoCell(
        Icons.person_rounded,
        assignees.length > 1 ? 'المسؤولون' : 'المسؤول',
        assignees.join('، '),
      ),
    if (assigneeBranches.isNotEmpty)
      _InfoCell(
        Icons.storefront_rounded,
        'فرع المسؤول',
        assigneeBranches.join('، '),
      ),
    if (documentBranch != null)
      _InfoCell(Icons.business_rounded, 'فرع المستند', documentBranch),
    if (_statusLabel(item.status).isNotEmpty)
      _InfoCell(
        Icons.flag_rounded,
        'الحالة',
        _statusLabel(item.status),
        valueColor: _statusColor(isDark, item),
      ),
    if (_priorityLabel(item.priority).isNotEmpty)
      _InfoCell(
        Icons.priority_high_rounded,
        'الأولوية',
        _priorityLabel(item.priority),
        valueColor: _priorityColor(isDark, item.priority),
      ),
    if (item.dueDate != null)
      _InfoCell(
        Icons.event_rounded,
        'تاريخ الاستحقاق',
        _arabicDate(item.dueDate),
        valueColor: item.isOverdue ? AppColors.classicError(isDark) : null,
      ),
    if (dueTime.isNotEmpty)
      _InfoCell(
        Icons.access_time_rounded,
        'وقت الاستحقاق',
        dueTime,
        valueColor: item.isOverdue ? AppColors.classicError(isDark) : null,
      ),
    if (item.createdAt != null)
      _InfoCell(
        Icons.schedule_rounded,
        'تاريخ الإنشاء',
        _arabicDate(item.createdAt),
      ),
    if (refType.isNotEmpty)
      _InfoCell(Icons.description_rounded, 'نوع المستند', refType),
    if (item.refId != null)
      _InfoCell(Icons.tag_rounded, 'رقم المستند', '${item.refId}'),
    if (linkedType.isNotEmpty &&
        _refKey(item.linkedEntityType) != _refKey(item.refType))
      _InfoCell(Icons.link_rounded, 'نوع الربط', linkedType),
    if (item.linkedEntityId != null && item.linkedEntityId != item.refId)
      _InfoCell(Icons.tag_rounded, 'رقم الربط', '${item.linkedEntityId}'),
    if (item.id != null)
      _InfoCell(Icons.tag_rounded, 'رقم المهمة', '${item.id}'),
  ];
}

/// شبكة معلومات بعمودين مسماة، بلا ارتفاع مفروض: كل صف يأخذ
/// ارتفاع أطول خليتيه طبيعيًا حتى لا ينكسر عند خط كبير.
class _InfoGrid extends StatelessWidget {
  final List<_InfoCell> cells;

  const _InfoGrid({required this.cells});

  @override
  Widget build(BuildContext context) {
    if (cells.isEmpty) return const SizedBox.shrink();
    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 2) {
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _cell(context, cells[i])),
            const SizedBox(width: 10),
            Expanded(
              child: i + 1 < cells.length
                  ? _cell(context, cells[i + 1])
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
      if (i + 2 < cells.length) rows.add(const SizedBox(height: 10));
    }
    return Column(children: rows);
  }

  Widget _cell(BuildContext context, _InfoCell cell) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.classicInner(isDark),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(cell.icon, size: 14, color: AppColors.classicGold(isDark)),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  cell.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            cell.value,
            style: textTheme.bodyMedium?.copyWith(
              color: cell.valueColor ?? AppColors.classicText(isDark),
              fontSize: 13,
              fontWeight: FontWeight.w800,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _Badge({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// كارت مهمة مقسم: شريط حالة جانبي، عنوان ووصف، شارات المصدر
/// والحالة والأولوية، شبكة معلومات بعمودين، وإجراءان متساويان.
class _MyTaskCard extends StatelessWidget {
  final MyTaskItem item;
  final VoidCallback onOpen;
  final VoidCallback onDetails;

  const _MyTaskCard({
    required this.item,
    required this.onOpen,
    required this.onDetails,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final title = item.title ?? item.description ?? 'مهمة بدون عنوان';
    final description = item.title != null && item.description != item.title
        ? item.description
        : null;
    final statusColor = _statusColor(isDark, item);
    return Material(
      color: AppColors.classicCard(isDark),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: AppColors.classicBorder(isDark)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            child: Stack(
              children: [
                PositionedDirectional(
                  start: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(width: 4, color: statusColor),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          if (_sourceLabel(item).isNotEmpty)
                            _Badge(
                              icon: _sourceIcon(item),
                              label: _sourceLabel(item),
                              color: AppColors.classicGold(isDark),
                            ),
                          if (_statusLabel(item.status).isNotEmpty)
                            _Badge(
                              icon: Icons.flag_rounded,
                              label: _statusLabel(item.status),
                              color: statusColor,
                            ),
                          if (item.isOverdue)
                            _Badge(
                              icon: Icons.warning_amber_rounded,
                              label: 'متأخرة',
                              color: AppColors.classicError(isDark),
                            ),
                          if (_priorityLabel(item.priority).isNotEmpty)
                            _Badge(
                              icon: Icons.priority_high_rounded,
                              label: 'أولوية ${_priorityLabel(item.priority)}',
                              color: _priorityColor(isDark, item.priority),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        title,
                        style: textTheme.titleMedium?.copyWith(
                          color: AppColors.classicText(isDark),
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          height: 1.45,
                        ),
                      ),
                      if (description != null) ...[
                        const SizedBox(height: 5),
                        Text(
                          description,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.classicText2(isDark),
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _InfoGrid(cells: _infoCells(isDark, item)),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: onOpen,
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 17,
                              ),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  _isGeneralItem(item)
                                      ? 'فتح التكليف'
                                      : 'فتح الشاشة الأصلية',
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: isDark
                                    ? AppColors.darkCard
                                    : AppColors.navy,
                                foregroundColor: Colors.white,
                                minimumSize: const Size.fromHeight(46),
                                side: isDark
                                    ? BorderSide(
                                        color: AppColors.gold.withValues(
                                          alpha: 0.45,
                                        ),
                                      )
                                    : null,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.sm,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: onDetails,
                              icon: const Icon(
                                Icons.info_outline_rounded,
                                size: 17,
                              ),
                              label: const FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'التفاصيل',
                                  maxLines: 1,
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.classicGold(isDark),
                                minimumSize: const Size.fromHeight(46),
                                side: BorderSide(
                                  color: AppColors.classicGold(isDark)
                                      .withValues(alpha: 0.65),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.sm,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// ورقة تفاصيل المهمة كاملة — وجهة النوع غير المعروف، وملخص
/// سريع لأي مهمة قبل فتح شاشتها.
class _MyTaskDetailsSheet extends StatelessWidget {
  final MyTaskItem item;
  final VoidCallback onOpen;

  const _MyTaskDetailsSheet({required this.item, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textTheme = Theme.of(context).textTheme;
    final title = item.title ?? item.description ?? 'مهمة بدون عنوان';
    final description = item.title != null && item.description != item.title
        ? item.description
        : null;
    return SafeArea(
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        decoration: BoxDecoration(
          color: AppColors.classicCard(isDark),
          borderRadius: BorderRadius.circular(AppRadius.xxl),
          border: Border.all(color: AppColors.classicBorder(isDark)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.classicBorder(isDark),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  if (_sourceLabel(item).isNotEmpty)
                    _Badge(
                      icon: _sourceIcon(item),
                      label: _sourceLabel(item),
                      color: AppColors.classicGold(isDark),
                    ),
                  if (_statusLabel(item.status).isNotEmpty)
                    _Badge(
                      icon: Icons.flag_rounded,
                      label: _statusLabel(item.status),
                      color: _statusColor(isDark, item),
                    ),
                  if (item.isOverdue)
                    _Badge(
                      icon: Icons.warning_amber_rounded,
                      label: 'متأخرة',
                      color: AppColors.classicError(isDark),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: textTheme.titleLarge?.copyWith(
                  color: AppColors.classicText(isDark),
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  height: 1.45,
                ),
              ),
              if (description != null) ...[
                const SizedBox(height: 8),
                Text(
                  description,
                  style: textTheme.bodyMedium?.copyWith(
                    color: AppColors.classicText2(isDark),
                    fontSize: 13.5,
                    height: 1.6,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              _InfoGrid(cells: _infoCells(isDark, item)),
              if (item.assignees.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'المسؤولون وفروعهم',
                  style: textTheme.titleSmall?.copyWith(
                    color: AppColors.classicText(isDark),
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                for (final assignee in item.assignees) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.person_rounded,
                        size: 17,
                        color: AppColors.classicGold(isDark),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          [
                            assignee.name ??
                                (assignee.id == null
                                    ? 'مسؤول'
                                    : 'موظف رقم ${assignee.id}'),
                            if (assignee.branchName != null)
                              'فرع المسؤول: ${assignee.branchName}',
                          ].join(' — '),
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.classicText(isDark),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                ],
              ],
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onOpen,
                  icon: const Icon(Icons.open_in_new_rounded, size: 17),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _isGeneralItem(item)
                          ? 'فتح التكليف'
                          : 'فتح الشاشة الأصلية',
                      maxLines: 1,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: isDark
                        ? AppColors.darkCard
                        : AppColors.navy,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    side: isDark
                        ? BorderSide(
                            color: AppColors.gold.withValues(alpha: 0.45),
                          )
                        : null,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
