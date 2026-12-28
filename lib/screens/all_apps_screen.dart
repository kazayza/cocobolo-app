import 'package:flutter/material.dart';
import '../widgets/app_snackbar.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../services/app_colors.dart';
import '../services/design_tokens.dart';
import '../services/permission_service.dart';
import '../widgets/design_kit.dart';
import 'reports/crm_dashboard_screen.dart';
import 'reports/party_statement_screen.dart';
import 'products_screen.dart';
import 'price_list_screen.dart';
import 'quotations_screen.dart';
import 'job_orders_screen.dart';
import 'manufacturing/manufacturing_plans_screen.dart';
import 'manufacturing/stage_management_screen.dart';
import 'manufacturing/production_dashboard_screen.dart';
import 'manufacturing/factory_reports_screen.dart';
import 'crm/crm_calendar_screen.dart';
import 'crm/crm_client_file_screen.dart';
import 'crm/crm_interaction_log_screen.dart';
import 'crm/crm_reports_screen.dart';
import 'manufacturing/stage_follow_screen.dart';
import 'job_order/execution_orders_screen.dart';
import 'job_order/job_order_sheet_picker_screen.dart';
import 'job_spec/job_spec_search_screen.dart';
import 'factory_purchases_screen.dart';
import 'delivery_tracking_screen.dart';
import 'maintenance/maintenance_orders_screen.dart';
import 'purchase_receipts_screen.dart';
import 'additional_charges_screen.dart';
import 'payments_screen.dart';
import 'customer_care_screen.dart';
import 'customer_care_history_screen.dart';
import 'executive_cockpit_screen.dart';
import 'expenses/expense_dashboard_screen.dart';
import 'clients_screen.dart';
import 'tasks_screen.dart';
import 'opportunities_screen.dart';
import 'add_client_screen.dart';
import 'add_expense_screen.dart';
import 'add_opportunity_screen.dart';
import 'reports_screen.dart';
import 'hr/commissions_screen.dart';
import 'my_profile_screen.dart';

class AllAppsScreen extends StatefulWidget {
  final int userId;
  final String username;

  const AllAppsScreen({
    super.key,
    required this.userId,
    required this.username,
  });

  @override
  State<AllAppsScreen> createState() => _AllAppsScreenState();
}

class _AllAppsScreenState extends State<AllAppsScreen> {
  // لتتبع القسم المفتوح حالياً
  int? _expandedIndex;

