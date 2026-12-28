import 'package:flutter/material.dart';

import 'app_colors.dart';

class Permission {
  final int permissionId;
  final String permissionName;
  final String formName;
  final String category;
  final bool canView;
  final bool canAdd;
  final bool canEdit;
  final bool canDelete;

  Permission({
    required this.permissionId,
    required this.permissionName,
    required this.formName,
    required this.category,
    required this.canView,
    required this.canAdd,
    required this.canEdit,
    required this.canDelete,
  });

  factory Permission.fromJson(String formName, Map<String, dynamic> json) {
    return Permission(
      permissionId: json['permissionId'] ?? 0,
      permissionName: json['permissionName'] ?? '',
      formName: formName,
      category: json['category'] ?? '',
      canView: json['canView'] == true || json['canView'] == 1,
      canAdd: json['canAdd'] == true || json['canAdd'] == 1,
      canEdit: json['canEdit'] == true || json['canEdit'] == 1,
      canDelete: json['canDelete'] == true || json['canDelete'] == 1,
    );
  }
}

class PermissionService {
  static final PermissionService _instance = PermissionService._internal();
  factory PermissionService() => _instance;
  PermissionService._internal();

  // بيانات المستخدم
  int? userId;
  String? username;
  String? fullName;
  String? email;
  int? employeeId;
  String? role;

  // الصلاحيات + Claims كاملة من الـAPI
  final Map<String, Permission> _permissions = {};
  final Set<String> _claims = {};

  // ✅ تهيئة الصلاحيات بعد تسجيل الدخول
  void initialize({
    required Map<String, dynamic> user,
    required Map<String, dynamic> permissions,
    List<dynamic> claims = const [],
  }) {
    // حفظ بيانات المستخدم
    userId = user['UserID'];
    username = user['Username'];
    fullName = user['FullName'];
    email = user['Email'];
    employeeId = user['employeeID'];
    role = user['Role'];

    // حفظ الصلاحيات
    _permissions.clear();
    permissions.forEach((formName, permData) {
      _permissions[formName] = Permission.fromJson(
        formName,
        permData as Map<String, dynamic>,
      );
    });
    _claims
      ..clear()
      ..addAll(claims.map((e) => e.toString()));

    // توافق مع API أقدم: نولّد Claims القياسية من الأربع صلاحيات.
    _permissions.forEach((formName, permission) {
      if (permission.canView) _claims.add('$formName:View');
      if (permission.canAdd) _claims.add('$formName:Add');
      if (permission.canEdit) _claims.add('$formName:Edit');
      if (permission.canDelete) _claims.add('$formName:Delete');
    });

    print(
      '✅ تم تحميل ${_permissions.length} صلاحية و${_claims.length} claim للمستخدم $username',
    );
  }

  // ✅ مسح البيانات عند تسجيل الخروج
  void clear() {
    userId = null;
    username = null;
    fullName = null;
    email = null;
    employeeId = null;
    role = null;
    _permissions.clear();
    _claims.clear();
    print('🚪 تم مسح بيانات المستخدم والصلاحيات');
  }

  // =====================
  // دوال التحقق من الدور (Role)
  // =====================

  String get _roleNorm =>
      (role ?? '').toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
  bool _isRole(String value) =>
      _roleNorm == value.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');

  bool get isAdmin => _isRole('Admin');
  bool get isSalesManager => _isRole('SalesManager');
  bool get isGeneralManager =>
      _isRole('GeneralManager') || _isRole('GM') || _isRole('General');

  // Leads لا يوجد بها طلب موافقة رفض؛ أي مستخدم مصادق يرفض مباشرة.
  bool get canRejectLeadDirectly => userId != null;

  bool get isSales => _isRole('Sales');
  // مدير الحسابات بصيغتيه: بلازور نفسه وحّد «AccountsManager» مع
  // «AccountManager» في صفحات الرواتب والورديات (12-H16)، فالصيغة
  // الثانية هي الدور نفسه لا دور آخر.
  bool get isAccountManager =>
      _isRole('AccountManager') || _isRole('AccountsManager');
  bool get isAccount => _isRole('Account') || _isRole('Accountant');

  /// صيغة مدير الحسابات الحرفية وحدها — بوابات الاعتماد في الويب
  /// لا تقبل AccountsManager، فلا تستخدم isAccountManager هناك.
  bool get isAccountManagerExact => _isRole('AccountManager');

  /// دور Account حرفيًا — بوابة استيراد البصمة لا تقبل Accountant.
  bool get isAccountExact => _isRole('Account');
  bool get isWarehouse => _isRole('Warehouse');
  bool get isCashier => _isRole('Cashier');
  bool get isSocial => _isRole('Social');
  bool get isSocialManager => _isRole('SocialManager');
  bool get isViewer => _isRole('Viewer');
  bool get isSocialView => _isRole('SocialView');
  bool get isHrManager => _isRole('HrManager') || _isRole('HRManager');
  bool get isProductionManager => _isRole('ProductionManager');
  // عمليات الموارد البشرية: في الجزاءات مشاهد فقط (يرى الكل بلا
  // اعتماد/رفض/تعديل) — مرآة بوابة الخادم isReadOnlyViewer.
  bool get isHrOperation => _isRole('HrOperation');
  bool get isDeliveryOfficer => _isRole('DeliveryOfficer');
  bool get isFactoryManager => _isRole('FactoryManager');
  bool get isProductionOfficer => _isRole('ProductionOfficer');
  bool get isMaterialStorekeeper => _isRole('MaterialStorekeeper');
  bool get isDesignEngineer => _isRole('DesignEngineer');
  bool get isExecutionEngineer => _isRole('ExecutionEngineer');
  bool get isPlanningManager => _isRole('PlanningManager');
  bool get isUserRole => _isRole('User');

  // هل هو خدمة عملاء؟
  bool get isCustomerService =>
      _isRole('CustomerService') || _isRole('CS') || _isRole('خدمة العملاء');

  // هل هو مختص B2B؟
  bool get isB2B => _isRole('B2B');

  // هل يشوف بيانات HR كلها؟ (Admin + HR Manager)
  bool get canSeeAllHR => isAdmin || isHrManager || isGeneralManager;

  // هل يشوف بيانات السوشيال ميديا؟ (Admin + SocialManager)
  bool get canSeeAllSocial => isAdmin || isSocialManager || isGeneralManager;

  // هل هو من الإدارة العليا؟ (يقدر يرفض ليد مباشرة + يشوف كل حاجة)
  bool get isExecutive =>
      isAdmin || isGeneralManager || isSalesManager || isAccountManager;

  // هل يشوف كل البيانات؟ (مش بتاعته بس)
  bool get canSeeAllData =>
      isAdmin ||
      isGeneralManager ||
      isSalesManager ||
      isAccountManager ||
      isHrManager;

  // هل يشوف بيانات المبيعات كلها؟
  bool get canSeeAllSales => isAdmin || isSalesManager;

  // هل يشوف بيانات الحسابات كلها؟
  bool get canSeeAllAccounts => isAdmin || isAccountManager;

  // =====================
  // دوال التحقق من الصلاحيات
  // =====================

  // ✅ هل يمكنه رؤية الشاشة؟
  bool canView(String formName) {
    final perm = _permissions[formName];
    return perm?.canView ?? false;
  }

  // ✅ هل يمكنه الإضافة؟
  bool canAdd(String formName) {
    final perm = _permissions[formName];
    return perm?.canAdd ?? false;
  }

  // ✅ هل يمكنه التعديل؟
  bool canEdit(String formName) {
    final perm = _permissions[formName];
    return perm?.canEdit ?? false;
  }

  // ✅ هل يمكنه الحذف؟
  bool canDelete(String formName) {
    final perm = _permissions[formName];
    return perm?.canDelete ?? false;
  }

  bool hasClaim(String claim) => _claims.contains(claim);
  bool hasAnyClaim(Iterable<String> claims) => claims.any(_claims.contains);
  Set<String> get claims => Set.unmodifiable(_claims);

  // ═══════════════════════════════════════════════════════════
  // وحدة L — بوابات مرآة API misc وبلازور
  // ═══════════════════════════════════════════════════════════

  /// إدارة B2B: Admin/GeneralManager/AccountManager أو B2B:View.
  bool get canManageB2b =>
      isAdmin ||
      isGeneralManager ||
      isAccountManager ||
      hasClaim('B2B:View') ||
      canView('B2B');

  /// سجل التدقيق: Admin/AccountManager أو frm_AuditViewer:View.
  bool get canViewAudit =>
      isAdmin ||
      isAccountManager ||
      hasClaim('frm_AuditViewer:View') ||
      canView(FormNames.auditViewer);

  /// تصدير التدقيق: Admin أو frm_AuditViewer:Export.
  bool get canExportAudit => isAdmin || hasClaim('frm_AuditViewer:Export');

  /// لوحة التسويق بأدوار MarketingDashboard في بلازور.
  bool get canViewMarketing =>
      isAdmin ||
      isGeneralManager ||
      isSalesManager ||
      isAccountManager ||
      isSocialManager ||
      isSocialView;

  /// متغيرات المنتج: Admin/factory أو frm_Products:Edit.
  bool get canManageProductVariables =>
      isAdmin ||
      isFactory ||
      hasClaim('frm_Products:Edit') ||
      canEdit(FormNames.productsAdd);

  /// الفروع للمدير فقط كما Admin/Branches.
  bool get canManageBranches => isAdmin;

  /// بيانات الشركة: بوابة الأدوار القائمة أو frm_CompanyInfo.
  bool get canViewCompanyInfo =>
      isAdmin ||
      isAccountManager ||
      isAccount ||
      hasClaim('frm_CompanyInfo:View') ||
      canView(FormNames.companyInfo);

  bool get canEditCompanyInfo =>
      isAdmin ||
      hasAnyClaim(const ['frm_CompanyInfo:Edit', 'frm_CompanyInfo:Add']) ||
      canEdit(FormNames.companyInfo) ||
      canAdd(FormNames.companyInfo);

  /// سلف العملاء كما CustomerAdvances.
  bool get canAddAdvance =>
      isAdmin || hasClaim('frmInvoices:Add') || canAdd('frmInvoices');

  bool get canDeleteAdvance =>
      isAdmin || hasClaim('frmInvoices:Delete') || canDelete('frmInvoices');

