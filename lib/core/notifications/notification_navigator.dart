import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'blazor_form_routes.dart';
import '../network/api_client.dart';
import '../../services/permission_service.dart';
import '../../services/app_colors.dart';
import '../../services/manufacturing_service.dart';
import '../../services/maintenance_service.dart';
import '../../screens/maintenance/maintenance_orders_screen.dart';
import '../../screens/maintenance/maintenance_order_detail_screen.dart';
import '../../screens/maintenance/maintenance_plan_screen.dart';
import '../../screens/manufacturing/manufacturing_plans_screen.dart';
import '../../screens/manufacturing/plan_detail_screen.dart';
import '../../screens/manufacturing/stage_follow_screen.dart';
import '../../screens/job_order/execution_orders_screen.dart';
import '../../screens/job_order/execution_order_detail_screen.dart';
import '../../screens/job_order/job_order_review_screen.dart';
import '../../screens/job_spec/job_spec_file_screen.dart';
import '../../screens/job_spec/job_spec_search_screen.dart';
import '../../screens/materials/material_invoice_form_screen.dart';
import '../../screens/materials/material_invoices_screen.dart';
import '../../screens/materials/material_receipts_screen.dart';
import '../../screens/materials/material_request_detail_screen.dart';
import '../../screens/materials/material_requests_screen.dart';
import '../../screens/materials/materials_dashboard_screen.dart';
import '../../screens/add_expense_screen.dart';
import '../../screens/attendance_screen.dart';
import '../../screens/exemptions_screen.dart';
import '../../screens/cashbox/cashbox_dashboard_screen.dart';
import '../../screens/cashbox_manual_screen.dart';
import '../../screens/cashbox_transactions_screen.dart';
import '../../screens/clients_screen.dart';
import '../../screens/complaint_details_screen.dart';
import '../../screens/complaints_screen.dart';
import '../../screens/delivery_tracking_screen.dart';
import '../../screens/purchase_receipts_screen.dart';
import '../../screens/additional_charges_screen.dart';
import '../../screens/expenses/expense_dashboard_screen.dart';
import '../../screens/lead_detail_screen.dart';
import '../../screens/leads_screen.dart';
import '../../screens/hr/payroll_list_screen.dart';
import '../../screens/hr/payslip_screen.dart';
import '../../screens/hr/loans_screen.dart';
import '../../screens/hr/off_payroll_screen.dart';
import '../../screens/hr/hr_dashboard_screen.dart';
import '../../screens/my_schedule_screen.dart';
import '../../screens/notifications_screen.dart';
import '../../screens/payments_screen.dart';
import '../../screens/penalties_screen.dart';
import '../../screens/opportunities_screen.dart';
import '../../screens/opportunity_details_screen.dart';
import '../../screens/pipeline_screen.dart';
import '../../screens/price_requests_screen.dart';
import '../../screens/price_list_screen.dart';
import '../../screens/quotations_screen.dart';
import '../../screens/quotation_details_screen.dart';
import '../../screens/job_orders_screen.dart';
import '../../screens/job_order_details_screen.dart';
import '../../screens/factory_purchases_screen.dart';
import '../../screens/financial_reports_screen.dart';
import '../../screens/misc/b2b_admin_screen.dart';
import '../../screens/reports/party_statement_screen.dart';
import '../../screens/manufacturing/factory_reports_screen.dart';
import '../../screens/misc/marketing_dashboard_screen.dart';
import '../../screens/pricing_margins_screen.dart';
import '../../screens/products_screen.dart';
import '../../screens/product_details_screen.dart';
import '../../screens/client_card_screen.dart';
import '../../screens/delivery_details_screen.dart';
import '../../screens/invoice/invoice_details_screen.dart';
import '../../screens/followups_screen.dart';
import '../../screens/general_tasks_screen.dart';
import '../../screens/invoice/invoices_list_screen.dart';
import '../../screens/closure_approval_requests_screen.dart'
    show ClosureApprovalRequestsScreen;
import '../../screens/lost_recovery_screen.dart';
import '../../screens/lost_recovery_report_screen.dart';
import '../../screens/customer_care_screen.dart';
import '../../screens/customer_care_history_screen.dart';
import '../../screens/executive_cockpit_screen.dart';
import '../../screens/hr/payroll_list_screen.dart';
import '../../screens/hr/off_payroll_screen.dart';
import '../../screens/hr/payslip_screen.dart';
import '../../screens/inventory/stock_transactions_screen.dart';
import '../../screens/inventory/warehouses_screen.dart';
import '../../screens/inventory/stock_transfer_screen.dart';
import 'notification_access_denied_screen.dart';

