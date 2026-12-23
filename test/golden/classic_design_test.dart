// Golden rendering of the approved classic design (home + drawer).
// Run with: flutter test --update-goldens test/golden/classic_design_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'package:cocobolo_app/features/home/providers/home_provider.dart';
import 'package:cocobolo_app/features/home/services/home_service.dart';
import 'package:cocobolo_app/features/home/widgets/due_list_section.dart';
import 'package:cocobolo_app/features/home/widgets/finance_carousel.dart';
import 'package:cocobolo_app/features/home/widgets/home_bottom_nav.dart';
import 'package:cocobolo_app/features/home/widgets/home_greeting_section.dart';
import 'package:cocobolo_app/features/home/widgets/home_search_bar.dart';
import 'package:cocobolo_app/features/home/widgets/home_top_bar.dart';
import 'package:cocobolo_app/features/home/widgets/modules_section.dart';
import 'package:cocobolo_app/features/home/widgets/quick_actions_row.dart';
import 'package:cocobolo_app/features/home/widgets/today_numbers_strip.dart';
import 'package:cocobolo_app/features/home/widgets/top_task_card.dart';
import 'package:cocobolo_app/features/home/widgets/upcoming_deliveries_section.dart';
import 'package:cocobolo_app/features/home/widgets/week_sales_chart.dart';
import 'package:cocobolo_app/providers/auth_provider.dart';
import 'package:cocobolo_app/services/app_colors.dart';
import 'package:cocobolo_app/services/permission_service.dart';
import 'package:cocobolo_app/features/home/widgets/profile_sheet.dart';
import 'package:cocobolo_app/screens/splash_screen.dart';
import 'package:cocobolo_app/widgets/app_drawer.dart';
import 'package:cocobolo_app/screens/hr/commissions_screen.dart';
import 'package:cocobolo_app/screens/manufacturing/date_change_requests_screen.dart';
import 'package:cocobolo_app/screens/manufacturing/factory_reports_screen.dart';
import 'package:cocobolo_app/screens/manufacturing/manufacturing_plans_screen.dart';
import 'package:cocobolo_app/screens/manufacturing/plan_detail_screen.dart';
import 'package:cocobolo_app/screens/manufacturing/production_dashboard_screen.dart';
import 'package:cocobolo_app/screens/manufacturing/stage_follow_screen.dart';
import 'package:cocobolo_app/screens/manufacturing/stage_images_screen.dart';
import 'package:cocobolo_app/screens/manufacturing/stage_management_screen.dart';
import 'package:cocobolo_app/screens/manufacturing/stage_materials_screen.dart';
import 'package:cocobolo_app/screens/crm/crm_calendar_screen.dart';
import 'package:cocobolo_app/screens/crm/crm_client_file_screen.dart';
import 'package:cocobolo_app/screens/crm/crm_interaction_log_screen.dart';
import 'package:cocobolo_app/screens/crm/crm_reports_screen.dart';
import 'package:cocobolo_app/screens/maintenance/maintenance_orders_screen.dart';
import 'package:cocobolo_app/screens/maintenance/maintenance_order_detail_screen.dart';
import 'package:cocobolo_app/screens/maintenance/maintenance_plan_screen.dart';
import 'package:cocobolo_app/screens/reports/party_statement_screen.dart';
import 'package:cocobolo_app/screens/product_cost_merged_screen.dart';
import 'package:cocobolo_app/screens/job_order/execution_orders_screen.dart';
import 'package:cocobolo_app/screens/job_order/execution_order_detail_screen.dart';
import 'package:cocobolo_app/screens/job_order/job_order_review_screen.dart';
import 'package:cocobolo_app/screens/job_order/job_order_sheet_screen.dart';
import 'package:cocobolo_app/screens/job_spec/job_spec_search_screen.dart';
import 'package:cocobolo_app/screens/job_spec/job_spec_file_screen.dart';
import 'package:cocobolo_app/screens/job_spec/job_spec_pricing_screen.dart';
import 'package:cocobolo_app/screens/materials/material_catalog_screen.dart';
import 'package:cocobolo_app/screens/materials/material_invoice_form_screen.dart';
import 'package:cocobolo_app/screens/materials/material_invoices_screen.dart';
import 'package:cocobolo_app/screens/materials/material_receipts_screen.dart';
import 'package:cocobolo_app/screens/materials/material_request_detail_screen.dart';
import 'package:cocobolo_app/screens/materials/material_requests_screen.dart';
import 'package:cocobolo_app/screens/materials/material_stock_screen.dart';
import 'package:cocobolo_app/screens/materials/materials_dashboard_screen.dart';
import 'package:cocobolo_app/services/theme_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeHomeProvider extends HomeProvider {
  _FakeHomeProvider(this._summary)
      : super(service: HomeService(permissions: PermissionService()));

  final Map<String, dynamic> _summary;

  @override
  Map<String, dynamic> get summary => _summary;

  @override
  bool get isLoading => false;

  @override
  bool get hasData => true;

  @override
  int get unreadCount => 7;

  @override
  DateTime? get lastUpdated => DateTime(2026, 12, 4, 12);

  @override
  Future<void> load({required int userId, required String username}) async {}

  @override
  Future<void> refresh({required int userId, required String username}) async {}
}

Map<String, dynamic> _mockSummary() => {
      'followUpsOverdue': 3,
      'followUpsToday': 4,
      'followUpsTomorrow': 2,
      'followUpsTotal': 9,
      'tasksToday': 5,
      'tasksTodayPercent': 62,
      'pendingApprovals': 2,
      'salesToday': 18200,
      'salesTodayTrend': '+12%',
      'leads': 6,
      'newClientsToday': 6,
      'openOpportunities': 9,
      'clientsTrend7': '2,3,1,4,2,5,6',
      'salesTrend7': '12500,15200,13800,18400,21000,26400,17600',
      'leadsTrend': 2,
      'opportunities': 12,
      'pendingInvoices': 9,
      'cashboxBalance': 284500,
      'cashboxCount': 3,
      'cashboxTodayIn': 18200,
      'cashboxTodayOut': 3450,
      'collectionsToday': 9800,
      'todayExpenses': 3450,
      'todayExpensesTop': [
        {'name': 'نقل وتوصيل', 'amount': 1200},
        {'name': 'خامات', 'amount': 950},
        {'name': 'صيانة', 'amount': 600},
        {'name': 'أخرى', 'amount': 700},
      ],
      'collectionsTodayCash': 6300,
      'collectionsTodayBank': 3500,
      'salesWeek': [
        {'Date': '2026-11-28', 'Total': 12500},
        {'Date': '2026-11-29', 'Total': 15200},
        {'Date': '2026-11-30', 'Total': 13800},
        {'Date': '2026-12-01', 'Total': 18400},
        {'Date': '2026-12-02', 'Total': 21000},
        {'Date': '2026-12-03', 'Total': 26400},
        {'Date': '2026-12-04', 'Total': 17600},
      ],
      'salesPrevWeekTotal': 106000,
      'openInvoices': 12,
      'quotationsToday': 3,
      'lowStock': 8,
      'presentToday': 14,
      'employees': 21,
      'latestReadyReport': 'تقرير نوفمبر جاهز',
      'deliveriesUpcoming': 5,
      'inventory': 342,
      'totalClients': 187,
    };

void _initAuth() {
  final forms = [
    'frm_CompanyInfo',
    'frm_ProductGroups',
    'frm_ProductList',
    'frm_PartiesList',
    'frm_Employeeslist',
    'frm_Products',
    'frm_Parties',
    'frm_StockLevels',
    'frmQuotationsList',
    'frmManamgerSales',
    'frm_PartiesInvoices',
    'frm_SupplierInvoices',
    'frm_empAttendance',
    'rpt_empAttendance',
    'frm_PayrollList',
    'frm_LoansPage',
    'frmCashBoxSummary',
    'frm_ExpensesList',
    'frm_Expenses',
    'frm_FinancialReports',
    'frm_GeneralTasks',
    'frmDailyTasks',
    'frmCashBoxDashboard',
    'frmCashBoxTransaction',
    'frmInvoiceDeliveryStatus',
    'frm_LeadsCRM',
    'frm_Complaints_Main',
    'frmIncomeStatement',
    'frm_CashFlowNew',
    'rpt_IncomeStatement',
    'frm_JobOrders',
  ];
  PermissionService().initialize(
    user: const {
      'UserID': 1,
      'Username': 'ahmed',
      'FullName': 'أحمد الرفاعي',
      'Role': 'Admin',
    },
    permissions: {
      for (final f in forms)
        f: {
          'permissionId': 1,
          'permissionName': f,
          'canView': true,
          'canAdd': true,
          'canEdit': true,
          'canDelete': true,
        },
    },
  );
  AuthProvider().login(
    userId: 1,
    username: 'ahmed',
    fullName: 'أحمد الرفاعي',
    role: 'Admin',
    token: 'golden',
  );
}

Widget _wrap({required bool dark, required Widget child}) {
  final brightness = dark ? Brightness.dark : Brightness.light;
  final textTheme = ThemeData(brightness: brightness)
      .textTheme
      .apply(fontFamily: 'Cairo');
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Cairo',
    textTheme: textTheme,
    brightness: brightness,
    scaffoldBackgroundColor: AppColors.classicBg(dark),
  );
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: base,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: MediaQuery(
      data: const MediaQueryData(size: Size(412, 2400)),
      child: DefaultTextStyle(
        style: TextStyle(
          fontFamily: 'Cairo',
          color: AppColors.classicText(dark),
        ),
        child: ChangeNotifierProvider<HomeProvider>.value(
          value: _FakeHomeProvider(_mockSummary()),
          child: child,
        ),
      ),
    ),
  );
}