  /// أنواع الشكاوى وتصديرها كما ComplaintPermissions.
  bool get canManageComplaintTypes =>
      isAdmin || isSalesManager || isGeneralManager;

  bool get canExportComplaints => canManageComplaintTypes || isAccountManager;

  /// إنشاء التكليفات العامة: الأدوار الثلاثة أو مطالبة الإضافة.
  bool get canCreateGeneralTasks =>
      isAdmin ||
      isGeneralManager ||
      isAccountManager ||
      hasAnyClaim(const ['frm_GeneralTasks:Add', 'frm_GeneralTasks:Create']) ||
      canAdd(FormNames.generalTasks);

  /// إدارة كل التكليفات العامة للأدوار الثلاثة فقط.
  bool get canManageAllGeneralTasks =>
      isAdmin || isGeneralManager || isAccountManager;

  // ═══════════════════════════════════════════════════════════
  // Policies مطابقة لمراجع الصلاحيات في Blazor 913cc57
  // ═══════════════════════════════════════════════════════════

  bool get canViewSalesInvoices => isAdmin || canView('frm_PartiesInvoices');
  bool get canViewPurchaseInvoices =>
      isAdmin ||
      isAccountManager ||
      isAccount ||
      isFactory ||
      isProductionManager ||
      isFactoryManager ||
      canView('frm_SupplierInvoices');
  bool get canViewFactoryPurchases => canViewPurchaseInvoices;
  bool get canCreateFactoryPurchase =>
      isAdmin || isFactory || canView(FormNames.supplierInvoices);
  bool get canFullEditInvoices => isAdmin || isAccountManager;

  /// إضافة دفعة لاحقة لفاتورة: frm_SalesInvoiveNew:Edit أو أدمن
  bool get canAddInvoicePayment =>
      isAdmin ||
      hasClaim('frm_SalesInvoiveNew:Edit') ||
      canEdit('frm_SalesInvoiveNew');

  /// طباعة/مشاركة PDF الفاتورة ببوابة العرض
  bool get canPrintInvoice =>
      isAdmin ||
      canViewSalesInvoices ||
      canViewPurchaseInvoices ||
      hasClaim('frm_PartiesInvoices:View') ||
      hasClaim('frm_SupplierInvoices:View');
  bool get canApproveInvoiceEdit => isAdmin || isAccountManager;
  bool get canViewInvoiceProfit => isAdmin || isAccountManager;
  bool get canViewInvoiceHistory => isAdmin || isAccountManager;
  bool get canRestoreInvoiceSnapshot => isAdmin || isAccountManager;
  bool get canSeeProtectedAccountManagerInvoices =>
      isAdmin || isAccountManager || isAccount;

  bool get canViewLostRecovery =>
      isAdmin ||
      isGeneralManager ||
      isSalesManager ||
      isCustomerService ||
      canView('frm_LostRecovery');
  bool get canReviveLostOpportunity =>
      isAdmin ||
      isGeneralManager ||
      isSalesManager ||
      isCustomerService ||
      hasClaim('frm_LostRecovery:Revive');
  bool get canLogLostRecoveryContact =>
      isAdmin ||
      isGeneralManager ||
      isSalesManager ||
      isCustomerService ||
      hasClaim('frm_LostRecovery:LogContact');

  // ComplaintPermissions.CanEscalate: Admin + AM + GM فقط.
  bool get canEscalateComplaint =>
      isAdmin || isAccountManager || isGeneralManager;

  bool get canViewCustomerCare =>
      isCustomerService ||
      isAdmin ||
      isAccountManager ||
      isSalesManager ||
      isGeneralManager ||
      isAccount ||
      canView(FormNames.customerCare);
  bool get canLogCustomerCare => canViewCustomerCare;
  bool get canViewAllCustomerCare =>
      isAdmin ||
      isAccountManager ||
      isSalesManager ||
      isGeneralManager ||
      isAccount;
  bool get canExportCustomerCare =>
      isAdmin ||
      isAccountManager ||
      isSalesManager ||
      isGeneralManager ||
      hasClaim('frm_CustomerCare:Export');

  // ═══ بوابات وحدات الرواتب/السلف/خارج الراتب — مرآة صفحات بلازور ═══

  /// سجل المرتبات — بوابة PayrollList.razor حرفيًا: الأدمن ومدير
  /// الموارد ومدير الحسابات (بصيغتيه) والمحاسب، أو مطالبة عرض
  /// الرواتب بأي من اسميها. (كان الدرج يحجبها عن «المحاسب» كليًا
  /// لأنه ليس في عائلة مدير الحسابات — وهو دور مستقل في بلازور.)
  bool get canViewPayrollModule =>
      isAdmin ||
      isHrManager ||
      isAccountManager ||
      isAccount ||
      hasClaim('frm_Payroll:View') ||
      hasClaim('frmPayrollProcessor:View');

  /// معالجة/حفظ الرواتب — CanProcessPayroll في الويب حرفيًا.
  bool get canProcessPayroll =>
      isAdmin ||
      isHrManager ||
      isAccountManager ||
      hasClaim('frm_Payroll:Edit');

  /// اعتماد/رفض الرواتب — Admin وAccountManager فقط، بلا محاسب
  /// ولا مدير موارد ولا AccountsManager بصيغتها الأخرى.
  bool get canApprovePayroll => isAdmin || isAccountManagerExact;

  /// صرف الرواتب — الاعتماد مضافًا إليه المحاسب بصيغتي دوره.
  bool get canPayPayroll => canApprovePayroll || isAccount;

  /// استيراد/معالجة البصمة — بوابة BiometricImportPage حرفيًا:
  /// Admin/HrManager/HRManager/AccountManager/Account أو المطالبة.
  bool get canImportBiometric =>
      isAdmin ||
      isHrManager ||
      isAccountManagerExact ||
      isAccountExact ||
      hasClaim('frm_ImportBiometric:View');

  /// التقارير الشهرية للحضور والرواتب — عائلة مديري الحضور أو
  /// مطالبة عرض الحضور/تقرير الرواتب، وعرض الرواتب نفسه.
  bool get canViewMonthlyHrReports =>
      canViewPayrollModule ||
      isSalesManager ||
      hasClaim('frm_Attendance:View') ||
      hasClaim('frmPayrollReport:View');

  /// دفعات خارج الراتب — بوابة OffPayrollPaymentsPage.razor: نفس
  /// عائلة الرواتب، ومطالباتها frm_PayrollPayment:View / frm_Payroll:View
  /// (ويقبل الـAPI أيضًا frmPayrollProcessor:View في canEnter).
  bool get canEnterOffPayrollModule =>
      isAdmin ||
      isHrManager ||
      isAccountManager ||
      isAccount ||
      hasClaim('frm_PayrollPayment:View') ||
      hasClaim('frm_Payroll:View') ||
      hasClaim('frmPayrollProcessor:View');

  /// السلف — بوابة LoansPage.razor هي المطالبة وحدها:
  /// frmEmployeeLoans:View (الاسم الحقيقي في جدول الصلاحيات؛ اسم
  /// FormNames.loansPage ‏«frm_LoansPage» اسم مسار داخل التطبيق فقط
  /// ولا توجد به صلاحية في القاعدة أصلًا).
  bool get canViewLoansModule =>
      canView('frmEmployeeLoans') || hasClaim('frmEmployeeLoans:View');

  /// لوحة الموارد البشرية — مطالبتها المخصصة في بلازور بلا اسم
  /// FormNames المطابق: frm_HR_Dashboard:View.
  bool get canViewHrDashboard =>
      canView('frm_HR_Dashboard') || hasClaim('frm_HR_Dashboard:View');

  // ═══ العمولات — بوابة الخادم نفسها حرفيًا ═══
  // الخادم يفرض frm_Commissions:View للعرض و:Add للإنشاء و:Edit
  // للاعتماد و:Delete للحذف، وAdmin بديلًا (لا مطالبة اعتماد
  // مستقلة في بلازور). التطبيق مرآة لها بلا أي توسيع بالأدوار:
  // مدير الحسابات/الموارد/العام لا يرون ولا يكتبون إلا بمطالبة.

  /// فتح شاشة العمولات: الأدمن أو مطالبة العرض.
  bool get canViewCommissions =>
      isAdmin ||
      canView(FormNames.commissions) ||
      hasClaim('frm_Commissions:View');

  /// إنشاء تكليف عمولة: الأدمن أو مطالبة الإضافة.
  bool get canAddCommissions =>
      isAdmin ||
      canAdd(FormNames.commissions) ||
      hasClaim('frm_Commissions:Add');

  /// اعتماد عمولة أو شهر كامل: الأدمن أو مطالبة التعديل.
  bool get canApproveCommissions =>
      isAdmin ||
      canEdit(FormNames.commissions) ||
      hasClaim('frm_Commissions:Edit');

  /// حذف تكليف قيد الاعتماد: الأدمن أو مطالبة الحذف.
  bool get canDeleteCommissions =>
      isAdmin ||
      canDelete(FormNames.commissions) ||
      hasClaim('frm_Commissions:Delete');

  // ═══ الراتب الأساسي — قرار المالك 2026-12-20 ═══
  /// الأدمن أو حامل frm_EmployeeBasicSalary:View الممنوحة للشخص
  /// بعينه فقط (بلازور CanViewEmployeeBasicSalary) — لا دور آخر
  /// يعوّضها. الخادم يفرّغ الراتب ويُبقي القائم عند الحفظ بلا
  /// صلاحية، والتطبيق يخفي الحقل والسجل لمن لا يملكها.
  bool get canViewEmployeeBasicSalary =>
      isAdmin ||
      canView(FormNames.employeeBasicSalary) ||
      hasClaim('frm_EmployeeBasicSalary:View');

  // ═══ الاستثناءات اليومية — مرآة ExemptionsPage + MyExemptions ═══

  /// أدوار إدارة الاستثناءات (IsExemptionManagerRole في بلازور):
  /// تعتمد وترفض، ومنشئوها تُولد طلباتهم معتمدة.
  bool get isExemptionManagerRole =>
      isAdmin || isGeneralManager || isAccountManager || isHrManager;

  /// فتح شاشة الاستثناءات: مديروها أو حامل مطالبة العرض أو أي موظف
  /// مرتبط (يرى طلباته هو فقط بنطاق الخادم — صفحة «استثناءاتي»).
  bool get canViewExemptions =>
      isExemptionManagerRole ||
      canView(FormNames.dailyExemptions) ||
      employeeId != null;

