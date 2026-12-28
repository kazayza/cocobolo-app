import 'package:flutter/material.dart';
import '../widgets/app_snackbar.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../core/network/api_client.dart';
import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../services/exemption_service.dart';
import '../services/permission_service.dart';
import '../services/theme_service.dart';
import '../widgets/app_drawer.dart';
import '../widgets/design_kit.dart';
import '../widgets/identity_dialog.dart';
import 'add_exemption_screen.dart';
import 'hr/exemption_status.dart';

/// قائمة واحدة «الأذونات والإجازات» بنطاق صلاحية: الموظف طلباته
/// فقط («طلباتي»)، ومن يملك العرض/الاعتماد نطاقه كاملًا مع فلتر
/// طلباتي/الكل يفرضه الخادم. نموذج واحد «طلب إذن» إضافة وتعديل،
/// ومدخل واحد في القائمة — لا شاشة «طلباتي» منفصلة بعد الآن.
///
/// التصميم بنفس لغة شاشة «طلب إذن» المعتمدة مرجعًا من أحمد
/// (2026-12-28) بألوانها وأزرارها: شريط نافي بأيقونة ذهبية
/// وكبسولة ذهبية، هيرو متدرج بقيمة ذهبية كبيرة وصندوق زجاجي
/// وحبوب زجاجية، كروت بيضاء بأقسام وبلاطات مختارها نافي بحد
/// ذهبي، مدخلات slate بتركيز ذهبي، وأزرار ذهبية.
class ExemptionsScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// طلب مقصود من إشعار: يُميّز في القائمة ويُفتح في التفاصيل.
  final int? initialExemptionId;

  const ExemptionsScreen({
    super.key,
    required this.userId,
    required this.username,
    this.initialExemptionId,
  });

  @override
  State<ExemptionsScreen> createState() => _ExemptionsScreenState();
}

class _ExemptionsScreenState extends State<ExemptionsScreen> {
  final ExemptionService _service = ExemptionService();
  final TextEditingController _searchController = TextEditingController();

  List<dynamic> _rows = [];
  Map<String, int> _counts = {'all': 0, 'pending': 0, 'approved': 0, 'rejected': 0};
  bool _loading = true;
  String? _error;
  String? _statusFilter; // null = الكل
  String? _typeFilter;
  DateTime? _dateFrom;
  DateTime? _dateTo;
  bool _acting = false;
  bool _mineOnly = false; // فلتر طلباتي/الكل لصاحب نطاق العرض

  PermissionService get _perms => PermissionService();
  bool get _isDark => ThemeService().isDarkMode;
  bool get _canView => _perms.canViewExemptions;
  bool get _isManagerScope => _perms.isExemptionManagerRole || _perms.canView(FormNames.dailyExemptions);
  bool get _canAdd => _perms.canAddExemptions || _perms.employeeId != null;
  bool get _canApprove => _perms.canApproveExemptions;
  bool get _canDelete => _perms.canDeleteExemptions;

  /// تعديل صف: صاحب بوابة الاعتماد/التعديل ضمن نطاقه، أو صاحب
  /// الطلب وهو قيد الاعتماد — نفس فرض الخادم، والمرفوض لا يُعدَّل.
  bool _canEditRow(Map row) {
    if (exemptionStatusKey(row) == 'rejected') return false;
    if (_canApprove) return true;
    final ownId = _perms.employeeId;
    return ownId != null &&
        (row['EmployeeID'] as num?)?.toInt() == ownId &&
        exemptionStatusKey(row) == 'pending';
  }

