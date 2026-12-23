import 'package:flutter/material.dart';
import 'app_snackbar.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../services/permission_service.dart';
import '../features/home/providers/home_provider.dart';
import '../features/home/services/home_service.dart';
import '../services/notification_service.dart';
import '../services/app_colors.dart';
import '../services/app_haptics.dart';
import '../features/home/widgets/profile_avatar.dart';
import '../screens/login_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/notifications_screen.dart';
import '../core/auth/session_service.dart';
import '../providers/auth_provider.dart';
import '../screens/add_opportunity_screen.dart';
import '../screens/products_screen.dart';
import '../screens/price_list_screen.dart';
import '../screens/quotations_screen.dart';
import '../screens/job_orders_screen.dart';
import '../screens/manufacturing/factory_reports_screen.dart';
import '../screens/manufacturing/manufacturing_plans_screen.dart';
import '../screens/manufacturing/production_dashboard_screen.dart';
import '../screens/manufacturing/stage_follow_screen.dart';
import '../screens/manufacturing/stage_management_screen.dart';
import '../screens/crm/crm_calendar_screen.dart';
import '../screens/crm/crm_client_file_screen.dart';
import '../screens/crm/crm_interaction_log_screen.dart';
import '../screens/crm/crm_reports_screen.dart';
import '../screens/job_order/execution_orders_screen.dart';
import '../screens/job_spec/job_spec_search_screen.dart';
import '../screens/materials/material_catalog_screen.dart';
import '../screens/materials/material_invoices_screen.dart';
import '../screens/materials/material_receipts_screen.dart';
import '../screens/materials/material_requests_screen.dart';
import '../screens/materials/material_stock_screen.dart';
import '../screens/materials/materials_dashboard_screen.dart';
import '../screens/clients_screen.dart';
import '../screens/expenses/expense_dashboard_screen.dart';
import '../screens/expenses/expense_groups_screen.dart';
import '../screens/personal_accounts/personal_accounts_screen.dart';
import '../screens/add_expense_screen.dart';
import '../screens/reports/crm_dashboard_screen.dart';
import '../screens/tasks_screen.dart';
import '../screens/opportunities_screen.dart';
import '../screens/closure_approval_requests_screen.dart'
    show ClosureApprovalRequestsScreen;
import '../screens/general_tasks_screen.dart';
import '../screens/lost_recovery_screen.dart';
import '../screens/lost_recovery_report_screen.dart';
import '../screens/invoice/invoices_list_screen.dart';
import '../screens/invoice/add_invoice_screen.dart';
import '../screens/factory_purchases_screen.dart';
import '../screens/factory_purchase_form_screen.dart';
import '../screens/inventory/stock_transactions_screen.dart';
import '../screens/inventory/stock_levels_screen.dart';
import '../screens/inventory/warehouses_screen.dart';
import '../screens/inventory/stock_transfer_screen.dart';
import '../screens/inventory/stock_entry_screen.dart';
import '../screens/inventory/stock_value_screen.dart';
import '../screens/inventory/stock_count_screen.dart';
import '../screens/pipeline_screen.dart';
import '../screens/pricing_margins_screen.dart';
import '../screens/price_requests_screen.dart';
import '../screens/crm_settings_screen.dart';
import '../screens/employees_screen.dart';
import '../screens/attendance_screen.dart';
import '../screens/add_employee_screen.dart';
import '../screens/employee_shifts_screen.dart';
import '../screens/all_shifts_screen.dart';
import '../screens/shifts_management_screen.dart';
import '../screens/penalties_screen.dart';
import '../screens/my_schedule_screen.dart';
import '../screens/exemptions_screen.dart';
import '../screens/attendance_report_screen.dart';
import '../screens/permissions_list_screen.dart';
import '../screens/complaints_screen.dart';
import '../screens/hr/payroll_list_screen.dart';
import '../screens/hr/my_payslips_screen.dart';
import '../screens/hr/loans_screen.dart';
import '../screens/hr/hr_dashboard_screen.dart';
import '../screens/hr/off_payroll_screen.dart';
import '../screens/hr/commissions_screen.dart';
import '../screens/hr/biometric_processing_screen.dart';
import '../screens/hr/payroll_processing_screen.dart';
import '../screens/hr/monthly_reports_screen.dart';
import '../screens/hr/my_attendance_screen.dart';
import '../screens/hr/my_exemptions_screen.dart';
import '../screens/delivery_tracking_screen.dart';
import '../screens/maintenance/maintenance_orders_screen.dart';
import '../screens/purchase_receipts_screen.dart';
import '../screens/additional_charges_screen.dart';
import '../screens/customer_care_screen.dart';
import '../screens/customer_care_history_screen.dart';
import '../screens/executive_cockpit_screen.dart';
import '../screens/cashbox_transactions_screen.dart';
import '../screens/cashbox_manual_screen.dart';
import '../screens/cashbox_summary_screen.dart';
import '../screens/cashbox_review_screen.dart';
import '../screens/financial_reports_screen.dart';
import '../screens/reports/party_statement_screen.dart';
import '../screens/payments_screen.dart';
import '../screens/cashbox/cashbox_dashboard_screen.dart';
import '../screens/leads_screen.dart';
import '../screens/followups_screen.dart';
import '../screens/admin/users_admin_screen.dart';
import '../screens/admin/broadcast_notification_screen.dart';
import '../screens/admin/user_form_screen.dart';
import '../core/arabic_search.dart';
import '../screens/misc/audit_log_screen.dart';
import '../screens/misc/b2b_admin_screen.dart';
import '../screens/misc/branches_company_screen.dart';
import '../screens/misc/client_advances_screen.dart';
import '../screens/misc/marketing_dashboard_screen.dart';
import '../screens/misc/permissions_catalog_screen.dart';
import '../screens/misc/product_variables_screen.dart';
import '../services/update_service.dart';

class AppDrawer extends StatefulWidget {
  final int userId;
  final String username;

  final String? fullName;
  final String currentRoute;

  const AppDrawer({
    super.key,
    required this.userId,
    required this.username,
    this.fullName,
    required this.currentRoute,
  });

  @override
  State<AppDrawer> createState() => _AppDrawerState();
}

/// نوع شارة العدد في صف الدرج
enum _DrawerBadge { deliveries, tasks, notifications }