  /// إنشاء لموظف آخر — بوابة إضافة الصفحة: أدمن/مدير حسابات/مدير
  /// موارد أو مطالبة الإضافة (المدير العام ليس فيها في بلازور).
  bool get canAddExemptions =>
      isAdmin ||
      isAccountManager ||
      isHrManager ||
      canAdd(FormNames.dailyExemptions);

  /// أزرار الاعتماد/الرفض — بوابة الصفحة: أدوار الإدارة أو مطالبة
  /// التعديل، والخادم يفرض أدوار الإدارة فعليًا عند التنفيذ.
  bool get canApproveExemptions =>
      isExemptionManagerRole || canEdit(FormNames.dailyExemptions);

  /// الحذف — بوابة الصفحة الحرفية: أدمن/مدير موارد أو مطالبة الحذف.
  bool get canDeleteExemptions =>
      isAdmin || isHrManager || canDelete(FormNames.dailyExemptions);

  // ═══ سجلات البصمة الخام + الحضور اليدوي — بوابات الـAPI نفسها ═══

  /// عرض سجلات البصمة الخام: أدمن أو مدير مبيعات أو مدير حسابات أو
  /// محاسب أو مدير موارد بشرية، أو مطالبة عرض الحضور.
  bool get canViewRawLogs =>
      isAdmin ||
      isSalesManager ||
      isAccountManager ||
      isAccount ||
      isHrManager ||
      hasClaim('${FormNames.attendance}:View');

  /// كتابة الحضور اليدوي اليومي (إنشاء/تعديل/حذف): أدمن أو مدير
  /// حسابات أو محاسب أو مدير موارد بشرية، أو مطالبة تعديل الحضور.
  bool get canManualWriteAttendance =>
      isAdmin ||
      isAccountManager ||
      isAccount ||
      isHrManager ||
      hasClaim('${FormNames.attendance}:Edit');

  // الجزاءات: العرض لمن له مطالبة على الشاشة الجديدة أو توقيع مباشر،
  // أو أحد أدوار إدارة الموارد البشرية/الحسابات المعتادة — حتى تظهر
  // الشاشة للمديرين قبل زرع المطالبات في قاعدة الصلاحيات، والخادم
  // يحدّد نطاق البيانات ويفرض البوابة الحقيقية في كل الأحوال.
  // ويفتحها أيضًا أي حساب مرتبط بموظف (يرى جزاءاته هو) — مرآة
  // CanAccessPage في بلازور التي تشمل EmployeeId != null.
  bool get canViewPenalties =>
      canView(FormNames.employeePenalties) ||
      hasClaim('frm_EmployeePenalties:View') ||
      hasClaim('frm_EmployeePenalties:DirectSign') ||
      hasClaim('frm_EmployeePenalties:Add') ||
      isAdmin ||
      isGeneralManager ||
      isAccountManager ||
      isHrManager ||
      isHrOperation ||
      isProductionManager ||
      employeeId != null;

  /// مشاهد الجزاءات فقط بحكم الدور (HrOperation): الشاشة تعرض له
  /// كل الجزاءات وتخفي أزرار الاعتماد/الرفض/الإلغاء/الإنشاء،
  /// والخادم يفرض المنع نفسه على كل مسار كتابة.
  bool get isPenaltiesReadOnly => isHrOperation;

  // إنشاء جزاء: مطالبة الإضافة (تُولّد تلقائيًا من صلاحية Add عند
  // توفرها) أو أحد الأدوار الأربعة المصادق عليها للإنشاء في التصميم.
  bool get canCreatePenalties =>
      !isPenaltiesReadOnly &&
      (canAdd(FormNames.employeePenalties) ||
          hasClaim('frm_EmployeePenalties:Add') ||
          isAdmin ||
          isGeneralManager ||
          isAccountManager ||
          isProductionManager);

  bool get canViewExecutiveCockpit =>
      isAdmin || canView(FormNames.executiveCockpit);
  bool get canExportExecutiveCockpit => canViewExecutiveCockpit;

  bool get canViewDelivery =>
      isAdmin ||
      isAccountManager ||
      isAccount ||
      isSales ||
      isUserRole ||
      canView('frmInvoiceDeliveryStatus');
  bool get canSeeDeliveryAmounts =>
      isAdmin || isAccountManager || isAccount || isSales;
  bool get canEditDeliveryFull =>
      isAdmin ||
      isAccountManager ||
      isSales ||
      canEdit('frmInvoiceDeliveryStatus');
  bool get canConfirmDelivery =>
      isAdmin ||
      isSales ||
      isUserRole ||
      hasClaim('frmInvoiceDeliveryStatus:Deliver');
  bool get canOverrideDeliveryRemaining => isAdmin || isAccountManager;

  bool get canViewPurchaseReceipts =>
      isAdmin ||
      isGeneralManager ||
      isAccountManager ||
      isSales ||
      isUserRole ||
      isFactory ||
      isProductionManager ||
      isFactoryManager ||
      canView(FormNames.purchaseReceiptStatus) ||
      canView(FormNames.supplierInvoices);
  bool get canSeePurchaseReceiptAmounts =>
      isAdmin ||
      isAccountManager ||
      isFactory ||
      isProductionManager ||
      isFactoryManager ||
      canView(FormNames.supplierInvoices);
  bool get canConfirmPurchaseReceipt =>
      canViewPurchaseReceipts &&
      (isAdmin ||
          isGeneralManager ||
          isFactory ||
          isProductionManager ||
          isFactoryManager ||
          canEdit(FormNames.purchaseReceiptStatus));

  bool get canViewAdditionalCharges =>
      isAdmin ||
      isAccountManager ||
      isAccount ||
      canView(FormNames.inspectionCharge);
  bool get canCreateAdditionalCharges =>
      isAdmin ||
      isAccountManager ||
      isAccount ||
      canAdd(FormNames.inspectionCharge) ||
      canAdd('frmInvoices');
  bool get canEditAdditionalCharges =>
      isAdmin ||
      isAccountManager ||
      isAccount ||
      canEdit(FormNames.inspectionCharge);
  bool get canDeleteAdditionalCharges =>
      isAdmin ||
      isAccountManager ||
      canDelete(FormNames.inspectionCharge) ||
      canDelete('frmInvoices');

  // =====================
  // صلاحيات خاصة بالأسعار (للمنتجات)
  // =====================
  // =====================
  // صلاحيات خاصة بالأسعار (للمنتجات) - بالـ Role
  // =====================

  // هل هو مصنع؟
  bool get isFactory => _isRole('factory');

  /// Admin + AccountManager + Account (المحاسب): يشوفوا (تكلفة + بيع
  /// + نسبة ربح) + يعدلوا بيع ونسبة — بلازور ProductForm
  /// (CanPriceAndCost) حرفيًا؛ المحاسب كان ساقطًا هنا خلافًا لبلازور.
  bool get canSeeFullProductPricing {
    return isAdmin || isAccountManager || isAccount;
  }

  /// Factory: يشوف ويعدل التكلفة فقط
  bool get canSeeCostOnlyProductPricing {
    return isFactory;
  }

  /// سعر بيع المنتج — قائمة سماح صريحة (قرار المالك 2026-12-20،
  /// بلازور CanViewProductSalePrice): Admin وSales وSalesManager
  /// وGeneralManager والمحاسب (Account) وAccountManager فقط.
  /// لا أحد غيرهم — المصنع خصوصًا لا يراه أبدًا.
  bool get canViewProductSalePrice {
    return isAdmin ||
        isSales ||
        isSalesManager ||
        _isRole('GeneralManager') ||
        isAccount ||
        _isRole('AccountManager');
  }

  /// Sales + SalesManager + GeneralManager: يشوفوا سعر البيع فقط
  /// (بلا تكلفة) — كان «كل من ليس كاملًا ولا مصنعًا» فيصل البيع
  /// لأي دور آخر.
  bool get canSeeSaleOnlyProductPricing {
    return isSales || isSalesManager || _isRole('GeneralManager');
  }

  /// هل يقدر يعدل سعر البيع مباشرة؟ (Admin + AccountManager)
  bool get canEditSalePrice {
    return isAdmin || isAccountManager;
  }

  /// هل يقدر يعدل التكلفة؟ — بلازور CanEditCost:
  /// Admin + AccountManager + Account + Factory
  bool get canEditCostPrice {
    return isAdmin || isAccountManager || isAccount || isFactory;
  }

  /// هل يقدر يعدل نسب الربح؟ (Admin + AccountManager)
  bool get canEditPricingMargins {
    return isAdmin || isAccountManager;
  }

  /// هل يقدر يطلب تعديل سعر؟ (Sales فقط)
  bool get canRequestPriceChange {
    return isSales;
  }

  /// مراجعة طلبات تعديل الأسعار: Admin + AccountManager + SalesManager.
  bool get canReviewPriceRequests {
    return isAdmin || isAccountManager || isSalesManager;
  }

  // ═══ بدائل المصنع — بلازور ProductForm.razor:3961-3974 ═══
  /// عرض البدائل لأدوار ShowCost: Admin + AccountManager + Account + Factory
  bool get canSeeFactoryAlternatives {
    return isAdmin || isAccountManager || isAccount || isFactory;
  }

  /// إدارة البدائل (إضافة/تعديل/حذف) دائمًا حتى بعد التسعير:
  /// Factory + Admin + Account + AccountManager، ومدير المصنع خارجها
  bool get canManageFactoryAlternatives {
    return isFactory || isAdmin || isAccount || isAccountManager;
  }

  /// اعتماد/رفض البدائل: Admin + AccountManager + SalesManager
  bool get canApproveFactoryAlternatives {
    return isAdmin || isAccountManager || isSalesManager;
  }

  bool get canViewPriceList => isAdmin || canView(FormNames.priceList);

  /// أسعار بيع قائمة الأسعار بنفس قائمة السماح الستة (كانت «غير
  /// المصنع») — والخادم يرسل القدرة نفسها في capabilities.
  bool get canSeePriceListSalePrices => canViewProductSalePrice;
  bool get canSeePriceListCosts => isAdmin || isAccountManager || isAccount;
  bool get canEditPriceListSalePrice => isAdmin || isAccountManager;
  bool get canEditPriceListCost => isAdmin || isAccountManager || isAccount;
  bool get canViewPriceListHistory => isAdmin || isAccountManager;
  bool get canExportPriceList => isAdmin || isAccountManager;

