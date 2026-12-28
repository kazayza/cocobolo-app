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
import '../screens/crm/my_tasks_screen.dart';
import '../screens/crm/crm_reports_screen.dart';
import '../screens/job_order/execution_orders_screen.dart';
import '../screens/job_order/job_order_review_center_screen.dart';
import '../screens/job_order/job_order_sheet_picker_screen.dart';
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
import '../screens/my_profile_screen.dart';
import '../screens/attendance_report_screen.dart';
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
import '../services/theme_service.dart';
import '../features/home/home_screen_v2.dart';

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

  static const String _favoritesPrefsKey = 'drawer_favorites_v1';
  static const int _maxFavorites = 4;

  /// بحث القائمة: يرشّح الصفوف بعناوينها أثناء الكتابة
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  /// القسم المختار حاليًا في شريط الأيقونات (Dual-Rail).
  /// يُضبط تلقائيًا على القسم الذي يحتوي الشاشة الحالية عند الفتح.
  String _selectedSectionTitle = '';
  bool _userSelectedRailSection = false;

  /// الشاشات المثبتة في قسم «وصول سريع ★» (محفوظة محليًا).
  List<String> _favorites = [];

  @override
  void initState() {
    super.initState();
    _perms = PermissionService();
    _cacheMenuItems();
    _searchController.addListener(_onSearchChanged);
    _loadAppVersion();
    _loadUnreadNotifications();
    _loadFavorites();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    setState(() => _searchQuery = _normalizeArabic(_searchController.text));
  }

  Future<void> _loadFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_favoritesPrefsKey);
      if (!mounted || saved == null) return;
      setState(() => _favorites = saved.take(_maxFavorites).toList());
    } catch (_) {
      // تجاهل أخطاء التخزين المحلي بصمت
    }
  }

  Future<void> _toggleFavorite(String formName) async {
    AppHaptics.selection();
    setState(() {
      if (_favorites.contains(formName)) {
        _favorites.remove(formName);
      } else {
        _favorites.insert(0, formName);
        if (_favorites.length > _maxFavorites) {
          _favorites.removeLast();
        }
      }
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_favoritesPrefsKey, _favorites);
    } catch (_) {}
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

  /// بناء القائمة المرئية من هيكل القائمة الكامل مع احترام كل
  /// بوابات الصلاحيات، ثم اختيار القسم الذي يضم الشاشة الحالية.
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
        .where((item) => item.children.any((sub) => !sub.isHeader))
        .toList();

    for (final section in _visibleItems) {
      if (section.children.any(
        (sub) => !sub.isHeader && sub.formName == widget.currentRoute,
      )) {
        _selectedSectionTitle = section.title;
        return;
      }
    }
    if (_visibleItems.isNotEmpty) {
      // تفضيل «المصنع» أو «المبيعات» إن لم تكن الشاشة الحالية ضمن قسم
      final preferred = _visibleItems.firstWhere(
        (s) => s.title == 'المصنع' || s.title == 'المبيعات',
        orElse: () => _visibleItems.first,
      );
      _selectedSectionTitle = preferred.title;
    }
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
    if (formName == FormNames.myAttendance) {
      return perms.employeeId != null;
    }
    if (formName == FormNames.myProfile) {
      // «ملفي»: خدمة ذاتية للمرتبط بموظف فقط، والخادم يفرض النطاق.
      return perms.canViewMyProfile;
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
    // مركز مراجعة أوامر التشغيل: بوابة مراجعة الجوب أوردر
    // الحالية نفسها، والخادم يفرضها على التجميع والإجراءات.
    if (formName == FormNames.jobOrderReviewCenter) {
      return perms.canViewJobOrderReview;
    }
    // طباعة الجوب أوردر باختيار المنتجات: بوابة الورقة نفسها
    // كما يفرض الخادم، والبائع محصور في عملائه.
    if (formName == FormNames.jobOrderSheetPrint) {
      return perms.canPrintJobOrderSheetSelection;
    }
    // تقارير CRM والتقويم وسجل التواصلات وملف العميل (Module J):
    // بوابات CrmSecurity في بلازور، والخادم يفرضها فعليًا.
    if (formName == FormNames.crmReports) {
      return perms.canViewCrmReports;
    }
    if (formName == FormNames.myCalendar) {
      return perms.canViewMyCalendar;
    }
    if (formName == FormNames.myTasks) {
      return perms.canViewMyTasks;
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
    final drawerWidth = (screenWidth * 0.91).clamp(0.0, 384.0);
    final edgeRadius = const BorderRadiusDirectional.only(
      topEnd: Radius.circular(28),
      bottomEnd: Radius.circular(28),
    );

    return SizedBox(
      width: drawerWidth,
      child: Drawer(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: edgeRadius,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF040A14).withValues(alpha: isDark ? 0.65 : 0.35),
                blurRadius: 42,
                offset: const Offset(-10, 0),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: edgeRadius,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildRail(context, isDark),
                Expanded(child: _buildPanel(context, isDark)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── العمود الأول (اليمين): شريط أيقونات كحلي داكن منحوت ──
  Widget _buildRail(BuildContext context, bool isDark) {
    final isHome = widget.currentRoute == 'home';
    return Container(
      width: 74,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF081322), Color(0xFF0D1D33)],
        ),
        border: BorderDirectional(
          end: BorderSide(
            color: AppColors.gold.withValues(alpha: 0.18),
            width: 1,
          ),
        ),
      ),
      child: SafeArea(
        left: false,
        right: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              ProfileAvatar(
                initial: _getInitials(),
                size: 42,
                circle: true,
                goldRing: true,
              ),
              const SizedBox(height: 12),
              Container(
                width: 34,
                height: 1,
                color: Colors.white.withValues(alpha: 0.10),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      _buildRailItem(
                        icon: Icons.home_rounded,
                        label: 'الرئيسية',
                        selected: isHome && !_userSelectedRailSection,
                        badgeCount: 0,
                        onTap: _goHome,
                      ),
                      const SizedBox(height: 2),
                      for (final section in _visibleItems) ...[
                        _buildRailItem(
                          icon: section.icon,
                          label: _shortSectionLabel(section.title),
                          selected: (!isHome || _userSelectedRailSection) &&
                              section.title == _selectedSectionTitle,
                          badgeCount: _sectionBadgeTotal(context, section),
                          onTap: () {
                            AppHaptics.selection();
                            setState(() {
                              _userSelectedRailSection = true;
                              _selectedSectionTitle = section.title;
                              if (_searchQuery.isNotEmpty) {
                                _searchController.clear();
                              }
                            });
                          },
                        ),
                        const SizedBox(height: 2),
                      ],
                    ],
                  ),
                ),
              ),
              Container(
                width: 34,
                height: 1,
                color: Colors.white.withValues(alpha: 0.08),
              ),
              const SizedBox(height: 8),
              // تبديل الوضع الفاتح / الداكن مباشرة من الشريط الجانبي
              _buildRailUtilityButton(
                icon: isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                tooltip: isDark ? 'الوضع الفاتح' : 'الوضع الداكن',
                color: AppColors.goldLight,
                filled: true,
                onTap: () {
                  AppHaptics.selection();
                  ThemeService().toggleTheme();
                },
              ),
              const SizedBox(height: 4),
              _buildRailUtilityButton(
                icon: Icons.notifications_none_rounded,
                tooltip: 'الإشعارات',
                color: const Color(0xFFE2E8F0),
                badgeCount: _unreadNotifications,
                onTap: _openNotifications,
              ),
              _buildRailUtilityButton(
                icon: Icons.tune_rounded,
                tooltip: 'الإعدادات',
                color: const Color(0xFFE2E8F0),
                onTap: _openSettings,
              ),
              _buildRailUtilityButton(
                icon: Icons.logout_rounded,
                tooltip: 'تسجيل الخروج',
                color: const Color(0xFFF08484),
                onTap: () {
                  AppHaptics.tap();
                  _showLogoutDialog();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRailItem({
    required IconData icon,
    required String label,
    required bool selected,
    required int badgeCount,
    required VoidCallback onTap,
  }) {
    final fg = selected
        ? const Color(0xFFF3D67B)
        : const Color(0xFFCBD5E1).withValues(alpha: 0.68);
    return SizedBox(
      width: 74,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (selected)
            PositionedDirectional(
              start: 0,
              top: 9,
              bottom: 9,
              child: Container(
                width: 3.5,
                decoration: BoxDecoration(
                  color: AppColors.goldLight,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          Material(
            color: selected
                ? AppColors.gold.withValues(alpha: 0.18)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 62,
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(icon, size: 21, color: fg),
                        if (badgeCount > 0)
                          PositionedDirectional(
                            top: -4,
                            end: -8,
                            child: Container(
                              constraints: const BoxConstraints(
                                minWidth: 15,
                                minHeight: 15,
                              ),
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE05252),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                badgeCount > 99 ? '99+' : '$badgeCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                  height: 1,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: fg,
                        fontSize: 10.2,
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRailUtilityButton({
    required IconData icon,
    required String tooltip,
    required Color color,
    bool filled = false,
    int badgeCount = 0,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: filled ? Colors.white.withValues(alpha: 0.09) : Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(icon, size: 19, color: color),
                if (badgeCount > 0)
                  PositionedDirectional(
                    top: 6,
                    end: 6,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE05252),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── العمود الثاني (اليسار): لوحة الشاشات المفتوحة الهادئة ──
  Widget _buildPanel(BuildContext context, bool isDark) {
    final panelBg = isDark ? const Color(0xFF0F1C2E) : const Color(0xFFFCFBF8);
    final hairline = isDark
        ? Colors.white.withValues(alpha: 0.07)
        : AppColors.navy.withValues(alpha: 0.08);
    final searchFill =
        isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF1EDE3);
    final txt = isDark ? const Color(0xFFF4F1EA) : AppColors.navy;
    final sub = isDark ? const Color(0xFF8FA0B5) : const Color(0xFF64748B);

    return Container(
      color: panelBg,
      child: SafeArea(
        left: false,
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
              child: _buildPanelSearch(isDark, searchFill, txt, sub),
            ),
            Expanded(
              child: _searchQuery.isNotEmpty
                  ? _buildSearchResults(context, isDark, txt, sub, hairline)
                  : _buildModuleContent(context, isDark, txt, sub, hairline),
            ),
            _buildPanelFooter(isDark, txt, sub, hairline, searchFill),
          ],
        ),
      ),
    );
  }

  Widget _buildPanelSearch(bool isDark, Color fill, Color txt, Color sub) {
    return Container(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(999),
      ),
      child: TextField(
        controller: _searchController,
        textDirection: TextDirection.rtl,
        style: TextStyle(color: txt, fontSize: 12.5, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          hintText: 'ابحث في كل الشاشات…',
          hintStyle: TextStyle(color: sub, fontSize: 12),
          prefixIcon: Icon(Icons.search_rounded, color: sub, size: 18),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.close_rounded, color: sub, size: 18),
                  onPressed: () {
                    _searchController.clear();
                    FocusScope.of(context).unfocus();
                  },
                )
              : null,
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 11,
          ),
        ),
      ),
    );
  }

  Widget _buildModuleContent(
    BuildContext context,
    bool isDark,
    Color txt,
    Color sub,
    Color hairline,
  ) {
    if (_visibleItems.isEmpty) {
      return Center(
        child: Text(
          'لا توجد أقسام متاحة لصلاحيتك',
          style: TextStyle(color: sub, fontSize: 13),
        ),
      );
    }

    final section = _visibleItems.firstWhere(
      (s) => s.title == _selectedSectionTitle,
      orElse: () => _visibleItems.first,
    );
    final screenCount = section.children.where((c) => !c.isHeader).length;
    final favItems = _resolveFavoriteItems();

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: ListView(
        key: ValueKey(section.title),
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _sectionEyebrow(section.title),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.classicGold(isDark),
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        section.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: txt,
                        ),
                      ),
                    ),
                    Text(
                      '$screenCount شاشة',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: sub,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(height: 1, color: hairline),
          const SizedBox(height: 6),
          for (var i = 0; i < section.children.length; i++) ...[
            if (section.children[i].isHeader) ...[
              if (i > 0) ...[
                const SizedBox(height: 6),
                Container(height: 1, color: hairline),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 4),
                child: Text(
                  section.children[i].title,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: sub,
                  ),
                ),
              ),
            ] else
              _buildPanelRow(
                context,
                title: section.children[i].title,
                formName: section.children[i].formName,
                badge: _badgeForFormName(section.children[i].formName),
                isDark: isDark,
                txt: txt,
                sub: sub,
              ),
          ],
          if (favItems.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(height: 1, color: hairline),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'وصول سريع ★',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.classicGold(isDark),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final fav in favItems)
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () {
                      AppHaptics.tap();
                      Navigator.pop(context);
                      _navigateToScreen(fav.formName);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : const Color(0xFFF1EDE3),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        fav.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: txt,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSearchResults(
    BuildContext context,
    bool isDark,
    Color txt,
    Color sub,
    Color hairline,
  ) {
    final hits = <(String sectionTitle, SubMenuItem item)>[];
    for (final section in _visibleItems) {
      for (final item in section.children) {
        if (item.isHeader) continue;
        if (_normalizeArabic(item.title).contains(_searchQuery) ||
            _normalizeArabic(section.title).contains(_searchQuery)) {
          hits.add((section.title, item));
        }
      }
    }
    final matchingSystem = _systemRows().where(
      (r) => _normalizeArabic(r.title).contains(_searchQuery),
    ).toList();

    if (hits.isEmpty && matchingSystem.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off_rounded, size: 36, color: sub),
            const SizedBox(height: 8),
            Text(
              'لا توجد نتائج',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: txt,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'جرّب كلمة بحث مختلفة',
              style: TextStyle(fontSize: 11.5, color: sub),
            ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            'نتائج البحث (${hits.length + matchingSystem.length})',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppColors.classicGold(isDark),
            ),
          ),
        ),
        for (final hit in hits)
          _buildPanelRow(
            context,
            title: hit.$2.title,
            formName: hit.$2.formName,
            subtitle: hit.$1,
            badge: _badgeForFormName(hit.$2.formName),
            isDark: isDark,
            txt: txt,
            sub: sub,
          ),
        if (matchingSystem.isNotEmpty) ...[
          if (hits.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(height: 1, color: hairline),
            const SizedBox(height: 6),
          ],
          for (final row in matchingSystem)
            _buildPanelRow(
              context,
              title: row.title,
              subtitle: 'النظام',
              badge: row.badge,
              onTap: row.onTap,
              isDark: isDark,
              txt: txt,
              sub: sub,
            ),
        ],
      ],
    );
  }

  Widget _buildPanelRow(
    BuildContext context, {
    required String title,
    String? formName,
    String? subtitle,
    _DrawerBadge? badge,
    VoidCallback? onTap,
    required bool isDark,
    required Color txt,
    required Color sub,
  }) {
    final badgeCount = badge != null ? _badgeCount(context, badge) : 0;
    final isActive = formName != null && formName == widget.currentRoute;
    final isFav = formName != null && _favorites.contains(formName);
    final activeBg = isDark
        ? AppColors.gold.withValues(alpha: 0.14)
        : AppColors.gold.withValues(alpha: 0.15);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Material(
            color: isActive ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                AppHaptics.tap();
                if (onTap != null) {
                  onTap();
                } else if (formName != null) {
                  Navigator.pop(context);
                  _navigateToScreen(formName);
                }
              },
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(12, 9, 6, 9),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.2,
                              fontWeight:
                                  isActive ? FontWeight.w900 : FontWeight.w600,
                              color: isActive
                                  ? (isDark
                                      ? const Color(0xFFF8DF8A)
                                      : AppColors.navy)
                                  : txt,
                            ),
                          ),
                          if (subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 10.5, color: sub),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (badgeCount > 0)
                      Container(
                        constraints: const BoxConstraints(
                          minWidth: 20,
                          minHeight: 20,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        margin: const EdgeInsetsDirectional.only(end: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.classicError(isDark)
                              .withValues(alpha: isDark ? 0.24 : 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$badgeCount',
                          style: TextStyle(
                            color: AppColors.classicError(isDark),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    if (formName != null)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _toggleFavorite(formName),
                        child: Padding(
                          padding: const EdgeInsets.all(5),
                          child: Icon(
                            isFav
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 16,
                            color: isFav
                                ? AppColors.classicGold(isDark)
                                : sub.withValues(alpha: 0.55),
                          ),
                        ),
                      )
                    else
                      Icon(Icons.chevron_left_rounded, size: 17, color: sub),
                  ],
                ),
              ),
            ),
          ),
          if (isActive)
            PositionedDirectional(
              start: 0,
              top: 8,
              bottom: 8,
              child: Container(
                width: 3.5,
                decoration: BoxDecoration(
                  color: AppColors.classicGold(isDark),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── التذييل الهادئ للوحة: الاسم + الدور + زر التحقق من التحديث (الإصدار مرة واحدة فقط) ──
  Widget _buildPanelFooter(
    bool isDark,
    Color txt,
    Color sub,
    Color hairline,
    Color pillFill,
  ) {
    final versionLabel = _appVersion.isEmpty ? 'تحديث' : 'v$_appVersion';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: hairline)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.fullName ?? widget.username,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: txt,
                  ),
                ),
                Text(
                  _getRoleTitle(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: sub,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: _checkForUpdates,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: pillFill,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.refresh_rounded, size: 13, color: sub),
                  const SizedBox(width: 4),
                  Text(
                    versionLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: sub,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _checkForUpdates() async {
    try {
      final info = await UpdateService.checkForUpdate();
      if (!mounted) return;
      if (info != null && info['hasUpdate'] == true) {
        await UpdateService.showUpdateDialog(
          context: context,
          updateInfo: info,
        );
      } else {
        AppSnackbar.show(
          context,
          'أنت على أحدث إصدار ✅',
          type: AppSnackType.success,
        );
      }
    } catch (_) {
      if (!mounted) return;
      AppSnackbar.show(
        context,
        'تعذر التحقق من التحديثات',
        type: AppSnackType.error,
      );
    }
  }

  List<_ClassicDrawerRow> _systemRows() {
    return [
      _ClassicDrawerRow(
        'الإشعارات',
        Icons.notifications_none_rounded,
        badge: _DrawerBadge.notifications,
        onTap: _openNotifications,
      ),
      _ClassicDrawerRow(
        'الإعدادات',
        Icons.tune_rounded,
        onTap: _openSettings,
      ),
    ];
  }

  List<SubMenuItem> _resolveFavoriteItems() {
    final result = <SubMenuItem>[];
    for (final fav in _favorites) {
      for (final section in _visibleItems) {
        final match = section.children.where(
          (c) => !c.isHeader && c.formName == fav,
        );
        if (match.isNotEmpty) {
          result.add(match.first);
          break;
        }
      }
    }
    return result;
  }

  int _sectionBadgeTotal(BuildContext context, MenuItem section) {
    var total = 0;
    for (final sub in section.children) {
      if (sub.isHeader) continue;
      final badge = _badgeForFormName(sub.formName);
      if (badge != null) total += _badgeCount(context, badge);
    }
    return total;
  }

  String _shortSectionLabel(String title) {
    if (title.contains('الأساسية')) return 'الأساسية';
    if (title.contains('المخازن')) return 'المخازن';
    if (title.contains('المبيعات')) return 'المبيعات';
    if (title.contains('خامات')) return 'خامات';
    if (title.contains('المصنع')) return 'المصنع';
    if (title.contains('الأسعار')) return 'الأسعار';
    if (title.contains('المالية')) return 'المالية';
    if (title.contains('الموارد')) return 'HR';
    if (title.contains('التقارير')) return 'التقارير';
    if (title.contains('CRM') || title.contains('العملاء')) return 'CRM';
    if (title.contains('الإدارة')) return 'الإدارة';
    return title;
  }

  String _sectionEyebrow(String title) {
    if (title.contains('الأساسية')) return 'إعدادات المنشأة';
    if (title.contains('المخازن')) return 'الأرصدة والجرد';
    if (title.contains('المبيعات')) return 'دورة البيع والتسليم';
    if (title.contains('خامات')) return 'سلسلة الإمداد';
    if (title.contains('المصنع')) return 'وحدة الإنتاج';
    if (title.contains('الأسعار')) return 'الأسعار السريعة';
    if (title.contains('المالية')) return 'الخزينة والمصروفات';
    if (title.contains('الموارد')) return 'فريق العمل والرواتب';
    if (title.contains('التقارير')) return 'المؤشرات التنفيذية';
    if (title.contains('CRM') || title.contains('العملاء')) return 'المتابعات والفرص';
    if (title.contains('الإدارة')) return 'النظام والصلاحيات';
    return 'أقسام النظام';
  }

  _DrawerBadge? _badgeForFormName(String formName) {
    if (formName == FormNames.invoiceDeliveryStatus) {
      return _DrawerBadge.deliveries;
    }
    if (formName == FormNames.generalTasks) {
      return _DrawerBadge.tasks;
    }
    return null;
  }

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

  void _goHome() {
    AppHaptics.tap();
    Navigator.pop(context);
    if (widget.currentRoute == 'home') return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const HomeScreenV2()),
      (route) => false,
    );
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
      case 'generalmanager':
        return 'المدير العام';
      case 'salesmanager':
        return 'مدير المبيعات';
      case 'sales':
        return 'موظف مبيعات';
      case 'accountmanager':
      case 'accountsmanager':
        return 'مدير الحسابات';
      case 'account':
      case 'accountant':
        return 'محاسب';
      case 'productionmanager':
        return 'مدير الإنتاج';
      case 'factory':
        return 'المصنع';
      case 'hr':
      case 'hrmanager':
        return 'الموارد البشرية';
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
    if (formName == widget.currentRoute) return;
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
      case 'frm_JobOrders/review-center':
        screen = JobOrderReviewCenterScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      case 'frm_JobOrderSheet/print':
        screen = JobOrderSheetPickerScreen(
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
      case 'crm/my-tasks':
        screen = MyTasksScreen(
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
      case 'hr/my-profile':
        screen = MyProfileScreen(
          userId: widget.userId,
          username: widget.username,
        );
        break;
      // مسار «طلباتي» القديم موحّد على القائمة الواحدة بنطاقها
      case 'frmDailyExemptions/my':
        screen = ExemptionsScreen(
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
      // مسار «الأذونات والطلبات» القديم موحّد على «الأذونات والإجازات»
      case 'frm_MyPermissions':
        screen = ExemptionsScreen(
          userId: widget.userId,
          username: widget.username,
        );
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
      final route = MaterialPageRoute(builder: (_) => screen!);
      if (widget.currentRoute != 'home' && Navigator.canPop(context)) {
        Navigator.pushReplacement(context, route);
      } else {
        Navigator.push(context, route);
      }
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