/// Opens the correct Flutter screen from a notification payload.
/// FormName keys follow **Blazor** naming; this file only maps.
class NotificationNavigator {
  NotificationNavigator._();

  static const _pendingKey = 'pending_notification_payload';
  static String? _lastPayload;
  static DateTime? _lastHandledAt;
  static bool _opening = false;

  static Future<void> queuePayload(String? payload) async {
    if (payload == null || payload.trim().isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pendingKey, payload);
  }

  /// هل يوجد حمول إشعار معلّق من بدء بارد؟
  /// تستخدمه شاشة البداية لتقصير انتظارها بدل المؤقّت الكامل.
  static Future<bool> hasPending() async {
    final prefs = await SharedPreferences.getInstance();
    final payload = prefs.getString(_pendingKey);
    return payload != null && payload.isNotEmpty;
  }

  /// تعليم «مقروء» في الخلفية: لا يُنتظَر ولا يجوز أن يعطّل فتح الشاشة.
  static Future<void> _markAsReadSilently(int notificationId) async {
    try {
      await ApiClient.instance.put('/api/notifications/$notificationId/read');
    } catch (_) {
      // صامت عمدًا: حالة القراءة تُقرأ من الخادم عند كل فتح لقائمة الإشعارات.
    }
  }

  static Future<void> flushPending(
    GlobalKey<NavigatorState> navigatorKey,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = prefs.getString(_pendingKey);
    if (payload == null || payload.isEmpty) return;
    await openFromPayload(navigatorKey, payload, fromPending: true);
  }

  /// يعمل في الحالات الثلاث: Foreground / Background / Terminated.
  /// لو الـNavigator أو الجلسة غير جاهزين، يحتفظ بالـpayload ويفتحه بعد تسجيل الدخول.
  static Future<void> openFromPayload(
    GlobalKey<NavigatorState> navigatorKey,
    String? payload, {
    bool fromPending = false,
  }) async {
    if (payload == null || payload.trim().isEmpty || _opening) return;

    final now = DateTime.now();
    if (_lastPayload == payload &&
        _lastHandledAt != null &&
        now.difference(_lastHandledAt!) < const Duration(seconds: 2)) {
      return;
    }

    try {
      final dynamic decoded = jsonDecode(payload);
      if (decoded is! Map) return;
      final data = Map<String, dynamic>.from(decoded);
      final prefs = await SharedPreferences.getInstance();
      final isLoggedIn = prefs.getBool('is_logged_in') == true;
      final userId = prefs.getInt('userId') ?? 0;
      final username = prefs.getString('username') ?? '';
      final nav = navigatorKey.currentState;

      if (!isLoggedIn || userId <= 0 || username.isEmpty || nav == null) {
        await queuePayload(payload);
        return;
      }

      _opening = true;
      final formName = (data['formName'] ?? data['FormName'])?.toString();
      final relatedTable =
          (data['relatedTable'] ?? data['RelatedTable'])?.toString();
      final relatedId =
          data['relatedId'] ?? data['RelatedID'] ?? data['relatedID'];

      final decision = BlazorNotificationRouter.resolve(
        formName: formName,
        relatedTable: relatedTable,
        relatedId: relatedId,
      );

      final page = _isAllowed(decision)
          ? _buildPage(decision, userId: userId, username: username)
          : const NotificationAccessDeniedScreen();

      final notificationId = int.tryParse(
        (data['notificationId'] ?? data['NotificationID'] ?? '').toString(),
      );

      await prefs.remove(_pendingKey);
      _lastPayload = payload;
      _lastHandledAt = DateTime.now();
      nav.push(MaterialPageRoute(builder: (_) => page));

      // تعليم «مقروء» بعد فتح الشاشة ودون انتظار: كان يُنتظَر هنا قبل
      // التنقّل، فتدفع كل ضغطة رحلة شبكة كاملة قبل أن تفتح الشاشة.
      if (notificationId != null && notificationId > 0) {
        unawaited(_markAsReadSilently(notificationId));
      }
    } catch (e) {
      print('NotificationNavigator error: $e');
      if (!fromPending) await queuePayload(payload);
    } finally {
      _opening = false;
    }
  }