  bool get isQuotationCostOnlyViewer => isProductionManager || isFactory;
  bool get canViewQuotations =>
      isAdmin || isQuotationCostOnlyViewer || canView(FormNames.quotationsList);
  bool get canAddQuotation =>
      !isQuotationCostOnlyViewer &&
      (isAdmin || canAdd(FormNames.quotationsList));
  bool get canEditQuotation =>
      !isQuotationCostOnlyViewer &&
      (isAdmin || canEdit(FormNames.quotationsList));
  bool get canDeleteQuotation =>
      !isQuotationCostOnlyViewer &&
      (isAdmin || canDelete(FormNames.quotationsList));
  bool get canViewQuotationCost =>
      isAdmin || isAccountManager || isQuotationCostOnlyViewer;
  bool get canEditQuotationCost => isFactory && !isAdmin;
  bool get canViewQuotationSalePrices => !isQuotationCostOnlyViewer;

  /// التسعير التجاري في عرض السعر: الأدمن ومدير الحسابات فقط —
  /// مرآة بوابة الخادم حرفيًا (AccountManager بصيغتها الدقيقة،
  /// لا AccountsManager)، والنسبة لا تصل لغيرهما من الخادم أصلًا.
  bool get canCommercialPriceQuotation => isAdmin || isAccountManagerExact;

  bool get canViewJobOrders =>
      isAdmin ||
      isSalesManager ||
      isSales ||
      isAccountManager ||
      isHrManager ||
      isProductionManager ||
      isFactoryManager ||
      isFactory ||
      canView(FormNames.jobOrders);
  bool get canSeeJobOrderAmounts => isAdmin || isAccountManager || isAccount;
  bool get canEditJobOrderDueDate =>
      isAdmin ||
      isProductionManager ||
      isFactoryManager ||
      canEdit(FormNames.jobOrders);
  // ═══ الجوب أوردر وتسعير المصنع (مرآة JobSpec في بلازور) ═══
  // العرض لأدوار الملف ومطالبة frm_JobOrders:View؛ التسعير
  // Admin/AccountManager/factory فقط؛ التكلفة Admin/AccountManager/
  // Account/factory (المبيعات لا تراها، والمصنع لا يرى سعر بيع).
  bool get canViewJobSpec =>
      isAdmin ||
      isSalesManager ||
      isSales ||
      isAccountManager ||
      isGeneralManager ||
      isProductionManager ||
      isProductionOfficer ||
      isFactoryManager ||
      isFactory ||
      isDesignEngineer ||
      isExecutionEngineer ||
      canView(FormNames.jobOrders);
  bool get canPriceJobSpec => isAdmin || isAccountManager || isFactory;
  bool get canSeeJobSpecCost =>
      isAdmin || isAccountManager || isAccount || isFactory;
  bool get canOpenJobOrderInvoices =>
      isAdmin ||
      isFactory ||
      isProductionManager ||
      isFactoryManager ||
      canView(FormNames.partiesInvoices) ||
      canView(FormNames.supplierInvoices);

  // ═══ التصنيع — خطط الإنتاج ومتابعة المراحل (مرآة بلازور الحالي) ═══
  // بلازور: صفحة الخطة ومتابعة المراحل بالأدوار، ومدير الموارد
  // البشرية يراهما، ومطالبة frm_ProductionPlans:View الشخصية تفتح
  // الخطط ومتابعة المراحل ولوحة متابعة التصنيع للعرض فقط (إجراءات
  // الخطة وخاماتها تبقى ببواباتها). مهندسا التصميم والتنفيذ مقعداهما
  // فقط (نطاق «خططي»)، وباقي المستخدمين مشاركتهم الشخصية (مسؤول
  // مرحلة أو مدعو اجتماع أو مسؤول جودة) — الخادم يفرض النطاق فعليًا
  // في scope=mine|all، وهذه البوابات للعرض والنطاق الافتراضي فقط.
  // خطط الصيانة تدخل القوائم نفسها موسومة «صيانة» بلا فاتورة أو أمر
  // تنفيذ وهمي، فلا بوابة منفصلة لها هنا.

  /// أدوار الخطة التي ترى كل الخطط (نطاق all).
  bool get canViewAllManufacturingPlans =>
      isAdmin ||
      isProductionManager ||
      isFactoryManager ||
      isProductionOfficer ||
      isFactory ||
      isHrManager ||
      isGeneralManager ||
      canView(FormNames.productionPlans);

  /// فتح مدخل خطط الإنتاج: أصحاب النطاق الكلي، ومهندسا التصميم
  /// والتنفيذ لمقعديهما، وأي مستخدم مسجل لمشاركته الشخصية.
  bool get canViewManufacturingPlans =>
      canViewAllManufacturingPlans ||
      isDesignEngineer ||
      isExecutionEngineer ||
      userId != null;

  /// متابعة المراحل وخطة الأقسام: نفس جمهور الخطط؛ النطاق الكلي
  /// (كل العملاء) لأدوار الخطة وحامل المطالبة، وغيرهم «مراحلي فقط».
  bool get canViewAllStageFollow => canViewAllManufacturingPlans;
  bool get canViewStageFollow => canViewManufacturingPlans;

  /// قرار طلبات تغيير تاريخ المرحلة: مدير الإنتاج والأدمن فقط
  /// (مسؤول الإنتاج نائب المدير في التحضير ولا يقرر التغيير).
  bool get canDecideManufacturingDateChanges => isAdmin || isProductionManager;

  // ═══ خامات المصنع — مرآة MaterialGates في بلازور ═══
  // فواتير شراء الخامات وأسعارها وبنودها للأدمن ومدير الحسابات
  // والمحاسب وصلاحية المصنع فقط؛ المعرض والمبيعات لا شيء.
  // الخادم يفرض البوابات قبل أي استعلام، وهذه للعرض والمداخل.

  bool get canViewMaterialsCatalog =>
      isAdmin ||
      isAccountManager ||
      isAccount ||
      isFactory ||
      isMaterialStorekeeper;
  bool get canManageMaterialsCatalog =>
      isAdmin || isFactory || isMaterialStorekeeper;
  bool get canViewMaterialsDashboard => canViewMaterialsCatalog;
  bool get canViewMaterialsStock => canViewMaterialsCatalog;
  bool get canViewMaterialPurchaseInvoices =>
      isAdmin || isAccountManager || isAccount || isFactory;
  bool get canWriteMaterialPurchaseInvoices => isAdmin || isFactory;
  bool get canReceiveMaterials => isMaterialStorekeeper || isFactory || isAdmin;
  bool get canCreateMaterialPurchaseRequest =>
      isAdmin ||
      isFactory ||
      isMaterialStorekeeper ||
      isProductionManager ||
      isFactoryManager ||
      isProductionOfficer;
  bool get canReviewMaterialPurchaseRequest => isFactory || isAdmin;
  bool get canApproveMaterialPurchaseRequest => isAccountManager || isAdmin;
  bool get canViewAllMaterialPurchaseRequests =>
      isFactory || isAccountManager || isAdmin;
  bool get canViewMaterialPurchaseRequests =>
      canCreateMaterialPurchaseRequest || canViewAllMaterialPurchaseRequests;

  // ═══ Module C — مراجعة الجوب أوردر وورقته وأمر التنفيذ ═══
  // مرآة بلازور عند 301b3e9: الاعتماد للمبيعات بمستوياتها
  // والأدمن، والعرض لطاقم المصنع والإنتاج والمهندسين وحامل
  // frm_JobOrders:View، والورقة لأصحاب frm_JobOrderSheet:View
  // وطاقم الإنتاج والمصنع والمهندسين (وموظف مبيعات العميل نفسه
  // فحص صفي على الخادم). الخادم يفرض كل ذلك فعليًا.
  bool get canApproveExecutionOrder =>
      isAdmin ||
      isSales ||
      isSalesManager ||
      isAccountManager ||
      isGeneralManager;
  bool get canViewExecutionOrders =>
      canApproveExecutionOrder ||
      isFactory ||
      isFactoryManager ||
      isProductionManager ||
      isProductionOfficer ||
      isDesignEngineer ||
      isExecutionEngineer ||
      canView(FormNames.jobOrders);
  bool get canViewJobOrderReview => canViewExecutionOrders;
  // مدير الحسابات يعرض الورقة ويطبعها بقرار المالك (بند
  // بيومى 3) بصيغة دوره الحرفية كما يفرضها الخادم، لا
  // الصيغة الواسعة التي تشمل AccountsManager.
  bool get canViewJobOrderSheet =>
      isAdmin ||
      isAccountManagerExact ||
      isProductionManager ||
      isFactoryManager ||
      isFactory ||
      isProductionOfficer ||
      isDesignEngineer ||
      isExecutionEngineer ||
      isSales ||
      canView(FormNames.jobOrderSheet);

  /// اختيار منتجات ورقة الجوب أوردر وطباعتها بلا ربط إلزامي
  /// بفاتورة (بند بيومى 3): نفس بوابة الورقة — أصحاب صلاحيتها
  /// وطاقم الإنتاج والمصنع ومهندسا التصميم والتنفيذ ومدير
  /// الحسابات والأدمن، وموظف المبيعات محصورًا في عملائه فقط
  /// على الخادم بحثًا واختيارًا وطباعة. هذه لإظهار المدخل فقط.
  bool get canPrintJobOrderSheetSelection => canViewJobOrderSheet;

  /// كشف حساب العملاء والموردين (قرار المالك 2026-12-22،
  /// AppAuthorization.CanViewPartyStatement حرفيًا): الأدمن ومدير
  /// الحسابات والمحاسب بصيغتي دوره (Account/Accountant) فقط.
  /// لا Claim يفتحه، و«AccountsManager» ليست في بوابة بلازور
  /// فلا تُستخدم isAccountManager الواسعة هنا. الحجب الفعلي
  /// خادمي في /api/reports/party-statement قبل أي رصيد، وهذه
  /// البوابة لإظهار المدخل والشاشة فقط.
  bool get canViewPartyStatement =>
      isAdmin || _isRole('AccountManager') || isAccount;

  // ═══ أوامر الصيانة (Module H — مرآة بلازور 301b3e9) ═══
  // صلاحية frmDeliveryMaintenance:View للعرض فقط بذاتها: لا
  // تنشئ ولا تنقل ولا تحسم؛ و:Edit مطالبة الانتقالات/الإنشاء.
  // هذه البوابات لعرض المداخل فقط — الخادم يرسل capabilities
  // وأعلام actions لكل أمر ويحجب المبالغ بحسب الدور.