  bool _canOpenForm(String formName) {
    final permissions = PermissionService();
    if (formName == FormNames.priceList) return permissions.canViewPriceList;
    if (formName == FormNames.quotationsList ||
        formName == FormNames.newQuotation) {
      return permissions.canViewQuotations;
    }
    if (formName == FormNames.jobOrders) {
      return permissions.canViewJobOrders;
    }
    if (formName == FormNames.productionPlans) {
      return permissions.canViewManufacturingPlans;
    }
    if (formName == FormNames.stageFollow) {
      return permissions.canViewStageFollow;
    }
    if (formName == FormNames.jobSpec) {
      return permissions.canViewJobSpec;
    }
    if (formName == FormNames.executionOrders) {
      return permissions.canViewExecutionOrders;
    }
    if (formName == FormNames.jobOrderSheetPrint) {
      return permissions.canPrintJobOrderSheetSelection;
    }
    if (formName == FormNames.productionDashboard) {
      return permissions.canViewProductionDashboard;
    }
    if (formName == FormNames.factoryReports) {
      return permissions.canViewFactoryReports;
    }
    if (formName == FormNames.stageManagement) {
      return permissions.canManageStages;
    }
    if (formName == FormNames.supplierInvoices) {
      return permissions.canViewFactoryPurchases;
    }
    if (formName == FormNames.invoiceDeliveryStatus) {
      return permissions.canViewDelivery;
    }
    if (formName == FormNames.deliveryMaintenance) {
      return permissions.canViewMaintenance;
    }
    if (formName == FormNames.purchaseReceiptStatus) {
      return permissions.canViewPurchaseReceipts;
    }
    if (formName == FormNames.additionalCharges) {
      return permissions.canViewAdditionalCharges;
    }
    if (formName == FormNames.customerCare ||
        formName == FormNames.customerCareHistory) {
      return permissions.canViewCustomerCare;
    }
    if (formName == FormNames.executiveCockpit) {
      return permissions.canViewExecutiveCockpit;
    }
    if (formName == FormNames.commissions) {
      return permissions.canViewCommissions;
    }
    // كشف الحساب: الأدوار وحدها كما في بلازور، لا المطالبة.
    if (formName == FormNames.reportCustomerBalance) {
      return permissions.canViewPartyStatement;
    }
    if (formName == FormNames.crmReports) {
      return permissions.canViewCrmReports;
    }
    if (formName == FormNames.myCalendar) {
      return permissions.canViewMyCalendar;
    }
    if (formName == FormNames.interactionsLog) {
      return permissions.canViewInteractionLog;
    }
    if (formName == FormNames.clientCard) {
      return permissions.canViewClientFile;
    }
    if (formName == FormNames.myProfile) {
      return permissions.canViewMyProfile;
    }
    return permissions.canView(formName) || permissions.canAdd(formName);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // تصفية الأقسام (نعرض فقط اللي فيه صلاحية لحاجة جواه)
    final allItems = MenuStructure.getItems();
    final visibleItems = allItems.where((item) {
      return item.children.any((sub) => _canOpenForm(sub.formName));
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.background(isDark),
      appBar: AppBar(
        title: Text(
          'كل التطبيقات',
          style: GoogleFonts.cairo(
              fontWeight: FontWeight.bold, color: Colors.white),
        ),
        centerTitle: true,
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: visibleItems.isEmpty
          ? const Center(child: AppEmpty(message: 'لا توجد تطبيقات متاحة'))
          : ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              itemCount: visibleItems.length,
              itemBuilder: (context, index) {
                final item = visibleItems[index];
                return _buildExpandableCard(item, index, isDark);
              },
            ),
    );
  }

  // === الكارت القابل للتوسيع (Accordion) ===
  Widget _buildExpandableCard(MenuItem item, int index, bool isDark) {
    final isExpanded = _expandedIndex == index;

    // تصفية الأزرار الفرعية
    final subItems = item.children.where((sub) {
      return _canOpenForm(sub.formName);
    }).toList();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : Colors.white,
        borderRadius: AppRadius.all(AppRadius.lg),
        border: Border.all(
          color: isExpanded ? item.color.withValues(alpha: 0.5) : Colors.transparent,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // 1. رأس الكارت (Header)
          InkWell(
            onTap: () {
              setState(() {
                _expandedIndex = isExpanded ? null : index;
              });
            },
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(AppRadius.lg),
              bottom: Radius.circular(isExpanded ? 0 : AppRadius.lg),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  // الأيقونة الملونة
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: item.color.withValues(alpha: 0.15),
                      borderRadius: AppRadius.all(AppRadius.sm),
                    ),
                    child: Icon(item.icon, color: item.color, size: 24),
                  ),
                  const SizedBox(width: 16),

                  // العنوان
                  Expanded(
                    child: Text(
                      item.title,
                      style: GoogleFonts.cairo(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ),

                  // سهم التوسيع
                  AnimatedRotation(
                    turns: isExpanded ? 0.5 : 0, // 180 درجة
                    duration: const Duration(milliseconds: 300),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: isDark ? Colors.grey : Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 2. المحتوى الفرعي (Body)
          AnimatedCrossFade(
            firstChild: const SizedBox(height: 0),
            secondChild: Column(
              children: [
                Divider(
                    height: 1,
                    color: isDark ? Colors.white10 : Colors.grey[200]),

                // Grid للأزرار الفرعية
                GridView.builder(
                  padding: const EdgeInsets.all(16),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3, // 3 في الصف
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.85,
                  ),
                  itemCount: subItems.length,
                  itemBuilder: (context, subIndex) {
                    return _buildSubButton(
                        subItems[subIndex], item.color, isDark);
                  },
                ),
              ],
            ),
            crossFadeState: isExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 300),
          ),
        ],
      ),
    )
        .animate()
        .fadeIn(delay: Duration(milliseconds: 50 * index))
        .slideY(begin: 0.1, end: 0);
  }

  // === الزر الفرعي الصغير ===
  Widget _buildSubButton(SubMenuItem sub, Color color, bool isDark) {
    return InkWell(
      onTap: () => _navigateToScreen(sub.formName),
      borderRadius: AppRadius.all(AppRadius.sm),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkCard : AppColors.lightInputFill,
          borderRadius: AppRadius.all(AppRadius.sm),
          border:
              Border.all(color: isDark ? Colors.white10 : Colors.transparent),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(sub.icon, color: color, size: 26),
            const SizedBox(height: 8),
            Text(
              sub.title,
              style: GoogleFonts.cairo(
                fontSize: 11,
                color: isDark ? Colors.white70 : Colors.black87,
                height: 1.2,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // === التوجيه ===
  void _navigateToScreen(String formName) {
    Widget? screen;

    switch (formName) {
      // --- CRM ---
      case FormNames.dashboardCRM:
        screen = CrmDashboardScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.crmReports:
        screen = CrmReportsScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.myCalendar:
        screen = CrmCalendarScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.interactionsLog:
        screen = CrmInteractionLogScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.clientCard:
        screen = CrmClientFileScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.salesPipeline:
        screen = OpportunitiesScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.dailyTasks:
        screen = TasksScreen(userId: widget.userId, username: widget.username);
        break;
      case FormNames.newInteraction:
        screen = AddOpportunityScreen(
            userId: widget.userId, username: widget.username);
        break;

      // --- منتجات ---
      case FormNames.productsList:
        screen =
            ProductsScreen(userId: widget.userId, username: widget.username);
        break;
      case FormNames.priceList:
        screen =
            PriceListScreen(userId: widget.userId, username: widget.username);
        break;
      case FormNames.quotationsList:
      case FormNames.newQuotation:
        screen =
            QuotationsScreen(userId: widget.userId, username: widget.username);
        break;
      case FormNames.jobOrders:
        screen =
            JobOrdersScreen(userId: widget.userId, username: widget.username);
        break;
      case FormNames.productionPlans:
        screen = ManufacturingPlansScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.stageFollow:
        screen = StageFollowScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.jobSpec:
        screen = JobSpecSearchScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.executionOrders:
        screen = ExecutionOrdersScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.jobOrderSheetPrint:
        screen = JobOrderSheetPickerScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.productionDashboard:
        screen = ProductionDashboardScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.factoryReports:
        screen = FactoryReportsScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.stageManagement:
        screen = StageManagementScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.supplierInvoices:
        screen = FactoryPurchasesScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.invoiceDeliveryStatus:
        screen = DeliveryTrackingScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.deliveryMaintenance:
        screen = MaintenanceOrdersScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.purchaseReceiptStatus:
        screen = PurchaseReceiptsScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.payments:
        screen = PaymentsScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.additionalCharges:
        screen = AdditionalChargesScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.customerCare:
        screen = CustomerCareScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.customerCareHistory:
        screen = CustomerCareHistoryScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.executiveCockpit:
        screen = ExecutiveCockpitScreen(
            userId: widget.userId, username: widget.username);
        break;

      // --- حسابات ---
      case FormNames.expensesList:
        screen = ExpenseDashboardScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.expensesAdd:
        screen = AddExpenseScreen(username: widget.username);
        break;

      // --- عملاء ---
      case FormNames.partiesList:
        screen =
            ClientsScreen(userId: widget.userId, username: widget.username);
        break;
      case FormNames.partiesAdd:
        screen = AddClientScreen(username: widget.username);
        break;

      // --- موارد بشرية ---
      case FormNames.myProfile:
        screen = MyProfileScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.commissions:
        screen = CommissionsScreen(
            userId: widget.userId, username: widget.username);
        break;

      // --- تقارير ---
      case FormNames.reportCustomerBalance:
        screen = PartyStatementScreen(
            userId: widget.userId, username: widget.username);
        break;
      case FormNames.reportExpenses:
        screen =
            ReportsScreen(userId: widget.userId, username: widget.username);
        break;

      default:
        AppSnackbar.show(context, 'قريباً: $formName', type: AppSnackbar.typeFor(Colors.grey[800]), backgroundColor: Colors.grey[800]);
        return;
    }

    Navigator.push(context, MaterialPageRoute(builder: (_) => screen!));
  }
}
