import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/job_order_module_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/design_kit.dart';
import '../manufacturing/manufacturing_common.dart';
import 'execution_order_detail_screen.dart';
import 'job_order_sheet_picker_screen.dart';

/// قائمة أوامر التنفيذ — شرائح بلازور نفسها (الكل/جارٍ/جزئي/
/// تم التسليم/بانتظار الاعتماد للمعتمِدين) بعدّادات حقيقية من
/// الخادم، وبطاقات منظمة بالناس والتواريخ والحالة. لا أسعار.
class ExecutionOrdersScreen extends StatefulWidget {
  final int userId;
  final String username;
  final int? partyId;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const ExecutionOrdersScreen({
    super.key,
    required this.userId,
    required this.username,
    this.partyId,
    this.debugSnapshot,
  });

  @override
  State<ExecutionOrdersScreen> createState() => _ExecutionOrdersScreenState();
}

class _ExecutionOrdersScreenState extends State<ExecutionOrdersScreen> {
  final JobOrderModuleService _service = JobOrderModuleService();
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _rows = [];
  Map<String, dynamic> _counts = {};
  bool _canApprove = false;
  String _slice = 'all';
  bool _loading = true;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  bool get _isDebug => widget.debugSnapshot != null;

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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _apply(Map<String, dynamic> data) {
    _rows = mList(data['rows']);
    _counts = mMap(data['counts']);
    _canApprove = mBool(mMap(data['permissions'])['canApprove']);
  }

  Future<void> _load() async {
    if (_isDebug) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getExecutionOrders(
        slice: _slice,
        search: _searchController.text.trim(),
        partyId: widget.partyId,
      );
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

  void _selectSlice(String slice) {
    if (_slice == slice) return;
    setState(() => _slice = slice);
    _load();
  }

  Future<void> _openRow(Map<String, dynamic> row) async {
    final invoiceId = mInt(row['invoiceId']);
    if (invoiceId <= 0) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ExecutionOrderDetailScreen(
          invoiceId: invoiceId,
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
    if (mounted) _load();
  }

  Widget _tiles(bool isDark) {
    final tiles = <(String, String, IconData, Color)>[
      ('all', 'الكل', Icons.list_alt_rounded, AppColors.classicGold(isDark)),
      ('running', 'جارٍ', Icons.play_circle_rounded,
          AppColors.classicInfo(isDark)),
      ('partial', 'جزئي', Icons.pie_chart_rounded,
          AppColors.classicWarning(isDark)),
      ('done', 'تم التسليم', Icons.verified_rounded,
          AppColors.classicSuccess(isDark)),
      if (_canApprove)
        ('waiting', 'بانتظار الاعتماد', Icons.hourglass_top_rounded,
            AppColors.classicError(isDark)),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final tile in tiles) ...[
            MStatTile(
              label: tile.$2,
              count: mInt(_counts[tile.$1]),
              icon: tile.$3,
              color: tile.$4,
              selected: _slice == tile.$1,
              onTap: () => _selectSlice(tile.$1),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _rowCard(bool isDark, Map<String, dynamic> row) {
    final textTheme = Theme.of(context).textTheme;
    final finished = mBool(row['finished']);
    final late = mBool(row['late']);
    return AppCard(
      onTap: () => _openRow(row),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mStr(row['partyName'], 'العميل'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(
                        color: AppColors.classicText(isDark),
                        fontWeight: FontWeight.w800,
                        fontSize: 15.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${mStr(row['invoiceNumber'])} · ${mInt(row['itemCount'])} منتج',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.classicGold(isDark),
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  mStatusBadge(isDark, row['stateText']),
                  if (late) ...[
                    const SizedBox(height: 5),
                    StatusBadge(
                      label: 'متأخر',
                      color: AppColors.classicError(isDark),
                      icon: Icons.warning_amber_rounded,
                      small: true,
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(color: AppColors.classicBorder(isDark), height: 1),
          const SizedBox(height: 8),
          mInfoLine(context, isDark, 'مهندس التصميم',
              mStr(row['designName'], 'لم يُستلم')),
          mInfoLine(context, isDark, 'مهندس التنفيذ',
              mStr(row['executionName'], 'لم يُستلم')),
          mInfoLine(context, isDark, 'موظف المبيعات',
              mStr(row['salesName'], 'غير مسجّل')),
          mInfoLine(context, isDark, 'تاريخ الفاتورة',
              mDate(row['invoiceDate'])),
          mInfoLine(
            context,
            isDark,
            'تاريخ التسليم',
            mStr(row['deliveryDate']).isEmpty
                ? 'غير مسجّل'
                : mDate(row['deliveryDate']),
            strong: true,
          ),
          if (mStr(row['approvedAt']).isNotEmpty)
            mInfoLine(context, isDark, 'تاريخ الاعتماد',
                mDate(row['approvedAt'])),
          if (finished && mStr(row['finishedOn']).isNotEmpty)
            mInfoLine(context, isDark, 'آخر تسليم فعلي',
                mDate(row['finishedOn'])),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    return Scaffold(
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'أوامر التنفيذ',
        drawer: widget.partyId == null,
        actions: [
          // اختيار منتجات الورقة وطباعتها ببوابة الورقة نفسها
          // (الخادم يفرضها ويحصر البائع في عملائه).
          if (PermissionService().canPrintJobOrderSheetSelection)
            IconButton(
              icon: const Icon(Icons.print_rounded),
              tooltip: 'طباعة الجوب أوردر باختيار المنتجات',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => JobOrderSheetPickerScreen(
                    userId: widget.userId,
                    username: widget.username,
                  ),
                ),
              ),
            ),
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
              icon: Icons.assignment_turned_in_rounded,
              title: 'أوامر التنفيذ',
              subtitle:
                  'الاعتماد من المبيعات بعد موافقة العميل، والتسليم تاريخ الاعتماد مضافًا إليه أطول مدة تصنيع',
            ),
            const SizedBox(height: 12),
            MSearchBar(
              controller: _searchController,
              hint: 'ابحث برقم الفاتورة أو العميل أو المهندس…',
              onSearch: _load,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            _tiles(isDark),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 56),
                child: AppLoading(message: 'جارٍ تحميل أوامر التنفيذ…'),
              )
            else if (_error != null)
              AppError(message: _error!, onRetry: _load)
            else if (_rows.isEmpty)
              AppEmpty(
                message: 'لا توجد أوامر تنفيذ في هذه الشريحة',
                hint: 'غيّر الشريحة أو امسح البحث',
                icon: Icons.assignment_turned_in_rounded,
                onRefresh: _load,
              )
            else
              for (final row in _rows) ...[
                _rowCard(isDark, row),
                const SizedBox(height: 10),
              ],
          ],
        ),
      ),
    );
  }
}