  /// عرض متابعة الصيانة: إدارة/حسابات/إنتاج/مصنع/تسليمات/
  /// موارد بشرية/مبيعات أو مطالبة العرض الشخصية. HrOperation
  /// متلقّي متابعة الصيانة: عرض فقط ليفتح الأمر من إشعاره،
  /// بلا إنشاء/انتقال/حسم (الخادم يحجب المبالغ والإجراءات).
  bool get canViewMaintenance =>
      isAdmin ||
      isAccountManager ||
      isProductionManager ||
      isFactoryManager ||
      isDeliveryOfficer ||
      isHrManager ||
      isHrOperation ||
      isSales ||
      canView(FormNames.deliveryMaintenance);

  /// إنشاء أمر صيانة من بحث عميل أو شكوى.
  bool get canCreateMaintenanceOrder =>
      isAdmin ||
      isAccountManager ||
      isProductionManager ||
      isFactoryManager ||
      isDeliveryOfficer ||
      isSales ||
      canEdit(FormNames.deliveryMaintenance);

  /// انتقالات الطابور (بدء/جاهزية/تعذّر) وإغلاق الأمر.
  bool get canTransitionMaintenance =>
      isAdmin ||
      isProductionManager ||
      isFactoryManager ||
      canEdit(FormNames.deliveryMaintenance);

  /// خطة مراحل الصيانة: إنشاؤها لمدير الإنتاج ومسؤول الإنتاج
  /// ومدير المصنع والمدير؛ ورؤيتها لأصحاب المتابعة ومسؤولي
  /// مراحلها (الخادم يسمح للمعيّن ولو بلا دور).
  bool get canCreateMaintenancePlan =>
      isAdmin || isProductionManager || isFactoryManager || isProductionOfficer;
  bool get canViewMaintenancePlan =>
      canCreateMaintenancePlan || isFactory || canViewMaintenance;

  // ═══ تقارير CRM والتقويم وملف العميل وسجل التواصلات (Module J)
  // مرآة CrmSecurity في بلازور (301b3e9)؛ الخادم يفرضها فعليًا
  // وهذه البوابات لظهور المداخل فقط.

  /// مدراء الليدز في بلازور.
  bool get isCrmLeadManager =>
      isAdmin ||
      isSalesManager ||
      isGeneralManager ||
      isSocialManager ||
      isAccountManager;

  /// جمهور B2B: مدراؤه ومختصه وحامل صلاحيته.
  bool get canViewB2bCrm =>
      isAdmin ||
      isAccountManager ||
      isGeneralManager ||
      isB2B ||
      hasClaim('frm_B2BCrm:View');

  /// التقارير الاثنا عشر وفهرسها.
  bool get canViewCrmReports =>
      isCrmLeadManager ||
      hasClaim('frmCRM_Dashboard:View') ||
      hasClaim('frmCrmDashboard:View');

  /// سجل التواصلات العام.
  bool get canViewInteractionLog =>
      isCrmLeadManager ||
      hasClaim('frmInteractionsLog:View') ||
      hasClaim('frmNewInteraction:View') ||
      canViewB2bCrm;

  /// ملف العميل الموحد.
  bool get canViewClientFile =>
      isAdmin ||
      hasClaim('frmClientCard:View') ||
      hasClaim('frm_PartiesList:View');

  /// تقويمي: أي مستخدم مسجل، واختيار موظف آخر للمدير خادميًا.
  bool get canViewMyCalendar => userId != null;

  /// مهامي الموحدة: أي مستخدم مسجل يرى مهامه، والنطاق والعزل
  /// (فريق/فرع/كل الفروع) يفرضهما الخادم في scope الرد.
  bool get canViewMyTasks => userId != null;

  /// «ملفي»: خدمة ذاتية — كل حساب مرتبط بموظف يرى ملفه هو فقط،
  /// ولا مدخل لغير المرتبط (نفس بوابة «حضوري»).
  bool get canViewMyProfile => employeeId != null;
  bool get canPickCalendarEmployee => isAdmin || isSalesManager;

  // ═══ مركز تقارير المصنع ومتابعة التصنيع وإدارة المراحل ═══
  // مرآة FactoryReportsService في بلازور: التشغيلي بمطالبة
  // frm_FactoryReports:View أو أدواره، والصيانة ببوابتها،
  // والخامات لأصحاب مخزونها فقط (المبيعات والمعرض لا يرونها)،
  // والربحية للأدمن ومدير الحسابات فقط. الخادم يفرض الحجب
  // فعليًا؛ هذه البوابة لمدخل القائمة فقط.

  /// دخول مركز تقارير المصنع: أيٌّ من بواباته الأربع.
  bool get canViewFactoryReports =>
      // تشغيلي
      canView(FormNames.factoryReports) ||
      isAdmin ||
      // صيغتا بلازور الحرفيتان هنا: الربحية والتكلفة لا تتسعان
      // لاختصارات الأدوار العامة في التطبيق
      _isRole('GeneralManager') ||
      _isRole('AccountManager') ||
      isProductionManager ||
      isFactoryManager ||
      isProductionOfficer ||
      isFactory ||
      isPlanningManager ||
      isSales ||
      isSalesManager ||
      isDeliveryOfficer ||
      // صيانة
      isHrManager ||
      canView(FormNames.deliveryMaintenance) ||
      // خامات (كميات؛ الأسعار لأصحابها على الخادم)
      isAccount ||
      isMaterialStorekeeper;

  /// لوحة متابعة التصنيع: طاقم المصنع أو مطالبة خطط الإنتاج.
  bool get canViewProductionDashboard =>
      isAdmin ||
      isFactory ||
      isFactoryManager ||
      isProductionManager ||
      isProductionOfficer ||
      canView(FormNames.productionPlans);

  /// إدارة المراحل (أسماء ومسؤولون افتراضيون): الأدمن فقط.
  bool get canManageStages => isAdmin;

  /// هل يشوف ملف PDF؟ (الكل ماعدا Account)
  bool get canSeePDF {
    return !isAccount;
  }

  /// هل يقدر يضيف PDF؟ (Sales + Factory + Admin + AccountManager)
  bool get canAddPDF {
    return isSales || isFactory || isAdmin || isAccountManager;
  }

  // ✅ جلب صلاحية معينة
  Permission? getPermission(String formName) {
    return _permissions[formName];
  }

  // ✅ جلب كل الصلاحيات
  Map<String, Permission> get allPermissions => _permissions;

  // ✅ هل عنده أي صلاحية على الشاشة؟
  bool hasAnyPermission(String formName) {
    final perm = _permissions[formName];
    if (perm == null) return false;
    return perm.canView || perm.canAdd || perm.canEdit || perm.canDelete;
  }

  // ✅ طباعة الصلاحيات (للتجربة)
  void printPermissions() {
    print('📋 صلاحيات المستخدم $username:');
    _permissions.forEach((formName, perm) {
      print(
        '  $formName: View=${perm.canView}, Add=${perm.canAdd}, Edit=${perm.canEdit}, Delete=${perm.canDelete}',
      );
    });
  }

  // =====================
  // صلاحيات الشكاوى
  // =====================

  // عرض قائمة الشكاوى
  bool get canViewComplaints => canView(FormNames.complaintsMain);

  // إضافة شكوى جديدة (نفس الشاشة)
  bool get canAddComplaint => canAdd(FormNames.complaintsMain);

  // التصعيد معرف مركزيًا في Policy أعلاه.
}

// =====================
// أسماء الشاشات (Constants)
// =====================
class FormNames {
  // ═══════════════════════════════════════
  // 1. البيانات الأساسية
  // ═══════════════════════════════════════
  static const String companyInfo = 'frm_CompanyInfo';
  static const String productGroups = 'frm_ProductGroups';
  static const String productsList = 'frm_ProductList';
  static const String partiesList = 'frm_PartiesList';
  static const String employeesList = 'frm_Employeeslist';
  static const String expenseTree = 'frmExpenseTree';
  static const String partiesAdd = 'frm_Parties';
  static const String productsAdd = 'frm_Products';
  static const String pricingMargins = 'frm_PricingMargins';
  static const String priceRequests = 'frm_PriceRequests';
  static const String priceHistory = 'frm_PriceHistory';
  static const String priceList = 'frm_PriceList';

  // ═══════════════════════════════════════
  // 2. المخازن
  // ═══════════════════════════════════════
  static const String stockLevels = 'frm_StockLevels';
  static const String transactionProductGroup = 'frm_TransactionProductGroup';
  static const String bestSellingItems = 'frm_Bestsellingitems';

  // ═══════════════════════════════════════
  // 3. الحسابات
  // ═══════════════════════════════════════
  static const String quotationsList = 'frmQuotationsList';
  static const String jobOrders = 'frm_JobOrders';
  static const String partiesInvoices = 'frm_PartiesInvoices';
  static const String supplierInvoices = 'frm_SupplierInvoices';
  static const String expensesAdd = 'frm_Expenses';
  static const String expensesList = 'frm_ExpensesList';
  static const String expensesGroup = 'frm_ExpensesGroup';
  static const String paymentsInvoicesNew = 'frm_PaymentsInvoicesNew';
  static const String customerDocs = 'frmCustomerDocs';

  // ═══════════════════════════════════════
  // 4. الموارد البشرية
  // ═══════════════════════════════════════
  static const String employeesAdd = 'frm_Employees';
  static const String payroll = 'frm_Payroll';
  static const String commissions = 'frm_Commissions';
  static const String employeeBasicSalary = 'frm_EmployeeBasicSalary';
  static const String importBiometric = 'frm_ImportBiometric';
  static const String payrollProcessor = 'frmPayrollProcessor';
  static const String employeeShifts = 'frm_EmpolyeeShifts';
  static const String dailyExemptions = 'frmDailyExemptions';
  static const String attendance = 'frm_Attendance';
  static const String allShifts = 'frm_AllShifts';
  static const String shiftsManagement = 'frm_ShiftsManagement';
  static const String empAttendance = 'frm_empAttendance';
  static const String rpt_empAttendance = 'rpt_empAttendance';
  /// اسم قديم لشاشة «الأذونات والطلبات» المحذوفة: يبقى للتوافق
  /// فقط، ومساره في الدرج موحّد على «الأذونات والإجازات».
  static const String myPermissions = 'frm_MyPermissions';
  static const String myschedule = 'frm_MySchedule';
  static const String payrollList = 'frm_PayrollList';
  static const String payslip = 'frm_Payslip';
  static const String loansPage = 'frm_LoansPage';
  static const String employeePenalties = 'frm_EmployeePenalties';
  static const String hrDashboard = 'frm_HRDashboard';
  static const String offPayroll = 'frm_OffPayroll';
  static const String offPayrollPayment = 'frm_PayrollPayment';