  static bool _isAllowed(NotifRouteDecision d) {
    final p = PermissionService();
    switch (d.target) {
      case MobileNotifTarget.lostRecovery:
      case MobileNotifTarget.lostRecoveryReport:
        return p.canViewLostRecovery;
      case MobileNotifTarget.customerCare:
      case MobileNotifTarget.customerCareHistory:
        return p.canViewCustomerCare;
      case MobileNotifTarget.executiveCockpit:
        return p.canViewExecutiveCockpit;
      case MobileNotifTarget.priceList:
        return p.canViewPriceList;
      case MobileNotifTarget.quotationsList:
      case MobileNotifTarget.maintenanceOrders:
        return p.canViewMaintenance;
      case MobileNotifTarget.maintenancePlan:
        // مسؤول مرحلة أو جودتها قد لا يملك عرض الصيانة العام؛
        // الخادم يسمح له بخطته هو ويفرض الباقي
        return p.userId != null;
      case MobileNotifTarget.quotationDetail:
        return p.canViewQuotations;
      case MobileNotifTarget.executionOrders:
      case MobileNotifTarget.executionOrderDetail:
        return p.canViewExecutionOrders;
      case MobileNotifTarget.jobOrderReview:
        return p.canViewJobOrderReview;
      // «أوامر التشغيل» القديمة (قائمة وتفاصيل) بوابتها واحدة
      // كبوابة مدخلها في القائمة، لا بوابة أوامر التنفيذ الجديدة:
      // وظيفتان مختلفتان وصلاحيتاهما مختلفتان.
      case MobileNotifTarget.jobOrders:
      case MobileNotifTarget.jobOrderDetail:
        return p.canViewJobOrders;
      case MobileNotifTarget.factoryPurchases:
        return p.canViewFactoryPurchases;
      case MobileNotifTarget.productionPlans:
        return p.canViewManufacturingPlans;
      case MobileNotifTarget.stageFollow:
        return p.canViewStageFollow;
      case MobileNotifTarget.jobSpec:
        return p.canViewJobSpec;
      case MobileNotifTarget.invoiceDetail:
      case MobileNotifTarget.invoices:
        final raw = (d.rawFormName ?? '').toLowerCase();
        final purchase = raw.contains('purchase') || raw.contains('supplier');
        return purchase ? p.canViewPurchaseInvoices : p.canViewSalesInvoices;
      case MobileNotifTarget.delivery:
      case MobileNotifTarget.deliveryDetail:
        return p.canViewDelivery;
      case MobileNotifTarget.purchaseReceipts:
        return p.canViewPurchaseReceipts;
      case MobileNotifTarget.payments:
        // نفس بوابة الويب: عرض المدفوعات أو الأدمن، لا الدور وحده
        return p.isAdmin || p.canView('frm_Payments');
      case MobileNotifTarget.penalties:
        // نفس بوابة مدخل الجزاءات في القائمة (وتشمل HrOperation
        // مشاهدًا فقط)؛ نطاق الصفوف وبوابات الكتابة على الخادم.
        return p.canViewPenalties;
      case MobileNotifTarget.additionalCharges:
        return p.canViewAdditionalCharges;
      case MobileNotifTarget.payroll:
      case MobileNotifTarget.payrollList:
      case MobileNotifTarget.payslip:
      case MobileNotifTarget.loans:
      case MobileNotifTarget.offPayroll:
      case MobileNotifTarget.hrDashboard:
        return true; // HR: الجميع يرى حسب دوره — البلازور يتحقق عبر Claim لاحقاً
      case MobileNotifTarget.complaintsList:
      case MobileNotifTarget.complaintDetail:
        return p.userId != null; // ComplaintPermissions.CanView
      case MobileNotifTarget.b2bRequests:
        return p.canManageB2b;
      case MobileNotifTarget.maintenance:
        return p.isAdmin ||
            p.isAccountManager ||
            p.isProductionManager ||
            p.isFactoryManager ||
            p.isDeliveryOfficer ||
            p.canView('frmDeliveryMaintenance');
      case MobileNotifTarget.partyStatement:
        return p.isAdmin || p.isAccountManager || p.isAccount;
      case MobileNotifTarget.marketingDashboard:
        return p.canViewMarketing;
      case MobileNotifTarget.factoryReports:
        return p.isAdmin ||
            p.isAccountManager ||
            p.isProductionManager ||
            p.isFactoryManager ||
            p.isFactory ||
            p.canView('frm_FactoryReports');
      case MobileNotifTarget.reports:
        return p.isAdmin ||
            p.isAccountManager ||
            p.isAccount ||
            p.canView('frm_FinancialReports');
      case MobileNotifTarget.factoryMaterials:
        return p.isAdmin ||
            p.isAccountManager ||
            p.isAccount ||
            p.isFactory ||
            p.isFactoryManager ||
            p.isProductionManager;
      default:
        return true;
    }
  }

