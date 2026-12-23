import 'package:flutter/material.dart';

import '../../services/app_colors.dart';
import '../../services/design_tokens.dart';
import '../../services/materials_service.dart';
import '../../services/permission_service.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/design_kit.dart';
import 'material_catalog_screen.dart';
import 'material_invoices_screen.dart';
import 'material_receipts_screen.dart';
import 'material_requests_screen.dart';
import 'material_stock_screen.dart';
import 'materials_common.dart';

/// لوحة خامات المصنع — مدخل الوحدة: عدّادات حقيقية من الخادم
/// وإجراءات سريعة ببوابات بلازور. مال مشتريات الشهر لمن يرى
/// فواتير الشراء فقط، وقيمة المخزون للأدمن ومدير الحسابات
/// والمحاسب فقط — يصلان null لغيرهما فلا تُرسم بلاطتاهما.
class MaterialsDashboardScreen extends StatefulWidget {
  final int userId;
  final String username;

  /// لقطة ثابتة للاختبارات الذهبية فقط بدل الجلب من الشبكة.
  final Map<String, dynamic>? debugSnapshot;

  const MaterialsDashboardScreen({
    super.key,
    required this.userId,
    required this.username,
    this.debugSnapshot,
  });

  @override
  State<MaterialsDashboardScreen> createState() =>
      _MaterialsDashboardScreenState();
}

class _MaterialsDashboardScreenState extends State<MaterialsDashboardScreen> {
  final MaterialsService _service = MaterialsService();