  // ═══════════════════════════════════════
  // 5. الخزينة
  // ═══════════════════════════════════════
  static const String payments = 'frm_Payments';
  static const String payrollPayment = 'frm_PayrollPayment';
  static const String personalAccounts = 'frmPersonalAccounts';
  static const String cashBoxManual = 'frm_CashBoxManual';
  static const String inspectionCharge = 'frmInspectionCharge';
  static const String cashBoxTransaction = 'frm_CashBoxTransaction';
  static const String cashBoxDashboard = 'frmCashBoxDashboard';
  static const String cashBoxSummary = 'frmCashBoxSummary';
  static const String cashBoxReview = 'frmCashBoxReview';

  // ═══════════════════════════════════════
  // 6. التقارير
  // ═══════════════════════════════════════
  static const String dashboard = 'DashBoard';
  static const String executiveCockpit = 'frm_ExecutiveCockpit';
  static const String financialReports = 'frm_FinancialReports';
  static const String filterIncomeStatement = 'frmFilterIncomeStatment';
  static const String cashFlowNew = 'frm_CashFlowNew';
  static const String expensesDashboard = 'frmExpensesDashboard';
  static const String dashboardSales = 'frmDashboard';
  static const String comparePeriods = 'frmComparePeriods';
  static const String expensesFilter = 'frmExpensesFilter';
  static const String payrollReport = 'frmPayrollReport';
  // مداخل Module K — مفاتيح توجيه داخل التطبيق، وبواباتها في
  // PermissionService مرآة للويب (لا صلاحيات جديدة مخترعة).
  static const String biometricProcessing = 'frm_ImportBiometric/processing';
  static const String payrollProcessing = 'frmPayrollProcessor/branch';
  static const String monthlyHrReports = 'frmPayrollReport/monthly';
  static const String myAttendance = 'frm_empAttendance/my';
  /// «ملفي»: ملف الموظف الشخصي لنفسه فقط — مفتاح توجيه داخل
  /// التطبيق بلا صلاحية شاشة في بلازور، وبوابته ربط الحساب بموظف
  /// (نفس بوابة «حضوري»)، والنطاق والعزل يفرضهما الخادم من التوكن.
  static const String myProfile = 'hr/my-profile';
  /// مسار قديم موحّد على قائمة الأذونات والإجازات الواحدة.
  static const String myExemptions = 'frmDailyExemptions/my';
  static const String dashboardMain = 'DashBoard';
  static const String dashboardCRM = 'frmCRM_Dashboard';
  static const String reportCustomerBalance = 'rpt_BalanseCustomer';
  static const String reportExpenses = 'rptExpensesReport';

  // ═══════════════════════════════════════
  // 7. إدارة علاقات العملاء (CRM)
  // ═══════════════════════════════════════
  static const String newInteraction = 'frmNewInteraction';
  static const String dailyTasks = 'frmDailyTasks';
  static const String crmTasksLegacy = 'frmCrmTasksLegacy';
  static const String salesPipeline = 'frmSalesPipeline';
  static const String newQuotation = 'frmNewQuotation';
  static const String interactionsLog = 'frmInteractionsLog';
  static const String clientCard = 'frmClientCard';
  // تقارير CRM الاثنا عشر بوابتها صلاحية لوحة CRM نفسها في بلازور؛
  // مفتاح المدخل مشتق منها لتمييزه في القائمة فقط.
  static const String crmReports = 'frmCRM_Dashboard/reports';
  // تقويمي بلا صلاحية شاشة في بلازور (أي مسجل يرى جدوله)؛
  // المفتاح لتمييز المدخل وبوابته في الدرج تسأل عن تسجيل الدخول.
  static const String myCalendar = 'crm/my-calendar';
  // مهامي الموحدة بلا صلاحية شاشة مستقلة؛ المفتاح لتمييز المدخل
  // وبوابته تسأل عن تسجيل الدخول، والنطاق من الخادم.
  static const String myTasks = 'crm/my-tasks';
  static const String managerSales = 'frmManamgerSales';
  static const String closureApprovalRequests = 'frm_ClosureApprovalRequests';
  static const String lostRecovery = 'frm_LostRecovery';
  static const String lostRecoveryReport = 'frm_LostRecoveryReport';
  static const String generalTasks = 'frm_GeneralTasks';
  static const String stockTransactions = 'frm_StockTransactions';
  static const String stockEntry = 'frm_StockEntry';
  static const String stockTransfer = 'frm_StockTransfer';
  static const String warehouses = 'frm_Warehouses';
  // مركز تقارير المصنع: مطالبة عرض شخصية في بلازور تفتح
  // التقارير التشغيلية فقط؛ الربحية والتكلفة والجزاءات وأسعار
  // الخامات تبقى لأصحابها على الخادم وفي التصدير.
  static const String factoryReports = 'frm_FactoryReports';
  // مفتاحا مدخل مشتقان للتمييز في القائمة فقط: لوحة التصنيع
  // ببوابة خطط الإنتاج، وإدارة المراحل للأدمن وحده.
  static const String productionDashboard =
      'frm_ProductionPlans/production-dashboard';
  static const String stageManagement = 'admin/stage-management';
  static const String stockCount = 'frm_StockCount';
  static const String stockValue = 'frm_StockValue';
  static const String complaintsMain = 'frm_Complaints_Main';
  static const String customerCare = 'frm_CustomerCare';
  static const String customerCareHistory = 'frm_CustomerCare_History';
  static const String crmDashboard = 'frmCRM_Dashboard';
  static const String invoiceDeliveryStatus = 'frmInvoiceDeliveryStatus';
  static const String deliveryMaintenance = 'frmDeliveryMaintenance';

  // التصنيع: مطالبة العرض الشخصية الواحدة في بلازور تفتح الخطط
  // ومتابعة المراحل معًا؛ مفتاح متابعة المراحل مشتق منها لتمييز
  // مدخل القائمة فقط، والبوابة تسأل عن المطالبة الأصلية.
  static const String productionPlans = 'frm_ProductionPlans';
  // Module C: مفتاح أوامر التنفيذ مشتق لتمييز مدخل القائمة فقط
  // (صفحة بلازور بالأدوار بلا مطالبة)، والورقة بمطالبتها الحقيقية.
  static const String executionOrders = 'frm_JobOrders/execution';
  // مركز مراجعة أوامر التشغيل (بند بيومى 6): مفتاح مدخل قائمة
  // مشتق، وبوابته صلاحية مراجعة الجوب أوردر الحالية نفسها
  // (canViewJobOrderReview) كما يفرضها الخادم.
  static const String jobOrderReviewCenter = 'frm_JobOrders/review-center';
  static const String jobOrderSheet = 'frm_JobOrderSheet';
  // مفتاح مدخل طباعة الورقة مشتق لتمييز القائمة فقط، والبوابة
  // بالأدوار (مدير الحسابات والأدمن) لا بمطالبة قابلة للمنح.
  static const String jobOrderSheetPrint = 'frm_JobOrderSheet/print';
  static const String jobSpec = 'customers/job-spec';
  static const String stageFollow = 'frm_ProductionPlans/stage-follow';

  // خامات المصنع: مفاتيح مداخل القائمة بمسارات بلازور نفسها،
  // والبوابة بالأدوار كما في قائمة بلازور الجانبية.
  static const String materialsDashboard = 'factory/materials-dashboard';
  static const String materialsCatalog = 'factory/materials';
  static const String materialsRequests = 'factory/material-purchase-requests';
  static const String materialsInvoices = 'factory/material-purchases';
  static const String materialsReceipts = 'factory/material-receipts';
  static const String materialsStock = 'factory/material-stock';
  static const String purchaseReceiptStatus = 'frm_PurchaseReceiptStatus';
  static const String additionalCharges = inspectionCharge;
  static const String editOpportunity = 'frmEditOpportunity';

  // ═══════════════════════════════════════
  // 8. الإدارة والصلاحيات
  // ═══════════════════════════════════════
  static const String addUser = 'frm_AddUser';
  static const String allUsers = 'frm_AllUsers';
  static const String addPermission = 'frm_AddPermission';
  static const String managePermissions = 'frmManagePermissions';
  static const String broadcastNotification = 'frm_BroadcastNotification';
  static const String auditViewer = 'frm_AuditViewer';

  // وحدة L — مفاتيح مسار داخلية لشاشات التطابق المتنوعة؛
  // البوابات الفعلية في PermissionService والدرج، لا مطالبات
  // مخترعة بهذه الأسماء.
  static const String b2bAdmin = 'admin/b2b';
  static const String marketingDashboard = 'reports/marketing-dashboard';
  static const String productVariables = 'admin/product-variables';
  static const String branches = 'admin/branches';
  static const String permissionsCatalog = 'admin/permissions-catalog';
  static const String clientAdvances = 'sales/client-advances';

  // ═══════════════════════════════════════
  // 9. User Profile (في الإعدادات)
  // ═══════════════════════════════════════
  static const String notificationsAll = 'frm_NotificationsAll';
  static const String changePassword = 'frm_ChangePassword';

  // ═══════════════════════════════════════
  // 10. إعدادات CRM
  // ═══════════════════════════════════════
  static const String adCampaigns = 'frmAdCampain';
  static const String leadsCrm = 'frm_LeadsCRM';

  /// My Leads entry (Blazor /crm/leads/my) — uses same permission as leads list
  static const String myLeads = 'frm_MyLeads';
  static const String contactSources = 'frmContactSourses';
  //static const String adCampaigns = 'frmAdCampain';
  //static const String contactSources = 'frmContactSourses';
  static const String salesStages = 'frmSalesStages';
  static const String interestCategories = 'frmInterestCategories';
  static const String contactStatuses = 'frmContactStatus';
  static const String taskTypes = 'frmTaskTypes';
  static const String lostReasons = 'frmLostReasons';
}

