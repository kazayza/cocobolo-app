/// Blazor = Source of Truth for FormName values stored in Notifications.FormName
/// Flutter only maps those keys to mobile screens.
///
/// Prefer RelatedTable + RelatedID when present.
class BlazorFormNames {
  BlazorFormNames._();

  // ── CRM / Leads (as used in Blazor services & menu) ─────────
  static const frmLeadsCrm = 'frm_LeadsCRM';
  static const crmLeads = 'crm/leads';
  static const crmLeadsMy = 'crm/leads/my';
  static const crmOpportunities = 'crm/opportunities';
  static const crmTasks = 'crm/tasks';
  static const crmGeneralTasks = 'crm/general-tasks';
  static const crmClosureRequests = 'crm/opportunities/closure-requests';
  static const crmLostRecovery = 'crm/lost-recovery';
  static const crmLostRecoveryReport = 'crm/lost-recovery/report';
  static const frmLostRecovery = 'frm_LostRecovery';
  static const crmCustomerCare = 'crm/customer-care';
  static const crmCustomerCareHistory = 'crm/customer-care/history';
  static const frmCustomerCare = 'frm_CustomerCare';
  static const crmPipeline = 'crm/pipeline';

  // ── Inventory / Stock (مطابقة بلازور) ─────────────────
  static const inventoryTransactions = 'inventory/transactions';
  static const frmStockTransactions = 'frm_StockTransactions';
  static const inventoryWarehouses = 'inventory/warehouses';
  static const frmWarehouses = 'frm_Warehouses';
  static const inventoryStockEntry = 'inventory/stock-entry';
  static const frmStockEntry = 'frm_StockEntry';
  static const inventoryStockTransfer = 'inventory/stock-transfer';
  static const frmStockTransfer = 'frm_StockTransfer';

  // ── Sales / Invoices (جديدة من بلازور) ───────────────────
  static const salesInvoices = 'sales/invoices';
  static const frmPartiesInvoices = 'frm_PartiesInvoices';
  static const frmSupplierInvoices = 'frm_SupplierInvoices';
  static const salesDeliveryStatus = 'sales-delivery-status';
  static const productionJobOrders = 'production/job-orders';

  // ── التصنيع وخامات المصنع وB2B ────────────────────────────
  // خطط الإنتاج ومتابعة المراحل وخامات المصنع لها شاشات حقيقية
  // الآن؛ B2B وحدها تهبط على قائمة مفلترة بنوعها.
  // تنبيه الرقم المرتبط: إشعارات الخطة في بلازور تحمل غالبًا رقم
  // أمر التنفيذ (ExecutionOrders) أو رقم المرحلة (ProductionStages)،
  // لا رقم الخطة — والمسار factory/production-plans/{id} رقمه أمر
  // التنفيذ كذلك. لا يُعامل الرقم كرقم خطة إلا إذا قال الجدول ذلك.
  static const factoryProductionPlans = 'factory/production-plans';
  // مسار خطة الصيانة رقمه رقم الخطة نفسه (لا أمر تنفيذ لها)
  static const factoryMaintenancePlans = 'factory/maintenance-plans';
  static const factoryStageFollow = 'factory/stage-follow';
  // أوامر الصيانة (Module H): إشعار الأمر يحمل رقم فاتورة البيع
  // (Transactions) كما في بلازور، وإشعار الخطة يحمل رقم الخطة
  // (ProductionPlans) أو رقم المرحلة (ProductionStages).
  static const deliveryMaintenance = 'delivery-maintenance';
  static const factoryMaterialsPrefix = 'factory/material-';
  static const factoryMaterialRequests = 'factory/material-purchase-requests';
  static const factoryMaterialPurchases = 'factory/material-purchases';
  static const factoryMaterialReceipts = 'factory/material-receipts';
  static const factoryMaterialIssues = 'factory/material-issues';
  static const adminB2bRequests = 'admin/b2b/requests';
  static const partyStatement = 'reports/party-statement';
  static const marketingDashboard = 'reports/marketing-dashboard';
  static const factoryPurchases = 'factory/purchases';
  static const quotations = 'quotations';
  static const salesQuotations = 'sales/quotations';
  static const frmQuotationsList = 'frmQuotationsList';
  static const frmNewQuotation = 'frmNewQuotation';
  static const frmJobOrders = 'frm_JobOrders';
  static const factoryJobOrders = 'factory/job-orders';
  static const purchaseReceiptStatus = 'purchase-receipt-status';
  static const additionalCharges = 'additional-charges';