Widget _homeColumn({required bool dark}) {
  void noop() {}
  return Material(
    color: AppColors.classicBg(dark),
    child: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HomeTopBar(onNotificationPressed: noop, onAvatarTap: noop),
          HomeSearchBar(onTap: noop),
          HomeGreetingSection(now: DateTime(2026, 12, 6, 20)),
          TopTaskCard(
            onOpenFollowUps: noop,
            onOpenTasks: noop,
            onOpenApprovals: noop,
          ),
          DueListSection(
            onOpenApprovals: noop,
            onOpenTasks: noop,
            onOpenAttendance: noop,
            showAttendance: true,
            extraCount: 3,
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                UpcomingDeliveriesSection(
                  debugAppointments: _mockAppointments(),
                ),
                const SizedBox(height: 20),
                QuickActionsRow(onAction: (_) {}),
                const SizedBox(height: 20),
                const TodayNumbersStrip(),
                const SizedBox(height: 20),
                const FinanceCarousel(),
                const SizedBox(height: 20),
                const WeekSalesChart(),
                const SizedBox(height: 24),
                const ModulesSection(),
                const SizedBox(height: 24),
              ],
            ),
          ),
          // شريط التنقل السفلي كما يظهر أسفل الشاشة
          HomeBottomNav(
            onMore: noop,
            onCreate: noop,
            middleItems: [
              HomeNavItem(
                label: 'المبيعات',
                icon: Icons.point_of_sale_rounded,
                onTap: noop,
              ),
              HomeNavItem(
                label: 'مهامي',
                icon: Icons.task_alt_rounded,
                onTap: noop,
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

List<Map<String, dynamic>> _mockAppointments() {
  // تواريخ ثابتة حتى تبقى اللقطات الذهبية مستقرة مع مرور الأيام
  final now = DateTime(2026, 12, 6);
  String iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}T10:00:00';
  return [
    {
      'TransactionID': 901,
      'ClientName': 'شركة النور للتوريدات',
      'ReferenceNumber': '1345',
      'DisplayDate': iso(now),
      'IsDueToday': true,
      'Status': 'today',
      'DueLineCount': 2,
      'RemainingQty': 14,
    },
    {
      'TransactionID': 902,
      'ClientName': 'م. كريم حسن',
      'ReferenceNumber': '1346',
      'DisplayDate': iso(now.add(const Duration(days: 1))),
      'IsDueToday': false,
      'Status': 'upcoming',
      'DueLineCount': 1,
      'RemainingQty': 6,
    },
    {
      'TransactionID': 903,
      'ClientName': 'أ. سارة فؤاد',
      'ReferenceNumber': '1351',
      'DisplayDate': iso(now.add(const Duration(days: 4))),
      'IsDueToday': false,
      'Status': 'upcoming',
      'DueLineCount': 3,
      'RemainingQty': 21,
    },
  ];
}

Widget _drawerBox({required bool dark}) {
  return Align(
    alignment: AlignmentDirectional.centerStart,
    child: SizedBox(
      width: 355,
      height: 2350,
      child: Material(
        color: AppColors.classicBg(dark),
        child: const AppDrawer(
          userId: 1,
          username: 'ahmed',
          fullName: 'أحمد الرفاعي',
          currentRoute: 'home',
        ),
      ),
    ),
  );
}

// لقطات Module J — تقارير CRM والتقويم وسجل التواصلات وملف العميل
// ببيانات عينة على عقد الـAPI نفسه.
Map<String, dynamic> crmReportsSnapshot() => {
      'reports': [
        {
          'key': 'dashboard',
          'title': 'لوحة تحكم CRM الشاملة',
          'description': 'نظرة شاملة على كل المؤشرات في مكان واحد',
          'employeeFilter': true,
          'hasPeriod': true,
        },
        {
          'key': 'pipeline',
          'title': 'خط أنابيب المبيعات',
          'description': 'عدد الفرص وقيمتها في كل مرحلة من مراحل البيع',
          'employeeFilter': true,
          'hasPeriod': true,
        },
        {
          'key': 'overdue-followups',
          'title': 'المتابعات المتأخرة',
          'description': 'كل المتابعات التي فات موعدها وتحتاج إلى إجراء فوري',
          'employeeFilter': true,
          'hasPeriod': false,
          'threshold': {'label': 'الحد الأدنى لأيام التأخير', 'default': 1},
        },
      ],
      'employees': [
        {'id': 9, 'name': 'محمود سامي'},
      ],
    };

Map<String, dynamic> crmReportDetailSnapshot() => {
      'period': {'from': '2026-01-01', 'to': '2026-12-22'},
      'kpis': [
        {'label': 'إجمالي الفرص', 'value': 42, 'format': 'count', 'previous': 35},
        {'label': 'قيمة خط الأنابيب المفتوح', 'value': 850000, 'format': 'money', 'previous': 700000},
        {'label': 'صفقات ناجحة', 'value': 12, 'format': 'count', 'previous': 9},
        {'label': 'معدل الإغلاق', 'value': 28.6, 'format': 'percent', 'previous': 25.7},
      ],
      'sections': [
        {
          'title': 'الفرص حسب المرحلة',
          'rows': [
            {'label': 'جديدة', 'count': 15, 'value': 300000, 'percent': 35.7, 'color': '#3b82f6'},
            {'label': 'تم البيع', 'count': 12, 'value': 620000, 'percent': 28.6, 'color': '#22c55e'},
            {'label': 'خسارة', 'count': 8, 'value': 150000, 'percent': 19, 'color': '#ef4444'},
          ],
        },
      ],
      'details': [
        {
          'opportunityId': 5,
          'clientName': 'أحمد محمد الرفاعي',
          'employeeName': 'محمود سامي',
          'stageName': 'تم البيع',
          'stageColor': '#22c55e',
          'expectedValue': 180000,
          'createdAt': '2026-12-10T10:00:00',
        },
      ],
    };

Map<String, dynamic> crmCalendarSnapshot() => {
      'month': '2026-12',
      'canPickEmployee': false,
      'employees': [],
      'counters': {
        'clientTasks': 3,
        'leadTasks': 2,
        'todayTasks': 2,
        'completedMonthTasks': 4,
        'totalMonthTasks': 9,
        'progressPercent': 44,
      },
      'days': [
        {
          'date': '2026-12-22',
          'events': [
            {
              'taskId': 1,
              'isLeadTask': false,
              'title': 'متابعة عميل',
              'subtitle': 'أحمد محمد الرفاعي - تأكيد موعد التسليم',
              'clientName': 'أحمد محمد الرفاعي',
              'phone': '01000000000',
              'priority': 'High',
              'status': 'Pending',
              'assignedToName': 'محمود سامي',
            },
            {
              'taskId': 1000002,
              'isLeadTask': true,
              'title': 'متابعة عميل محتمل',
              'subtitle': 'سارة محمود',
              'clientName': 'سارة محمود',
              'priority': 'Normal',
              'status': 'Pending',
              'assignedToName': 'محمود سامي',
            },
          ],
        },
      ],
    };

Map<String, dynamic> crmInteractionLogSnapshot() => {
      'items': [
        {
          'interactionId': 11,
          'clientName': 'أحمد محمد الرفاعي',
          'employeeName': 'محمود سامي',
          'sourceName': 'فيسبوك',
          'statusNameAr': 'مكالمة',
          'interactionDate': '2026-12-22T11:30:00',
          'summary': 'تم تأكيد موعد التسليم والاتفاق على الدفعة الأخيرة',
          'stageBeforeNameAr': 'قيد التفاوض',
          'stageAfterNameAr': 'تم البيع',
          'stageAfterColor': '#22c55e',
          'nextFollowUpDate': '2026-12-28',
          'isFuture': false,
        },
      ],
      'totalCount': 1,
      'stats': {
        'totalInteractions': 128,
        'todayCount': 6,
        'weekCount': 31,
        'stageChanges': 18,
        'noFollowUp': 9,
        'uniqueClients': 74,
        'futureCount': 0,
      },
      'options': {
        'employees': [
          {'id': 9, 'name': 'محمود سامي'},
        ],
        'sources': [
          {'id': 1, 'name': 'فيسبوك'},
        ],
        'statuses': [
          {'id': 1, 'name': 'مكالمة'},
        ],
      },
    };

Map<String, dynamic> crmClientFileSnapshot() => {
      'party': {
        'partyId': 44,
        'partyName': 'أحمد محمد الرفاعي',
        'phone': '01000000000',
        'city': 'القاهرة',
        'customerStage': 'عميل فعلي',
        'isB2b': false,
      },
      'permissions': {
        'canViewInvoices': true,
        'canViewQuotations': true,
        'canViewComplaints': true,
        'canViewCost': false,
      },
      'stats': {
        'opportunitiesCount': 3,
        'wonCount': 1,
        'winRate': 33,
        'pipelineValue': 240000,
        'interactionsCount': 14,
        'activeTaskCount': 2,
        'totalSales': 180000,
        'totalPaid': 120000,
        'totalRemaining': 60000,
        'lastContactDate': '2026-12-22T11:30:00',
        'nextFollowUpDate': '2026-12-28',
        'stageGroups': [
          {'name': 'تم البيع', 'color': '#22c55e', 'count': 1},
          {'name': 'قيد التفاوض', 'color': '#f59e0b', 'count': 2},
        ],
      },
      'opportunities': [],
      'interactions': [],
      'tasks': [],
      'invoices': [],
      'quotations': [],
      'complaints': [],
      'timeline': [],
    };


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('ar');
    final regular = File('assets/fonts/Cairo-Regular.ttf').readAsBytesSync();
    final bold = File('assets/fonts/Cairo-Bold.ttf').readAsBytesSync();
    final loader = FontLoader('Cairo')
      ..addFont(Future.value(ByteData.view(regular.buffer)))
      ..addFont(Future.value(ByteData.view(bold.buffer)));
    await loader.load();
    // flutter_tester lives in bin/cache/artifacts/engine/linux-x64/
    final engineDir = File(Platform.resolvedExecutable).parent.path;
    final icons = File(
      '$engineDir/../../material_fonts/MaterialIcons-Regular.otf',
    ).readAsBytesSync();
    final iconsLoader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(icons.buffer)));
    await iconsLoader.load();
    final alexandria =
        File('assets/fonts/Alexandria-Light.ttf').readAsBytesSync();
    final alexLoader = FontLoader('Alexandria')
      ..addFont(Future.value(ByteData.view(alexandria.buffer)));
    await alexLoader.load();
    _initAuth();
  });

  Future<void> snap(
    WidgetTester tester,
    Widget widget,
    String name, {
    Size size = const Size(412, 2400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(widget);
    // تحميل اللوجو فعلياً حتى لا تتسابق فكّ ترميز الصورة مع اللقطة
    await tester.runAsync(() async {
      final element = tester.element(find.byWidget(widget));
      await precacheImage(
        const AssetImage('assets/images/logo.png'),
        element,
      );
    });
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await expectLater(
      find.byWidget(widget),
      matchesGoldenFile('$name.png'),
    );
  }

  testWidgets('home dark', (tester) async {
    await snap(tester, _wrap(dark: true, child: _homeColumn(dark: true)), 'home_dark');
  });

  testWidgets('home light', (tester) async {
    await snap(tester, _wrap(dark: false, child: _homeColumn(dark: false)), 'home_light');
  });

  testWidgets('finance expenses light', (tester) async {
    await snap(
      tester,
      _wrap(
        dark: false,
        child: const Material(
          color: AppColors.classicLightBg,
          child: Padding(
            padding: EdgeInsets.all(16),
            child: FinanceCarousel(initialPage: 1),
          ),
        ),
      ),
      'finance_expenses_light',
      size: const Size(412, 320),
    );
  });

  testWidgets('finance collections light', (tester) async {
    await snap(
      tester,
      _wrap(
        dark: false,
        child: const Material(
          color: AppColors.classicLightBg,
          child: Padding(
            padding: EdgeInsets.all(16),
            child: FinanceCarousel(initialPage: 2),
          ),
        ),
      ),
      'finance_collections_light',
      size: const Size(412, 320),
    );
  });

  testWidgets('drawer dark', (tester) async {
    await snap(tester, _wrap(dark: true, child: _drawerBox(dark: true)),
        'drawer_dark');
  });

  testWidgets('drawer light', (tester) async {
    await snap(tester, _wrap(dark: false, child: _drawerBox(dark: false)),
        'drawer_light');
  });

  testWidgets('splash dark', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final widget = _wrap(dark: true, child: const SplashScreen());
    await tester.pumpWidget(widget);
    // تحميل صورة اللوجو فعلياً حتى يظهر المونوجرام داخل اللقطة الذهبية
    await tester.runAsync(() async {
      final element = tester.element(find.byType(SplashScreen));
      await precacheImage(
        const AssetImage('assets/images/logo.png'),
        element,
      );
    });
    // عند اكتمال الكلمة والخط واللمعة وقبل التلاشي الختامي
    await tester.pump(const Duration(milliseconds: 2600));
    await expectLater(find.byType(SplashScreen), matchesGoldenFile('splash_dark.png'));
    // إكمال المؤقت حتى لا يبقى Timer معلق
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('profile sheet light', (tester) async {
    await snap(
      tester,
      _wrap(
        dark: false,
        child: const Material(
          color: AppColors.classicLightBg,
          child: ProfileSheet(),
        ),
      ),
      'profile_sheet_light',
      size: const Size(412, 620),
    );
  });

  testWidgets('profile sheet dark', (tester) async {
    await snap(
      tester,
      _wrap(
        dark: true,
        child: const Material(
          color: AppColors.classicDarkBg,
          child: ProfileSheet(),
        ),
      ),
      'profile_sheet_dark',
      size: const Size(412, 620),
    );
  });

  // العمولات (المرحلة ب): لقطة ثابتة بلا شبكة — صف معتمد وصف
  // قيد الاعتماد حتى تظهر الشارات وأزرار الإجراء في الوضعين.
  // حقول الشهر والموظف تقرأ ThemeService، لذا يُضبط وضعه صراحة.
  Map<String, dynamic> commissionsSnapshot() => {
        'month': '2026-12',
        'customers': [
          {
            'AssignmentID': 11,
            'TransactionID': 901,
            'EmployeeID': 5,
            'CommissionMonth': 12,
            'CommissionYear': 2026,
            'TransactionAmount': 185000,
            'CommissionRate': 2.5,
            'CommissionAmount': 4625,
            'ApprovedBy': null,
            'ApprovedAt': null,
            'CreatedBy': 'ahmed',
            'CreatedAt': '2026-12-10T10:00:00',
            'EmployeeName': 'محمود سامي',
            'TransactionDate': '2026-12-08T00:00:00',
            'GrandTotal': 185000,
            'ClientName': 'شركة النور للتوريدات',
          },
          {
            'AssignmentID': 10,
            'TransactionID': 887,
            'EmployeeID': 7,
            'CommissionMonth': 12,
            'CommissionYear': 2026,
            'TransactionAmount': 96000,
            'CommissionRate': 3,
            'CommissionAmount': 2880,
            'ApprovedBy': 'ahmed',
            'ApprovedAt': '2026-12-05T12:00:00',
            'CreatedBy': 'ahmed',
            'CreatedAt': '2026-12-03T09:00:00',
            'EmployeeName': 'سارة فؤاد',
            'TransactionDate': '2026-12-01T00:00:00',
            'GrandTotal': 96000,
            'ClientName': 'أ. كريم حسن',
          },
        ],
        'monthly': [
          {
            'EmployeeID': 5,
            'FullName': 'محمود سامي',
            'transactionsCount': 1,
            'totalSales': 185000,
            'totalCommission': 4625,
          },
        ],
      };

  testWidgets('commissions light', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await ThemeService().setDarkMode(false);
    await snap(
      tester,
      _wrap(
        dark: false,
        child: CommissionsScreen(
          userId: 1,
          username: 'ahmed',
          debugSnapshot: commissionsSnapshot(),
        ),
      ),
      'commissions_light',
      size: const Size(412, 915),
    );
  });

  testWidgets('commissions dark', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await ThemeService().setDarkMode(true);
    await snap(
      tester,
      _wrap(
        dark: true,
        child: CommissionsScreen(
          userId: 1,
          username: 'ahmed',
          debugSnapshot: commissionsSnapshot(),
        ),
      ),
      'commissions_dark',
      size: const Size(412, 915),
    );
  });

  // ── Manufacturing goldens (branch language, both modes) ──────────────
  Map<String, dynamic> mfgStage({
    required int id,
    required String name,
    required String status,
    bool maintenance = false,
    bool canStart = false,
    String? blockedReason,
  }) =>
      {
        'stageId': id,
        'planId': maintenance ? 19 : 7,
        'planKind': maintenance ? 'Maintenance' : 'Production',
        'isMaintenance': maintenance,
        'maintenanceId': maintenance ? 2 : null,
        'maintenanceNumber': maintenance ? 'صيانة #2' : null,
        'executionOrderId': maintenance ? null : 92,
        'stageName': name,
        'stageNumber': maintenance ? 5 : 1,
        'status': status,
        'clientName': maintenance ? 'رامي منير' : 'أحمد محمد الرفاعي',
        'orderCode': maintenance ? null : 'EXE-00092',
        'number': maintenance ? 'صيانة #2' : 'EXE-00092',
        'workerName': 'محمود سامي',
        'qualityUserName': 'سارة فؤاد',
        'plannedStart': '2026-12-14',
        'plannedEnd': '2026-12-23',
        'durationDays': 10,
        'imagesCount': 4,
        'materialsCount': 3,
        'canStart': canStart,
        'blockedReason': blockedReason,
        'approvals': {
          'worker': {'done': true, 'by': 'محمود سامي'},
          'factory': {'done': false},
          'production': {'done': false},
          'execution': {'done': false},
          'quality': {'done': false},
        },
        'actions': {
          'canStart': canStart,
          'blockedReason': blockedReason,
          'canComplete': true,
          'canReportUnable': true,
          'canRequestDateChange': !maintenance,
        },
        'subStages': [
          {
            'stageName': 'نوم وسفرة',
            'plannedStart': '2026-12-14',
            'plannedEnd': '2026-12-19',
          },
        ],
      };

  Map<String, dynamic> mfgPlansSnapshot() => {
        'scope': 'all',
        'pendingDateChanges': 2,
        'counters': {
          'total': 2,
          'maintenance': 1,
          'running': 2,
          'late': 0,
          'dueThisWeek': 1,
          'awaitingApproval': 1,
          'finished': 0,
        },
        'plans': [
          {
            'planId': 7,
            'planKind': 'Production',
            'isMaintenance': false,
            'maintenanceId': null,
            'executionOrderId': 92,
            'clientName': 'أحمد محمد الرفاعي',
            'orderCode': 'EXE-00092',
            'number': 'EXE-00092',
            'invoiceNumber': 'INV-2026-00092',
            'status': 'Saved',
            'invitationStatus': 'Invited',
            'currentStageName': 'نجارة',
            'stagesCompleted': 3,
            'stagesTotal': 10,
            'stagesAwaitingApproval': 1,
            'progressPercent': 30,
            'isLate': false,
            'deliveryDate': '2027-01-20',
          },
          {
            'planId': 19,
            'planKind': 'Maintenance',
            'isMaintenance': true,
            'maintenanceId': 2,
            'maintenanceNumber': 'صيانة #2',
            'executionOrderId': null,
            'clientName': 'رامي منير',
            'orderCode': null,
            'number': 'صيانة #2',
            'invoiceNumber': null,
            'issueDescription': 'إصلاح سرير ودولاب',
            'costBearerName': 'على العميل',
            'status': 'Saved',
            'currentStageName': 'دهان',
            'stagesCompleted': 1,
            'stagesTotal': 2,
            'stagesAwaitingApproval': 0,
            'progressPercent': 50,
            'isLate': false,
            'deliveryDate': '2026-12-28',
          },
        ],
      };

  Map<String, dynamic> mfgPlanDetailSnapshot() => {
        'plan': {
          'planId': 7,
          'planKind': 'Production',
          'isMaintenance': false,
          'executionOrderId': 92,
          'clientName': 'أحمد محمد الرفاعي',
          'orderCode': 'EXE-00092',
          'number': 'EXE-00092',
          'invoiceNumber': 'INV-2026-00092',
          'status': 'Saved',
          'deliveryDate': '2027-01-20',
          'executionOrderId': 92,
          'savedBy': 'مدير الإنتاج',
          'savedAt': '2026-12-13',
        },
        'counters': {
          'stagesTotal': 2,
          'stagesCompleted': 0,
          'stagesAwaitingApproval': 0,
          'stagesAwaitingQuality': 0,
          'stagesRunning': 1,
          'stagesLate': 0,
          'progressPercent': 0,
          'currentStageName': 'نجارة',
        },
        'meeting': {
          'meetingAt': '2026-12-15 11:00',
          'canRespondMeeting': true,
          'attendees': [
            {'employeeName': 'محمود سامي', 'myStatus': 'موافق'},
            {'employeeName': 'أحمد الرفاعي', 'myStatus': 'بانتظار الرد'},
          ],
        },
        'sample': {
          'required': true,
          'stateText': 'مطلوبة',
          'note': 'قشرة أرو ودهان مطفي',
          'dueAt': '2026-12-18T10:00:00',
          'responsibleName': 'محمود سامي',
          'batchStatusText': 'أُرسلت العينتان معًا في 2026/12/14. آخر موعد للرد 2026/12/19.',
          'batch': {'status': 'Pending'},
          'permissions': {'canDecide': true},
        },
        'delivery': {
          'deliveryDate': '2027-01-20',
          'batches': [
            {'batchName': 'الدفعة الأولى', 'quantity': 6, 'deliveryDate': '2027-01-20'},
          ],
        },
        'permissions': {'canRespondMeeting': true},
        'stages': [
          mfgStage(id: 71, name: 'نجارة', status: 'Started'),
          mfgStage(
            id: 72,
            name: 'قشرة',
            status: 'Pending',
            blockedReason:
                'لا تبدأ «قشرة» قبل انتهاء واعتماد «نجارة» (لم تنتهِ بعد).',
          ),
        ],
      };

  Map<String, dynamic> mfgFollowSnapshot(String mode) => {
        'mode': mode,
        'counters': {
          'total': 2,
          'everything': 2,
          'late': 0,
          'quality': 1,
          'managers': 1,
          'running': 1,
          'maintenance': 1,
        },
        'stages': [
          mfgStage(id: 71, name: 'نجارة', status: 'Started'),
          mfgStage(
            id: 81,
            name: 'دهان',
            status: 'Pending',
            maintenance: true,
            canStart: true,
          ),
        ],
        'departments': [
          {
            'stageName': 'نجارة',
            'responsibleName': 'محمود سامي',
            'counters': {
              'total': 1,
              'running': 1,
              'late': 0,
              'upcoming': 0,
              'maintenance': 0,
            },
            'rows': [mfgStage(id: 71, name: 'نجارة', status: 'Started')],
          },
        ],
      };

  // ── Merged cost sheet «المنتج بالكامل» goldens (both modes) ───
  // أرقام المثال المحسوب يدويًا في اختبارات الـAPI نفسها (Premium:
  // مباشر 265، أساس 290، إجمالي 387.98) حتى تبقى اللقطة شاهدًا
  // على الحساب لا مجرد شكل.
  Map<String, dynamic> mergedCostSnapshot() => {
        'productId': 5075,
        'productName': 'كنبة ثلاثية',
        'readOnly': true,
        'hasData': true,
        'components': [
          {'componentId': 11, 'name': 'هيكل', 'quantity': 3},
          {'componentId': 12, 'name': 'وسائد', 'quantity': 2},
        ],
        'tiers': {
          'CClass': {
            'label': 'ستاندرد',
            'hasData': true,
            'packaging': 0,
            'internalTransport': 0,
            'delivery': 0,
            'lines': [
              {
                'name': 'قماش',
                'statement': '',
                'notes': '',
                'quantity': 0,
                'amount': 40,
              },
            ],
            'totals': {
              'direct': 40,
              'base': 40,
              'indirect': 6,
              'profit': 2.3,
              'deviation': 0.8,
              'total': 49.1,
            },
          },
          'Premium': {
            'label': 'بريميوم',
            'hasData': true,
            'packaging': 16,
            'internalTransport': 9,
            'delivery': 32,
            'lines': [
              {
                'name': 'قماش',
                'statement': 'قطن',
                'notes': '',
                'quantity': 3,
                'amount': 130,
              },
              {
                'name': 'نجارة',
                'statement': '',
                'notes': '',
                'quantity': 0,
                'amount': 60,
              },
              {
                'name': 'دهان',
                'statement': '',
                'notes': '',
                'quantity': 0,
                'amount': 60,
              },
              {
                'name': 'إسفنج',
                'statement': '',
                'notes': '',
                'quantity': 0,
                'amount': 15,
              },
            ],
            'totals': {
              'direct': 265,
              'base': 290,
              'indirect': 43.5,
              'profit': 16.68,
              'deviation': 5.8,
              'total': 387.98,
            },
          },
          'Elite': {
            'label': 'إيليت',
            'hasData': true,
            'packaging': 22,
            'internalTransport': 12,
            'delivery': 40,
            'lines': [
              {
                'name': 'قماش',
                'statement': 'قطن',
                'notes': '',
                'quantity': 3,
                'amount': 180,
              },
              {
                'name': 'نجارة',
                'statement': '',
                'notes': '',
                'quantity': 0,
                'amount': 80,
              },
              {
                'name': 'دهان',
                'statement': '',
                'notes': '',
                'quantity': 0,
                'amount': 75,
              },
              {
                'name': 'إسفنج',
                'statement': '',
                'notes': '',
                'quantity': 0,
                'amount': 20,
              },
            ],
            'totals': {
              'direct': 355,
              'base': 389,
              'indirect': 58.35,
              'profit': 22.37,
              'deviation': 7.78,
              'total': 517.5,
            },
          },
        },
      };


  // ── Maintenance goldens (Module H, branch language, both modes) ─────
  Map<String, dynamic> maintOrderRow() => {
        'maintenanceId': 2,
        'partyName': 'رامي منير',
        'productName': 'دولاب ملابس',
        'issueDescription': 'ضلفة الدولاب لا تُغلق بإحكام',
        'status': 'InProgress',
        'statusName': 'قيد الصيانة',
        'source': 'Complaint',
        'sourceName': 'شكوى',
        'costBearer': 'Client',
        'costBearerName': 'على العميل',
        'reasonClass': 'ManufacturingDefect',
        'reasonClassName': 'عيب تصنيع',
        'transactionRef': 'INV-2026-00098',
        'quantity': 1,
        'dueDate': '2026-12-28',
        'dueState': {'kind': 'dueSoon', 'days': 2},
        'ageDays': 5,
        'handledByEmployeeName': 'محمود سامي',
        'repairCost': 4500,
        'quoteAmount': 8000,
        'planId': 19,
      };

  Map<String, dynamic> maintOrdersSnapshot() => {
        'rows': [
          maintOrderRow(),
          {
            'maintenanceId': 3,
            'partyName': 'أحمد عادل سليمان',
            'productName': 'سرير',
            'issueDescription': 'كسر في قاعدة السرير',
            'status': 'Pending',
            'statusName': 'بانتظار الصيانة',
            'source': 'Direct',
            'sourceName': 'مباشر',
            'costBearer': 'Company',
            'costBearerName': 'على الشركة',
            'transactionRef': 'INV-2026-00071',
            'quantity': 1,
            'dueDate': '2026-12-20',
            'dueState': {'kind': 'overdue', 'days': 2},
            'ageDays': 9,
          },
        ],
        'counters': {
          'inLoop': 8,
          'ready': 2,
          'blocked': 1,
          'overdue': 1,
          'pendingPenalty': 3,
          'pendingQuote': 1,
        },
        'capabilities': {'canCreateMaintenanceOrder': true},
      };

  Map<String, dynamic> maintOrderDetailSnapshot() => {
        'order': {
          ...maintOrderRow(),
          'createdAt': '2026-12-21T10:00:00',
          'createdBy': 'ahmed',
          'quoteStatus': 'Approved',
          'quoteStatusName': 'وافق العميل',
          'maintenanceInvoiceRef': 'INV-2026-00098',
          'maintenanceInvoiceRemaining': 0,
          'costLines': [
            {
              'id': 1,
              'lineType': 'Materials',
              'lineTypeName': 'خامات',
              'description': 'مفصلات ألماني',
              'amount': 1800,
              'createdBy': 'ahmed',
              'createdAt': '2026-12-21',
            },
            {
              'id': 2,
              'lineType': 'Labor',
              'lineTypeName': 'مصنعية',
              'amount': 2700,
              'createdBy': 'ahmed',
              'createdAt': '2026-12-22',
            },
          ],
          'costLinesTotal': 4500,
          'actions': {
            'canReady': true,
            'canUnrepairable': true,
            'canEditCost': true,
            'canViewPlan': true,
          },
        },
        'capabilities': {'canSeeRepairCost': true},
      };

  Map<String, dynamic> maintPlanSnapshot() => {
        'plan': {
          'planId': 19,
          'maintenanceId': 2,
          'isMaintenance': true,
          'badge': 'صيانة',
          'clientName': 'رامي منير',
          'issue': 'ضلفة الدولاب لا تُغلق بإحكام',
          'costBearerName': 'على العميل',
          'dueDate': '2026-12-28',
          'orderStatus': 'InProgress',
          'stages': [
            {
              'stageId': 191,
              'planId': 19,
              'stageName': 'نجارة',
              'sortOrder': 1,
              'status': 'Done',
              'workerName': 'محمود سامي',
              'qualityUserName': 'سارة فؤاد',
              'plannedStart': '2026-12-15',
              'plannedEnd': '2026-12-17',
              'durationDays': 3,
              'actualStart': '2026-12-15T09:00:00',
              'actualEnd': '2026-12-17T15:00:00',
              'qualityStatus': 'Approved',
              'qualityBy': 'سارة فؤاد',
              'productionApprovedBy': 'مدير الإنتاج',
              'productionApprovedAt': '2026-12-17T16:00:00',
              'actions': {'canApproveFactory': true},
            },
            {
              'stageId': 192,
              'planId': 19,
              'stageName': 'دهان',
              'sortOrder': 5,
              'status': 'Started',
              'workerName': 'كريم حسن',
              'qualityUserName': 'سارة فؤاد',
              'plannedStart': '2026-12-19',
              'plannedEnd': '2026-12-24',
              'durationDays': 6,
              'actualStart': '2026-12-19T09:00:00',
              'qualityStatus': 'Pending',
              'actions': {'canFinish': true, 'isWorker': true},
            },
          ],
        },
        'capabilities': {'canViewMaintenancePlan': true},
      };

  Map<String, dynamic> factoryReportsSnapshot() => {
        'preset': 'month',
        'from': '2026-12-01',
        'to': '2026-12-22',
        'selectedKey': 'delays',
        'center': {
          'showDashboard': true,
          'gates': {'profitability': true},
          'latePlans': 1,
          'pendingApprovals': 1,
          'deliveriesThisWeek': 1,
          'lateSamples': 1,
          'lateKpi': {
            'chip': 'أقدمها 2 يومًا',
            'sub': 'أقدمها: عميل متأخر — موعد 2026/12/20',
            'spark': [0, 0, 1, 0, 2, 0, 1, 0, 0, 1, 0, 2, 1, 1],
          },
          'pendingKpi': {
            'chip': 'أقدمها منذ 1 يوم',
            'sub': 'دهانات (1)',
            'spark': [0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 1, 0],
          },
          'deliveriesKpi': {
            'chip': '1 على الموعد',
            'sub': 'أقرب تسليم: عميلة في الموعد — الأحد 2026/12/27',
            'spark': [0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1],
          },
          'samplesKpi': {
            'chip': 'جزاء يقترب',
            'sub': 'عميلة في الموعد — بانتظار قرار العميل',
            'spark': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1],
          },
          'pulse': [
            for (var i = 0; i < 14; i++)
              {
                'label': i == 13 ? 'اليوم' : 'الأربعاء',
                'date': '2026-12-${(9 + i).toString().padLeft(2, '0')}',
                'started': i % 3,
                'completed': i % 2,
                'isToday': i == 13,
              },
          ],
          'heat': [
            {
              'dept': 'نجارة',
              'counts': [2, 3, 1, 0],
              'percents': [67, 100, 33, 0],
            },
            {
              'dept': 'دهانات',
              'counts': [1, 2, 2, 1],
              'percents': [33, 67, 67, 33],
            },
          ],
          'heatBusiest': 'الأعلى: نجارة',
          'weekDays': ['السبت', 'الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة'],
          'weekLabel': '2026/12/19 — 2026/12/25',
          'todayPct': 50,
          'gantt': [
            {
              'stage': 'نجارة',
              'client': 'عميل متأخر',
              'orderCode': 'EXE-00007',
              'startPct': 0,
              'widthPct': 43,
              'label': 'نجارة — متأخر 3 يوم',
              'tone': 'red',
              'link': {'kind': 'plan', 'planId': 10},
            },
            {
              'stage': 'دهانات',
              'client': 'صيانة — عميل الصيانة',
              'orderCode': 'صيانة #2',
              'startPct': 14,
              'widthPct': 71,
              'label': 'دهانات — تنتهي الخميس',
              'tone': 'teal',
              'link': {'kind': 'maintenancePlan', 'planId': 19},
            },
          ],
          'decisions': [
            {
              'title': 'خطة تجاوزت التسليم 2 يومًا',
              'detail': 'عميل متأخر — نجارة، المسؤول عامل النجارة',
              'chip': 'عاجل',
              'tone': 'red',
              'reportKey': 'delays',
              'status': 'متأخر',
            },
            {
              'title': '1 مرحلة بانتظار الاعتماد',
              'detail': 'أقدمها دهانات منذ 1 يوم — الاعتماد يفتح ما بعدها',
              'chip': 'اليوم',
              'tone': 'warn',
              'reportKey': 'stages',
              'status': 'بانتظار الاعتماد',
            },
          ],
          'reports': [
            {
              'key': 'stages',
              'title': 'إنتاجية كل مرحلة',
              'restricted': false,
              'description': 'خطط منتهية ومتأخرة، ومتوسط أيام المرحلة مقابل حدها الأقصى.',
              'indicator': 'الأكثر تأخيرًا: نجارة (1)',
              'columns': ['المرحلة', 'الكل', 'منتهية', 'متأخرة'],
              'rows': [
                {
                  'cells': ['نجارة', '3', '1', '1'],
                  'link': {'kind': 'stageFollow'},
                },
              ],
              'deptOptions': ['نجارة', 'دهانات'],
              'responsibleOptions': ['عامل النجارة'],
              'statusOptions': ['لم تبدأ', 'قيد التشغيل', 'متأخرة'],
              'miniKind': 'bars',
              'bars': [
                {'label': 'نجارة', 'value': 5, 'display': 'نجارة 5.0 يوم', 'tone': 'red'},
                {'label': 'دهانات', 'value': 2, 'display': 'دهانات 2.0 يوم', 'tone': 'teal'},
              ],
              'segments': [],
              'statLines': [],
            },
            {
              'key': 'delays',
              'title': 'تأخير العملاء',
              'restricted': false,
              'description': 'خطط تجاوزت موعد التسليم بسبب كل تأخير ومسؤوله.',
              'indicator': '1 خطط متأخرة — أقدمها 2 يومًا',
              'columns': ['العميل', 'أمر التنفيذ', 'الفاتورة', 'موعد التسليم', 'أيام التأخير', 'المرحلة الحالية', 'المسؤول', 'سبب التأخير', 'الحالة'],
              'rows': [
                {
                  'cells': ['عميل متأخر', 'EXE-00007', 'INV-2026-00076', '2026/12/20', '2', 'نجارة', 'عامل النجارة', 'نقص خشب', 'متأخر'],
                  'link': {'kind': 'plan', 'planId': 10},
                },
              ],
              'deptOptions': ['نجارة'],
              'responsibleOptions': ['عامل النجارة'],
              'statusOptions': ['متأخر', 'يستحق خلال أسبوع', 'في الموعد'],
              'miniKind': 'stats',
              'bars': [],
              'segments': [],
              'statLines': [
                {'label': 'أقدم خطة متأخرة', 'value': '2 يوم', 'tone': 'red'},
                {'label': 'متوسط التأخير', 'value': '2.0 يوم', 'tone': ''},
              ],
            },
            {
              'key': 'maintenance',
              'title': 'الصيانة والجزاءات',
              'restricted': true,
              'description': 'تكلفة صيانة الشركة شهريًا، وأكثر المتسببين وأسباب الخطأ.',
              'indicator': 'على الشركة: 1 أوامر بتكلفة 4,500 ج.م',
              'columns': ['أمر الصيانة', 'العميل', 'التكلفة'],
              'rows': [
                {
                  'cells': ['صيانة #2', 'عميل الصيانة', 'محجوبة'],
                  'link': {'kind': 'maintenance'},
                },
              ],
              'deptOptions': ['عيب تصنيع'],
              'responsibleOptions': [],
              'statusOptions': ['قيد الصيانة'],
              'miniKind': 'stats',
              'bars': [],
              'segments': [],
              'statLines': [
                {'label': 'أوامر على الشركة هذا الشهر', 'value': '1', 'tone': ''},
                {'label': 'أوامر مفتوحة', 'value': '1', 'tone': ''},
              ],
            },
            {
              'key': 'profit',
              'title': 'ربحية الفاتورة بعد الصيانة',
              'restricted': true,
              'description': 'ربح كل فاتورة وعميل ومنتج بعد تحميل صيانة الشركة.',
              'indicator': 'ربح 82,000 − صيانة 4,500 = 77,500 ج.م',
              'columns': ['العميل', 'الفاتورة', 'الربح بعد الصيانة'],
              'rows': [
                {
                  'cells': ['عميل متأخر', 'INV-2026-00076', '77,500'],
                  'link': {'kind': 'plan', 'planId': 10},
                },
              ],
              'deptOptions': ['نجارة'],
              'responsibleOptions': ['مندوب المبيعات'],
              'statusOptions': ['مدفوعة جزئياً'],
              'miniKind': 'bars',
              'bars': [
                {'label': 'INV-2026-00076', 'value': 77500, 'display': 'INV-2026-00076: 77,500', 'tone': 'gold'},
              ],
              'segments': [],
              'statLines': [],
            },
          ],
        },
      };

  Map<String, dynamic> productionDashboardSnapshot(String view) => {
        'view': view,
        'dashboard': {
          'today': '2026-12-22',
          'counts': {'running': 2, 'quality': 1, 'late': 1, 'all': 3},
          'bottleneck': 'نجارة متأخرة في 1 أمر',
          'openExcuses': 1,
          'loads': [
            {'name': 'عامل النجارة', 'count': 1},
            {'name': 'عامل الدهانات', 'count': 1},
          ],
          'qualityOptions': ['مسؤول الجودة'],
          'stageColumns': ['نجارة', 'دهانات'],
          'rows': [
            {
              'orderId': 7,
              'executionOrderId': 7,
              'planId': 10,
              'isMaintenance': false,
              'number': 'EXE-00007',
              'invoiceNumber': 'INV-2026-00076',
              'customerName': 'عميل متأخر',
              'dueDate': '2026-12-20',
              'currentStage': 'نجارة',
              'state': 'قيد التشغيل',
              'stageCount': 2,
              'passed': 0,
              'ring': 0,
              'parallel': false,
              'late': true,
              'remainText': 'متأخر 2 يوم',
              'alert': 'مرحلة قيد التشغيل تجاوزت نهايتها بـ 3 يوم',
              'sentence': 'أمر عميل متأخر الآن في مرحلة نجارة، اكتمل 0 من 2 من المراحل، متأخر 2 يوم عن التنفيذ.',
              'workerLine': 'الموظف: عامل النجارة · الجودة: مسؤول الجودة',
              'people': 'عامل النجارة مسؤول الجودة',
              'excuseCount': 1,
              'qualityNames': ['مسؤول الجودة'],
              'laneCount': 1,
              'showToday': true,
              'todayPct': 87.5,
              'duePct': 62.5,
              'ticks': ['15/12', '17/12', '19/12', '20/12', '22/12'],
              'bars': [
                {
                  'index': 1, 'stageId': 1, 'name': 'نجارة', 'css': 'late',
                  'lane': 0, 'fill': 100, 'leftPct': 0, 'widthPct': 62.5,
                  'startText': '2026/12/15', 'endText': '2026/12/19',
                  'plannedStart': '2026-12-15', 'plannedEnd': '2026-12-19',
                  'stateText': 'متأخرة وما زالت قيد التشغيل',
                  'worker': 'عامل النجارة', 'quality': 'مسؤول الجودة',
                  'lateText': 'متأخرة 3 يوم عن نهايتها',
                },
                {
                  'index': 2, 'stageId': 2, 'name': 'دهانات', 'css': 'wait',
                  'lane': 0, 'fill': 100, 'leftPct': 62.5, 'widthPct': 37.5,
                  'startText': '2026/12/20', 'endText': '2026/12/22',
                  'plannedStart': '2026-12-20', 'plannedEnd': '2026-12-22',
                  'stateText': 'بانتظار الجودة',
                  'worker': 'عامل الدهانات', 'quality': 'مسؤول الجودة',
                  'lateText': '',
                },
              ],
            },
            {
              'orderId': -2,
              'maintenanceId': 2,
              'planId': 19,
              'isMaintenance': true,
              'number': 'صيانة #2',
              'customerName': 'صيانة — عميل الصيانة',
              'dueDate': '2026-12-28',
              'currentStage': 'دهانات',
              'state': 'قيد التشغيل',
              'stageCount': 2,
              'passed': 1,
              'ring': 50,
              'parallel': false,
              'late': false,
              'remainText': 'باقي 6 يوم',
              'alert': '',
              'sentence': 'صيانة صيانة — عميل الصيانة الآن في مرحلة دهانات، اكتمل 1 من 2 من المراحل، باقي 6 يوم على التنفيذ.',
              'workerLine': 'الموظف: عامل الدهانات · الجودة: مسؤول الجودة',
              'people': 'عامل الدهانات مسؤول الجودة',
              'excuseCount': 0,
              'qualityNames': ['مسؤول الجودة'],
              'laneCount': 1,
              'showToday': true,
              'todayPct': 50,
              'duePct': 92,
              'ticks': ['15/12', '18/12', '21/12', '24/12', '28/12'],
              'bars': [
                {
                  'index': 1, 'stageId': 4, 'name': 'نجارة', 'css': 'done',
                  'lane': 0, 'fill': 100, 'leftPct': 0, 'widthPct': 21,
                  'startText': '2026/12/15', 'endText': '2026/12/17',
                  'plannedStart': '2026-12-15', 'plannedEnd': '2026-12-17',
                  'stateText': 'اكتملت واعتُمدت',
                  'worker': 'عامل النجارة', 'quality': 'مسؤول الجودة',
                  'lateText': '',
                },
                {
                  'index': 2, 'stageId': 5, 'name': 'دهانات', 'css': 'live',
                  'lane': 0, 'fill': 55, 'leftPct': 28, 'widthPct': 43,
                  'startText': '2026/12/19', 'endText': '2026/12/24',
                  'plannedStart': '2026-12-19', 'plannedEnd': '2026-12-24',
                  'stateText': 'قيد التشغيل',
                  'worker': 'عامل الدهانات', 'quality': 'مسؤول الجودة',
                  'lateText': '',
                },
              ],
            },
          ],
        },
      };

  Map<String, dynamic> stageManagementSnapshot() => {
        'catalog': {
          'ready': true,
          'staff': [
            {'employeeId': 12, 'label': 'عامل النجارة — نجارة'},
            {'employeeId': 13, 'label': 'مسؤول الجودة — جودة'},
          ],
          'stages': [
            {
              'id': 1, 'name': 'نجارة', 'standardDays': 7, 'sortOrder': 1,
              'defaultResponsibleEmployeeId': 59,
              'defaultQualityEmployeeId': 13,
            },
            {
              'id': 2, 'name': 'دهانات', 'standardDays': null, 'sortOrder': 2,
              'defaultResponsibleEmployeeId': 12,
              'defaultQualityEmployeeId': null,
            },
          ],
        },
      };

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';
    testWidgets('merged cost sheet $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: ProductCostMergedScreen(
            productId: 5075,
            productName: 'كنبة ثلاثية',
            initialTier: 'Premium',
            debugSnapshot: mergedCostSnapshot(),
          ),
        ),
        'merged_cost_sheet_$suffix',
        size: const Size(412, 1600),
      );
    });
    testWidgets('factory reports $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: FactoryReportsScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: factoryReportsSnapshot(),
          ),
        ),
        'factory_reports_$suffix',
        size: const Size(412, 2800),
      );
    });

    testWidgets('production dashboard cards $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: ProductionDashboardScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: productionDashboardSnapshot('cards'),
          ),
        ),
        'production_dashboard_cards_$suffix',
        size: const Size(412, 1600),
      );
    });

    testWidgets('production dashboard board $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: ProductionDashboardScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: productionDashboardSnapshot('board'),
          ),
        ),
        'production_dashboard_board_$suffix',
        size: const Size(412, 1600),
      );
    });


    testWidgets('production dashboard calendar $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: ProductionDashboardScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: productionDashboardSnapshot('calendar'),
          ),
        ),
        'production_dashboard_calendar_$suffix',
        size: const Size(412, 1600),
      );
    });

    testWidgets('production dashboard timeline $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: ProductionDashboardScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: productionDashboardSnapshot('timeline'),
          ),
        ),
        'production_dashboard_timeline_$suffix',
        size: const Size(412, 1600),
      );
    });

    testWidgets('stage management $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: StageManagementScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: stageManagementSnapshot(),
          ),
        ),
        'stage_management_$suffix',
        size: const Size(412, 1200),
      );
    });

  }

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';
    testWidgets('manufacturing plans $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: ManufacturingPlansScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: mfgPlansSnapshot(),
          ),
        ),
        'manufacturing_plans_$suffix',
        size: const Size(412, 915),
      );
    });

    testWidgets('plan detail $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: PlanDetailScreen(
            planId: 7,
            userId: 1,
            username: 'ahmed',
            debugSnapshot: mfgPlanDetailSnapshot(),
          ),
        ),
        'plan_detail_$suffix',
        size: const Size(412, 1600),
      );
    });

    testWidgets('stage follow $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: StageFollowScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: mfgFollowSnapshot('follow'),
          ),
        ),
        'stage_follow_$suffix',
        size: const Size(412, 915),
      );
    });

    testWidgets('department plan $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: StageFollowScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: mfgFollowSnapshot('department'),
          ),
        ),
        'department_plan_$suffix',
        size: const Size(412, 915),
      );
    });

    testWidgets('stage images $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: StageImagesScreen(
            stageId: 71,
            stageName: 'نجارة',
            debugSnapshot: {
              'canManage': true,
              'slots': [
                {'slotKey': 'wardrobe', 'slotName': 'دولاب', 'images': []},
                {'slotKey': 'bed', 'slotName': 'سرير', 'images': []},
              ],
            },
          ),
        ),
        'stage_images_$suffix',
        size: const Size(412, 915),
      );
    });

    testWidgets('stage materials $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: StageMaterialsScreen(
            stageId: 71,
            stageName: 'نجارة',
            debugSnapshot: {
              'canEdit': true,
              'materials': [
                {
                  'materialName': 'خشب زان',
                  'quantity': 12,
                  'unit': 'لوح',
                  'status': 'مطلوبة',
                  'ownerName': 'محمود سامي',
                },
              ],
            },
          ),
        ),
        'stage_materials_$suffix',
        size: const Size(412, 915),
      );
    });

    // ── Module C goldens: execution orders, review, sheet ────────
    Map<String, dynamic> executionOrdersSnapshot() => {
          'counts': {
            'all': 3,
            'running': 1,
            'partial': 1,
            'done': 0,
            'waiting': 1,
          },
          'permissions': {'canApprove': true},
          'rows': [
            {
              'invoiceId': 92,
              'partyId': 5,
              'partyName': 'أحمد محمد الرفاعي',
              'invoiceNumber': 'INV-2026-00092',
              'itemCount': 4,
              'designName': 'مايا أحمد محمود',
              'executionName': 'حنان عزيز زكي',
              'salesName': 'سارة فؤاد',
              'invoiceDate': '2026-12-10',
              'deliveryDate': '2027-01-20',
              'approved': true,
              'approvedAt': '2026-12-12',
              'stateText': 'جارٍ',
              'late': false,
            },
            {
              'invoiceId': 98,
              'partyId': 9,
              'partyName': 'رامي منير',
              'invoiceNumber': 'INV-2026-00098',
              'itemCount': 2,
              'designName': null,
              'executionName': null,
              'salesName': 'غير مسجّل',
              'invoiceDate': '2026-12-21',
              'deliveryDate': '2026-12-28',
              'approved': false,
              'stateText': 'بانتظار الاعتماد',
              'late': true,
            },
          ],
        };

    Map<String, dynamic> executionDetailSnapshot() => {
          'invoice': {
            'invoiceId': 92,
            'partyId': 5,
            'partyName': 'أحمد محمد الرفاعي',
            'partyPhone': '01000000000',
            'invoiceNumber': 'INV-2026-00092',
            'invoiceDate': '2026-12-10',
            'deliveryDate': '2027-01-20',
            'itemCount': 2,
            'longestPeriod': 39,
          },
          'people': {
            'designName': 'مايا أحمد محمود',
            'executionName': 'حنان عزيز زكي',
            'salesName': 'سارة فؤاد',
            'executionEmployeeId': 20,
          },
          'order': {
            'executionOrderId': 92,
            'status': 'Approved',
            'createdBy': 'sales1',
            'createdAt': '2026-12-12T10:00:00',
            'periodDays': 39,
            'dueDate': '2027-01-20',
          },
          'stateText': 'أمر معتمد',
          'finished': false,
          'changePending': false,
          'sample': {
            'required': true,
            'stateText': 'مطلوبة',
            'note': 'قشرة أرو ودهان مطفي',
            'dueAt': '2026-12-17T10:00:00',
            'responsibleName': 'حنان عزيز زكي',
            'batchStatusText': 'لم تُرسل العينات.',
            'permissions': {'canSend': true},
          },
          'lines': [
            {
              'detailId': 1,
              'productId': 11,
              'productName': 'دولاب ملابس',
              'alternativeName': null,
              'quantity': 1,
              'periodDays': 39,
              'specSnapshot': 'القشرة: أرو | الدهان: مطفي',
              'componentSnapshot': 'باب × 2، جسم × 1',
              'deliveryDateIsCustom': false,
              'frozenText': 'مثبتة عند الاعتماد',
            },
          ],
          'permissions': {
            'canApprove': false,
            'canRequestChange': true,
            'canAssignExecution': false,
            'isDesignSeat': false,
          },
        };

    Map<String, dynamic> reviewSnapshot() => {
          'ready': true,
          'invoice': {
            'invoiceId': 92,
            'partyId': 5,
            'partyName': 'أحمد محمد الرفاعي',
            'invoiceNumber': 'INV-2026-00092',
            'invoiceDate': '2026-12-10',
          },
          'invoices': [
            {
              'invoiceId': 92,
              'invoiceNumber': 'INV-2026-00092',
              'itemCount': 4,
            },
            {
              'invoiceId': 93,
              'invoiceNumber': 'INV-2026-00093',
              'itemCount': 1,
            },
          ],
          'people': {
            'designName': 'مايا أحمد محمود',
            'executionName': 'حنان عزيز زكي',
            'salesName': 'سارة فؤاد',
          },
          'products': [
            {'productName': 'دولاب ملابس', 'quantity': 1},
            {'productName': 'سرير', 'quantity': 2},
          ],
          'phase': 'WaitingManagers',
          'phaseText': 'بانتظار مدير المصنع ومدير الإنتاج',
          'roundNo': 1,
          'factoryCloseText': 'اعتماد مبدئي',
          'productionCloseText': 'لم يُغلق',
          'closed': false,
          'entries': [
            {
              'reviewId': 1,
              'roundNo': 1,
              'kindText': 'إنهاء المراجعة',
              'body': 'راجعت المواصفات والمقاسات.',
              'createdBy': 'execution1',
              'createdAt': '2026-12-11T10:00:00',
              'affectsCost': false,
            },
            {
              'reviewId': 2,
              'roundNo': 1,
              'kindText': 'اعتماد مبدئي',
              'body': 'اعتماد مبدئي.',
              'createdBy': 'factorymgr',
              'createdAt': '2026-12-11T12:00:00',
              'affectsCost': false,
            },
          ],
          'actions': {
            'canCloseProduction': true,
            'canNote': true,
            'canComment': true,
          },
        };

    Map<String, dynamic> sheetSnapshot() => {
          'invoice': {
            'invoiceId': 92,
            'invoiceNumber': 'INV-2026-00092',
            'approvalDate': '2026-12-10',
            'deliveryDate': '2027-01-20',
            'manufacturingDays': 39,
          },
          'customer': {
            'name': 'أحمد محمد الرفاعي',
            'phone': '01000000000',
            'address': 'المعادي - القاهرة',
            'receiveAddress': 'القاهرة - المعادي',
          },
          'people': {
            'designName': 'مايا أحمد محمود',
            'executionName': 'حنان عزيز زكي',
            'salesName': 'سارة فؤاد',
          },
          'products': [
            {
              'index': 1,
              'productId': 11,
              'code': 'P-11',
              'name': 'دولاب ملابس',
              'description': 'دولاب بقشرة أرو',
              'manufacturingDescription': 'تجميع على مراحل',
              'quantityText': '1',
              'componentsText': 'مكونان',
              'variableRows': [
                {'label': 'القشرة', 'value': 'أرو'},
              ],
              'pieces': [
                {
                  'name': 'باب',
                  'quantityText': '2',
                  'size': '200 × 60 سم',
                  'variables': 'القشرة: أرو',
                  'exclusions': '',
                  'variableRows': [],
                  'finalImages': [],
                  'drawingImages': [],
                  'manufacturingImages': [],
                },
              ],
              'alternatives': [],
              'inquiries': [],
              'missingSize': false,
            },
          ],
          'approvalTexts': [
            'تم الاطلاع و الموافقة علي امر التشغيل ورقيا او pdf و لا يحق للعميل اجراء أي تعديل بعد الموافق علي ال job order',
            'ينطبق على job order  الشروط و الاحكام المرفقة في التعاقد',
          ],
        };

    testWidgets('execution orders $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: ExecutionOrdersScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: executionOrdersSnapshot(),
          ),
        ),
        'execution_orders_$suffix',
        size: const Size(412, 1200),
      );
    });

    testWidgets('execution order detail $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: ExecutionOrderDetailScreen(
            invoiceId: 92,
            userId: 1,
            username: 'ahmed',
            debugSnapshot: executionDetailSnapshot(),
          ),
        ),
        'execution_order_detail_$suffix',
        size: const Size(412, 1600),
      );
    });

    testWidgets('job order review $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: JobOrderReviewScreen(
            invoiceId: 92,
            userId: 1,
            username: 'ahmed',
            debugSnapshot: reviewSnapshot(),
          ),
        ),
        'job_order_review_$suffix',
        size: const Size(412, 1600),
      );
    });

    testWidgets('job order sheet $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: JobOrderSheetScreen(
            invoiceId: 92,
            userId: 1,
            username: 'ahmed',
            debugSnapshot: sheetSnapshot(),
          ),
        ),
        'job_order_sheet_$suffix',
        size: const Size(412, 1400),
      );
    });

    testWidgets('date change requests $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: DateChangeRequestsScreen(
            debugSnapshot: {
              'requests': [
                {
                  'requestId': 3,
                  'clientName': 'أحمد محمد الرفاعي',
                  'stageName': 'نجارة',
                  'oldStart': '2026-12-14',
                  'oldEnd': '2026-12-23',
                  'newStart': '2026-12-16',
                  'newEnd': '2026-12-25',
                  'reason': 'تأخر توريد الخشب',
                  'requestedBy': 'محمود سامي',
                  'status': 'بانتظار القرار',
                },
              ],
            },
          ),
        ),
        'date_change_requests_$suffix',
        size: const Size(412, 915),
      );
    });
  }
  // ── Factory materials goldens (branch language, both modes) ─────────
  // لقطات ثابتة للاختبار فقط؛ أرقام الشاشات الحية تأتي من الخادم.
  Map<String, dynamic> matPermissions() => {
        'canManageCatalog': true,
        'canViewDesignation': true,
        'isAdmin': true,
        'canCreatePurchaseRequest': true,
        'canWritePurchaseInvoices': true,
        'canViewCatalog': true,
        'canViewStock': true,
        'canViewPurchaseInvoices': true,
        'canReceive': true,
      };

  Map<String, dynamic> matDashboardSnapshot() => {
        'permissions': matPermissions(),
        'summary': {
          'activeMaterials': 24,
          'designatedWarehouses': 2,
          'lowStockCount': 3,
          'pendingFactoryReview': 2,
          'pendingApproval': 1,
          'approvedWithRemaining': 4,
          'pendingReceipts': 2,
          'monthPurchasesCount': 5,
          'monthPurchasesTotal': 184500,
          'stockValue': 920000,
        },
      };

  Map<String, dynamic> matCatalogSnapshot() => {
        'permissions': matPermissions(),
        'materials': [
          {
            'materialId': 1,
            'code': 'M-0001',
            'name': 'خشب زان',
            'unit': 'لوح',
            'minLevel': 10,
            'isActive': true,
            'notes': 'درجة أولى',
          },
          {
            'materialId': 2,
            'code': 'M-0002',
            'name': 'دهان أبيض',
            'unit': 'جالون',
            'minLevel': 4,
            'isActive': true,
          },
        ],
        'factoryWarehouses': [
          {
            'warehouseId': 3,
            'warehouseName': 'مخزن خامات المصنع',
            'location': 'المصنع',
            'isDesignated': true,
          },
          {
            'warehouseId': 4,
            'warehouseName': 'مخزن الدهانات',
            'location': 'المصنع',
            'isDesignated': false,
          },
        ],
      };

  Map<String, dynamic> matStockSnapshot() => {
        'permissions': matPermissions(),
        'warehouses': [
          {'warehouseId': 3, 'warehouseName': 'مخزن خامات المصنع'},
          {'warehouseId': 4, 'warehouseName': 'مخزن الدهانات'},
        ],
        'stock': {
          'stockValue': 920000,
          'levels': [
            {
              'materialCode': 'M-0001',
              'materialName': 'خشب زان',
              'unit': 'لوح',
              'quantity': 8,
              'minLevel': 10,
              'isLow': true,
              'lastUpdatedAt': '2026-12-20',
            },
            {
              'materialCode': 'M-0002',
              'materialName': 'دهان أبيض',
              'unit': 'جالون',
              'quantity': 22,
              'minLevel': 4,
              'isLow': false,
              'lastUpdatedAt': '2026-12-21',
            },
          ],
          'movements': [
            {
              'materialCode': 'M-0001',
              'materialName': 'خشب زان',
              'unit': 'لوح',
              'quantity': 20,
              'transactionType': 'In',
              'referenceType': 'MaterialPurchaseReceipt',
              'referenceId': 12,
              'movementDate': '2026-12-20',
              'createdBy': 'أمين المخزن',
              'unitPrice': 1500,
              'totalAmount': 30000,
            },
          ],
        },
      };

  Map<String, dynamic> matRequestsSnapshot() => {
        'permissions': matPermissions(),
        'requests': [
          {
            'requestId': 7,
            'requestNumber': 'PR-2026-0007',
            'status': 'PendingApproval',
            'requestingDepartment': 'النجارة',
            'requestedBy': 'محمود سامي',
            'warehouseName': 'مخزن خامات المصنع',
            'linesCount': 2,
            'requestedTotal': 30,
            'approvedTotal': 0,
            'remainingApprovedTotal': 0,
            'createdAt': '2026-12-20',
          },
          {
            'requestId': 6,
            'requestNumber': 'PR-2026-0006',
            'status': 'Approved',
            'requestingDepartment': 'الدهان',
            'requestedBy': 'سارة فؤاد',
            'warehouseName': 'مخزن الدهانات',
            'linesCount': 1,
            'requestedTotal': 12,
            'approvedTotal': 12,
            'remainingApprovedTotal': 5,
            'createdAt': '2026-12-18',
          },
        ],
      };

  Map<String, dynamic> matRequestDetailSnapshot() => {
        'permissions': matPermissions(),
        'request': {
          'requestId': 7,
          'requestNumber': 'PR-2026-0007',
          'status': 'PendingApproval',
          'requestingDepartment': 'النجارة',
          'requestedBy': 'محمود سامي',
          'warehouseName': 'مخزن خامات المصنع',
          'reason': 'استكمال خشب طلبات التسليم',
          'createdAt': '2026-12-20',
          'submittedAt': '2026-12-20',
          'factoryReviewedBy': 'مدير المصنع',
          'factoryReviewedAt': '2026-12-21',
          'factoryReviewNote': 'الكميات مناسبة',
          'linkedInvoices': <Map<String, dynamic>>[],
          'lines': [
            {
              'requestLineId': 11,
              'materialCode': 'M-0001',
              'materialName': 'خشب زان',
              'unit': 'لوح',
              'requestedQuantity': 20,
              'approvedQuantity': 20,
              'invoicedQuantity': 0,
              'remainingApproved': 20,
              'notes': 'درجة أولى',
              'allocations': [
                {
                  'allocationId': 21,
                  'label': 'مخزون عام',
                  'requestedQuantity': 20,
                  'approvedQuantity': 20,
                  'invoicedQuantity': 0,
                  'remainingApproved': 20,
                },
              ],
            },
          ],
        },
      };

  Map<String, dynamic> matInvoicesSnapshot() => {
        'permissions': matPermissions(),
        'invoices': [
          {
            'invoiceId': 12,
            'invoiceNumber': 'MAT-2026-00012',
            'partyName': 'مورّد الأخشاب',
            'warehouseName': 'مخزن خامات المصنع',
            'invoiceDate': '2026-12-20',
            'linesCount': 2,
            'purchaseRequestNumber': 'PR-2026-0006',
            'attachmentsCount': 1,
            'grandTotal': 45000,
            'isReceived': false,
            'status': 'PendingReceipt',
          },
          {
            'invoiceId': 11,
            'invoiceNumber': 'MAT-2026-00011',
            'partyName': 'مورّد الدهانات',
            'warehouseName': 'مخزن الدهانات',
            'invoiceDate': '2026-12-18',
            'linesCount': 1,
            'attachmentsCount': 0,
            'grandTotal': 12000,
            'isReceived': true,
            'status': 'Received',
          },
        ],
      };

  Map<String, dynamic> matInvoiceFormSnapshot() => {
        'permissions': matPermissions(),
        'invoiceNumber': 'MAT-2026-00013',
        'materials': [
          {
            'materialId': 1,
            'code': 'M-0001',
            'name': 'خشب زان',
            'unit': 'لوح',
            'isActive': true,
          },
        ],
        'warehouses': [
          {'warehouseId': 3, 'warehouseName': 'مخزن خامات المصنع'},
        ],
      };

  Map<String, dynamic> matReceiptsSnapshot() => {
        'receipts': [
          {
            'invoiceId': 12,
            'invoiceNumber': 'MAT-2026-00012',
            'partyName': 'مورّد الأخشاب',
            'warehouseName': 'مخزن خامات المصنع',
            'invoiceDate': '2026-12-20',
            'linesCount': 2,
          },
        ],
      };

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';

    Future<void> materialsSnap(
      WidgetTester tester,
      Widget child,
      String name, {
      Size size = const Size(412, 915),
    }) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(tester, _wrap(dark: dark, child: child), name, size: size);
    }

    testWidgets('materials dashboard $suffix', (tester) async {
      await materialsSnap(
        tester,
        MaterialsDashboardScreen(
          userId: 1,
          username: 'ahmed',
          debugSnapshot: matDashboardSnapshot(),
        ),
        'materials_dashboard_$suffix',
        size: const Size(412, 1400),
      );
    });

    testWidgets('material catalog $suffix', (tester) async {
      await materialsSnap(
        tester,
        MaterialCatalogScreen(
          userId: 1,
          username: 'ahmed',
          debugSnapshot: matCatalogSnapshot(),
        ),
        'material_catalog_$suffix',
        size: const Size(412, 1200),
      );
    });

    testWidgets('material stock $suffix', (tester) async {
      await materialsSnap(
        tester,
        MaterialStockScreen(
          userId: 1,
          username: 'ahmed',
          debugSnapshot: matStockSnapshot(),
        ),
        'material_stock_$suffix',
      );
    });

    testWidgets('material requests $suffix', (tester) async {
      await materialsSnap(
        tester,
        MaterialRequestsScreen(
          userId: 1,
          username: 'ahmed',
          debugSnapshot: matRequestsSnapshot(),
        ),
        'material_requests_$suffix',
        size: const Size(412, 1200),
      );
    });

    testWidgets('material request detail $suffix', (tester) async {
      await materialsSnap(
        tester,
        MaterialRequestDetailScreen(
          requestId: 7,
          userId: 1,
          username: 'ahmed',
          debugSnapshot: matRequestDetailSnapshot(),
        ),
        'material_request_detail_$suffix',
        size: const Size(412, 1600),
      );
    });

    testWidgets('material invoices $suffix', (tester) async {
      await materialsSnap(
        tester,
        MaterialInvoicesScreen(
          userId: 1,
          username: 'ahmed',
          debugSnapshot: matInvoicesSnapshot(),
        ),
        'material_invoices_$suffix',
        size: const Size(412, 1200),
      );
    });

    testWidgets('material invoice form $suffix', (tester) async {
      await materialsSnap(
        tester,
        MaterialInvoiceFormScreen(
          userId: 1,
          username: 'ahmed',
          debugSnapshot: matInvoiceFormSnapshot(),
        ),
        'material_invoice_form_$suffix',
        size: const Size(412, 1400),
      );
    });

    testWidgets('material receipts $suffix', (tester) async {
      await materialsSnap(
        tester,
        MaterialReceiptsScreen(
          userId: 1,
          username: 'ahmed',
          debugSnapshot: matReceiptsSnapshot(),
        ),
        'material_receipts_$suffix',
      );
    });

    // ── JobSpec goldens (branch language, both modes) ────────────────
    Map<String, dynamic> jsSheet(num base) => {
          'CClass': {
            'packaging': 500,
            'internalTransport': 300,
            'delivery': 800,
            'loadedWithData': true,
            'lines': [
              {
                'name': 'خشب',
                'statement': 'زان مجفف',
                'notes': '',
                'quantity': 2,
                'amount': base,
              },
              {
                'name': 'دهان',
                'statement': 'أستر مطفي',
                'notes': '',
                'quantity': 1,
                'amount': base * 0.4,
              },
            ],
          },
          'Premium': {
            'packaging': 700,
            'internalTransport': 300,
            'delivery': 800,
            'loadedWithData': true,
            'lines': [
              {
                'name': 'خشب',
                'statement': 'زان مجفف',
                'notes': '',
                'quantity': 2,
                'amount': base * 1.3,
              },
              {
                'name': 'دهان',
                'statement': 'أستر مطفي',
                'notes': '',
                'quantity': 1,
                'amount': base * 0.55,
              },
            ],
          },
          'Elite': {
            'packaging': 900,
            'internalTransport': 400,
            'delivery': 1000,
            'loadedWithData': true,
            'lines': [
              {
                'name': 'خشب',
                'statement': 'زان مجفف',
                'notes': '',
                'quantity': 2,
                'amount': base * 1.7,
              },
              {
                'name': 'دهان',
                'statement': 'أستر مطفي',
                'notes': '',
                'quantity': 1,
                'amount': base * 0.7,
              },
            ],
          },
        };

    testWidgets('job spec search $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: JobSpecSearchScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: {
              'total': 42,
              'rows': [
                {
                  'partyId': 11,
                  'partyName': 'أحمد محمد الرفاعي',
                  'phone': '01000000000',
                  'productCount': 6,
                },
                {
                  'partyId': 12,
                  'partyName': 'محمد الباز',
                  'phone': '01100000000',
                  'productCount': 3,
                },
              ],
            },
          ),
        ),
        'job_spec_search_$suffix',
        size: const Size(412, 915),
      );
    });

    testWidgets('job spec file $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: JobSpecFileScreen(
            userId: 1,
            username: 'ahmed',
            partyId: 11,
            focusProductId: 501,
            debugSnapshot: {
              'party': {
                'partyId': 11,
                'partyName': 'أحمد محمد الرفاعي',
                'phone': '01000000000',
              },
              'permissions': {
                'canPrice': true,
                'canSeeCost': true,
                'canAsk': true,
                'canAnswer': false,
              },
              'cards': [
                {
                  'productId': 501,
                  'name': 'دولاب ملابس ست ضلف',
                  'statusName': 'انتظار التسعير',
                  'isPriced': false,
                  'cannotPrice': false,
                  'needsReply': true,
                  'period': 45,
                  
                  'createdAt': '2026-12-10',
                  
                  'specText': {
                    'real': 'الخامة: زان\nاللون: بني',
                    'none': 'بدون مرايا',
                    'size': 'العرض 240 سم',
                  },
                  'description': 'دولاب بضلف جرار وداخلي مقسم.',
                  'manufacturing': '',
                  'images': [],
                  'invoices': [
                    {
                      'transactionId': 92,
                      'number': 'INV-2026-00092',
                      'invoiceDate': '2026-12-10',
                      'dueDate': '2027-01-20',
                      'deliveryText': 'لم يتم التسليم',
                      'late': false,
                      'delivered': false,
                      'partial': false,
                    },
                  ],
                  'components': [
                    {
                      'name': 'جسم الدولاب',
                      'quantity': 1,
                      'specText': {'real': 'كونتر 18 مم', 'none': '', 'size': ''},
                    },
                  ],
                  'alternatives': [
                    {
                      'alternativeId': 9,
                      'name': 'بديل بضلف مفصلية',
                      'isApproved': false,
                      'summary': 'نفس المقاس بمفصلات ألمانية.',
                      'manufacturing': '',
                      'period': 40,
                      'images': [],
                      'specText': {'real': '', 'none': '', 'size': ''},
                    },
                  ],
                  'notes': [],
                  'changes': [],
                },
                {
                  'productId': 502,
                  'name': 'سرير رئيسي',
                  'statusName': 'تم التسعير',
                  'isPriced': true,
                  'cannotPrice': false,
                  'needsReply': false,
                  'period': 30,
                  
                  'createdAt': '2026-12-08',
                  'specText': {'real': '', 'none': '', 'size': ''},
                  'images': [],
                  'invoices': [],
                  'components': [],
                  'alternatives': [],
                  'notes': [],
                  'changes': [],
                },
              ],
            },
          ),
        ),
        'job_spec_file_$suffix',
        size: const Size(412, 1600),
      );
    });

    testWidgets('job spec pricing $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: JobSpecPricingScreen(
            productId: 501,
            productName: 'دولاب ملابس ست ضلف',
            debugSnapshot: {
              'productName': 'دولاب ملابس ست ضلف',
              'period': 45,
              'manufacturing': 'يُركب في الموقع.',
              'canPrice': true,
              'canSeeCost': true,
              'costs': {'CClass': 42000, 'Premium': 54500, 'Elite': 71300},
              'canKeepCost': true,
              'hasOpenChangeRequest': true,
'itemNames': ['خشب', 'دهان'],
              'sheets': jsSheet(30000),
              'merged': jsSheet(36000),
              'components': [
                {
                  'componentId': 601,
                  'name': 'ضلفة جرار',
                  'quantity': 2,
                },
              ],
              'parts': {'601': jsSheet(6000)},
            },
          ),
        ),
        'job_spec_pricing_$suffix',
        size: const Size(412, 1600),
      );
    });

    // ── Party statement goldens (branch language, both modes) ──────
    // Snapshot carries a collected delivery charge (رسوم توصيل
    // محصلة, «رسوم» badge); goldens cover chronological (default)
    // and grouped-by-invoice view modes in light and dark.
    Map<String, dynamic> partyStatementSnapshot(
      String view, {
      bool groupByInvoice = false,
    }) =>
        {
          'kind': 'Customer',
          'view': view,
          'groupByInvoice': groupByInvoice,
          'branches': [
            {'branchId': 1, 'name': 'المعرض'},
            {'branchId': 2, 'name': 'فرع البارون'},
          ],
          'selected': {
            'partyId': 7,
            'name': 'أحمد محمد الرفاعي',
            'phone': '01001234567',
          },
          'statement': {
            'kind': 'Customer',
            'partyId': 7,
            'partyName': 'أحمد محمد الرفاعي',
            'phone': '01001234567',
            'from': null,
            'to': null,
            'openingBalance': 1000,
            'totalDebit': 10000,
            'totalCredit': 5500,
            'closingBalance': 5500,
            'overdue': 6000,
            'lastMovementDate': '2026-12-06',
            'movements': [
              {
                'partyId': 7,
                'date': '2026-12-01',
                'kind': 'فاتورة مبيعات',
                'reference': 'INV-2026-00092',
                'debit': 10000,
                'credit': 0,
                'runningBalance': 11000,
                'isInvoice': true,
                'transactionId': 92,
                'refId': 92,
                'sortOrder': 1,
                'notes': null,
              },
              {
                'partyId': 7,
                'date': '2026-12-05',
                'kind': 'دفعة من العميل',
                'reference': 'INV-2026-00092',
                'debit': 0,
                'credit': 4000,
                'runningBalance': 7000,
                'isInvoice': false,
                'transactionId': 92,
                'refId': 55,
                'sortOrder': 2,
                'notes': 'نقدى',
              },
              {
                'partyId': 7,
                'date': '2026-12-05',
                'kind': 'رسوم توصيل محصلة',
                'reference': 'INV-2026-00092',
                'debit': 0,
                'credit': 1000,
                'runningBalance': 6000,
                'isInvoice': false,
                'isCharge': true,
                'transactionId': 92,
                'refId': 501,
                'sortOrder': 2,
                'notes': 'محصلة بالخزنة',
              },
              {
                'partyId': 7,
                'date': '2026-12-06',
                'kind': 'دفعة مقدمة',
                'reference': 'عربون',
                'debit': 0,
                'credit': 500,
                'runningBalance': 5500,
                'isInvoice': false,
                'transactionId': null,
                'refId': 9,
                'sortOrder': 2,
                'notes': null,
              },
            ],
            'aging': [
              {'label': 'حالي', 'amount': 0, 'count': 0, 'invoiceIds': []},
              {
                'label': 'من 1 إلى 30 يوم',
                'amount': 6000,
                'count': 1,
                'invoiceIds': [92],
              },
              {
                'label': 'من 31 إلى 60 يوم',
                'amount': 0,
                'count': 0,
                'invoiceIds': [],
              },
              {
                'label': 'من 61 إلى 90 يوم',
                'amount': 0,
                'count': 0,
                'invoiceIds': [],
              },
              {
                'label': 'أكثر من 90 يوم',
                'amount': 0,
                'count': 0,
                'invoiceIds': [],
              },
            ],
            'invoices': [
              {
                'transactionId': 92,
                'reference': 'INV-2026-00092',
                'isMirror': false,
                'date': '2026-12-01',
                'dueDate': '2026-12-20',
                'total': 10000,
                'paid': 4000,
                'remaining': 6000,
                'isSettled': false,
                'ageDays': 2,
                'ageLabel': 'من 1 إلى 30 يوم',
              },
            ],
          },
          'balances': [
            {
              'partyId': 7,
              'name': 'أحمد محمد الرفاعي',
              'phone': '01001234567',
              'balance': 5500,
              'balanceLabel': 'عليه',
              'overdue': 6000,
              'lastMovementDate': '2026-12-06',
            },
            {
              'partyId': 8,
              'name': 'رامي منير',
              'phone': '01009876543',
              'balance': -500,
              'balanceLabel': 'له',
              'overdue': 0,
              'lastMovementDate': '2026-12-10',
            },
          ],
        };

    testWidgets('party statement $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: PartyStatementScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: partyStatementSnapshot('statement'),
          ),
        ),
        'party_statement_$suffix',
        size: const Size(412, 1850),
      );
    });

    testWidgets('party statement grouped $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: PartyStatementScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: partyStatementSnapshot(
              'statement',
              groupByInvoice: true,
            ),
          ),
        ),
        'party_statement_grouped_$suffix',
        size: const Size(412, 1850),
      );
    });

    testWidgets('party balances $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: PartyStatementScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: partyStatementSnapshot('balances'),
          ),
        ),
        'party_balances_$suffix',
        size: const Size(412, 1200),
      );
    });

    testWidgets('maintenance orders $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: MaintenanceOrdersScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: maintOrdersSnapshot(),
          ),
        ),
        'maintenance_orders_$suffix',
        size: const Size(412, 1600),
      );
    });

    testWidgets('maintenance order detail $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: MaintenanceOrderDetailScreen(
            maintenanceId: 2,
            userId: 1,
            username: 'ahmed',
            debugSnapshot: maintOrderDetailSnapshot(),
          ),
        ),
        'maintenance_order_detail_$suffix',
        size: const Size(412, 2400),
      );
    });

    testWidgets('maintenance plan $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: MaintenancePlanScreen(
            planId: 19,
            userId: 1,
            username: 'ahmed',
            debugSnapshot: maintPlanSnapshot(),
          ),
        ),
        'maintenance_plan_$suffix',
        size: const Size(412, 1600),
      );
    });
    testWidgets('crm reports index $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: CrmReportsScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: crmReportsSnapshot(),
          ),
        ),
        'crm_reports_$suffix',
        size: const Size(412, 915),
      );
    });

    testWidgets('crm report detail $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: CrmReportDetailScreen(
            userId: 1,
            username: 'ahmed',
            report: const {
              'key': 'pipeline',
              'title': 'خط أنابيب المبيعات',
              'description': 'عدد الفرص وقيمتها في كل مرحلة',
              'employeeFilter': true,
              'hasPeriod': true,
            },
            employees: const [
              {'id': 9, 'name': 'محمود سامي'},
            ],
            debugSnapshot: crmReportDetailSnapshot(),
          ),
        ),
        'crm_report_detail_$suffix',
        size: const Size(412, 1200),
      );
    });

    testWidgets('crm calendar $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: CrmCalendarScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: crmCalendarSnapshot(),
          ),
        ),
        'crm_calendar_$suffix',
        size: const Size(412, 915),
      );
    });

    testWidgets('crm interaction log $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: CrmInteractionLogScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: crmInteractionLogSnapshot(),
          ),
        ),
        'crm_interaction_log_$suffix',
        size: const Size(412, 1200),
      );
    });

    testWidgets('crm client file $suffix', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await ThemeService().setDarkMode(dark);
      await snap(
        tester,
        _wrap(
          dark: dark,
          child: CrmClientFileScreen(
            userId: 1,
            username: 'ahmed',
            debugSnapshot: crmClientFileSnapshot(),
          ),
        ),
        'crm_client_file_$suffix',
        size: const Size(412, 1200),
      );
    });

  }
}