// ═══════════════════════════════════════
// 10. إعدادات CRM
// ═══════════════════════════════════════

//static const String adCampaigns = 'frmAdCampain';
//static const String contactSources = 'frmContactSourses';
// ✅ لما تضيف الباقي في القاعدة ضيفهم هنا:
// static const String salesStages = 'frmSalesStages';
// static const String interestCategories = 'frmInterestCategories';
// static const String contactStatuses = 'frmContactStatus';
// static const String taskTypes = 'frmTaskTypes';
// static const String lostReasons = 'frmLostReasons';

// =====================
// هيكل القائمة (Menu Structure) - لازم يكون برا FormNames
// =====================

class MenuItem {
  final String title;
  final IconData icon;
  final Color color;
  final List<SubMenuItem> children;

  MenuItem({
    required this.title,
    required this.icon,
    required this.color,
    required this.children,
  });
}

class SubMenuItem {
  final String title;
  final String formName;
  final IconData icon;

  /// هل هذا العنوان مجرد عنوان تجميع داخل القسم (غير قابل للنقر)؟
  final bool isHeader;

  SubMenuItem(this.title, this.formName, this.icon, {this.isHeader = false});

  /// عنوان تجميع يوضح بداية مجموعة فرعية داخل القسم.
  SubMenuItem.header(this.title)
    : formName = '',
      icon = Icons.chevron_right_rounded,
      isHeader = true;
}