/// صف في قائمة الدرج المسطّحة
class _ClassicDrawerRow {
  final String title;
  final IconData icon;
  final String? formName;
  final _DrawerBadge? badge;
  final void Function()? onTap;

  const _ClassicDrawerRow(
    this.title,
    this.icon, {
    this.formName,
    this.badge,
    this.onTap,
  });
}



/// درج جاهز لأي شاشة رئيسية — يقرأ بيانات المستخدم من جلسة الدخول
/// الحالية (نفس ما تمرره الرئيسية يدويًا) حتى لا تحتاج كل شاشة لتمريرها.
AppDrawer buildAppDrawer({required String currentRoute}) {
  final auth = AuthProvider();
  return AppDrawer(
    userId: auth.userId ?? 0,
    username: auth.username ?? '',
    fullName: auth.fullName,
    currentRoute: currentRoute,
  );
}

/// زر فتح القائمة الجانبية الموحد — يوضع في `leading` شريط عنوان أي
/// شاشة رئيسية (وجهة من وجهات الدرج نفسه) ليصل المستخدم للقائمة
/// بضغطة واحدة من أي مكان.
class AppDrawerMenuButton extends StatelessWidget {
  final Color? color;

  const AppDrawerMenuButton({super.key, this.color});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(Icons.menu_rounded, color: color),
      tooltip: 'القائمة',
      onPressed: () => Scaffold.of(context).openDrawer(),
    );
  }
}

class _AppDrawerState extends State<AppDrawer> {
  late final PermissionService _perms;
  late final List<MenuItem> _visibleItems;
  String _appVersion = '';

  /// عدّاد الإشعارات غير المقروءة لشارة صف «الإشعارات»
  int _unreadNotifications = 0;

  /// بحث القائمة: يرشّح الصفوف بعناوينها أثناء الكتابة
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  /// أقسام القائمة المفتوحة أثناء التصفح — مطوية كلها افتراضيًا،
  /// والنقر على عنوان القسم يبدّل حالته. أثناء البحث تُعرض الأقسام
  /// ذات النتائج مفتوحة تلقائيًا دون تغيير هذه الحالة.
  final Set<String> _expandedSections = {};

  @override
  void initState() {
    super.initState();
    _perms = PermissionService();
    _cacheMenuItems();
    _searchController.addListener(_onSearchChanged);
    _loadAppVersion();
    _loadUnreadNotifications();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    setState(() => _searchQuery = _normalizeArabic(_searchController.text));
  }

  /// جلب عدّاد غير المقروء من نفس خدمة الرئيسية (مصدر الحقيقة)
  Future<void> _loadUnreadNotifications() async {
    try {
      final count = await HomeService(permissions: _perms).fetchUnreadCount();
      if (!mounted || count == null) return;
      setState(() => _unreadNotifications = count);
    } catch (_) {
      // فشل الجلب يبقي الشارة مخفية بصمت
    }
  }

  /// قراءة الأقسام الجديدة غير المُشاهدة من SharedPreferences.






  /// بناء القائمة المرئية من هيكل القائمة الكامل — نفس منطق الدرج
  /// القديم حرفيًا: يُبقى العنصر إذا كان عنوان تجميع أو مسموحًا
  /// للمستخدم، ويُحذف القسم الذي لا يبقى فيه أي عنصر.
  void _cacheMenuItems() {
    _visibleItems = MenuStructure.getItems()
        .map((item) {
          final kids = item.children
              .where((sub) => sub.isHeader || _canViewMenu(sub.formName))
              .toList();
          return MenuItem(
            title: item.title,
            icon: item.icon,
            color: item.color,
            children: kids,
          );
        })
        .where((item) => item.children.isNotEmpty)
        .toList();
  }

