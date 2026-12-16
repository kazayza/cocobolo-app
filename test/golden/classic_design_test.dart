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
        'rows': [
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
}