  // ── Classic ERP form keys ───────────────────────────────────
  static const frmExpenses = 'frm_Expenses';
  static const frmExpensesList = 'frm_ExpensesList';
  static const frmProducts = 'frm_Products';
  static const frmProductPricing = 'frm_ProductPricing';
  static const frmProductList = 'frm_ProductList';
  static const frmPriceRequests = 'frm_PriceRequests';
  static const frmPriceList = 'frm_PriceList';
  static const productsPriceList = 'products/price-list';
  static const frmPricingMargins = 'frm_PricingMargins';
  static const frmComplaintsMain = 'frm_Complaints_Main';
  static const frmInvoiceDelivery = 'frmInvoiceDeliveryStatus';
  static const frmPurchaseReceiptStatus = 'frm_PurchaseReceiptStatus';
  static const frmInspectionCharge = 'frmInspectionCharge';
  static const frmEmpAttendance = 'frm_empAttendance';
  static const frmAttendance = 'frm_Attendance';
  static const frmDailyTasks = 'frmDailyTasks';
  static const frmSalesPipeline = 'frmSalesPipeline';
  static const frmManamgerSales = 'frmManamgerSales';
  static const frmClientCard = 'frmClientCard';
  static const frmCashBoxManual = 'frm_CashBoxManual';
  static const frmCashBoxDashboard = 'frmCashBoxDashboard';
  static const frmCashBoxTransaction = 'frm_CashBoxTransaction';
  static const frmExecutiveCockpit = 'frm_ExecutiveCockpit';
  static const executiveCockpit = 'executive-cockpit';
  static const frmPermissionsList = 'frm_PermissionsList';
  static const frmMySchedule = 'frm_MySchedule';
  static const frmOffPayroll = 'frm_OffPayroll';
  static const frmPayrollPayment = 'frm_PayrollPayment';
  static const frmPayroll = 'frm_Payroll';
  static const frmPayments = 'frm_Payments';
  static const frmDailyExemptions = 'frmDailyExemptions';
  static const frmEmployeePenalties = 'frm_EmployeePenalties';

  // ── Mobile-era aliases (accept for backward compatibility) ──
  static const aliasLeadDetail = 'lead_detail_screen';
  static const aliasLeadReject = 'lead_reject_approval';
  static const aliasOppDetail = 'opportunity_detail_screen';
  static const aliasAttendance = 'attendance_screen';
}

/// What mobile screen to open
enum MobileNotifTarget {
  leadDetail,
  leadsList,
  opportunityDetail,
  opportunitiesList,
  closureRequests,
  generalTasks,
  lostRecovery,
  lostRecoveryReport,
  customerCare,
  customerCareHistory,
  expensesAdd,
  expensesList,
  products,
  productDetail,
  priceRequests,
  priceList,
  quotationsList,
  quotationDetail,
  jobOrders,
  jobOrderDetail,
  pricingMargins,
  complaintsList,
  complaintDetail,
  delivery,
  deliveryDetail,
  purchaseReceipts,
  additionalCharges,
  payroll,
  payrollList,
  payslip,
  loans,
  offPayroll,
  hrDashboard,
  attendance,
  exemptions,
  penalties,
  tasks,
  pipeline,
  clients,
  clientCard,
  cashboxDashboard,
  cashboxManual,
  cashboxTransactions,
  mySchedule,
  factoryPurchases,
  invoices,
  invoiceDetail,
  stockTransactions,
  warehouses,
  stockTransfer,
  executiveCockpit,
  productionPlans,
  stageFollow,
  maintenanceOrders,
  maintenancePlan,
  factoryMaterials,
  maintenance,
  partyStatement,
  marketingDashboard,
  factoryReports,
  reports,
  materialRequest,
  materialInvoice,
  materialReceipts,
  b2bRequests,
  jobSpec,
  executionOrders,
  executionOrderDetail,
  jobOrderReview,
  payments,
  notifications,
  home,
}

class NotifRouteDecision {
  final MobileNotifTarget target;
  final int? relatedId;
  final String? relatedTable;
  final String? rawFormName;

  /// Module C: رقم الفاتورة والعميل المستخرجان من مسار بلازور
  /// (sales/invoices/{id}/execution وcustomers/{id}/job-spec?invoice=).
  final int? invoiceId;
  final int? partyId;

  const NotifRouteDecision({
    required this.target,
    this.relatedId,
    this.relatedTable,
    this.rawFormName,
    this.invoiceId,
    this.partyId,
  });
}

/// Resolve Blazor FormName (+ table/id) → mobile target
class BlazorNotificationRouter {
  BlazorNotificationRouter._();