  bool _canViewMenu(String formName) {
    final perms = PermissionService();
    // HR — بوابات مرآة لصفحات بلازور لكل وحدة (لا كتلة أدوار واحدة):
    // الكتلة القديمة كانت تحجب الرواتب والسلف وخارج الراتب واللوحة
    // كليًا عن دور «المحاسب» (Accountant) وعن صيغة «AccountsManager»
    // وعن كل حامل مطالبة، لأنها لم تعرف إلا مدير الحسابات بصيغته
    // الأولى ولم تسأل عن المطالبات إطلاقًا.
    if (formName == FormNames.payrollList) {
      // سجل المرتبات: عائلة بلازور كاملة (تشمل المحاسب) أو المطالبة،
      // ويبقى المدير العام ظاهرًا له كما استقر في التطبيق.
      return perms.canViewPayrollModule ||
          perms.canSeeAllHR ||
          perms.isGeneralManager;
    }
    if (formName == FormNames.payslip) {
      // قسيمتي: خدمة ذاتية — كل حساب مرتبط بموظف يرى قسائمه،
      // ومديرو الرواتب يرون الكل (الشاشة والخادم يفرضان النطاق).
      return perms.canViewPayrollModule ||
          perms.canSeeAllHR ||
          perms.isGeneralManager ||
          perms.employeeId != null;
    }
    if (formName == FormNames.loansPage) {
      // السلف: مطالبتها frmEmployeeLoans:View (بوابة بلازور الوحيدة)
      // مع بقاء ظهورها لمديري الموارد/الحسابات كما هو مستقر.
      return perms.canViewLoansModule ||
          perms.canSeeAllHR ||
          perms.isAdmin ||
          perms.isAccountManager ||
          perms.isGeneralManager;
    }
    if (formName == FormNames.hrDashboard) {
      return perms.canViewHrDashboard ||
          perms.canSeeAllHR ||
          perms.isAdmin ||
          perms.isAccountManager;
    }
    if (formName == FormNames.offPayroll) {
      return perms.canEnterOffPayrollModule ||
          perms.canSeeAllHR ||
          perms.isGeneralManager;
    }
    if (formName == FormNames.commissions) {
      // العمولات: مطالبة frm_Commissions:View (بوابة بلازور
      // المعلنة) أو عائلة إدارة الحسابات والموارد — الـAPI نفسه
      // بلا بوابة دور، فهذه هي الحاجز الفعلي.
      return perms.canViewCommissions;
    }
    if (formName == FormNames.payrollProcessing) {
      return perms.canViewPayrollModule;
    }
    if (formName == FormNames.biometricProcessing) {
      return perms.canImportBiometric;
    }
    if (formName == FormNames.monthlyHrReports) {
      return perms.canViewMonthlyHrReports;
    }
    if (formName == FormNames.myAttendance ||
        formName == FormNames.myExemptions) {
      return perms.employeeId != null;
    }
    if (formName == FormNames.dailyExemptions) {
      // الاستثناءات: مديروها أو حامل المطالبة أو الموظف المرتبط
      // (نطاقه هو فقط) — مرآة صفحتي بلازور معًا.
      return perms.canViewExemptions;
    }
    if (formName == 'frmCrmTasksLegacy') {
      // Legacy CRM tasks list: same audience as daily tasks / opportunities
      return perms.canView(FormNames.dailyTasks) ||
          perms.canView(FormNames.managerSales) ||
          perms.isAdmin ||
          perms.isSalesManager;
    }
    // My Leads uses same permission as leads list (Blazor /crm/leads/my)
    if (formName == FormNames.myLeads || formName == 'frm_MyLeads') {
      return perms.canView(FormNames.leadsCrm) ||
          perms.isSales ||
          perms.isSalesManager ||
          perms.isAdmin ||
          perms.isGeneralManager;
    }
    // مؤشر المصروفات / المجموعات / تقرير المصروفات:
    // نفس جمهور "كافة المصروفات" — أي حد يشوف المصروفات يشوفهم
    if (formName == FormNames.expensesDashboard ||
        formName == FormNames.expenseTree ||
        formName == FormNames.expensesFilter) {
      return perms.isAdmin ||
          perms.canView(FormNames.expensesList) ||
          perms.canView(FormNames.expensesAdd);
    }
    if (formName == FormNames.priceList) {
      return perms.canViewPriceList;
    }
    if (formName == FormNames.quotationsList ||
        formName == FormNames.newQuotation) {
      return perms.canViewQuotations;
    }
    if (formName == FormNames.jobOrders) {
      return perms.canViewJobOrders;
    }
    // المصنع: خطط الإنتاج ومتابعة المراحل ببوابتي التصنيع (أدوار
    // الخطة كلها، المهندسان لمقعديهما، والباقي لمشاركته الشخصية).
    if (formName == FormNames.productionPlans) {
      return perms.canViewManufacturingPlans;
    }
    if (formName == FormNames.stageFollow) {
      return perms.canViewStageFollow;
    }
    // خامات المصنع: بوابات بلازور بالأدوار — الفواتير لأصحاب
    // رؤيتها فقط فلا يظهر مدخلها للمعرض والمبيعات أصلًا.
    if (formName == FormNames.materialsDashboard) {
      return perms.canViewMaterialsDashboard;
    }
    if (formName == FormNames.materialsCatalog) {
      return perms.canViewMaterialsCatalog;
    }
    if (formName == FormNames.materialsRequests) {
      return perms.canViewMaterialPurchaseRequests;
    }
    if (formName == FormNames.materialsInvoices) {
      return perms.canViewMaterialPurchaseInvoices;
    }
    if (formName == FormNames.materialsReceipts) {
      return perms.canReceiveMaterials;
    }
    if (formName == FormNames.materialsStock) {
      return perms.canViewMaterialsStock;
    }
    if (formName == FormNames.jobSpec) {
      return perms.canViewJobSpec;
    }
    if (formName == FormNames.executionOrders) {
      return perms.canViewExecutionOrders;
    }
    // تقارير CRM والتقويم وسجل التواصلات وملف العميل (Module J):
    // بوابات CrmSecurity في بلازور، والخادم يفرضها فعليًا.
    if (formName == FormNames.crmReports) {
      return perms.canViewCrmReports;
    }
    if (formName == FormNames.myCalendar) {
      return perms.canViewMyCalendar;
    }
    if (formName == FormNames.interactionsLog) {
      return perms.canViewInteractionLog;
    }
    if (formName == FormNames.clientCard) {
      return perms.canViewClientFile;
    }
    if (formName == FormNames.productionDashboard) {
      return perms.canViewProductionDashboard;
    }
    if (formName == FormNames.factoryReports) {
      return perms.canViewFactoryReports;
    }
    if (formName == FormNames.stageManagement) {
      return perms.canManageStages;
    }
    if (formName == FormNames.supplierInvoices) {
      return perms.canViewFactoryPurchases;
    }
    if (formName == FormNames.executiveCockpit) {
      return perms.canViewExecutiveCockpit;
    }
    // التقارير المالية: بوابات بلازور الحقيقية للقوائم الثلاث
    // (frmIncomeStatement / frm_CashFlowNew / frmCashBoxDashboard /
    // rpt_IncomeStatement) — الأسماء القديمة هنا كانت مخترعة وغير قابلة للمنح.
    if (formName == FormNames.financialReports) {
      return perms.isAdmin ||
          perms.isAccountManager ||
          perms.canView('frmIncomeStatement') ||
          perms.canView('frm_CashFlowNew') ||
          perms.canView('rpt_IncomeStatement') ||
          perms.canView(FormNames.cashBoxDashboard);
    }
    // كشف حساب العملاء والموردين: الأدوار وحدها كما في بلازور
    // (Admin/AccountManager/Account/Accountant) — مطالبة
    // rpt_BalanseCustomer مفتاح قائمة فقط ولا تفتحه.
    if (formName == FormNames.reportCustomerBalance) {
      return perms.canViewPartyStatement;
    }
    // ملخص الخزينة: نفس جمهور مؤشرات/حركات الخزينة
    if (formName == FormNames.cashBoxSummary) {
      return perms.isAdmin ||
          perms.isAccountManager ||
          perms.canView(FormNames.cashBoxDashboard) ||
          perms.canView(FormNames.cashBoxTransaction);
    }
    // مراجعة الخزينة: مطابقة لبوابة الخادم (Item 27)
    if (formName == FormNames.cashBoxReview) {
      return perms.isAdmin ||
          perms.isAccountManager ||
          perms.isAccount ||
          perms.canView('frmCashBoxReview');
    }
    if (formName == FormNames.invoiceDeliveryStatus) {
      return perms.canViewDelivery;
    }
    // متابعة الصيانة: مطابقة لبوابة الخادم — تشمل الموارد
    // البشرية والمبيعات، وصلاحية العرض وحدها لا تنشئ ولا تنقل
    if (formName == FormNames.deliveryMaintenance) {
      return perms.canViewMaintenance;
    }
    if (formName == FormNames.purchaseReceiptStatus) {
      return perms.canViewPurchaseReceipts;
    }
    if (formName == FormNames.additionalCharges) {
      return perms.canViewAdditionalCharges;
    }

    // الحسابات الشخصية: الادمن + مدير الحسابات فقط.
    if (formName == FormNames.personalAccounts) {
      return perms.isAdmin || perms.isAccountManager;
    }

    // المخازن: نفس قواعد العرض في Blazor حتى لو لم تُضف الصلاحيات الجديدة للمستخدم بعد.
    if (formName == FormNames.stockEntry ||
        formName == FormNames.stockTransfer ||
        formName == FormNames.stockTransactions ||
        formName == FormNames.stockLevels) {
      return perms.isAdmin ||
          perms.isGeneralManager ||
          perms.isAccountManager ||
          perms.isProductionManager ||
          perms.isFactory ||
          perms.isWarehouse ||
          perms.canView(formName);
    }
    if (formName == FormNames.warehouses) {
      return perms.isAdmin || perms.canView(formName);
    }
    if (formName == FormNames.stockCount) {
      return perms.isAdmin || perms.canView(formName);
    }
    if (formName == FormNames.stockValue) {
      return perms.isAdmin || perms.isAccountManager || perms.canView(formName);
    }

    // إدارة الشيفتات الموحّدة: نفس جمهور المدخلين القديمين معًا —
    // تظهر لمن كان يرى «شيفتات الموظفين» أو «متابعة الشيفتات».
    // الجزاءات: بوابة مركّبة على نمط مداخل HR الجديدة — مطالبة
    // الشاشة الجديدة أو توقيع مباشر أو أحد أدوار الإدارة ذات الصلة،
    // حتى لا يختفي المدخل عن المديرين قبل زرع المطالبات؛ الخادم
    // يحدّد نطاق القائمة ويفرض الإنشاء/الاعتماد فعليًا.
    if (formName == FormNames.employeePenalties) {
      return perms.canViewPenalties;
    }

    if (formName == FormNames.shiftsManagement) {
      return perms.canView(FormNames.employeeShifts) ||
          perms.canView(FormNames.allShifts);
    }

    // الاسترداد والتكليفات تظهر حسب Policy الأدوار وليس Claim العرض فقط.
    if (formName == FormNames.lostRecovery ||
        formName == FormNames.lostRecoveryReport) {
      return perms.canViewLostRecovery;
    }
    if (formName == FormNames.customerCare ||
        formName == FormNames.customerCareHistory) {
      return perms.canViewCustomerCare;
    }
    if (formName == FormNames.generalTasks) {
      return perms.isAdmin ||
          perms.isGeneralManager ||
          perms.isAccountManager ||
          perms.canView(formName);
    }

    // وحدة L — بوابات مرآة API/بلازور لشاشات التطابق المتنوعة.
    if (formName == FormNames.b2bAdmin) return perms.canManageB2b;
    if (formName == FormNames.auditViewer) return perms.canViewAudit;
    if (formName == FormNames.marketingDashboard) {
      return perms.canViewMarketing;
    }
    if (formName == FormNames.productVariables) {
      return perms.canManageProductVariables;
    }
    if (formName == FormNames.branches) return perms.canManageBranches;
    if (formName == FormNames.companyInfo) {
      return perms.canViewCompanyInfo;
    }
    if (formName == FormNames.permissionsCatalog) return perms.isAdmin;
    if (formName == FormNames.clientAdvances) {
      return perms.canAddAdvance ||
          perms.canDeleteAdvance ||
          perms.canViewAdditionalCharges;
    }

    return perms.canView(formName);
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() {
          _appVersion = info.version;
          
        });
      }
    } catch (e) {
      debugPrint('Error: $e');
    }
  }

  /// تطبيع عربي موحّد لبحث القائمة — نفس خوارزمية بحث قائمة الأسعار
  /// في التطبيق: حذف التشكيل والتطويل، توحيد الألف (أإآ←ا) والهاء
  /// (ة←ه) والياء (ى←ي)، حتى يجد البحث العناوين مهما اختلف الإملاء
  /// (مثال: «فواتير» تجد «الفواتير»، و«الاسعار» تجد «الأسعار»).
  static String _normalizeArabic(String value) {
    // التطبيع المشترك الكامل (يشمل ئ/ؤ والأرقام العربية) مع
    // إبقاء حذف الرموز الذي يعتمد عليه بحث الدرج.
    return normalizeForSearch(value)
        .replaceAll(RegExp(r'[^\u0600-\u06FFa-z0-9]'), '');
  }


  // ═══════════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // التصميم المعتمد «الكلاسي الهادئ»: هيكل القائمة الكامل
    // (MenuStructure) بأقسام وعناوين ذهبية، بعرض ~٨٦٪ من الشاشة،
    // وبلا أي تعبئة ذهبية.
    return SizedBox(
      // ٨٦٪ من الشاشة بسقف حتى لا يتضخم الدرج على شاشة عريضة
      width: (screenWidth * 0.86).clamp(0.0, 360.0),
      child: Drawer(
        backgroundColor: AppColors.classicBg(isDark),
        child: SafeArea(
          child: Column(
            children: [
              _buildClassicHeader(isDark),
              _buildClassicSearchField(isDark),
              Expanded(child: _buildClassicList(isDark)),
              _buildClassicFooter(isDark),
            ],
          ),
        ),
      ),
    );
  }

  // ── الترويسة: رأس كحلي متدرج كما في المرجع — صورة المستخدم
  // بحلقة ذهبية + اسمه بالكريمي + دوره الحقيقي بالذهبي الفاتح ──
  Widget _buildClassicHeader(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.navyLight,
            AppColors.navy,
            AppColors.navyDark,
          ],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
        border: Border(
          bottom: BorderSide(color: AppColors.gold, width: 1.2),
        ),
      ),
      child: Row(
        children: [
          ProfileAvatar(
            initial: _getInitials(),
            size: 54,
            circle: true,
            goldRing: true,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.fullName ?? widget.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFF7F1E5),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _getRoleTitle(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.goldLight,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── صفوف ثابتة لا تأتي من هيكل القائمة: الإشعارات والإعدادات ──
  List<_ClassicDrawerRow> _systemRows() {
    return [
      _ClassicDrawerRow('الإشعارات', Icons.notifications_none_rounded,
          badge: _DrawerBadge.notifications, onTap: _openNotifications),
      _ClassicDrawerRow('الإعدادات', Icons.tune_rounded,
          onTap: _openSettings),
    ];
  }

  /// شارة العدد لعنصر قائمة حسب شاشته — نفس مواضع الشارات السابقة:
  /// التسليمات على «متابعة التسليم» والمهام على «التكليفات العامة».
  _DrawerBadge? _badgeForFormName(String formName) {
    if (formName == FormNames.invoiceDeliveryStatus) {
      return _DrawerBadge.deliveries;
    }
    if (formName == FormNames.generalTasks) {
      return _DrawerBadge.tasks;
    }
    return null;
  }

  /// عدد شارة معيّنة من بيانات لوحة الرئيسية إن وُجدت في الشجرة
  int _badgeCount(BuildContext context, _DrawerBadge badge) {
    switch (badge) {
      case _DrawerBadge.notifications:
        return _unreadNotifications;
      case _DrawerBadge.tasks:
      case _DrawerBadge.deliveries:
        final provider = Provider.of<HomeProvider?>(context);
        if (provider == null) return 0;
        final key = badge == _DrawerBadge.tasks
            ? 'tasksToday'
            : 'deliveriesUpcoming';
        final v = provider.summary[key];
        if (v is int) return v;
        if (v is num) return v.toInt();
        return int.tryParse('${v ?? ''}') ?? 0;
    }
  }

  void _openNotifications() {
    Navigator.pop(context);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationsScreen(
          userId: widget.userId,
          username: widget.username,
        ),
      ),
    );
  }

  void _openSettings() {
    Navigator.pop(context);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          userId: widget.userId,
          username: widget.username,
          fullName: widget.fullName,
        ),
      ),
    );
  }

  // ── حقل بحث القائمة: يرشّح الصفوف بعناوينها أثناء الكتابة ──
  Widget _buildClassicSearchField(bool isDark) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 14, 14, 2),
      decoration: BoxDecoration(
        color: AppColors.classicCard(isDark),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.classicBorder(isDark)),
      ),
      child: TextField(
        controller: _searchController,
        textDirection: TextDirection.rtl,
        style: TextStyle(
          color: AppColors.classicText(isDark),
          fontSize: 13,
        ),
        decoration: InputDecoration(
          hintText: 'بحث في القائمة...',
          hintStyle: TextStyle(
            color: AppColors.classicText2(isDark),
            fontSize: 12,
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: AppColors.classicText2(isDark),
            size: 18,
          ),
          suffixIcon: _searchQuery.isNotEmpty
              ? GestureDetector(
                  onTap: () {
                    _searchController.clear();
                    FocusScope.of(context).unfocus();
                  },
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: Icon(
                        Icons.close_rounded,
                        color: AppColors.classicText2(isDark),
                        size: 20,
                      ),
                    ),
                  ),
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildClassicList(bool isDark) {
    final searching = _searchQuery.isNotEmpty;

    // أطفال كل قسم بعد مرشّح البحث؛ القسم الذي لا يبقى فيه عنصر
    // يُخفى كاملًا. بلا بحث تظهر الأقسام كما بُنيت من هيكل القائمة.
    final sectionChildren = <MenuItem, List<SubMenuItem>>{};
    var anyVisible = false;
    for (final section in _visibleItems) {
      final children =
          searching ? _searchFilteredChildren(section) : section.children;
      sectionChildren[section] = children;
      if (children.isNotEmpty) anyVisible = true;
    }

    // صفوف النظام الثابتة (الإشعارات/الإعدادات) تُرشّح بالبحث أيضًا.
    final systemRows = _systemRows().where((row) {
      return !searching ||
          _normalizeArabic(row.title).contains(_searchQuery);
    }).toList();
    if (systemRows.isNotEmpty) anyVisible = true;

    if (searching && !anyVisible) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 40,
              color: AppColors.classicText2(isDark),
            ),
            const SizedBox(height: 10),
            Text(
              'لا توجد نتائج',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.classicText(isDark),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'جرّب كلمة بحث مختلفة',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.classicText2(isDark),
              ),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      children: [
        for (final section in _visibleItems)
          if (sectionChildren[section]!.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildMenuSectionHeader(
                  section,
                  isDark,
                  expanded: searching ||
                      _expandedSections.contains(section.title),
                  searching: searching,
                ),
                if (searching || _expandedSections.contains(section.title))
                  for (final sub in sectionChildren[section]!)
                    if (sub.isHeader)
                      _buildMenuSubHeader(sub.title, isDark)
                    else
                      _buildClassicRow(
                        _ClassicDrawerRow(
                          sub.title,
                          sub.icon,
                          formName: sub.formName,
                          badge: _badgeForFormName(sub.formName),
                        ),
                        isDark,
                      ),
              ],
            ),
        if (systemRows.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildMenuGroupTitle('النظام', isDark),
              for (final row in systemRows) _buildClassicRow(row, isDark),
            ],
          ),
      ],
    );
  }

  /// أطفال القسم أثناء البحث: العناصر المطابقة لعنوانها فقط،
  /// والعنوان التجميعي يظهر فقط إذا تبعه عنصر مطابق قبل العنوان
  /// التجميعي التالي (وإلا بقي معلّقًا بلا عناصر تحته).
  List<SubMenuItem> _searchFilteredChildren(MenuItem section) {
    final result = <SubMenuItem>[];
    SubMenuItem? pendingHeader;
    for (final sub in section.children) {
      if (sub.isHeader) {
        pendingHeader = sub;
        continue;
      }
      if (_normalizeArabic(sub.title).contains(_searchQuery)) {
        if (pendingHeader != null) {
          result.add(pendingHeader);
          pendingHeader = null;
        }
        result.add(sub);
      }
    }
    return result;
  }

  // ── عنوان قسم من هيكل القائمة: أيقونته + اسمه بالذهبي + سهم
  // طيّ/فتح. النقر يبدّل إظهار عناصر القسم (مطوية افتراضيًا)؛
  // أثناء البحث يظهر القسم مفتوحًا دائمًا ولا يعمل العنوان كمبدّل ──
  Widget _buildMenuSectionHeader(
    MenuItem section,
    bool isDark, {
    required bool expanded,
    required bool searching,
  }) {
    // القسم المفتوح أو الذي يحتوي الشاشة الحالية يأخذ خلفية ذهبية
    // فاتحة ونصًا كحليًا كما في المرجع (العمليات الرئيسية/إعدادات النظام)
    final highlighted = expanded ||
        section.children.any(
          (sub) => !sub.isHeader && sub.formName == widget.currentRoute,
        );
    final titleColor = highlighted
        ? (isDark ? AppColors.goldLight : AppColors.navy)
        : AppColors.classicGold(isDark);
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 2),
      child: Material(
        color: highlighted
            ? AppColors.gold.withValues(alpha: isDark ? 0.18 : 0.28)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: searching
              ? null
              : () {
                  AppHaptics.selection();
                  setState(() {
                    if (!_expandedSections.remove(section.title)) {
                      _expandedSections.add(section.title);
                    }
                  });
                },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  section.icon,
                  size: 19,
                  color: highlighted
                      ? (isDark ? AppColors.goldLight : AppColors.navy)
                      : AppColors.classicGold(isDark),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    section.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: titleColor,
                    ),
                  ),
                ),
                Icon(
                  expanded
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 18,
                  color: AppColors.classicText2(isDark),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── عنوان مجموعة بلا أيقونة (صفوف النظام الثابتة) ──
  Widget _buildMenuGroupTitle(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.classicGold(isDark),
        ),
      ),
    );
  }

  // ── عنوان تجميع فرعي داخل القسم: نص صغير باهت، غير قابل للنقر ──
  Widget _buildMenuSubHeader(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 2),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: AppColors.classicText2(isDark),
        ),
      ),
    );
  }

  Widget _buildClassicRow(_ClassicDrawerRow row, bool isDark) {
    return Builder(
      builder: (context) {
        final badgeCount =
            row.badge != null ? _badgeCount(context, row.badge!) : 0;
        // العنصر النشط: شاشة الدرج الحالية — خلفية ذهبية فاتحة
        // ونص كحلي كما في المرجع
        final isActive =
            row.formName != null && row.formName == widget.currentRoute;

        return Material(
          color: isActive
              ? AppColors.gold.withValues(alpha: isDark ? 0.18 : 0.28)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              AppHaptics.tap();
              if (row.onTap != null) {
                row.onTap!();
              } else if (row.formName != null) {
                // إغلاق الدرج أولًا ثم التنقّل — كما كان الدرج القديم
                Navigator.pop(context);
                _navigateToScreen(row.formName!);
              }
            },
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  // أيقونة كحلية (ذهبية فاتحة ليلًا) في صندوق ناعم
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: isActive
                          ? AppColors.gold.withValues(alpha: 0.35)
                          : AppColors.classicInner(isDark),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      row.icon,
                      size: 20,
                      color: isDark ? AppColors.goldLight : AppColors.navy,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Text(
                      row.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight:
                            isActive ? FontWeight.w800 : FontWeight.w500,
                        color: isActive && !isDark
                            ? AppColors.navy
                            : AppColors.classicText(isDark),
                      ),
                    ),
                  ),
                  if (badgeCount > 0)
                    Container(
                      constraints: const BoxConstraints(
                        minWidth: 22,
                        minHeight: 22,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      margin: const EdgeInsets.only(left: 6),
                      decoration: BoxDecoration(
                        color: AppColors.classicError(isDark),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '$badgeCount',
                          maxLines: 1,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  Icon(
                    Icons.chevron_left_rounded,
                    size: 18,
                    color: AppColors.classicText2(isDark),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ── التذييل: تسجيل الخروج + رقم الإصدار من pubspec ──
  Widget _buildClassicFooter(bool isDark) {
    final versionText = _appVersion.isEmpty
        ? 'COCOBOLO ERP'
        : 'COCOBOLO ERP v$_appVersion';

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: AppColors.classicBorder(isDark)),
        ),
      ),
      child: Column(
        children: [
          _buildUpdateCheckTile(isDark),
          const SizedBox(height: 8),
          // تسجيل الخروج: زر وردي هادئ بعرض التذييل كما في المرجع،
          // بنفس حوار التأكيد وإجراء الخروج الحاليين
          Material(
            color: AppColors.classicError(isDark)
                .withValues(alpha: isDark ? 0.16 : 0.10),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                AppHaptics.tap();
                _showLogoutDialog();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.logout_rounded,
                      size: 19,
                      color: AppColors.classicError(isDark),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'تسجيل الخروج',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.classicError(isDark),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            versionText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.classicText2(isDark),
            ),
          ),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════
  // HEADER
  // ═══════════════════════════════════════════════════════════════



  // ═══════════════════════════════════════════════════════════════
  // QUICK ACTIONS - Permission Based
  // ═══════════════════════════════════════════════════════════════



  // ═══════════════════════════════════════════════════════════════
  // SEARCH
  // ═══════════════════════════════════════════════════════════════


  // ═══════════════════════════════════════════════════════════════
  // EMPTY SEARCH
  // ═══════════════════════════════════════════════════════════════


  // ═══════════════════════════════════════════════════════════════
  // MENU LIST
  // ═══════════════════════════════════════════════════════════════




  // ═══════════════════════════════════════════════════════════════
  // 🔄 البحث عن التحديثات
  // ═══════════════════════════════════════════════════════════════

  /// بلاطة فحص التحديثات في التذييل — نفس آلية الدرج القديم وخدمته
  /// (UpdateService: فحص ثم حوار التحديث)، بمظهر «الكلاسي الهادئ»،
  /// وتحت عنوانها الإصدار الحالي كما كان يعرضه الدرج القديم.
  Widget _buildUpdateCheckTile(bool isDark) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          try {
            final info = await UpdateService.checkForUpdate();
            if (!mounted) return;
            if (info != null && info['hasUpdate'] == true) {
              await UpdateService.showUpdateDialog(
                  context: context, updateInfo: info);
            } else {
              // لا يوجد تحديث → رسالة مطمئنة
              AppSnackbar.show(context, 'أنت على أحدث إصدار ✅', type: AppSnackType.success);
            }
          } catch (e) {
            if (!mounted) return;
            AppSnackbar.show(context, 'تعذر التحقق من التحديثات', type: AppSnackType.error);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.classicInner(isDark),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.system_update_rounded,
                  size: 19,
                  color: AppColors.classicText(isDark),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'البحث عن التحديثات',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.classicText(isDark),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _appVersion.isNotEmpty
                          ? 'الإصدار الحالي: v$_appVersion'
                          : 'تحقق من وجود نسخة أحدث',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.classicText2(isDark),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_left_rounded,
                size: 18,
                color: AppColors.classicText2(isDark),
              ),
            ],
          ),
        ),
      ),
    );
  }


  // ═══════════════════════════════════════════════════════════════
  // FOOTER (Logout + Version)
  // ═══════════════════════════════════════════════════════════════


  // ═══════════════════════════════════════════════════════════════
  // DIALOGS
  // ═══════════════════════════════════════════════════════════════

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkSurface
            : AppColors.lightSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.classicError(
                  Theme.of(context).brightness == Brightness.dark,
                ).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.logout_rounded,
                color: AppColors.classicError(
                  Theme.of(context).brightness == Brightness.dark,
                ),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'تسجيل الخروج',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          'هل أنت متأكد من تسجيل الخروج؟',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 14,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'إلغاء',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _logout();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              'خروج',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _logout() async {
    _perms.clear();
    AuthProvider().clear();
    NotificationService().stopPolling();
    await SessionService.instance.clear();

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('userId');
    await prefs.remove('username');
    await prefs.remove('fullName');

    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  // ═══════════════════════════════════════════════════════════════
  // HELPERS
  // ═══════════════════════════════════════════════════════════════

  String _getInitials() {
    final name = widget.fullName ?? widget.username;
    if (name.isEmpty) return 'م';
    final parts = name.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return name[0].toUpperCase();
  }

  String _getRoleTitle() {
    switch (_perms.role?.toLowerCase()) {
      case 'admin':
        return 'المدير العام';
      case 'SalesManager':
        return 'مدير المبيعات';
      case 'sales':
        return 'موظف مبيعات';
      case 'accountmanager':
        return 'مدير الحسابات';
      case 'account':
        return 'موظف حسابات';
      case 'warehouse':
        return 'أمين المخزن';
      case 'cashier':
        return 'أمين الخزينة';
      case 'social':
        return 'سوشيال ميديا';
      default:
        return 'مستخدم';
    }
  }


  // ═══════════════════════════════════════════════════════════════
  // NAVIGATION
  // ═══════════════════════════════════════════════════════════════

  void _navigateToScreen(String formName) {
    Widget? screen;

    switch (formName) {
      case 'frm_ProductList':
        screen = ProductsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_PriceList':
      case 'products/price-list':
      case 'sales/price-list':
        screen = PriceListScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmQuotationsList':
      case 'frmNewQuotation':
      case 'quotations':
      case 'sales/quotations':
        screen = QuotationsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_JobOrders':
      case 'production/job-orders':
      case 'factory/job-orders':
        screen = JobOrdersScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_ProductionPlans':
      case 'factory/production-plans':
        screen = ManufacturingPlansScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_ProductionPlans/stage-follow':
      case 'factory/stage-follow':
        screen = StageFollowScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'factory/materials-dashboard':
        screen = MaterialsDashboardScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'factory/materials':
        screen = MaterialCatalogScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'factory/material-purchase-requests':
        screen = MaterialRequestsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'factory/material-purchases':
        screen = MaterialInvoicesScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'factory/material-receipts':
        screen = MaterialReceiptsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'factory/material-stock':
        screen = MaterialStockScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'customers/job-spec':
        screen = JobSpecSearchScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_JobOrders/execution':
      case 'sales/execution-orders':
        screen = ExecutionOrdersScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_ProductionPlans/production-dashboard':
      case 'factory/production-dashboard':
        screen = ProductionDashboardScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_FactoryReports':
      case 'factory/reports':
        screen = FactoryReportsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'admin/stage-management':
        screen = StageManagementScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_StockLevels':
      case 'inventory/stock-levels':
      case 'inventory/movements':
        screen = StockLevelsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_StockTransactions':
      case 'inventory/transactions':
        screen = StockTransactionsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_Warehouses':
      case 'inventory/warehouses':
        screen =
            WarehousesScreen(userId: widget.userId, username: widget.username);
        break;
      case 'frm_StockTransfer':
      case 'inventory/transfer':
      case 'inventory/warehouse-transfer':
        screen = StockTransferScreen(
            userId: widget.userId, username: widget.username);
        break;
      case 'frm_StockEntry':
      case 'inventory/stock-entry':
      case 'inventory/opening-balance':
        screen =
            StockEntryScreen(userId: widget.userId, username: widget.username);
        break;
      case 'frm_StockValue':
      case 'inventory/stock-value':
        screen =
            StockValueScreen(userId: widget.userId, username: widget.username);
        break;
      case 'frm_StockCount':
      case 'inventory/count':
      case 'inventory/stock-count':
        screen =
            StockCountScreen(userId: widget.userId, username: widget.username);
        break;
      case 'frm_PartiesList':
        screen = ClientsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_PricingMargins':
        screen = PricingMarginsScreen(username: widget.username);
        break;
      case 'frm_PriceRequests':
        screen = PriceRequestsScreen(username: widget.username);
        break;
      case 'frm_ExpensesList':
        screen = ExpenseDashboardScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_Expenses':
        screen = AddExpenseScreen(username: widget.username);
        break;
      case 'frmExpensesDashboard':
        // مؤشر المصروفات (الداشبورد الجديد)
        screen = ExpenseDashboardScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmExpenseTree':
        // مجموعات المصروفات
        screen = ExpenseGroupsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmExpensesFilter':
        // تقرير المصروفات → الداشبورد (فيه كل التفاصيل)
        screen = ExpenseDashboardScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmPersonalAccounts':
        // الحسابات الشخصية (ادمن + مدير حسابات فقط)
        screen = PersonalAccountsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_ExecutiveCockpit':
        screen = ExecutiveCockpitScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_FinancialReports':
        screen = FinancialReportsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'rpt_BalanseCustomer':
      case 'reports/party-statement':
        screen = PartyStatementScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmCRM_Dashboard':
        screen = CrmDashboardScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmDailyTasks':
        // Unified follow-ups (Leads + CRM + Tasks) — Blazor daily tasks entry
        screen = FollowUpsScreen(
          userId: widget.userId,
          username: widget.username,
          employeeId: (PermissionService().isAdmin ||
                  PermissionService().isSalesManager ||
                  PermissionService().isGeneralManager)
              ? null
              : PermissionService().employeeId,
        );
        break;
      case 'frmCrmTasksLegacy':
        screen = TasksScreen(userId: widget.userId, username: widget.username);
        break;
      case 'frm_MyLeads':
        screen = LeadsScreen(
          userId: widget.userId,
          username: widget.username,
          myLeadsOnly: true,
          title: 'My Leads',
        );
        break;
      case 'frmClientCard':
        // ملف العميل الموحد كما في ويب /crm/customers
        screen = CrmClientFileScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmCRM_Dashboard/reports':
        screen = CrmReportsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'crm/my-calendar':
        screen = CrmCalendarScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmInteractionsLog':
        screen = CrmInteractionLogScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmManamgerSales':
        screen = OpportunitiesScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_ClosureApprovalRequests':
        screen = ClosureApprovalRequestsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_LostRecovery':
      case 'crm/lost-recovery':
        screen = LostRecoveryScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_LostRecoveryReport':
      case 'crm/lost-recovery/report':
        screen = LostRecoveryReportScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'crm/general-tasks':
      case 'frm_GeneralTasks':
        screen = GeneralTasksScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmSalesPipeline':
        screen = PipelineScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmNewInteraction':
        screen = AddOpportunityScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmAdCampain':
        screen = CrmSettingsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_LeadsCRM':
        screen = LeadsScreen(userId: widget.userId, username: widget.username);
        break;
      case 'frm_Employeeslist':
        screen = EmployeesScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_empAttendance':
        screen = AttendanceScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_Employees':
        screen = AddEmployeeScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_EmpolyeeShifts':
        screen = EmployeeShiftsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_AllShifts':
        screen = AllShiftsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_ShiftsManagement':
        screen = ShiftsManagementScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_EmployeePenalties':
        screen = PenaltiesScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_MySchedule':
        screen = MyScheduleScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmDailyExemptions':
        screen = ExemptionsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'rpt_empAttendance':
        screen = AttendanceReportScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_PayrollList':
        screen = PayrollListScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_Payslip':
        screen = MyPayslipsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_LoansPage':
        screen = LoansScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_ImportBiometric/processing':
        screen = BiometricProcessingScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmPayrollProcessor/branch':
        screen = PayrollProcessingScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmPayrollReport/monthly':
        screen = MonthlyReportsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_empAttendance/my':
        screen = MyAttendanceScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmDailyExemptions/my':
        screen = MyExemptionsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_HRDashboard':
        screen = HrDashboardScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_OffPayroll':
      case 'frm_PayrollPayment':
        screen = OffPayrollScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_Commissions':
        screen = CommissionsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_MyPermissions':
        screen = PermissionsListScreen(userId: widget.userId);
        break;
      case 'frm_Complaints_Main':
        screen = ComplaintsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_CustomerCare':
        screen = CustomerCareScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_CustomerCare_History':
        screen = CustomerCareHistoryScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmInvoiceDeliveryStatus':
        screen = DeliveryTrackingScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmDeliveryMaintenance':
        screen = MaintenanceOrdersScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_PurchaseReceiptStatus':
        screen = PurchaseReceiptsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmInspectionCharge':
        screen = AdditionalChargesScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_CashBoxTransaction':
        screen = CashboxTransactionsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;

      case 'frm_CashBoxManual':
        screen = CashboxManualScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmCashBoxSummary':
        screen = CashboxSummaryScreen(username: widget.username);
        break;
      case 'frmCashBoxReview':
        screen = CashboxReviewScreen(username: widget.username);
        break;
      case 'frmCashBoxDashboard':
        screen = CashBoxDashboardScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_Payments':
        screen = PaymentsScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;

      // ── إدارة المستخدمين والصلاحيات ───────────────────
      case 'frm_PartiesInvoices':
        screen = SalesInvoicesScreen(
          userId: widget.userId,
          username: widget.username,
          initialTab: 'Sale',
        );
        break;
      case 'frm_SupplierInvoices':
      case 'factory/purchases':
        screen = FactoryPurchasesScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'factory/purchases/new':
        screen = FactoryPurchaseFormScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_SalesInvoiveNew':
      case 'sales/invoices/new':
        screen = AddInvoiceScreen(
            userId: widget.userId,
            username: widget.username,
            initialType: 'Sale');
        break;
      case 'frm_AllUsers':
        screen = UsersAdminScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      // 📢 بث إشعار عام (خاص بالأدمن — مش بيظهر لغير الأدمن)
      case 'frm_BroadcastNotification':
        screen = BroadcastNotificationScreen(
          username: widget.username,
        );
        break;
      case 'frm_AddUser':
        screen = UserFormScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frmManagePermissions':
        screen = UsersAdminScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_AddPermission':
        screen = UserFormScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      // وحدة L — شاشات التطابق المتنوعة.
      case 'admin/b2b':
      case 'admin/b2b/requests':
        screen = B2bAdminScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_AuditViewer':
        screen = AuditLogScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'reports/marketing-dashboard':
        screen = MarketingDashboardScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'admin/product-variables':
        screen = ProductVariablesScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'admin/branches':
        screen = BranchesCompanyScreen(
          userId: widget.userId,
          username: widget.username,
          initialTab: 'branches',
        );
        break;
      case 'frm_CompanyInfo':
        screen = BranchesCompanyScreen(
          userId: widget.userId,
          username: widget.username,
          initialTab: 'company',
        );
        break;
      case 'admin/permissions-catalog':
        screen = PermissionsCatalogScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'sales/client-advances':
        screen = ClientAdvancesScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
    }

    if (screen != null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen!));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(
                Icons.construction_rounded,
                color: AppColors.warningLight,
                size: 18,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'هذه الشاشة قيد التطوير',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.lightBackground,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.navyDark,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.all(12),
        ),
      );
    }
  }
}

// ═══════════════════════════════════════════════════════════════
// QUICK ACTION DATA
// ═══════════════════════════════════════════════════════════════