class MenuStructure {
  static List<MenuItem> getItems() {
    return [
      // ═══════════════════════════════════════
      // 1. البيانات الأساسية
      // ═══════════════════════════════════════
      MenuItem(
        title: 'البيانات الأساسية',
        icon: Icons.domain,
        color: AppColors.navy,
        children: [
          SubMenuItem(
            'بيانات الشركة',
            FormNames.companyInfo,
            Icons.business_rounded,
          ),
          SubMenuItem('الفروع', FormNames.branches, Icons.store_rounded),
          //SubMenuItem('مجموعة المنتجات', FormNames.productGroups, Icons.category),
        ],
      ),

      // ═══════════════════════════════════════
      // 2. المخازن
      // ═══════════════════════════════════════
      MenuItem(
        title: 'المخازن',
        icon: Icons.warehouse,
        color: AppColors.goldDark,
        children: [
          SubMenuItem(
            'المنتجات',
            FormNames.productsList,
            Icons.inventory_2_rounded,
          ),
          SubMenuItem(
            'أرصدة المخزون',
            FormNames.stockLevels,
            Icons.inventory_rounded,
          ),
          SubMenuItem(
            'إضافة رصيد',
            FormNames.stockEntry,
            Icons.add_box_rounded,
          ),
          SubMenuItem(
            'حركة المخزون',
            FormNames.stockTransactions,
            Icons.history_rounded,
          ),
          SubMenuItem(
            'تحويل مخزني',
            FormNames.stockTransfer,
            Icons.swap_horiz_rounded,
          ),
          SubMenuItem(
            'جرد فعلي',
            FormNames.stockCount,
            Icons.fact_check_rounded,
          ),
          SubMenuItem(
            'قيمة المخزون',
            FormNames.stockValue,
            Icons.attach_money_rounded,
          ),
          SubMenuItem(
            'إدارة المخازن',
            FormNames.warehouses,
            Icons.warehouse_rounded,
          ),
          SubMenuItem(
            'حركة المخازن',
            FormNames.transactionProductGroup,
            Icons.swap_horiz,
          ),
          SubMenuItem(
            'الأصناف الأكثر مبيعاً',
            FormNames.bestSellingItems,
            Icons.star_rounded,
          ),
          SubMenuItem(
            'متغيرات المنتج',
            FormNames.productVariables,
            Icons.tune_rounded,
          ),
        ],
      ),
      // جديد المبيعات
      MenuItem(
        title: 'المبيعات',
        icon: Icons.sell,
        color: AppColors.gold,
        children: [
          // ── الأسعار والعروض ──
          SubMenuItem.header('الأسعار والعروض'),
          SubMenuItem('المنتجات', FormNames.productsList, Icons.inventory_2),
          SubMenuItem('قائمة الأسعار', FormNames.priceList, Icons.sell_rounded),
          // مدخل «طلبات تعديل الأسعار» محذوف من كل المداخل المرئية
          // بقرار المالك (2026-12-02) — الشاشة نفسها باقية لمن يملك
          // صلاحيتها وتُفتح من تنقّل الإشعارات.
          SubMenuItem('نسب الربح', FormNames.pricingMargins, Icons.percent),
          SubMenuItem(
            'عروض الأسعار',
            FormNames.quotationsList,
            Icons.request_quote,
          ),
          // ── الفواتير والتحصيل ──
          SubMenuItem.header('الفواتير والتحصيل'),
          SubMenuItem(
            'فواتير العملاء',
            FormNames.partiesInvoices,
            Icons.receipt,
          ),
          SubMenuItem(
            'فواتير المصنع',
            FormNames.supplierInvoices,
            Icons.receipt_long,
          ),
          SubMenuItem(
            'متابعة التسليم',
            FormNames.invoiceDeliveryStatus,
            Icons.local_shipping,
          ),
          SubMenuItem(
            'صيانة التسليمات',
            FormNames.deliveryMaintenance,
            Icons.build_rounded,
          ),
          SubMenuItem(
            'استلامات الشراء',
            FormNames.purchaseReceiptStatus,
            Icons.inventory_rounded,
          ),
          SubMenuItem(
            'الرسوم والدفعات المقدمة',
            FormNames.additionalCharges,
            Icons.account_balance_wallet_rounded,
          ),
          SubMenuItem(
            'سلف العملاء',
            FormNames.clientAdvances,
            Icons.savings_rounded,
          ),
          SubMenuItem(
            'إدارة B2B',
            FormNames.b2bAdmin,
            Icons.business_center_rounded,
          ),
          SubMenuItem('مدفوعات الفواتير', FormNames.payments, Icons.payment),
          // ── العملاء والإنتاج ──
          SubMenuItem.header('العملاء والإنتاج'),
          SubMenuItem('العملاء', FormNames.partiesList, Icons.people),
          SubMenuItem(
            'أوامر التشغيل',
            FormNames.jobOrders,
            Icons.factory_rounded,
          ),
          SubMenuItem(
            'طباعة مستندات العميل',
            FormNames.customerDocs,
            Icons.print,
          ),
          SubMenuItem(
            'أوامر التنفيذ',
            FormNames.executionOrders,
            Icons.assignment_rounded,
          ),
          SubMenuItem(
            'مركز مراجعة أوامر التشغيل',
            FormNames.jobOrderReviewCenter,
            Icons.rate_review_rounded,
          ),
          SubMenuItem(
            'طباعة الجوب أوردر',
            FormNames.jobOrderSheetPrint,
            Icons.print_rounded,
          ),
        ],
      ),
      // ═══════════════════════════════════════
      // المصنع — كما في قائمة بلازور الجانبية: متابعة التصنيع
      // وخطة الإنتاج ومتابعة المراحل ومركز تقارير المصنع وإدارة
      // المراحل (خطط الصيانة داخل القوائم نفسها موسومة «صيانة»).
      // ═══════════════════════════════════════
      MenuItem(
        title: 'المصنع',
        icon: Icons.precision_manufacturing_rounded,
        color: AppColors.navy,
        children: [
          SubMenuItem(
            'متابعة التصنيع',
            FormNames.productionDashboard,
            Icons.dashboard_rounded,
          ),
          SubMenuItem(
            'خطة الإنتاج',
            FormNames.productionPlans,
            Icons.account_tree_rounded,
          ),
          SubMenuItem(
            'متابعة المراحل',
            FormNames.stageFollow,
            Icons.assignment_turned_in_rounded,
          ),
          SubMenuItem(
            'الجوب أوردر',
            FormNames.jobSpec,
            Icons.assignment_rounded,
          ),
          SubMenuItem(
            'مركز تقارير المصنع',
            FormNames.factoryReports,
            Icons.bar_chart_rounded,
          ),
          SubMenuItem(
            'إدارة المراحل',
            FormNames.stageManagement,
            Icons.tune_rounded,
          ),
        ],
      ),
      // ═══════════════════════════════════════
      // خامات المصنع — كما في قائمة بلازور الجانبية وببواباتها:
      // اللوحة والكتالوج والأرصدة لجمهور الكتالوج، والطلبات
      // لأصحاب إنشائها ومراجعتها واعتمادها، والفواتير لأصحاب
      // رؤيتها فقط، والاستلام لأمين المخزن والمصنع والأدمن.
      // ═══════════════════════════════════════
      MenuItem(
        title: 'خامات المصنع',
        icon: Icons.warehouse_rounded,
        color: AppColors.navy,
        children: [
          SubMenuItem(
            'لوحة خامات المصنع',
            FormNames.materialsDashboard,
            Icons.dashboard_rounded,
          ),
          SubMenuItem(
            'كتالوج الخامات',
            FormNames.materialsCatalog,
            Icons.category_rounded,
          ),
          SubMenuItem(
            'طلبات شراء الخامات',
            FormNames.materialsRequests,
            Icons.assignment_rounded,
          ),
          SubMenuItem(
            'فواتير شراء الخامات',
            FormNames.materialsInvoices,
            Icons.receipt_long_rounded,
          ),
          SubMenuItem(
            'استلام شراء الخامات',
            FormNames.materialsReceipts,
            Icons.move_to_inbox_rounded,
          ),
          SubMenuItem(
            'أرصدة الخامات وحركاتها',
            FormNames.materialsStock,
            Icons.inventory_2_rounded,
          ),
        ],
      ),
      // ══════════════════════════════════════════════════════════════════════
      // قائمة الأسعار (مستقلة للوصول السريع من المبيعات)
      // ══════════════════════════════════════════════════════════════════════
      MenuItem(
        title: 'قائمة الأسعار',
        icon: Icons.sell_rounded,
        color: AppColors.gold,
        children: [
          SubMenuItem('قائمة الأسعار', FormNames.priceList, Icons.sell_rounded),
        ],
      ),
      // ══════════════════════════════════════════════════════════════════════
      // 3. المالية (الخزينة + المصروفات + الحسابات)
      // ══════════════════════════════════════════════════════════════════════
      MenuItem(
        title: 'المالية',
        icon: Icons.account_balance_wallet,
        color: AppColors.navy,
        children: [
          // ── الخزينة ──
          SubMenuItem(
            'مؤشرات الخزينة',
            FormNames.cashBoxDashboard,
            Icons.analytics,
          ),
          SubMenuItem(
            'حركات الخزينة',
            FormNames.cashBoxTransaction,
            Icons.history,
          ),
          SubMenuItem('سند قبض / صرف', FormNames.cashBoxManual, Icons.receipt),
          SubMenuItem(
            'ملخص الخزينة',
            FormNames.cashBoxSummary,
            Icons.summarize_rounded,
          ),
          SubMenuItem(
            'مراجعة الخزينة',
            FormNames.cashBoxReview,
            Icons.assignment_turned_in_rounded,
          ),
          // ── المصروفات ──
          SubMenuItem(
            'كافة المصروفات',
            FormNames.expensesList,
            Icons.money_off,
          ),
          SubMenuItem('إضافة مصروف', FormNames.expensesAdd, Icons.add_card),
          SubMenuItem(
            'مجموعات المصروفات',
            FormNames.expenseTree,
            Icons.account_tree,
          ),
          // ── الحسابات الشخصية ──
          SubMenuItem(
            'الحسابات الشخصية',
            FormNames.personalAccounts,
            Icons.people_alt,
          ),
          SubMenuItem('سداد الرواتب', FormNames.payrollPayment, Icons.money),
          SubMenuItem(
            'رسوم المعاينة',
            FormNames.inspectionCharge,
            Icons.fact_check,
          ),
        ],
      ),

      // ═══════════════════════════════════════
      // 4. الموارد البشرية
      // ═══════════════════════════════════════
      MenuItem(
        title: 'الموارد البشرية',
        icon: Icons.people_alt,
        color: AppColors.navyLight,
        children: [
          SubMenuItem('ملفي', FormNames.myProfile, Icons.badge_rounded),
          SubMenuItem('الموظفين', FormNames.employeesList, Icons.badge),
          SubMenuItem(
            ' بصمه الموظف',
            FormNames.empAttendance,
            Icons.fingerprint,
          ),
          SubMenuItem(
            'جدول مواعيدي',
            FormNames.myschedule,
            Icons.calendar_month_rounded,
          ),
          SubMenuItem(
            'سجل المرتبات',
            FormNames.payrollList,
            Icons.payments_rounded,
          ),
          SubMenuItem(
            'معالجة الرواتب فرعًا فرعًا',
            FormNames.payrollProcessing,
            Icons.account_tree_rounded,
          ),
          SubMenuItem(
            'قسيمة الراتب',
            FormNames.payslip,
            Icons.receipt_long_rounded,
          ),
          SubMenuItem(
            'السلف والأقساط',
            FormNames.loansPage,
            Icons.account_balance_wallet_rounded,
          ),
          SubMenuItem(
            'الجزاءات',
            FormNames.employeePenalties,
            Icons.gavel_rounded,
          ),
          SubMenuItem(
            'لوحة HR',
            FormNames.hrDashboard,
            Icons.dashboard_customize_rounded,
          ),
          SubMenuItem(
            'دفعات خارج الراتب',
            FormNames.offPayroll,
            Icons.card_giftcard_rounded,
          ),
          SubMenuItem('العمولات', FormNames.commissions, Icons.percent_rounded),
          SubMenuItem(
            'إدارة الشيفتات',
            FormNames.shiftsManagement,
            Icons.schedule_rounded,
          ),
          SubMenuItem(
            'متابعه الحضور والانصراف',
            FormNames.rpt_empAttendance,
            Icons.fingerprint,
          ),
          SubMenuItem(
            'الأذونات والإجازات',
            FormNames.dailyExemptions,
            Icons.event_busy,
          ),
          SubMenuItem(
            'معالجة البصمة',
            FormNames.biometricProcessing,
            Icons.fingerprint_rounded,
          ),
          SubMenuItem(
            'التقارير الشهرية',
            FormNames.monthlyHrReports,
            Icons.summarize_rounded,
          ),
          SubMenuItem(
            'حضوري',
            FormNames.myAttendance,
            Icons.fact_check_rounded,
          ),
        ],
      ),

      // ═══════════════════════════════════════
      // 5. التقارير
      // ═══════════════════════════════════════
      MenuItem(
        title: 'التقارير',
        icon: Icons.analytics,
        color: AppColors.goldDark,
        children: [
          SubMenuItem(
            'لوحة القيادة التنفيذية',
            FormNames.executiveCockpit,
            Icons.workspace_premium_rounded,
          ),
          SubMenuItem(
            'التقارير المالية',
            FormNames.financialReports,
            Icons.account_balance_rounded,
          ),
          // كشف الحساب: مفتاح القائمة هو تقرير رصيد العميل القائم
          // في الكتالوج، لكن البوابة بالأدوار وحدها كما في بلازور
          // (canViewPartyStatement) — المطالبة نفسها لا تفتحه.
          SubMenuItem(
            'كشف حساب العملاء والموردين',
            FormNames.reportCustomerBalance,
            Icons.account_balance_wallet_rounded,
          ),
          SubMenuItem(
            'لوحة التسويق',
            FormNames.marketingDashboard,
            Icons.campaign_rounded,
          ),
          SubMenuItem('لوحة المعلومات', FormNames.dashboard, Icons.dashboard),
          SubMenuItem(
            'قائمة الدخل',
            FormNames.filterIncomeStatement,
            Icons.bar_chart,
          ),
          SubMenuItem(
            'التدفقات النقدية',
            FormNames.cashFlowNew,
            Icons.water_drop,
          ),
          SubMenuItem(
            'مؤشر المصروفات',
            FormNames.expensesDashboard,
            Icons.pie_chart,
          ),
          SubMenuItem(
            'مؤشر المبيعات',
            FormNames.dashboardSales,
            Icons.show_chart,
          ),
          SubMenuItem(
            'مقارنة المبيعات',
            FormNames.comparePeriods,
            Icons.compare_arrows,
          ),
          SubMenuItem(
            'تقرير المصروفات',
            FormNames.expensesFilter,
            Icons.filter_list,
          ),
          SubMenuItem(
            'استعلام الرواتب',
            FormNames.payrollReport,
            Icons.summarize,
          ),
        ],
      ),

      // ═══════════════════════════════════════
      // 7. إدارة علاقات العملاء (CRM)
      // ═══════════════════════════════════════
      MenuItem(
        title: 'إدارة العملاء (CRM)',
        icon: Icons.handshake,
        color: AppColors.navy,
        children: [
          SubMenuItem('مهامي', FormNames.myTasks, Icons.task_alt_rounded),
          SubMenuItem(
            'المتابعات (ليدز + CRM)',
            FormNames.dailyTasks,
            Icons.event_available,
          ),
          SubMenuItem('مهام CRM', FormNames.crmTasksLegacy, Icons.task_alt),
          SubMenuItem(
            'متابعة الفرص',
            FormNames.managerSales,
            Icons.trending_up,
          ),
          SubMenuItem(
            'مراحل البيع',
            FormNames.salesPipeline,
            Icons.filter_list,
          ),
          //SubMenuItem('إنشاء عرض سعر', FormNames.newQuotation, Icons.request_quote),
          SubMenuItem(
            'تقارير CRM',
            FormNames.crmReports,
            Icons.assessment_rounded,
          ),
          SubMenuItem(
            'تقويمي',
            FormNames.myCalendar,
            Icons.calendar_month_rounded,
          ),
          SubMenuItem(
            'سجل التواصلات',
            FormNames.interactionsLog,
            Icons.history,
          ),
          SubMenuItem(
            'ملف العميل الموحد',
            FormNames.clientCard,
            Icons.contact_page,
          ),
          SubMenuItem(
            'الشكاوى',
            FormNames.complaintsMain,
            Icons.report_problem,
          ),
          SubMenuItem(
            'خدمة العملاء',
            FormNames.customerCare,
            Icons.support_agent_rounded,
          ),
          SubMenuItem(
            'سجل خدمة العملاء',
            FormNames.customerCareHistory,
            Icons.history_rounded,
          ),
          SubMenuItem(
            'لوحة CRM',
            FormNames.crmDashboard,
            Icons.dashboard_customize,
          ),
          SubMenuItem('My Leads', FormNames.myLeads, Icons.assignment_ind),
          SubMenuItem(
            'طلبات موافقة إغلاق الفرص',
            FormNames.closureApprovalRequests,
            Icons.admin_panel_settings_rounded,
          ),
          SubMenuItem(
            'استرداد الفرص الخاسرة',
            FormNames.lostRecovery,
            Icons.restart_alt_rounded,
          ),
          SubMenuItem(
            'تقرير الاسترداد',
            FormNames.lostRecoveryReport,
            Icons.assessment_rounded,
          ),
          SubMenuItem(
            'التكليفات العامة',
            FormNames.generalTasks,
            Icons.assignment_ind_rounded,
          ),
          //SubMenuItem('تعديل الفرص', FormNames.editOpportunity, Icons.edit),
          SubMenuItem(
            'إعدادات CRM',
            FormNames.adCampaigns,
            Icons.settings_rounded,
          ),
          SubMenuItem(
            'كل الـ Leads (Meta)',
            FormNames.leadsCrm,
            Icons.campaign,
          ),
        ],
      ),

      // ═══════════════════════════════════════
      // 8. الإدارة والصلاحيات
      // ═══════════════════════════════════════
      MenuItem(
        title: 'الإدارة والصلاحيات',
        icon: Icons.admin_panel_settings,
        color: AppColors.navyLight,
        children: [
          SubMenuItem('إضافة مستخدم', FormNames.addUser, Icons.person_add),
          SubMenuItem('جميع المستخدمين', FormNames.allUsers, Icons.people),
          SubMenuItem(
            'إضافة صلاحية',
            FormNames.addPermission,
            Icons.add_moderator,
          ),
          SubMenuItem(
            'إدارة الصلاحيات',
            FormNames.managePermissions,
            Icons.lock,
          ),
          SubMenuItem(
            'كتالوج الصلاحيات ونسخها',
            FormNames.permissionsCatalog,
            Icons.admin_panel_settings_rounded,
          ),
          SubMenuItem('متابعة النظام', FormNames.auditViewer, Icons.visibility),
          SubMenuItem(
            '📢 إشعار عام (بث)',
            FormNames.broadcastNotification,
            Icons.campaign_rounded,
          ),
        ],
      ),
    ];
  }
}