  /// دالة عامة لبناء الشاشة من قرار الراوتر (يستخدمها كمان شاشة الإشعارات)
  static Widget buildPage(
    NotifRouteDecision d, {
    required int userId,
    required String username,
  }) {
    if (!_isAllowed(d)) return const NotificationAccessDeniedScreen();
    return _buildPage(d, userId: userId, username: username);
  }

  static Widget _buildPage(
    NotifRouteDecision d, {
    required int userId,
    required String username,
  }) {
    switch (d.target) {
      case MobileNotifTarget.leadDetail:
        return LeadDetailScreen(
          leadId: d.relatedId ?? 0,
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.leadsList:
        return LeadsScreen(userId: userId, username: username);
      case MobileNotifTarget.opportunityDetail:
        return OpportunityDetailsScreen(
          opportunityId: d.relatedId ?? 0,
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.opportunitiesList:
        return OpportunitiesScreen(userId: userId, username: username);
      case MobileNotifTarget.expensesAdd:
        return AddExpenseScreen(
          username: username,
          expenseId: d.relatedId,
        );
      case MobileNotifTarget.expensesList:
        return ExpenseDashboardScreen(userId: userId, username: username);
      case MobileNotifTarget.products:
        return ProductsScreen(userId: userId, username: username);
      case MobileNotifTarget.productDetail:
        return ProductDetailsScreen(
          productId: d.relatedId ?? 0,
          username: username,
        );
      case MobileNotifTarget.priceRequests:
        return PriceRequestsScreen(username: username);
      case MobileNotifTarget.priceList:
        return PriceListScreen(userId: userId, username: username);
      case MobileNotifTarget.quotationsList:
        return QuotationsScreen(userId: userId, username: username);
      case MobileNotifTarget.quotationDetail:
        return QuotationDetailsScreen(
          userId: userId,
          username: username,
          quotationId: d.relatedId ?? 0,
        );
      case MobileNotifTarget.jobOrders:
        return JobOrdersScreen(userId: userId, username: username);
      case MobileNotifTarget.jobOrderDetail:
        return JobOrderDetailsScreen(
          userId: userId,
          username: username,
          transactionId: d.relatedId ?? 0,
        );
      case MobileNotifTarget.pricingMargins:
        return PricingMarginsScreen(username: username);
      case MobileNotifTarget.complaintsList:
        return ComplaintsScreen(userId: userId, username: username);
      case MobileNotifTarget.complaintDetail:
        return ComplaintDetailsScreen(
          complaintId: d.relatedId ?? 0,
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.delivery:
        return DeliveryTrackingScreen(userId: userId, username: username);
      case MobileNotifTarget.deliveryDetail:
        return DeliveryDetailsScreen(
          transactionId: d.relatedId ?? 0,
          username: username,
        );
      case MobileNotifTarget.purchaseReceipts:
        return PurchaseReceiptsScreen(
          userId: userId,
          username: username,
          initialTransactionId: d.relatedId,
        );
      case MobileNotifTarget.additionalCharges:
        return AdditionalChargesScreen(
          userId: userId,
          username: username,
          initialChargeId: d.relatedId,
        );
      case MobileNotifTarget.attendance:
        return AttendanceScreen(userId: userId, username: username);
      case MobileNotifTarget.exemptions:
        // شاشة الاستثناءات نفسها: المدير يعتمد ويرفض، والموظف
        // يرى طلباته بنطاق الخادم، والطلب المقصود مميّز.
        return ExemptionsScreen(
          userId: userId,
          username: username,
          initialExemptionId: d.relatedId,
        );
      case MobileNotifTarget.penalties:
        // شاشة الجزاءات نفسها والجزاء المقصود أولها مميّزًا
        // بشارة «جزاء الإشعار» (على نمط طلب الإذن).
        return PenaltiesScreen(
          userId: userId,
          username: username,
          initialPenaltyId: d.relatedId,
        );
      case MobileNotifTarget.tasks:
        return FollowUpsScreen(userId: userId, username: username);
      case MobileNotifTarget.pipeline:
        return PipelineScreen(userId: userId, username: username);
      case MobileNotifTarget.clients:
        return ClientsScreen(userId: userId, username: username);
      case MobileNotifTarget.clientCard:
        return ClientCardScreen(
          userId: userId,
          username: username,
          initialPartyId: d.relatedId,
        );
      case MobileNotifTarget.cashboxDashboard:
        return CashBoxDashboardScreen(userId: userId, username: username);
      case MobileNotifTarget.cashboxManual:
        return CashboxManualScreen(userId: userId, username: username);
      case MobileNotifTarget.cashboxTransactions:
        return CashboxTransactionsScreen(userId: userId, username: username);
      case MobileNotifTarget.factoryPurchases:
        return FactoryPurchasesScreen(userId: userId, username: username);
      case MobileNotifTarget.invoices:
        final raw = (d.rawFormName ?? '').toLowerCase();
        final purchase = raw.contains('purchase') || raw.contains('supplier');
        return SalesInvoicesScreen(
          userId: userId,
          username: username,
          initialTab: purchase ? 'Purchase' : 'Sale',
        );
      case MobileNotifTarget.invoiceDetail:
        final raw = (d.rawFormName ?? '').toLowerCase();
        final purchase = raw.contains('purchase') || raw.contains('supplier');
        return InvoiceDetailsScreen(
          transactionId: d.relatedId ?? 0,
          username: username,
          invoiceType: purchase ? 'Purchase' : 'Sale',
        );
      case MobileNotifTarget.closureRequests:
        return ClosureApprovalRequestsScreen(
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.generalTasks:
        // رابط عميق إلى التكليف نفسه (إصلاح بلازور): الشاشة تفتح حواره
        // بعد التحميل إن كان مرئيًا للمستخدم.
        return GeneralTasksScreen(
          userId: userId,
          username: username,
          initialTaskId: d.relatedId,
        );
      case MobileNotifTarget.lostRecovery:
        return LostRecoveryScreen(
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.lostRecoveryReport:
        return LostRecoveryReportScreen(
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.customerCare:
        return CustomerCareScreen(
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.customerCareHistory:
        return CustomerCareHistoryScreen(
          userId: userId,
          username: username,
          initialFeedbackId: d.relatedId,
        );
      case MobileNotifTarget.stockTransactions:
        return StockTransactionsScreen(userId: userId, username: username);
      case MobileNotifTarget.warehouses:
        return WarehousesScreen(userId: userId, username: username);
      case MobileNotifTarget.stockTransfer:
        return StockTransferScreen(userId: userId, username: username);
      case MobileNotifTarget.executiveCockpit:
        return ExecutiveCockpitScreen(userId: userId, username: username);
      case MobileNotifTarget.payrollList:
      case MobileNotifTarget.payroll:
        return PayrollListScreen(userId: userId, username: username);
      case MobileNotifTarget.payslip:
        return PayslipScreen(payrollId: d.relatedId ?? 0, username: username);
      case MobileNotifTarget.loans:
        return LoansScreen(userId: userId, username: username);
      // الصيانة: إشعار الأمر يحمل رقم فاتورة البيع فيُطابَق
      // بأوامرها، وإشعار الخطة يحمل رقم الخطة أو المرحلة
      // فيُطابَق بمتابعة المراحل — انظر المحلّلين أسفله.
      case MobileNotifTarget.maintenanceOrders:
        return _MaintenanceOrderResolver(
          relatedId: d.relatedId,
          relatedTable: d.relatedTable,
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.maintenancePlan:
        return _MaintenancePlanResolver(
          relatedId: d.relatedId,
          relatedTable: d.relatedTable,
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.offPayroll:
        return OffPayrollScreen(userId: userId, username: username);
      case MobileNotifTarget.hrDashboard:
        return HrDashboardScreen(userId: userId, username: username);
      case MobileNotifTarget.mySchedule:
        return MyScheduleScreen(userId: userId, username: username);
      // التصنيع: شاشتان حقيقيتان. إشعار الخطة يحمل رقم أمر التنفيذ
      // للإنتاج أو رقم الخطة للصيانة، فيمرّ بمحلّل يطابق الرقم
      case MobileNotifTarget.executionOrders:
        return ExecutionOrdersScreen(
          userId: userId,
          username: username,
          partyId: d.partyId,
        );
      case MobileNotifTarget.executionOrderDetail:
        return ExecutionOrderDetailScreen(
          invoiceId: d.invoiceId ?? d.relatedId ?? 0,
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.jobOrderReview:
        return JobOrderReviewScreen(
          invoiceId: d.invoiceId ?? d.relatedId ?? 0,
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.maintenance:
        return MaintenanceOrdersScreen(
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.partyStatement:
        return PartyStatementScreen(userId: userId, username: username);
      case MobileNotifTarget.marketingDashboard:
        return MarketingDashboardScreen(
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.factoryReports:
        return FactoryReportsScreen(
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.reports:
        return FinancialReportsScreen(
          userId: userId,
          username: username,
        );
      // بجدوله قبل فتح تفاصيل الخطة (انظر _ManufacturingPlanResolver).
      case MobileNotifTarget.productionPlans:
        return _ManufacturingPlanResolver(
          relatedId: d.relatedId,
          relatedTable: d.relatedTable,
          userId: userId,
          username: username,
        );
      case MobileNotifTarget.stageFollow:
        return StageFollowScreen(userId: userId, username: username);
      // خامات المصنع: شاشات حقيقية ببواباتها — الطلب لتفاصيله،
      // والفاتورة لنموذجها، والاستلام لقائمته، وباقي مسارات
      // الخامات للوحتها.
      case MobileNotifTarget.materialRequest:
        return d.relatedId != null && d.relatedId! > 0
            ? MaterialRequestDetailScreen(
                requestId: d.relatedId!,
                userId: userId,
                username: username,
              )
            : MaterialRequestsScreen(userId: userId, username: username);
      case MobileNotifTarget.materialInvoice:
        return d.relatedId != null && d.relatedId! > 0
            ? MaterialInvoiceFormScreen(
                userId: userId,
                username: username,
                invoiceId: d.relatedId,
              )
            : MaterialInvoicesScreen(userId: userId, username: username);
      case MobileNotifTarget.materialReceipts:
        return MaterialReceiptsScreen(userId: userId, username: username);
      case MobileNotifTarget.factoryMaterials:
        return MaterialsDashboardScreen(userId: userId, username: username);
      case MobileNotifTarget.b2bRequests:
        return B2bAdminScreen(
          userId: userId,
          username: username,
          initialRequestId: d.relatedId,
        );
      case MobileNotifTarget.jobSpec:
        // ملف الجوب أوردر الحقيقي: customers/{partyId}/job-spec
        // مع ?product= اختياري لفتح المنتج المقصود، أو
        // products/{productId}/job-spec لمنتج بلا عميل.
        final raw = d.rawFormName ?? '';
        final productMatch =
            RegExp(r'[?&]product=(\d+)').firstMatch(raw) ??
                RegExp(r'products/(\d+)/job-spec', caseSensitive: false)
                    .firstMatch(raw);
        final productId = productMatch == null
            ? null
            : int.tryParse(productMatch.group(1)!);
        if (d.relatedId != null && d.relatedId! > 0) {
          return JobSpecFileScreen(
            userId: userId,
            username: username,
            partyId: d.relatedId,
            focusProductId: productId,
          );
        }
        if (productId != null && productId > 0) {
          return JobSpecFileScreen(
            userId: userId,
            username: username,
            productId: productId,
          );
        }
        return JobSpecSearchScreen(userId: userId, username: username);
      case MobileNotifTarget.payments:
        final table = (d.relatedTable ?? '').toLowerCase();
        final isPaymentRow = table == 'payments' || table == 'payment';
        return PaymentsScreen(
          userId: userId,
          username: username,
          initialPaymentId: isPaymentRow ? d.relatedId : null,
          transactionId: isPaymentRow ? null : d.relatedId,
        );
      case MobileNotifTarget.home:
      case MobileNotifTarget.notifications:
        return NotificationsScreen(userId: userId, username: username);
    }
  }
}

/// محلّل إشعار خطة التصنيع: الرقم المرتبط يُحلّ بجدوله مباشرة:
/// - جدول ProductionPlans: الرقم رقم خطة (صيانة غالبًا)، تُفتح
///   التفاصيل مباشرة بلا بحث.
/// - جدول ExecutionOrders أو مسار factory/production-plans/{id}:
///   الرقم رقم أمر التنفيذ، يُطابَق بحقل executionOrderId الحقيقي
///   في صفوف الخطط (خطط الصيانة قيمته فارغة فلا تلتبس).
/// - جدول ProductionStages (إشعارات قديمة): يُطابَق رقم المرحلة
///   بصفوف متابعة المراحل (stageId ← planId) فتُفتح خطتها.
/// عند تعذر المطابقة تُفتح قائمة الخطط الحقيقية بنطاق المستخدم
/// بدل فتح خطة خاطئة أو قائمة إشعارات مفلترة.
class _ManufacturingPlanResolver extends StatefulWidget {
  final int? relatedId;
  final String? relatedTable;
  final int userId;
  final String username;

  const _ManufacturingPlanResolver({
    required this.relatedId,
    required this.relatedTable,
    required this.userId,
    required this.username,
  });

  @override
  State<_ManufacturingPlanResolver> createState() =>
      _ManufacturingPlanResolverState();
}

class _ManufacturingPlanResolverState
    extends State<_ManufacturingPlanResolver> {
  final ManufacturingService _service = ManufacturingService();
  int? _planId;
  int? _focusStageId;
  bool _resolved = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  int _intOf(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('${value ?? ''}') ?? 0;

  Future<void> _resolve() async {
    final id = widget.relatedId ?? 0;
    final table = (widget.relatedTable ?? '').trim().toLowerCase();
    int? planId;
    int? focusStageId;
    try {
      // تحذير الويب أولًا: الخادم يتحقق من شروطه الحالية ويعيد
      // الخطة والمرحلة للمهندس المسند وحده. أي إشعار خطة آخر
      // لا تنطبق عليه الشروط يكمل بالمطابقة المعتادة أسفله.
      if (id > 0 &&
          (table == 'productionstages' ||
              table == 'productionplans' ||
              table == 'executionorders')) {
        try {
          final warning = await _service.resolveExecutionApprovalWarning(
            relatedTable: widget.relatedTable!.trim(),
            relatedId: id,
          );
          planId = _intOf(warning['planId']);
          focusStageId = _intOf(warning['stageId']);
          if (planId <= 0) {
            planId = null;
            focusStageId = null;
          }
        } catch (_) {
          planId = null;
          focusStageId = null;
        }
      }
      if (planId == null) {
      if (id > 0 && table == 'productionplans') {
        planId = id;
      } else if (id > 0 && table == 'productionstages') {
        final stages = await _service.getStageFollow();
        for (final stage in stages) {
          if (_intOf(stage['stageId']) == id) {
            planId = _intOf(stage['planId']);
            break;
          }
        }
      } else if (id > 0) {
        final scope =
            PermissionService().canViewAllManufacturingPlans ? 'all' : 'mine';
        final plans = await _service.getPlans(scope: scope);
        for (final plan in plans) {
          final orderId = _intOf(plan['executionOrderId'] ??
              plan['executionOrderID'] ??
              plan['orderId']);
          if (orderId == id) {
            planId = _intOf(plan['planId']);
            break;
          }
        }
      }
      }
    } catch (_) {
      // فشل المطابقة لا يحبس المستخدم: القائمة الحقيقية هي البديل،
      // إلا رقم خطة صريح فيُفتح مباشرة ولو تعذر الجلب.
      planId = (id > 0 && table == 'productionplans') ? id : null;
      focusStageId = null;
    }
    if (!mounted) return;
    setState(() {
      _planId = (planId != null && planId > 0) ? planId : null;
      _focusStageId =
          (focusStageId != null && focusStageId > 0) ? focusStageId : null;
      _resolved = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_resolved) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: AppColors.gold),
        ),
      );
    }
    final planId = _planId;
    if (planId != null) {
      return PlanDetailScreen(
        planId: planId,
        userId: widget.userId,
        username: widget.username,
        focusStageId: _focusStageId,
      );
    }
    return ManufacturingPlansScreen(
      userId: widget.userId,
      username: widget.username,
    );
  }
}

/// محلّل إشعار أمر الصيانة: الرقم المرتبط في بلازور والـAPI هو
/// رقم فاتورة البيع (Transactions) لا رقم الأمر، إلا إن قال
/// الجدول DeliveryMaintenanceItems فهو رقم الأمر نفسه.
/// يُطابَق رقم الفاتورة بأوامر الصيانة (الجارية أولًا ثم
/// الأحدث إنشاءً) فيُفتح الأمر نفسه؛ وعند تعذر المطابقة تُفتح
/// قائمة متابعة الصيانة الحقيقية بدل أمر خاطئ.
class _MaintenanceOrderResolver extends StatefulWidget {
  final int? relatedId;
  final String? relatedTable;
  final int userId;
  final String username;

  const _MaintenanceOrderResolver({
    required this.relatedId,
    required this.relatedTable,
    required this.userId,
    required this.username,
  });

  @override
  State<_MaintenanceOrderResolver> createState() =>
      _MaintenanceOrderResolverState();
}

class _MaintenanceOrderResolverState extends State<_MaintenanceOrderResolver> {
  final MaintenanceService _service = MaintenanceService();
  int? _maintenanceId;
  bool _resolved = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  int _intOf(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('${value ?? ''}') ?? 0;

  Future<void> _resolve() async {
    final id = widget.relatedId ?? 0;
    final table = (widget.relatedTable ?? '').trim().toLowerCase();
    int? maintenanceId;
    try {
      if (id > 0 && table == 'deliverymaintenanceitems') {
        maintenanceId = id;
      } else if (id > 0) {
        final data = await _service.getOrders(includeTerminal: true);
        final rows = data['rows'] is List
            ? (data['rows'] as List).whereType<Map>().toList()
            : const <Map>[];
        final matches = rows
            .where((row) => _intOf(row['transactionId']) == id)
            .toList()
          ..sort((a, b) {
            final aOpen = a['isInLoop'] == true ? 0 : 1;
            final bOpen = b['isInLoop'] == true ? 0 : 1;
            if (aOpen != bOpen) return aOpen - bOpen;
            return '${b['createdAt'] ?? ''}'
                .compareTo('${a['createdAt'] ?? ''}');
          });
        if (matches.isNotEmpty) {
          maintenanceId = _intOf(matches.first['maintenanceId']);
        }
      }
    } catch (_) {
      // فشل المطابقة لا يحبس المستخدم: القائمة الحقيقية هي البديل
      maintenanceId = null;
    }
    if (!mounted) return;
    setState(() {
      _maintenanceId =
          (maintenanceId != null && maintenanceId > 0) ? maintenanceId : null;
      _resolved = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_resolved) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: AppColors.gold),
        ),
      );
    }
    final maintenanceId = _maintenanceId;
    if (maintenanceId != null) {
      return MaintenanceOrderDetailScreen(
        maintenanceId: maintenanceId,
        userId: widget.userId,
        username: widget.username,
      );
    }
    return MaintenanceOrdersScreen(
      userId: widget.userId,
      username: widget.username,
    );
  }
}

/// محلّل إشعار خطة مراحل الصيانة: جدول ProductionPlans رقمه
/// رقم الخطة فيُفتح مباشرة، وجدول ProductionStages رقمه رقم
/// المرحلة فيُطابَق بصفوف متابعة المراحل (stageId ← planId).
/// عند تعذر المطابقة تُفتح قائمة متابعة الصيانة بدل خطة خاطئة.
/// مسؤول المرحلة يصل لخطته ولو لم يملك عرض الصيانة العام —
/// الخادم يفرض ذلك في نقطة الخطة نفسها.
class _MaintenancePlanResolver extends StatefulWidget {
  final int? relatedId;
  final String? relatedTable;
  final int userId;
  final String username;

  const _MaintenancePlanResolver({
    required this.relatedId,
    required this.relatedTable,
    required this.userId,
    required this.username,
  });

  @override
  State<_MaintenancePlanResolver> createState() =>
      _MaintenancePlanResolverState();
}

class _MaintenancePlanResolverState extends State<_MaintenancePlanResolver> {
  final ManufacturingService _service = ManufacturingService();
  int? _planId;
  bool _resolved = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  int _intOf(dynamic value) =>
      value is num ? value.toInt() : int.tryParse('${value ?? ''}') ?? 0;

  Future<void> _resolve() async {
    final id = widget.relatedId ?? 0;
    final table = (widget.relatedTable ?? '').trim().toLowerCase();
    int? planId;
    try {
      if (id > 0 && table == 'productionplans') {
        planId = id;
      } else if (id > 0 && table == 'productionstages') {
        final stages = await _service.getStageFollow();
        for (final stage in stages) {
          if (_intOf(stage['stageId']) == id) {
            planId = _intOf(stage['planId']);
            break;
          }
        }
      } else if (id > 0) {
        // بلا جدول: جرّب الرقم رقمَ خطة صيانة، والخادم يرد 404
        // إن لم يكن كذلك فنهبط على القائمة
        try {
          await MaintenanceService().getPlan(id);
          planId = id;
        } catch (_) {
          planId = null;
        }
      }
    } catch (_) {
      planId = null;
    }
    if (!mounted) return;
    setState(() {
      _planId = (planId != null && planId > 0) ? planId : null;
      _resolved = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_resolved) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: AppColors.gold),
        ),
      );
    }
    final planId = _planId;
    if (planId != null) {
      return MaintenancePlanScreen(
        planId: planId,
        userId: widget.userId,
        username: widget.username,
      );
    }
    return MaintenanceOrdersScreen(
      userId: widget.userId,
      username: widget.username,
    );
  }
}