  Map<String, dynamic> _data = {};
  bool _loading = true;
  String? _error;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Map<String, dynamic> get _summary => mMap(_data['summary']);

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
    if (widget.debugSnapshot != null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getSummary();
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

  Future<void> _open(Widget screen) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = _isDark;
    final summary = _summary;
    final canCreateRequest = matPerm(_data, 'canCreatePurchaseRequest');
    final canWriteInvoice = matPerm(_data, 'canWritePurchaseInvoices');
    final canViewInvoices = matPerm(_data, 'canViewPurchaseInvoices');
    final canReceive = matPerm(_data, 'canReceive');
    final monthTotal = summary['monthPurchasesTotal'];
    final stockValue = summary['stockValue'];

    return Scaffold(
      drawer: buildAppDrawer(currentRoute: FormNames.materialsDashboard),
      backgroundColor: AppColors.classicBg(isDark),
      appBar: mAppBar(
        context,
        title: 'لوحة خامات المصنع',
        drawer: true,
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
        emptyIcon: Icons.warehouse_rounded,
        onRefresh: _load,
        children: [
          mAnchor(
            context,
            icon: Icons.warehouse_rounded,
            title: 'خامات المصنع',
            subtitle: 'كتالوج وأرصدة وطلبات شراء وفواتير شراء الخامات '
                'في مخازن خامات المصنع المعيّنة',
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: MStatTile(
                  label: 'خامات نشطة',
                  count: mInt(summary['activeMaterials']),
                  icon: Icons.category_rounded,
                  color: AppColors.classicGold(isDark),
                  selected: false,
                  onTap: () => _open(
                    MaterialCatalogScreen(
                      userId: widget.userId,
                      username: widget.username,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: MStatTile(
                  label: 'مخازن معيّنة',
                  count: mInt(summary['designatedWarehouses']),
                  icon: Icons.warehouse_rounded,
                  color: AppColors.classicInfo(isDark),
                  selected: false,
                  onTap: () => _open(
                    MaterialStockScreen(
                      userId: widget.userId,
                      username: widget.username,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: MStatTile(
                  label: 'تحت حد الطلب',
                  count: mInt(summary['lowStockCount']),
                  icon: Icons.warning_amber_rounded,
                  color: AppColors.classicWarning(isDark),
                  selected: mInt(summary['lowStockCount']) > 0,
                  onTap: () => _open(
                    MaterialStockScreen(
                      userId: widget.userId,
                      username: widget.username,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          matSectionTitle(
            context,
            icon: Icons.assignment_rounded,
            title: 'يحتاج متابعة الآن',
            subtitle: 'طلبات وفواتير بانتظار حسم أو استلام',
          ),
          const SizedBox(height: AppSpacing.sm),
          MatCard(
            icon: Icons.fact_check_rounded,
            title: 'طلبات بانتظار مراجعة المصنع',
            badge: StatusBadge(
              label: '${mInt(summary['pendingFactoryReview'])}',
              color: AppColors.classicWarning(isDark),
              icon: Icons.hourglass_top_rounded,
              small: true,
            ),
            onTap: () => _open(
              MaterialRequestsScreen(
                userId: widget.userId,
                username: widget.username,
                initialStatus: 'PendingFactoryReview',
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          MatCard(
            icon: Icons.approval_rounded,
            title: 'طلبات بانتظار اعتماد الكميات',
            badge: StatusBadge(
              label: '${mInt(summary['pendingApproval'])}',
              color: AppColors.classicWarning(isDark),
              icon: Icons.hourglass_top_rounded,
              small: true,
            ),
            onTap: () => _open(
              MaterialRequestsScreen(
                userId: widget.userId,
                username: widget.username,
                initialStatus: 'PendingApproval',
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          MatCard(
            icon: Icons.assignment_turned_in_rounded,
            title: 'طلبات معتمدة بها متبقٍّ قابل للشراء',
            badge: StatusBadge(
              label: '${mInt(summary['approvedWithRemaining'])}',
              color: AppColors.classicSuccess(isDark),
              icon: Icons.verified_rounded,
              small: true,
            ),
            onTap: () => _open(
              MaterialRequestsScreen(
                userId: widget.userId,
                username: widget.username,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          MatCard(
            icon: Icons.move_to_inbox_rounded,
            title: 'فواتير بانتظار الاستلام',
            badge: StatusBadge(
              label: '${mInt(summary['pendingReceipts'])}',
              color: AppColors.classicInfo(isDark),
              icon: Icons.schedule_rounded,
              small: true,
            ),
            onTap: canReceive
                ? () => _open(
                      MaterialReceiptsScreen(
                        userId: widget.userId,
                        username: widget.username,
                      ),
                    )
                : null,
          ),
          if (monthTotal != null || stockValue != null) ...[
            const SizedBox(height: AppSpacing.md),
            matSectionTitle(
              context,
              icon: Icons.account_balance_wallet_rounded,
              title: 'أرقام الخامات',
              subtitle: 'بآخر سعر شراء، ولأصحاب بواباتها فقط',
            ),
            const SizedBox(height: AppSpacing.sm),
            if (monthTotal != null)
              MatCard(
                icon: Icons.receipt_long_rounded,
                title: 'مشتريات الشهر',
                lines: [
                  mInfoLine(
                    context,
                    isDark,
                    'الإجمالي',
                    matMoney(monthTotal),
                    strong: true,
                  ),
                  mInfoLine(
                    context,
                    isDark,
                    'الفواتير',
                    '${mInt(summary['monthPurchasesCount'])}',
                  ),
                ],
                onTap: canViewInvoices
                    ? () => _open(
                          MaterialInvoicesScreen(
                            userId: widget.userId,
                            username: widget.username,
                          ),
                        )
                    : null,
              ),
            if (monthTotal != null && stockValue != null)
              const SizedBox(height: AppSpacing.sm),
            if (stockValue != null)
              MatCard(
                icon: Icons.inventory_2_rounded,
                title: 'قيمة مخزون الخامات',
                lines: [
                  mInfoLine(
                    context,
                    isDark,
                    'القيمة بآخر سعر شراء',
                    matMoney(stockValue),
                    strong: true,
                  ),
                ],
                onTap: () => _open(
                  MaterialStockScreen(
                    userId: widget.userId,
                    username: widget.username,
                  ),
                ),
              ),
          ],
          const SizedBox(height: AppSpacing.md),
          matSectionTitle(
            context,
            icon: Icons.bolt_rounded,
            title: 'إجراءات سريعة',
          ),
          const SizedBox(height: AppSpacing.sm),
          if (canCreateRequest)
            MActionButton(
              label: 'طلب شراء جديد',
              icon: Icons.add_rounded,
              color: AppColors.classicGold(isDark),
              onTap: () => _open(
                MaterialRequestsScreen(
                  userId: widget.userId,
                  username: widget.username,
                  openNewOnStart: true,
                ),
              ),
            ),
          if (canCreateRequest && canWriteInvoice)
            const SizedBox(height: AppSpacing.sm),
          if (canWriteInvoice)
            MActionButton(
              label: 'فاتورة شراء خامات جديدة',
              icon: Icons.receipt_long_rounded,
              color: AppColors.classicInfo(isDark),
              onTap: () => _open(
                MaterialInvoicesScreen(
                  userId: widget.userId,
                  username: widget.username,
                  openNewOnStart: true,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