  @override
  void initState() {
    super.initState();
    if (_canView) _loadAll();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _service.getList(
          mineOnly: _isManagerScope && _mineOnly,
          status: _statusFilter,
          employeeName: _searchController.text.trim().isEmpty
              ? null
              : _searchController.text.trim(),
          reasonCode: _typeFilter,
          dateFrom: _dateFrom == null
              ? null
              : DateFormat('yyyy-MM-dd').format(_dateFrom!),
          dateTo: _dateTo == null
              ? null
              : DateFormat('yyyy-MM-dd').format(_dateTo!),
        ),
        _service.getList(mineOnly: _isManagerScope && _mineOnly),
      ]);
      if (!mounted) return;
      final all = results[1];
      final rows = List<dynamic>.from(results[0]);
      // طلب الإشعار أولًا حتى يراه المدير فور الفتح
      final targetId = widget.initialExemptionId;
      if (targetId != null && targetId > 0) {
        rows.sort((a, b) {
          final aHit = (a as Map)['ExemptionID'] == targetId ? 0 : 1;
          final bHit = (b as Map)['ExemptionID'] == targetId ? 0 : 1;
          return aHit - bHit;
        });
      }
      setState(() {
        _rows = rows;
        _counts = {
          'all': all.length,
          'pending': all.where((r) => exemptionStatusKey(r as Map) == 'pending').length,
          'approved': all.where((r) => exemptionStatusKey(r as Map) == 'approved').length,
          'rejected': all.where((r) => exemptionStatusKey(r as Map) == 'rejected').length,
        };
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'فشل الاتصال بالخادم';
        _loading = false;
      });
    }
  }

  void _snack(String message, {bool error = false}) {
    AppSnackbar.show(context, message, type: AppSnackbar.typeFor(error
            ? (mounted ? (_isDark ? AppColors.errorLight : AppColors.error) : null)
            : null), backgroundColor: error
            ? (mounted ? (_isDark ? AppColors.errorLight : AppColors.error) : null)
            : null);
  }

  Future<void> _approve(Map row) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      await _service.approve((row['ExemptionID'] as num).toInt());
      _snack('تم اعتماد الطلب');
      await _loadAll();
    } on ApiException catch (e) {
      _snack(e.message, error: true);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _reject(Map row) async {
    final outcome = await showDialog<_RejectOutcome>(
      context: context,
      builder: (_) => _RejectExemptionDialog(row: row),
    );
    if (outcome == null || _acting) return;
    setState(() => _acting = true);
    try {
      await _service.reject(
        (row['ExemptionID'] as num).toInt(),
        reason: outcome.reason,
      );
      _snack('تم رفض الطلب');
      await _loadAll();
    } on ApiException catch (e) {
      _snack(e.message, error: true);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _delete(Map row) async {
    final confirmed = await showIdentityConfirmDialog(
      context: context,
      icon: Icons.delete_rounded,
      title: 'حذف الطلب',
      message:
          'سيُحذف طلب ${row['EmployeeName'] ?? ''} بتاريخ ${_dateLabel(row)} نهائيًا، ومعه سجل الحضور المرتبط إن كان معتمدًا.',
      confirmLabel: 'حذف',
      danger: true,
    );
    if (!confirmed || _acting) return;
    setState(() => _acting = true);
    try {
      await _service.delete((row['ExemptionID'] as num).toInt());
      _snack('تم حذف الطلب');
      await _loadAll();
    } on ApiException catch (e) {
      _snack(e.message, error: true);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _openCreate() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddExemptionScreen(username: widget.username),
      ),
    );
    if (result == true) _loadAll();
  }

  Future<void> _openEdit(Map row) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddExemptionScreen(
          username: widget.username,
          existing: Map<String, dynamic>.from(row),
        ),
      ),
    );
    if (result == true) _loadAll();
  }

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      initialDateRange: _dateFrom != null && _dateTo != null
          ? DateTimeRange(start: _dateFrom!, end: _dateTo!)
          : null,
    );
    if (picked != null) {
      setState(() {
        _dateFrom = picked.start;
        _dateTo = picked.end;
      });
      _loadAll();
    }
  }

  String _dateLabel(Map row) {
    final raw = row['ExemptionDate']?.toString() ?? '';
    final d = DateTime.tryParse(raw);
    if (d == null) return raw;
    return DateFormat('d MMMM yyyy', 'ar').format(d);
  }

  String _dayName(Map row) {
    final d = DateTime.tryParse(row['ExemptionDate']?.toString() ?? '');
    if (d == null) return '';
    return DateFormat('EEEE', 'ar').format(d);
  }

  bool get _largeFont => MediaQuery.textScalerOf(context).scale(10) > 12;

  String _durationLabel(Map row) {
    final isFullDay = row['IsFullDay'] != false && row['IsFullDay'] != 0;
    if (isFullDay) return 'يوم كامل';
    final from = row['FromTime']?.toString() ?? '';
    final to = row['ToTime']?.toString() ?? '';
    final hours = row['Hours'];
    final range = (from.isNotEmpty && to.isNotEmpty)
        ? 'من $from إلى $to'
        : '';
    final amount = hours == null ? '' : '$hours ساعة';
    if (range.isNotEmpty && amount.isNotEmpty) return '$range • $amount';
    return range.isNotEmpty ? range : (amount.isEmpty ? 'بالساعات' : amount);
  }

  InputDecoration _modernInputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        color: AppColors.textSecondary(_isDark),
        fontSize: 11.5,
      ),
      prefixIcon: Icon(icon, color: AppColors.goldDark, size: 19),
      filled: true,
      fillColor:
          _isDark ? Colors.white.withValues(alpha: 0.03) : AppPalette.slate50,
      border: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: AppColors.divider(_isDark)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: BorderSide(color: AppColors.divider(_isDark)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.all(AppRadius.md),
        borderSide: const BorderSide(color: AppColors.gold, width: 1.4),
      ),
    );
  }

  Widget _card({required Widget child}) {
    return AppCard(
      color: _isDark ? AppPalette.slate800 : Colors.white,
      padding: const EdgeInsets.all(AppSpacing.lg),
      radius: AppRadius.xxl,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _isManagerScope && !_mineOnly ? 'الأذونات والإجازات' : 'طلباتي';
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        drawer: buildAppDrawer(currentRoute: 'frmDailyExemptions'),
        backgroundColor: _isDark ? AppPalette.navyInk : AppPalette.slate100,
        appBar: AppBar(
          backgroundColor: AppColors.navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
          leading: const AppDrawerMenuButton(),
          title: Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.2),
                  borderRadius: AppRadius.all(AppRadius.xs),
                ),
                child: const Icon(
                  Icons.event_note_rounded,
                  color: AppColors.gold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      _isManagerScope && !_mineOnly
                          ? 'طلبات الموظفين واعتمادها'
                          : 'طلباتك وحالة اعتمادها',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: <Widget>[
            Container(
              margin: const EdgeInsets.symmetric(
                vertical: AppSpacing.sm + 2,
                horizontal: AppSpacing.md,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: AppColors.gold,
                borderRadius: AppRadius.all(AppRadius.pill),
              ),
              alignment: Alignment.center,
              child: Text(
                '${_counts['pending'] ?? 0} قيد الاعتماد',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: AppColors.navy,
                ),
              ),
            ),
          ],
        ),
        body: !_canView
            ? const AppEmpty(
                message: 'لا توجد صلاحية لعرض الأذونات والإجازات',
                icon: Icons.lock_rounded,
              )
            : SafeArea(
                child: RefreshIndicator(
                  onRefresh: _loadAll,
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.lg,
                      AppSpacing.lg,
                      AppSpacing.xxl,
                    ),
                    children: <Widget>[
                      _buildHero(),
                      if (_isManagerScope) ...<Widget>[
                        const SizedBox(height: AppSpacing.lg),
                        _buildScopeToggle(),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      _buildFiltersCard(),
                      const SizedBox(height: AppSpacing.lg),
                      ..._buildBodyChildren(),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildHero() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppGradients.identityCard,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xxl),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    const Text(
                      'قيد الاعتماد',
                      style: TextStyle(fontSize: 11.5, color: Colors.white70),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_counts['pending'] ?? 0}',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: AppColors.gold,
                        height: 1.15,
                      ),
                    ),
                    Text(
                      _isManagerScope && !_mineOnly
                          ? 'طلبات الموظفين بانتظار القرار'
                          : 'طلباتك بانتظار القرار',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: AppRadius.all(AppRadius.lg),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: Column(
                  children: <Widget>[
                    Text(
                      '${_counts['all'] ?? 0}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.1,
                      ),
                    ),
                    const Text(
                      'كل الطلبات',
                      style: TextStyle(fontSize: 11, color: AppColors.gold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final pillWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - 10) / 2;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  SizedBox(
                    width: pillWidth,
                    child: _glassPill(
                      icon: Icons.check_circle_rounded,
                      label: 'معتمد',
                      value: '${_counts['approved'] ?? 0}',
                    ),
                  ),
                  SizedBox(
                    width: pillWidth,
                    child: _glassPill(
                      icon: Icons.cancel_rounded,
                      label: 'مرفوض',
                      value: '${_counts['rejected'] ?? 0}',
                      isHighlighted: true,
                    ),
                  ),
                ],
              );
            },
          ),
          if (_canAdd) ...<Widget>[
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              width: double.infinity,
              child: GoldButton(
                label: _perms.canAddExemptions ? 'إضافة طلب' : 'طلب جديد',
                icon: Icons.add_rounded,
                onPressed: _openCreate,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _glassPill({
    required IconData icon,
    required String label,
    required String value,
    bool isHighlighted = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: isHighlighted
            ? AppColors.gold.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.07),
        borderRadius: AppRadius.all(AppRadius.sm),
        border: Border.all(
          color: isHighlighted
              ? AppColors.gold.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: AppColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoCell(String label, String value, IconData icon) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: _isDark
            ? Colors.white.withValues(alpha: 0.03)
            : AppPalette.slate50,
        borderRadius: AppRadius.all(AppRadius.md),
        border: Border.all(color: AppColors.divider(_isDark)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 18, color: AppColors.goldDark),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary(_isDark),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text(_isDark),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoGrid(List<Widget> cells) {
    final visible = cells.where((c) => c is! SizedBox).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final cellWidth = _largeFont
            ? constraints.maxWidth
            : (constraints.maxWidth - AppSpacing.sm) / 2;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final cell in visible)
              SizedBox(width: cellWidth, child: cell),
          ],
        );
      },
    );
  }

  /// فلتر النطاق لصاحب العرض/الاعتماد: الكل أو طلباته هو فقط.
  Widget _buildScopeToggle() {
    Widget option(String label, bool mine) {
      final selected = _mineOnly == mine;
      return Expanded(
        child: FilledButton(
          onPressed: selected
              ? null
              : () {
                  setState(() => _mineOnly = mine);
                  _loadAll();
                },
          style: FilledButton.styleFrom(
            backgroundColor: selected
                ? AppColors.navy
                : (_isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : AppPalette.slate100),
            foregroundColor:
                selected ? Colors.white : AppColors.text(_isDark),
            disabledBackgroundColor: AppColors.navy,
            disabledForegroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.all(AppRadius.md),
              side: BorderSide(
                color: selected ? AppColors.gold : AppColors.divider(_isDark),
              ),
            ),
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
          ),
        ),
      );
    }

    return Row(
      children: <Widget>[
        option('الكل', false),
        const SizedBox(width: AppSpacing.sm),
        option('طلباتي', true),
      ],
    );
  }

  Widget _filterTile({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.all(AppRadius.md),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.navy
              : (_isDark
                  ? Colors.white.withValues(alpha: 0.03)
                  : AppPalette.slate50),
          borderRadius: AppRadius.all(AppRadius.md),
          border: Border.all(
            color: selected ? AppColors.gold : AppColors.divider(_isDark),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: <Widget>[
            if (icon != null) ...<Widget>[
              Icon(icon, size: 20, color: AppColors.gold),
              const SizedBox(width: AppSpacing.sm),
            ],
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w900,
                  color: selected ? Colors.white : AppColors.text(_isDark),
                ),
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: AppColors.gold,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFiltersCard() {
    const types = ['إذن', 'مأمورية', 'مهمة رسمية', 'انصراف مبكر'];
    final statuses = <(String?, String, String)>[
      (null, 'الكل', 'all'),
      ('Pending', 'قيد الاعتماد', 'pending'),
      ('Approved', 'معتمد', 'approved'),
      ('Rejected', 'مرفوض', 'rejected'),
    ];
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const AppSectionHeader(
            title: 'بحث وفلاتر',
            icon: Icons.search_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _searchController,
            decoration: _modernInputDecoration(
              _isManagerScope && !_mineOnly
                  ? 'بحث باسم الموظف'
                  : 'بحث في طلباتي',
              Icons.search_rounded,
            ),
            onSubmitted: (_) => _loadAll(),
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final tileWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - AppSpacing.sm) / 2;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  for (final (value, label, countKey) in statuses)
                    SizedBox(
                      width: tileWidth,
                      child: _filterTile(
                        label: '$label (${_counts[countKey] ?? 0})',
                        selected: _statusFilter == value,
                        onTap: () {
                          setState(() => _statusFilter = value);
                          _loadAll();
                        },
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final tileWidth = _largeFont
                  ? constraints.maxWidth
                  : (constraints.maxWidth - AppSpacing.sm) / 2;
              return Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  SizedBox(
                    width: tileWidth,
                    child: _filterTile(
                      label: 'كل الأنواع',
                      selected: _typeFilter == null,
                      onTap: () {
                        setState(() => _typeFilter = null);
                        _loadAll();
                      },
                    ),
                  ),
                  for (final type in types)
                    SizedBox(
                      width: tileWidth,
                      child: _filterTile(
                        label: type,
                        icon: exemptionReasonIcon(type),
                        selected: _typeFilter == type,
                        onTap: () {
                          setState(() => _typeFilter = type);
                          _loadAll();
                        },
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDateRange,
                  icon: Icon(
                    _dateFrom == null
                        ? Icons.calendar_month_rounded
                        : Icons.event_available_rounded,
                    size: 18,
                  ),
                  label: Text(
                    _dateFrom == null
                        ? 'تصفية بمدى تاريخ'
                        : '${DateFormat('d MMMM', 'ar').format(_dateFrom!)} — ${DateFormat('d MMMM yyyy', 'ar').format(_dateTo!)}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor:
                        _isDark ? AppColors.goldLight : AppColors.navy,
                    side: BorderSide(
                      color: _isDark ? AppColors.goldLight : AppColors.gold,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: AppRadius.all(AppRadius.md),
                    ),
                  ),
                ),
              ),
              if (_dateFrom != null) ...<Widget>[
                const SizedBox(width: AppSpacing.sm),
                IconButton(
                  onPressed: () {
                    setState(() {
                      _dateFrom = null;
                      _dateTo = null;
                    });
                    _loadAll();
                  },
                  icon: const Icon(Icons.clear_rounded, size: 20),
                  tooltip: 'إلغاء التاريخ',
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildBodyChildren() {
    if (_loading) {
      return const <Widget>[
        Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: AppLoading(),
        ),
      ];
    }
    if (_error != null) {
      return <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: AppError(message: _error!, onRetry: _loadAll),
        ),
      ];
    }
    if (_rows.isEmpty) {
      return const <Widget>[
        Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: AppEmpty(message: 'لا توجد طلبات مطابقة'),
        ),
      ];
    }
    return <Widget>[
      for (var i = 0; i < _rows.length; i++) ...<Widget>[
        if (i > 0) const SizedBox(height: AppSpacing.lg),
        _buildCard(_rows[i] as Map),
      ],
    ];
  }

  Widget _actionButtons(Map row, {VoidCallback? beforeAction}) {
    final statusKey = exemptionStatusKey(row);
    final canDecide = statusKey == 'pending' && _canApprove;
    final buttons = <Widget>[
      if (canDecide)
        GoldButton(
          label: 'اعتماد',
          icon: Icons.check_rounded,
          onPressed: _acting
              ? null
              : () {
                  beforeAction?.call();
                  _approve(row);
                },
        ),
      if (canDecide)
        OutlinedButton.icon(
          onPressed: _acting
              ? null
              : () {
                  beforeAction?.call();
                  _reject(row);
                },
          icon: const Icon(Icons.close_rounded, size: 18),
          label: const Text(
            'رفض',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: _isDark ? AppColors.errorLight : AppColors.error,
            side: BorderSide(
              color: _isDark ? AppColors.errorLight : AppColors.error,
            ),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.all(AppRadius.md),
            ),
          ),
        ),
      if (_canEditRow(row))
        OutlinedButton.icon(
          onPressed: _acting
              ? null
              : () {
                  beforeAction?.call();
                  _openEdit(row);
                },
          icon: const Icon(Icons.edit_rounded, size: 18),
          label: const Text(
            'تعديل',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: _isDark ? AppColors.goldLight : AppColors.navy,
            side: BorderSide(
              color: _isDark ? AppColors.goldLight : AppColors.gold,
            ),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.all(AppRadius.md),
            ),
          ),
        ),
      if (_canDelete)
        OutlinedButton.icon(
          onPressed: _acting
              ? null
              : () {
                  beforeAction?.call();
                  _delete(row);
                },
          icon: const Icon(Icons.delete_outline_rounded, size: 18),
          label: const Text(
            'حذف',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: _isDark ? AppColors.errorLight : AppColors.error,
            side: BorderSide(
              color: _isDark ? AppColors.errorLight : AppColors.error,
            ),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.all(AppRadius.md),
            ),
          ),
        ),
    ];
    if (buttons.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final count = _largeFont ? 1 : buttons.length;
        final width = count == 1
            ? constraints.maxWidth
            : (constraints.maxWidth - AppSpacing.sm * (count - 1)) / count;
        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final button in buttons)
              SizedBox(width: width, child: button),
          ],
        );
      },
    );
  }

  Widget _buildCard(Map row) {
    final statusKey = exemptionStatusKey(row);
    final reason = row['ReasonCode']?.toString() ?? '';
    final isDeducted = row['IsDeducted'] != false && row['IsDeducted'] != 0;
    final isTarget = widget.initialExemptionId != null &&
        row['ExemptionID'] == widget.initialExemptionId;
    final hasActions = (statusKey == 'pending' && _canApprove) ||
        _canDelete ||
        _canEditRow(row);

    return InkWell(
      onTap: () => _showDetails(row),
      borderRadius: BorderRadius.circular(AppRadius.xxl),
      child: _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _avatar(row),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        row['EmployeeName']?.toString() ?? '—',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: AppColors.text(_isDark),
                        ),
                      ),
                      if ((row['Department']?.toString() ?? '').isNotEmpty)
                        Text(
                          row['Department'].toString(),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textSecondary(_isDark),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    StatusBadge(
                      label: exemptionStatusLabel(statusKey),
                      color: exemptionStatusColor(statusKey, _isDark),
                      icon: exemptionStatusIcon(statusKey),
                      small: true,
                    ),
                    if (isTarget) ...<Widget>[
                      const SizedBox(height: 6),
                      const StatusBadge(
                        label: 'طلب الإشعار',
                        color: AppColors.gold,
                        icon: Icons.notifications_active_rounded,
                        small: true,
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: AppGradients.identityCard,
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: AppRadius.all(AppRadius.lg),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    exemptionReasonIcon(reason),
                    size: 22,
                    color: AppColors.gold,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          reason.isEmpty ? '—' : reason,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: AppColors.gold,
                          ),
                        ),
                        Text(
                          '${_dateLabel(row)} • ${_dayName(row)}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: AppRadius.all(AppRadius.md),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Column(
                      children: <Widget>[
                        Text(
                          _durationLabel(row),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        const Text(
                          'المدة',
                          style:
                              TextStyle(fontSize: 11, color: AppColors.gold),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _infoGrid(<Widget>[
              _infoCell(
                'الخصم',
                isDeducted ? 'يُخصم من الراتب' : 'لا يُخصم',
                Icons.payments_outlined,
              ),
              _infoCell(
                'القسم',
                row['Department']?.toString() ?? '',
                Icons.apartment_rounded,
              ),
              _infoCell(
                'السبب',
                row['Description']?.toString() ?? '',
                Icons.edit_note_rounded,
              ),
              _infoCell(
                'ملاحظات',
                row['Notes']?.toString() ?? '',
                Icons.notes_rounded,
              ),
              _infoCell(
                'المنشئ',
                row['CreatedBy']?.toString() ?? '',
                Icons.person_rounded,
              ),
              _infoCell(
                statusKey == 'rejected' ? 'الرافض' : 'المعتمد',
                row['ApprovedBy']?.toString() ?? '',
                Icons.verified_rounded,
              ),
              _infoCell(
                'تاريخ الإنشاء',
                row['CreatedDate'] == null
                    ? ''
                    : _dateLabel({'ExemptionDate': row['CreatedDate']}),
                Icons.calendar_month_rounded,
              ),
            ]),
            if (hasActions) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              _actionButtons(row),
            ],
          ],
        ),
      ),
    );
  }

  void _showDetails(Map row) {
    final statusKey = exemptionStatusKey(row);
    final reason = row['ReasonCode']?.toString() ?? '';
    final isDeducted = row['IsDeducted'] != false && row['IsDeducted'] != 0;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          decoration: BoxDecoration(
            color: _isDark ? AppPalette.navyInk : AppPalette.slate100,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppRadius.xxl),
            ),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: AppGradients.identityCard,
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.xxl),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: AppColors.navy.withValues(alpha: 0.25),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            _avatar(row),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  const Text(
                                    'تفاصيل الطلب',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: Colors.white70,
                                    ),
                                  ),
                                  Text(
                                    row['EmployeeName']?.toString() ?? '—',
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w900,
                                      color: AppColors.gold,
                                      height: 1.15,
                                    ),
                                  ),
                                  if ((row['Department']?.toString() ?? '')
                                      .isNotEmpty)
                                    Text(
                                      row['Department'].toString(),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.white70,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            StatusBadge(
                              label: exemptionStatusLabel(statusKey),
                              color: exemptionStatusColor(statusKey, _isDark),
                              icon: exemptionStatusIcon(statusKey),
                              small: true,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        LayoutBuilder(
                          builder:
                              (BuildContext context, BoxConstraints c) {
                            final pillWidth = _largeFont
                                ? c.maxWidth
                                : (c.maxWidth - 10) / 2;
                            return Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: <Widget>[
                                SizedBox(
                                  width: pillWidth,
                                  child: _glassPill(
                                    icon: exemptionReasonIcon(reason),
                                    label: 'نوع الطلب',
                                    value: reason.isEmpty ? '—' : reason,
                                  ),
                                ),
                                SizedBox(
                                  width: pillWidth,
                                  child: _glassPill(
                                    icon: Icons.schedule_rounded,
                                    label: 'المدة',
                                    value: _durationLabel(row),
                                    isHighlighted: true,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const AppSectionHeader(
                          title: 'بيانات الطلب',
                          icon: Icons.event_note_rounded,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        _infoGrid(<Widget>[
                          _infoCell(
                            'التاريخ',
                            '${_dateLabel(row)} • ${_dayName(row)}',
                            Icons.calendar_month_rounded,
                          ),
                          _infoCell(
                            'المدة',
                            _durationLabel(row),
                            Icons.schedule_rounded,
                          ),
                          _infoCell(
                            'الخصم',
                            isDeducted ? 'يُخصم من الراتب' : 'لا يُخصم',
                            Icons.payments_outlined,
                          ),
                          _infoCell(
                            'القسم',
                            row['Department']?.toString() ?? '',
                            Icons.apartment_rounded,
                          ),
                          _infoCell(
                            'السبب',
                            row['Description']?.toString() ?? '',
                            Icons.edit_note_rounded,
                          ),
                          _infoCell(
                            'ملاحظات',
                            row['Notes']?.toString() ?? '',
                            Icons.notes_rounded,
                          ),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const AppSectionHeader(
                          title: 'الإنشاء والاعتماد',
                          icon: Icons.verified_rounded,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        _infoGrid(<Widget>[
                          _infoCell(
                            'المنشئ',
                            row['CreatedBy']?.toString() ?? '',
                            Icons.person_rounded,
                          ),
                          _infoCell(
                            statusKey == 'rejected' ? 'الرافض' : 'المعتمد',
                            row['ApprovedBy']?.toString() ?? '',
                            Icons.verified_rounded,
                          ),
                          _infoCell(
                            'تاريخ الإنشاء',
                            row['CreatedDate'] == null
                                ? ''
                                : _dateLabel(
                                    {'ExemptionDate': row['CreatedDate']}),
                            Icons.calendar_month_rounded,
                          ),
                          _infoCell(
                            'الحالة',
                            exemptionStatusLabel(statusKey),
                            exemptionStatusIcon(statusKey),
                          ),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _actionButtons(
                    row,
                    beforeAction: () => Navigator.pop(sheetContext),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _avatar(Map row) {
    final gender = row['Gender']?.toString();
    if (gender != null && gender.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.asset(
          gender == 'أنثى'
              ? 'assets/images/default_avatar_female.png'
              : 'assets/images/default_avatar_male.png',
          width: 44,
          height: 44,
          fit: BoxFit.cover,
        ),
      );
    }
    final name = row['EmployeeName']?.toString() ?? '';
    return CircleAvatar(
      radius: 22,
      backgroundColor: AppColors.navy.withValues(alpha: _isDark ? 0.5 : 0.1),
      child: Text(
        name.isNotEmpty ? name.characters.first : '؟',
        style: TextStyle(
          color: _isDark ? AppColors.goldLight : AppColors.navy,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// نتيجة حوار الرفض: تأكيد مع سبب اختياري.
class _RejectOutcome {
  final String? reason;
  const _RejectOutcome(this.reason);
}

/// حوار رفض يملك وحدة تحكّمه داخل حالته — تُحرَّر في dispose الخاصة
/// بالحوار بعد زوال مساره تمامًا (نفس درس حوارات السلف: تحرير وحدة
/// تحكّم من حالة الشاشة لحظة بدء إغلاق الحوار كان يُسقط التطبيق).
class _RejectExemptionDialog extends StatefulWidget {
  final Map row;
  const _RejectExemptionDialog({required this.row});

  @override
  State<_RejectExemptionDialog> createState() =>
      _RejectExemptionDialogState();
}

class _RejectExemptionDialogState extends State<_RejectExemptionDialog> {
  final TextEditingController _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = ThemeService().isDarkMode;
    final name = widget.row['EmployeeName']?.toString() ?? '';
    return IdentityDialog(
      icon: Icons.cancel_rounded,
      title: 'رفض الطلب',
      subtitle: name,
      actions: [
        IdentityDialogAction(
          label: 'إلغاء',
          onPressed: () => Navigator.pop(context),
        ),
        IdentityDialogAction(
          label: 'رفض',
          icon: Icons.close_rounded,
          danger: true,
          filled: true,
          onPressed: () => Navigator.pop(
            context,
            _RejectOutcome(_reasonController.text.trim()),
          ),
        ),
      ],
      child: TextField(
        controller: _reasonController,
        maxLines: 3,
        decoration: InputDecoration(
          labelText: 'سبب الرفض (اختياري)',
          filled: true,
          fillColor: AppColors.inputFill(isDark),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}