  static NotifRouteDecision resolve({
    String? formName,
    String? relatedTable,
    dynamic relatedId,
  }) {
    final id = _toInt(relatedId);
    final table = (relatedTable ?? '').trim().toLowerCase();
    final form = (formName ?? '').trim();
    final formLower = form.toLowerCase().replaceFirst(RegExp(r'^/+'), '');
    final invoicePathMatch = RegExp(
      r'(?:sales/invoices|sales-delivery-status|factory/purchases|purchase-receipt-status)/(\d+)',
      caseSensitive: false,
    ).firstMatch(formLower);
    final invoiceId = id ??
        (invoicePathMatch == null
            ? null
            : int.tryParse(invoicePathMatch.group(1)!));

    // المسارات المتخصصة أولاً؛ FormName يحدد سياق الـID أحياناً أدق من RelatedTable.

    // جزاءات الموظفين (بند بيومى): إشعار الجزاء يحمل جدول
    // EmployeePenalties ورقم الجزاء نفسه ونموذج frm_EmployeePenalties
    // — يفتح شاشة الجزاءات على هذا الجزاء بعينه، لا قائمة إشعارات
    // مفلترة. قبل أي احتياطي عام حتى لا يبتلعه مسار HR/رواتب.
    if (table == 'employeepenalties' ||
        formLower.contains(BlazorFormNames.frmEmployeePenalties.toLowerCase()) ||
        formLower == 'employee-penalties' ||
        formLower == 'penalties') {
      return NotifRouteDecision(
        target: MobileNotifTarget.penalties,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // الصيانة قبل احتياطي جداول الإنتاج: إشعارات خطتها تحمل
    // ProductionPlans/ProductionStages نفسهما فلا تبتلعها خطط
    // الإنتاج، وإشعار أمرها يحمل رقم فاتورة البيع لا رقم الأمر.
    if (formLower.contains(BlazorFormNames.factoryMaintenancePlans)) {
      return NotifRouteDecision(
        target: MobileNotifTarget.maintenancePlan,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    if (formLower.contains(BlazorFormNames.deliveryMaintenance) ||
        table == 'deliverymaintenanceitems') {
      return NotifRouteDecision(
        target: MobileNotifTarget.maintenanceOrders,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // التصنيع: خطط الإنتاج ومتابعة المراحل تفتحان شاشتيهما
    // الحقيقيتين. رقم المسار factory/production-plans/{id} هو رقم
    // أمر التنفيذ في بلازور، فيُستخرج عند غياب الرقم المرتبط ويُوسم
    // بجدوله حتى لا يُفتح كرقم خطة بالخطأ.
    // خطة الصيانة أولًا: رقم مسارها رقم الخطة، فيُفتح مباشرة
    // ويُوسم بجدوله ProductionPlans حتى لا يُطابَق بأمر تنفيذ.
    final maintenancePathMatch = RegExp(
      r'factory/maintenance-plans/(\d+)',
      caseSensitive: false,
    ).firstMatch(formLower);
    if (formLower.contains(BlazorFormNames.factoryMaintenancePlans)) {
      return NotifRouteDecision(
        target: MobileNotifTarget.productionPlans,
        relatedId: id ??
            (maintenancePathMatch == null
                ? null
                : int.tryParse(maintenancePathMatch.group(1)!)),
        relatedTable: relatedTable ?? 'ProductionPlans',
        rawFormName: formName,
      );
    }
    final planPathMatch = RegExp(
      r'factory/production-plans/(\d+)',
      caseSensitive: false,
    ).firstMatch(formLower);
    if (formLower.contains(BlazorFormNames.factoryProductionPlans)) {
      return NotifRouteDecision(
        target: MobileNotifTarget.productionPlans,
        relatedId: id ??
            (planPathMatch == null
                ? null
                : int.tryParse(planPathMatch.group(1)!)),
        relatedTable: relatedTable ??
            (planPathMatch == null ? null : 'ExecutionOrders'),
        rawFormName: formName,
      );
    }
    // متابعة المراحل قبل احتياطي الجدول: إشعاراتها تحمل RelatedTable
    // نفسه (ProductionStages) فلا يجوز أن يبتلعها مسار الخطط.
    if (formLower.contains(BlazorFormNames.factoryStageFollow)) {
      return NotifRouteDecision(
        target: MobileNotifTarget.stageFollow,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    // Module C: أمر تنفيذ فاتورة بعينها — قبل احتياطي الجدول،
    // فإشعارات الاعتماد والعينة تحمل جدول ExecutionOrders أو
    // Transactions ولا يجوز أن تبتلعها قائمة الخطط أو الفاتورة.
    final executionPath = RegExp(
      r'sales/invoices/(\d+)/execution',
      caseSensitive: false,
    ).firstMatch(formLower);
    if (executionPath != null) {
      final executionInvoiceId = int.tryParse(executionPath.group(1)!);
      return NotifRouteDecision(
        target: MobileNotifTarget.executionOrderDetail,
        relatedId: executionInvoiceId,
        relatedTable: relatedTable,
        rawFormName: formName,
        invoiceId: executionInvoiceId,
      );
    }
    if (formLower == 'sales/execution-orders' ||
        formLower == 'execution' ||
        formLower.contains('/execution-orders')) {
      return NotifRouteDecision(
        target: MobileNotifTarget.executionOrders,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    if (table == 'productionstages' ||
        table == 'executionorders' ||
        table == 'productionplans') {
      return NotifRouteDecision(
        target: MobileNotifTarget.productionPlans,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    // كشف حساب العملاء والموردين لشاشته الحقيقية.
    if (formLower.contains(BlazorFormNames.partyStatement) ||
        formLower.contains('party-statement') ||
        formLower.contains('party_statement') ||
        table == 'partystatement') {
      return NotifRouteDecision(
        target: MobileNotifTarget.partyStatement,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    // لوحة التسويق المستقلة.
    if (formLower.contains(BlazorFormNames.marketingDashboard) ||
        formLower.contains('marketing-dashboard') ||
        formLower.contains('reports/marketing') ||
        table == 'marketingdashboard') {
      return NotifRouteDecision(
        target: MobileNotifTarget.marketingDashboard,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    // تقارير المصنع والتقارير العامة.
    if (formLower.contains('factory/reports') ||
        formLower.contains('factory-reports') ||
        formLower.contains('frm_factoryreports') ||
        table == 'factoryreports') {
      return NotifRouteDecision(
        target: MobileNotifTarget.factoryReports,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    if (formLower == 'reports' ||
        formLower.startsWith('reports/') ||
        formLower.contains('financial-reports') ||
        formLower.contains('frm_financialreports')) {
      return NotifRouteDecision(
        target: MobileNotifTarget.reports,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    // خامات المصنع: طلب الشراء يفتح تفاصيله (رقمه في المسار أو
    // الرقم المرتبط)، وفاتورة الشراء تفتح نموذجها، وإشعار
    // الاستلام يفتح قائمة الاستلام. البوابات على الخادم والشاشة.
    final materialRequestMatch = RegExp(
      r'factory/material-purchase-requests/(\d+)',
      caseSensitive: false,
    ).firstMatch(formLower);
    if (formLower.contains(BlazorFormNames.factoryMaterialRequests) ||
        table == 'materialpurchaserequests') {
      return NotifRouteDecision(
        target: MobileNotifTarget.materialRequest,
        relatedId: id ??
            (materialRequestMatch == null
                ? null
                : int.tryParse(materialRequestMatch.group(1)!)),
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    if (formLower.contains(BlazorFormNames.factoryMaterialReceipts)) {
      return NotifRouteDecision(
        target: MobileNotifTarget.materialReceipts,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    if (formLower.contains(BlazorFormNames.factoryMaterialPurchases) ||
        table == 'materialpurchaseinvoices') {
      return NotifRouteDecision(
        target: MobileNotifTarget.materialInvoice,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    if (formLower.contains(BlazorFormNames.factoryMaterialsPrefix) ||
        formLower.contains('factory/materials')) {
      return NotifRouteDecision(
        target: MobileNotifTarget.factoryMaterials,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    final b2bPathId = RegExp(
      r'(?:admin/)?b2b/requests/(\d+)',
      caseSensitive: false,
    ).firstMatch(formLower);
    if (formLower.contains('b2b/requests') ||
        formLower.contains('admin/b2b') ||
        table == 'b2brequests' ||
        table == 'b2bportalusers') {
      return NotifRouteDecision(
        target: MobileNotifTarget.b2bRequests,
        relatedId: id ??
            (b2bPathId == null
                ? null
                : int.tryParse(b2bPathId.group(1)!)),
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // customers/{partyId}/job-spec?invoice={id} تفتح مراجعة
    // الجوب أوردر لفاتورتها (Module C)، وبلا رقم فاتورة تفتح
    // ملف JobSpec الحقيقي للعميل (وحدة JobSpec).
    final jobSpecPath =
        RegExp(r'customers/(\d+)/job-spec', caseSensitive: false)
            .firstMatch(formLower);
    if (jobSpecPath != null) {
      final partyId = int.tryParse(jobSpecPath.group(1)!);
      final invoiceMatch =
          RegExp(r'[?&]invoice=(\d+)').firstMatch(formLower);
      final reviewInvoiceId = invoiceMatch == null
          ? null
          : int.tryParse(invoiceMatch.group(1)!);
      if (reviewInvoiceId != null && reviewInvoiceId > 0) {
        return NotifRouteDecision(
          target: MobileNotifTarget.jobOrderReview,
          relatedId: reviewInvoiceId,
          relatedTable: relatedTable,
          rawFormName: formName,
          invoiceId: reviewInvoiceId,
          partyId: partyId,
        );
      }
      return NotifRouteDecision(
        target: MobileNotifTarget.jobSpec,
        relatedId: partyId,
        relatedTable: relatedTable,
        rawFormName: formName,
        partyId: partyId,
      );
    }
    if (formLower == 'job-spec' ||
        formLower.contains('/job-spec') ||
        formLower.contains('job-specs') ||
        formLower.contains('jobspec') ||
        table == 'jobspecs' ||
        table == 'jobspec') {
      return NotifRouteDecision(
        target: MobileNotifTarget.jobSpec,
        relatedId: table == 'parties' || table == 'customers' ? id : null,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // JobOrder: ورقة أمر التشغيل وأوامر التنفيذ. جدول أوامر
    // التنفيذ عولج أعلاه لخطط الإنتاج، فلا يُبتلع هنا.
    if (formLower.contains('job-order-sheet') ||
        formLower.contains('jobordersheet') ||
        formLower.contains('frm_jobordersheet') ||
        table == 'joborders' ||
        table == 'joborder') {
      return NotifRouteDecision(
        target: id != null && id > 0
            ? MobileNotifTarget.jobOrderDetail
            : MobileNotifTarget.jobOrders,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    if (formLower.contains('execution-orders') ||
        formLower.contains('executionorders')) {
      return NotifRouteDecision(
        target: MobileNotifTarget.productionPlans,
        relatedId: id,
        relatedTable: relatedTable ?? 'ExecutionOrders',
        rawFormName: formName,
      );
    }

    if (formLower.contains('closure-requests') ||
        table == 'opportunityclosureapprovalrequests') {
      return NotifRouteDecision(
        target: MobileNotifTarget.closureRequests,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (formLower.contains('sales/price-requests') ||
        formLower == BlazorFormNames.frmPriceRequests.toLowerCase()) {
      return NotifRouteDecision(
        target: MobileNotifTarget.priceRequests,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (formLower.contains('products/price-list') ||
        formLower.contains('sales/price-list') ||
        formLower == BlazorFormNames.frmPriceList.toLowerCase()) {
      return NotifRouteDecision(
        target: MobileNotifTarget.priceList,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (formLower == BlazorFormNames.quotations ||
        formLower.contains('sales/quotations') ||
        formLower == BlazorFormNames.frmQuotationsList.toLowerCase() ||
        formLower == BlazorFormNames.frmNewQuotation.toLowerCase()) {
      return NotifRouteDecision(
        target: id != null && id > 0
            ? MobileNotifTarget.quotationDetail
            : MobileNotifTarget.quotationsList,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (formLower == BlazorFormNames.productionJobOrders ||
        formLower == BlazorFormNames.factoryJobOrders ||
        formLower == BlazorFormNames.frmJobOrders.toLowerCase()) {
      return NotifRouteDecision(
        target: id != null && id > 0
            ? MobileNotifTarget.jobOrderDetail
            : MobileNotifTarget.jobOrders,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (formLower.contains('lost-recovery/report')) {
      return NotifRouteDecision(
        target: MobileNotifTarget.lostRecoveryReport,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    if (formLower.contains('lost-recovery') ||
        formLower == BlazorFormNames.frmLostRecovery.toLowerCase()) {
      return NotifRouteDecision(
        target: MobileNotifTarget.lostRecovery,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (formLower.contains('customer-care/history')) {
      return NotifRouteDecision(
        target: MobileNotifTarget.customerCareHistory,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }
    if (formLower.contains('customer-care') ||
        formLower == BlazorFormNames.frmCustomerCare.toLowerCase()) {
      return NotifRouteDecision(
        target: MobileNotifTarget.customerCare,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (formLower == BlazorFormNames.executiveCockpit ||
        formLower == BlazorFormNames.frmExecutiveCockpit.toLowerCase()) {
      return NotifRouteDecision(
        target: MobileNotifTarget.executiveCockpit,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (formLower.contains('sales-delivery-status')) {
      return NotifRouteDecision(
        target: invoiceId != null
            ? MobileNotifTarget.deliveryDetail
            : MobileNotifTarget.delivery,
        relatedId: invoiceId,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (formLower.contains(BlazorFormNames.purchaseReceiptStatus) ||
        formLower == BlazorFormNames.frmPurchaseReceiptStatus.toLowerCase()) {
      return NotifRouteDecision(
        target: MobileNotifTarget.purchaseReceipts,
        relatedId: invoiceId,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (formLower.contains(BlazorFormNames.additionalCharges) ||
        formLower == BlazorFormNames.frmInspectionCharge.toLowerCase()) {
      return NotifRouteDecision(
        target: MobileNotifTarget.additionalCharges,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (formLower.contains(BlazorFormNames.factoryPurchases)) {
      return NotifRouteDecision(
        target: invoiceId != null
            ? MobileNotifTarget.invoiceDetail
            : MobileNotifTarget.factoryPurchases,
        relatedId: invoiceId,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // HR — مطابق للبلازور frm_Payroll / frm_PayrollPayment / frm_OffPayroll
    if (formName == BlazorFormNames.frmPayroll || formName == 'frm_Payroll' || formName == 'hr/payroll') {
      return NotifRouteDecision(target: MobileNotifTarget.payrollList, relatedId: relatedId, relatedTable: relatedTable, rawFormName: formName);
    }
    if (formName == BlazorFormNames.frmPayrollPayment || formName == 'frm_PayrollPayment') {
      return NotifRouteDecision(target: MobileNotifTarget.payslip, relatedId: relatedId, relatedTable: relatedTable, rawFormName: formName);
    }
    if (formName == BlazorFormNames.frmOffPayroll || formName == 'frm_OffPayroll') {
      return NotifRouteDecision(target: MobileNotifTarget.offPayroll, relatedId: relatedId, relatedTable: relatedTable, rawFormName: formName);
    }
    if (formName == 'frm_LoansPage' || formName == 'hr/loans') {
      return NotifRouteDecision(target: MobileNotifTarget.loans, relatedId: relatedId, relatedTable: relatedTable, rawFormName: formName);
    }
    if (formName == 'frm_HRDashboard' || formName == 'hr/dashboard') {
      return NotifRouteDecision(target: MobileNotifTarget.hrDashboard, relatedId: relatedId, relatedTable: relatedTable, rawFormName: formName);
    }

    // المدفوعات: إشعار دفعة يحمل رقم الدفعة (Payments) فيفتح سندها،
    // وإشعار إلغائها يحمل رقم الفاتورة (Transactions) فيفتح سجلها.
    if (formLower.contains('frm_payments') ||
        formLower == 'payments' ||
        formLower.contains('payments/invoices') ||
        table == 'payments' ||
        table == 'payment') {
      return NotifRouteDecision(
        target: MobileNotifTarget.payments,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (formLower.contains('sales/invoices')) {
      return NotifRouteDecision(
        target: invoiceId != null
            ? MobileNotifTarget.invoiceDetail
            : MobileNotifTarget.invoices,
        relatedId: invoiceId,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // 1) RelatedTable بعد المسارات المتخصصة
    if (table == 'leadscrm' || table == 'leads') {
      if (id != null && id > 0) {
        return NotifRouteDecision(
          target: MobileNotifTarget.leadDetail,
          relatedId: id,
          relatedTable: relatedTable,
          rawFormName: formName,
        );
      }
      return NotifRouteDecision(
        target: MobileNotifTarget.leadsList,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (table == 'salesopportunities' || table == 'opportunities') {
      if (id != null && id > 0) {
        return NotifRouteDecision(
          target: MobileNotifTarget.opportunityDetail,
          relatedId: id,
          relatedTable: relatedTable,
          rawFormName: formName,
        );
      }
      return NotifRouteDecision(
        target: MobileNotifTarget.opportunitiesList,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (table == 'expenses') {
      return NotifRouteDecision(
        target: id != null
            ? MobileNotifTarget.expensesAdd
            : MobileNotifTarget.expensesList,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (table == 'complaints') {
      return NotifRouteDecision(
        target: id != null
            ? MobileNotifTarget.complaintDetail
            : MobileNotifTarget.complaintsList,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // طلبات إذن الإجازة (الاستثناءات اليومية): من الويب أو الفلاتر
    if (table == 'dailyexemptions' || table == 'exemptions') {
      return NotifRouteDecision(
        target: MobileNotifTarget.exemptions,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (table == 'attendance' || table == 'employeeshifts') {
      return NotifRouteDecision(
        target: MobileNotifTarget.attendance,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (table == 'additionalcharges') {
      return NotifRouteDecision(
        target: MobileNotifTarget.additionalCharges,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (table == 'customerfeedbacks' || table == 'customerfeedback') {
      return NotifRouteDecision(
        target: MobileNotifTarget.customerCareHistory,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (table == 'transactions') {
      return NotifRouteDecision(
        target: invoiceId != null
            ? MobileNotifTarget.invoiceDetail
            : MobileNotifTarget.invoices,
        relatedId: invoiceId,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (table == 'quotations') {
      return NotifRouteDecision(
        target: id != null && id > 0
            ? MobileNotifTarget.quotationDetail
            : MobileNotifTarget.quotationsList,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (table == 'products') {
      return NotifRouteDecision(
        target: id != null
            ? MobileNotifTarget.productDetail
            : MobileNotifTarget.products,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (table == 'parties' || table == 'customers') {
      return NotifRouteDecision(
        target: id != null
            ? MobileNotifTarget.clientCard
            : MobileNotifTarget.clients,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    if (table == 'stocktransactions') {
      return NotifRouteDecision(
        target: MobileNotifTarget.stockTransactions,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // 2) FormName (Blazor keys + aliases)
    // Leads
    if (_match(formLower, [
      BlazorFormNames.frmLeadsCrm,
      BlazorFormNames.crmLeads,
      BlazorFormNames.crmLeadsMy,
      BlazorFormNames.aliasLeadDetail,
      BlazorFormNames.aliasLeadReject,
      'leads',
    ])) {
      // list vs detail: id present → detail
      if (id != null && id > 0) {
        return NotifRouteDecision(
          target: MobileNotifTarget.leadDetail,
          relatedId: id,
          rawFormName: formName,
        );
      }
      return NotifRouteDecision(
        target: MobileNotifTarget.leadsList,
        rawFormName: formName,
      );
    }

    // path style /crm/leads/123
    final leadPath =
        RegExp(r'crm/leads/(\d+)', caseSensitive: false).firstMatch(form);
    if (leadPath != null) {
      return NotifRouteDecision(
        target: MobileNotifTarget.leadDetail,
        relatedId: int.tryParse(leadPath.group(1)!),
        rawFormName: formName,
      );
    }

    // Opportunities
    if (_match(formLower, [
      BlazorFormNames.crmOpportunities,
      BlazorFormNames.frmManamgerSales,
      BlazorFormNames.aliasOppDetail,
      'opportunity',
    ])) {
      if (id != null && id > 0) {
        return NotifRouteDecision(
          target: MobileNotifTarget.opportunityDetail,
          relatedId: id,
          rawFormName: formName,
        );
      }
      return NotifRouteDecision(
        target: MobileNotifTarget.opportunitiesList,
        rawFormName: formName,
      );
    }

    final oppPath = RegExp(r'crm/opportunities/(\d+)', caseSensitive: false)
        .firstMatch(form);
    if (oppPath != null) {
      return NotifRouteDecision(
        target: MobileNotifTarget.opportunityDetail,
        relatedId: int.tryParse(oppPath.group(1)!),
        rawFormName: formName,
      );
    }

    // Pipeline / tasks
    if (_match(formLower, [
      BlazorFormNames.frmSalesPipeline,
      BlazorFormNames.crmPipeline,
      'pipeline',
    ])) {
      return NotifRouteDecision(
        target: MobileNotifTarget.pipeline,
        rawFormName: formName,
      );
    }

    if (_match(formLower, [
      BlazorFormNames.frmDailyTasks,
      BlazorFormNames.crmTasks,
      'tasks',
      'followups',
      'follow-ups',
    ])) {
      // Open unified follow-ups hub (Leads + CRM)
      return NotifRouteDecision(
        target: MobileNotifTarget.tasks,
        relatedId: id,
        rawFormName: formName,
      );
    }

    // Expenses
    if (_match(formLower, [
      BlazorFormNames.frmExpenses,
      BlazorFormNames.frmExpensesList,
    ])) {
      final isList = formLower.contains('list');
      return NotifRouteDecision(
        target: isList
            ? MobileNotifTarget.expensesList
            : MobileNotifTarget.expensesAdd,
        relatedId: id,
        rawFormName: formName,
      );
    }

    // Products / pricing
    if (_match(formLower, [
      BlazorFormNames.frmProducts,
      BlazorFormNames.frmProductPricing,
      BlazorFormNames.frmProductList,
      'products/form',
    ])) {
      return NotifRouteDecision(
        target: id != null
            ? MobileNotifTarget.productDetail
            : MobileNotifTarget.products,
        relatedId: id,
        rawFormName: formName,
      );
    }

    if (_match(formLower, [BlazorFormNames.frmPriceRequests])) {
      return NotifRouteDecision(
        target: MobileNotifTarget.priceRequests,
        rawFormName: formName,
      );
    }

    if (_match(formLower, [BlazorFormNames.frmPricingMargins])) {
      return NotifRouteDecision(
        target: MobileNotifTarget.pricingMargins,
        rawFormName: formName,
      );
    }

    // Complaints
    if (_match(formLower, [BlazorFormNames.frmComplaintsMain, 'complaints'])) {
      return NotifRouteDecision(
        target: id != null
            ? MobileNotifTarget.complaintDetail
            : MobileNotifTarget.complaintsList,
        relatedId: id,
        rawFormName: formName,
      );
    }

    // Delivery
    if (_match(formLower, [
      BlazorFormNames.frmInvoiceDelivery,
      'frm_DeliveryTracking',
      'sales-delivery-status',
      'delivery',
    ])) {
      return NotifRouteDecision(
        target: id != null
            ? MobileNotifTarget.deliveryDetail
            : MobileNotifTarget.delivery,
        relatedId: id,
        rawFormName: formName,
      );
    }

    // Purchase receipts
    if (_match(formLower, [
      BlazorFormNames.purchaseReceiptStatus,
      BlazorFormNames.frmPurchaseReceiptStatus,
    ])) {
      return NotifRouteDecision(
        target: MobileNotifTarget.purchaseReceipts,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // Additional charges and customer advances
    if (_match(formLower, [
      BlazorFormNames.additionalCharges,
      BlazorFormNames.frmInspectionCharge,
    ])) {
      return NotifRouteDecision(
        target: MobileNotifTarget.additionalCharges,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // طلبات إذن الإجازة: نموذج الويب والفلاتر واحد
    if (_match(formLower, [
      BlazorFormNames.frmDailyExemptions,
      'dailyexemptions',
      'exemptions',
      'my-exemptions',
    ])) {
      return NotifRouteDecision(
        target: MobileNotifTarget.exemptions,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // Attendance
    if (_match(formLower, [
      BlazorFormNames.frmEmpAttendance,
      BlazorFormNames.frmAttendance,
      BlazorFormNames.aliasAttendance,
      'attendance',
    ])) {
      return NotifRouteDecision(
        target: MobileNotifTarget.attendance,
        rawFormName: formName,
      );
    }

    // Client card
    if (_match(formLower, [BlazorFormNames.frmClientCard, 'clients'])) {
      return NotifRouteDecision(
        target: id != null
            ? MobileNotifTarget.clientCard
            : MobileNotifTarget.clients,
        relatedId: id,
        rawFormName: formName,
      );
    }

    // Cashbox
    if (_match(formLower, [BlazorFormNames.frmCashBoxDashboard])) {
      return NotifRouteDecision(
        target: MobileNotifTarget.cashboxDashboard,
        rawFormName: formName,
      );
    }
    if (_match(formLower, [BlazorFormNames.frmCashBoxManual])) {
      return NotifRouteDecision(
        target: MobileNotifTarget.cashboxManual,
        rawFormName: formName,
      );
    }
    if (_match(formLower, [BlazorFormNames.frmCashBoxTransaction])) {
      return NotifRouteDecision(
        target: MobileNotifTarget.cashboxTransactions,
        rawFormName: formName,
      );
    }

    // «الأذونات والطلبات» القديمة محذوفة من الفرونت بقرار أحمد:
    // إشعاراتها (النموذج أو جدول ShortPermissions) تفتح القائمة
    // الموحدة «الأذونات والإجازات» دون تمييز طلب، لأن رقم الطلب
    // القديم ليس رقم طلب في DailyExemptions. بيانات الباك كما هي.
    if (_match(formLower, [
          BlazorFormNames.frmPermissionsList,
          'frm_MyPermissions',
          'shortpermissions',
        ]) ||
        table == 'shortpermissions') {
      return NotifRouteDecision(
        target: MobileNotifTarget.exemptions,
        rawFormName: formName,
      );
    }

    if (_match(formLower, [BlazorFormNames.frmMySchedule])) {
      return NotifRouteDecision(
        target: MobileNotifTarget.mySchedule,
        rawFormName: formName,
      );
    }

    // Invoices (جديدة من بلازور)
    if (_match(formLower, [
      BlazorFormNames.salesInvoices,
      BlazorFormNames.frmPartiesInvoices,
      BlazorFormNames.frmSupplierInvoices,
      'invoices',
      'sales/invoices',
    ])) {
      return NotifRouteDecision(
        target: id != null
            ? MobileNotifTarget.invoiceDetail
            : MobileNotifTarget.invoices,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // Job order (أمر شغل فاتورة) — يفتح الفاتورة المرتبطة
    final jobOrderPath =
        RegExp(r'sales/invoices/\d+/job-order', caseSensitive: false)
            .firstMatch(form);
    if (jobOrderPath != null) {
      return NotifRouteDecision(
        target: id != null
            ? MobileNotifTarget.invoiceDetail
            : MobileNotifTarget.invoices,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // General tasks (المهام العامة — جديدة من بلازور)
    if (_match(formLower,
        [BlazorFormNames.crmGeneralTasks, 'general-tasks', 'general_tasks'])) {
      return NotifRouteDecision(
        target: MobileNotifTarget.generalTasks,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // Closure requests (طلبات إغلاق الفرص — جديدة من بلازور)
    if (_match(formLower, [
      BlazorFormNames.crmClosureRequests,
      'closure-requests',
      'closureapproval',
      'closure-approval',
      'opportunityclosure'
    ])) {
      // لو Table هو طلبات الإغلاق → افتح شاشة طلبات الإغلاق للمدير
      if (table == 'opportunityclosureapprovalrequests' ||
          formLower.contains('closure-requests')) {
        return NotifRouteDecision(
          target: MobileNotifTarget.closureRequests,
          relatedId: id,
          relatedTable: relatedTable,
          rawFormName: formName,
        );
      }
      return NotifRouteDecision(
        target: MobileNotifTarget.opportunityDetail,
        relatedId: id,
        relatedTable: 'SalesOpportunities',
        rawFormName: formName,
      );
    }

    // Lost Recovery (استرداد الفرص الخاسرة — جديد من بلازور 98a5746)
    if (_match(formLower, [
      BlazorFormNames.crmLostRecovery,
      BlazorFormNames.frmLostRecovery,
      'lost-recovery',
      'lostrecovery',
      'recovery'
    ])) {
      if (formLower.contains('report')) {
        return NotifRouteDecision(
          target: MobileNotifTarget.lostRecoveryReport,
          relatedId: id,
          relatedTable: relatedTable,
          rawFormName: formName,
        );
      }
      if (id != null &&
          id > 0 &&
          (table == 'salesopportunities' ||
              formLower.contains('opportunities'))) {
        return NotifRouteDecision(
          target: MobileNotifTarget.opportunityDetail,
          relatedId: id,
          relatedTable: 'SalesOpportunities',
          rawFormName: formName,
        );
      }
      return NotifRouteDecision(
        target: MobileNotifTarget.lostRecovery,
        relatedId: id,
        relatedTable: relatedTable,
        rawFormName: formName,
      );
    }

    // Inventory / Stock
    if (_match(formLower, [
      BlazorFormNames.inventoryTransactions,
      BlazorFormNames.frmStockTransactions,
      'stocktransactions',
      'stock-transactions'
    ])) {
      return NotifRouteDecision(
          target: MobileNotifTarget.stockTransactions,
          relatedId: id,
          relatedTable: relatedTable,
          rawFormName: formName);
    }
    if (_match(formLower, [
      BlazorFormNames.inventoryWarehouses,
      BlazorFormNames.frmWarehouses,
      'warehouses'
    ])) {
      return NotifRouteDecision(
          target: MobileNotifTarget.warehouses,
          relatedId: id,
          relatedTable: relatedTable,
          rawFormName: formName);
    }
    if (_match(formLower, [
      BlazorFormNames.inventoryStockTransfer,
      BlazorFormNames.frmStockTransfer,
      'inventory/transfer',
      'stock-transfer'
    ])) {
      return NotifRouteDecision(
          target: MobileNotifTarget.stockTransfer,
          relatedId: id,
          relatedTable: relatedTable,
          rawFormName: formName);
    }

    // Default
    return NotifRouteDecision(
      target: MobileNotifTarget.notifications,
      relatedId: id,
      relatedTable: relatedTable,
      rawFormName: formName,
    );
  }

  static bool _match(String formLower, List<String> keys) {
    for (final k in keys) {
      final kk = k.toLowerCase();
      if (formLower == kk || formLower.contains(kk)) return true;
    }
    return false;
  }

  static int? _toInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    return int.tryParse(v.toString());
  }
}
